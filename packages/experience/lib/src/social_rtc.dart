import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'phase5.dart';

abstract interface class SocialRtcOfferProvider {
  Future<String> createOffer(SocialCall call);
  Future<void> close();
}

typedef SocialRtcOfferProviderFactory = SocialRtcOfferProvider Function();

enum SocialPeerState { preparing, connecting, connected, failed, closed }

abstract interface class SocialRtcPeer implements SocialRtcOfferProvider {
  Stream<SocialPeerState> get states;
  Stream<String> get candidates;
  Future<String> answer(SocialCall call, String offer);
  Future<void> acceptAnswer(String answer);
  Future<void> addCandidate(String candidate);
  Widget? get localVideo;
  Widget? get remoteVideo;
}

final class SocialIceConfiguration {
  const SocialIceConfiguration(this.servers, this.expiresAt);
  final List<Map<String, Object?>> servers;
  final DateTime expiresAt;
  factory SocialIceConfiguration.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value['transport_policy'] != 'relay') {
      throw const FormatException('Secure relay policy is required.');
    }
    final expiry = DateTime.tryParse(value['expires_at'] as String? ?? '');
    final raw = value['ice_servers'];
    if (expiry == null ||
        !expiry.isAfter(DateTime.now().toUtc()) ||
        expiry.isAfter(
          DateTime.now().toUtc().add(const Duration(minutes: 5)),
        ) ||
        raw is! List<Object?> ||
        raw.isEmpty ||
        raw.length > 8) {
      throw const FormatException('ICE configuration is unavailable.');
    }
    final servers = <Map<String, Object?>>[];
    bool hasTurn = false;
    for (final item in raw) {
      if (item is! Map<String, Object?> || item['urls'] is! List<Object?>) {
        throw const FormatException('Invalid relay configuration.');
      }
      final urls = item['urls']! as List<Object?>;
      if (urls.isEmpty || urls.length > 8) {
        throw const FormatException('Invalid relay URLs.');
      }
      bool turn = false;
      for (final entry in urls) {
        if (entry is! String || entry.length > 512) {
          throw const FormatException('Invalid ICE address.');
        }
        final parsed = Uri.tryParse(entry);
        if (parsed == null ||
            !const {'turn', 'turns', 'stun', 'stuns'}.contains(parsed.scheme) ||
            parsed.path.isEmpty ||
            entry.contains('@') ||
            entry.contains('\r') ||
            entry.contains('\n') ||
            parsed.hasFragment) {
          throw const FormatException('Invalid ICE address.');
        }
        final host = Uri.tryParse('https://${parsed.path}');
        if (host == null ||
            host.host.isEmpty ||
            host.path.isNotEmpty ||
            host.userInfo.isNotEmpty) {
          throw const FormatException('Invalid ICE host.');
        }
        if (const {'turn', 'turns'}.contains(parsed.scheme)) turn = true;
      }
      if (turn &&
          (item['username'] is! String ||
              (item['username']! as String).isEmpty ||
              (item['username']! as String).length > 512 ||
              item['credential'] is! String ||
              (item['credential']! as String).isEmpty ||
              (item['credential']! as String).length > 4096)) {
        throw const FormatException('Fresh TURN credentials are required.');
      }
      hasTurn = hasTurn || turn;
      servers.add({
        'urls': urls.cast<String>(),
        if (item['username'] != null) 'username': item['username'],
        if (item['credential'] != null) 'credential': item['credential'],
      });
    }
    if (!hasTurn) throw const FormatException('Secure TURN relay is required.');
    return SocialIceConfiguration(List.unmodifiable(servers), expiry);
  }
}

final class SocialRelayFrame {
  const SocialRelayFrame({
    required this.sequence,
    required this.type,
    required this.payload,
  });
  final int sequence;
  final String type, payload;
  factory SocialRelayFrame.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value['sequence'] is! int ||
        (value['sequence']! as int) < 1 ||
        !const {'OFFER', 'ANSWER', 'ICE', 'END'}.contains(value['type']) ||
        value['payload'] is! String ||
        utf8.encode(value['payload']! as String).length > 16384) {
      throw const FormatException('Invalid relay frame.');
    }
    return SocialRelayFrame(
      sequence: value['sequence']! as int,
      type: value['type']! as String,
      payload: value['payload']! as String,
    );
  }
}

final class SocialRelayPage {
  const SocialRelayPage(this.frames, this.cursor);
  final List<SocialRelayFrame> frames;
  final int cursor;
  factory SocialRelayPage.fromJson(Object? value) {
    if (value is! Map<String, Object?> || value['items'] is! List<Object?>) {
      throw const FormatException('Invalid relay page.');
    }
    final cursor = int.tryParse(value['next_cursor'] as String? ?? '');
    final frames = (value['items']! as List<Object?>)
        .map(SocialRelayFrame.fromJson)
        .toList();
    if (cursor == null ||
        cursor < 0 ||
        frames.length > 50 ||
        frames.any((f) => f.sequence > cursor)) {
      throw const FormatException('Invalid relay cursor.');
    }
    return SocialRelayPage(frames, cursor);
  }
}

enum SocialCallingAvailability { checking, available, disabled, unavailable }

final class SocialCallInbox {
  const SocialCallInbox({required this.callingAvailable, required this.items});
  final bool callingAvailable;
  final List<SocialCall> items;

  factory SocialCallInbox.fromJson(Object? value) {
    if (value is! Map<String, Object?> || value['items'] is! List<Object?>) {
      throw const FormatException('Invalid incoming call inbox.');
    }
    final available = value['calling_available'];
    final items = value['items']! as List<Object?>;
    if ((value.containsKey('calling_available') && available is! bool) ||
        (available == false && items.isNotEmpty) ||
        items.length > 100) {
      throw const FormatException('Invalid calling availability.');
    }
    return SocialCallInbox(
      callingAvailable: available != false,
      items: List.unmodifiable(items.map(SocialCall.fromJson)),
    );
  }
}

abstract interface class SocialCallRelayRemote {
  Future<SocialCallInbox> incomingCalls({
    ApiCancellationToken? cancellationToken,
  });
  Future<SocialCall> callSession(String id);
  Future<SocialRelayPage> callFrames(String id, int after);
  Future<SocialCall> sendCallFrame(
    String id,
    String type,
    String payload,
    String key,
  );
  Future<SocialIceConfiguration> callIce(String id);
}

/// Owns one foreground call. Server ANSWERED never implies media connected.
final class SocialRtcCallController extends ChangeNotifier {
  SocialRtcCallController({
    required this.call,
    required this.peer,
    required this.remote,
    required this.incoming,
    this.onClosed,
  }) {
    _stateSubscription = peer.states.listen((state) {
      if (_closed) return;
      mediaState = state;
      if (state == SocialPeerState.failed || state == SocialPeerState.closed) {
        unawaited(end());
      } else {
        _notify();
      }
    });
    _candidateSubscription = peer.candidates.listen((value) {
      if (_closed || value.isEmpty) return;
      if (_localCandidates.length >= 64) {
        unawaited(_fail());
        return;
      }
      _localCandidates.add(value);
      if (_descriptionSent) unawaited(_flushCandidates());
    });
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(poll()),
    );
    unawaited(poll());
  }
  final SocialRtcPeer peer;
  final SocialCallRelayRemote remote;
  final bool incoming;
  final VoidCallback? onClosed;
  SocialCall call;
  SocialPeerState mediaState = SocialPeerState.preparing;
  bool accepted = false, busy = false;
  String? message;
  bool _closed = false,
      _disposed = false,
      _polling = false,
      _descriptionSent = false,
      _answering = false,
      _flushing = false;
  int _cursor = 0, _pollFailures = 0;
  String? _offer;
  final _localCandidates = <String>[];
  final _remoteCandidates = <String>[];
  Timer? _timer;
  StreamSubscription<SocialPeerState>? _stateSubscription;
  StreamSubscription<String>? _candidateSubscription;
  Future<void> _sendTail = Future.value();
  bool get closed => _closed;
  Future<void> connect() async {
    if (_closed || accepted || busy) return;
    accepted = true;
    busy = true;
    message = null;
    _notify();
    try {
      // Creation and command replay may return an earlier RINGING snapshot.
      // Recheck current authorization and expiry before enabling native capture.
      final current = await remote.callSession(call.id);
      if (_closed) return;
      _validateSession(current);
      call = current;
      if (call.status == 'ENDED' ||
          !call.expiresAt.isAfter(DateTime.now().toUtc())) {
        await end(notifyRemote: false);
        return;
      }
      if (!incoming) {
        final offer = await peer.createOffer(call);
        if (_closed) return;
        await _send('OFFER', offer);
        if (_closed) return;
        _descriptionSent = true;
        for (final candidate in List<String>.of(_remoteCandidates)) {
          await peer.addCandidate(candidate);
        }
        _remoteCandidates.clear();
        await _flushCandidates();
      } else {
        await _answerIfReady();
      }
      if (!_closed && mediaState != SocialPeerState.connected) {
        mediaState = SocialPeerState.connecting;
        _notify();
      }
    } catch (_) {
      await _fail();
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> _answerIfReady() async {
    if (_closed ||
        !incoming ||
        !accepted ||
        _offer == null ||
        _descriptionSent ||
        _answering) {
      return;
    }
    _answering = true;
    try {
      final answer = await peer.answer(call, _offer!);
      if (_closed) return;
      await _send('ANSWER', answer);
      if (_closed) return;
      _descriptionSent = true;
      for (final candidate in List<String>.of(_remoteCandidates)) {
        await peer.addCandidate(candidate);
      }
      _remoteCandidates.clear();
      await _flushCandidates();
    } finally {
      _answering = false;
    }
  }

  Future<void> _send(String type, String payload) {
    if (_closed) return Future.value();
    final key = IdempotencyKey.generate();
    final operation = _sendTail.then((_) async {
      if (_closed) return;
      // A single ambiguous retry retains exactly the same command key/payload.
      try {
        call = await remote.sendCallFrame(call.id, type, payload, key);
      } catch (_) {
        if (_closed) rethrow;
        call = await remote.sendCallFrame(call.id, type, payload, key);
      }
    });
    _sendTail = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _flushCandidates() async {
    if (_flushing || !_descriptionSent || _closed) return;
    _flushing = true;
    try {
      while (_localCandidates.isNotEmpty && !_closed) {
        final value = _localCandidates.first;
        await _send('ICE', value);
        _localCandidates.removeAt(0);
      }
    } catch (_) {
      await _fail();
    } finally {
      _flushing = false;
    }
  }

  Future<void> poll() async {
    if (_closed || _polling) return;
    _polling = true;
    try {
      final current = await remote.callSession(call.id);
      if (_closed) return;
      _validateSession(current);
      call = current;
      if (call.status == 'ENDED' ||
          !call.expiresAt.isAfter(DateTime.now().toUtc())) {
        await end(notifyRemote: false);
        return;
      }
      final page = await remote.callFrames(call.id, _cursor);
      if (_closed) return;
      if (page.cursor < _cursor) {
        throw const FormatException('Relay cursor regressed.');
      }
      for (final frame in page.frames) {
        if (frame.sequence <= _cursor) continue;
        if (frame.type == 'END') {
          await end(notifyRemote: false);
          return;
        }
        if (frame.type == 'OFFER' && incoming) {
          _offer = frame.payload;
          await _answerIfReady();
        }
        if (frame.type == 'ANSWER' && !incoming && accepted) {
          await peer.acceptAnswer(frame.payload);
        }
        if (frame.type == 'ICE') {
          if (!accepted || !_descriptionSent) {
            if (_remoteCandidates.length >= 64) {
              throw const FormatException('Too many candidates.');
            }
            _remoteCandidates.add(frame.payload);
          } else {
            await peer.addCandidate(frame.payload);
          }
        }
        _cursor = frame.sequence;
      }
      _cursor = page.cursor;
      _pollFailures = 0;
      _notify();
    } catch (_) {
      if (++_pollFailures >= 3) {
        await _fail();
      }
    } finally {
      _polling = false;
    }
  }

  void _validateSession(SocialCall current) {
    if (current.id != call.id ||
        current.conversationId != call.conversationId ||
        current.kind != call.kind ||
        !const {'RINGING', 'ANSWERED', 'ENDED'}.contains(current.status)) {
      throw const FormatException('Invalid call session.');
    }
  }

  Future<void> _fail() async {
    message = 'Secure calling could not connect. Try again later.';
    mediaState = SocialPeerState.failed;
    await end();
  }

  Future<void> end({bool notifyRemote = true}) async {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    // Invalidate callbacks synchronously above and stop capture before waiting
    // for stream cancellation or any network shutdown attempt.
    try {
      await peer.close();
    } catch (_) {}
    await _candidateSubscription?.cancel();
    await _stateSubscription?.cancel();
    if (notifyRemote) {
      try {
        await remote.sendCallFrame(
          call.id,
          'END',
          '',
          IdempotencyKey.generate(),
        );
      } catch (_) {}
    }
    if (mediaState != SocialPeerState.failed) {
      mediaState = SocialPeerState.closed;
    }
    onClosed?.call();
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(end());
    super.dispose();
  }
}
