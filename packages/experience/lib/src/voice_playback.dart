import 'dart:async';
import 'package:flutter/foundation.dart';

final class SocialVoiceGrant {
  const SocialVoiceGrant({
    required this.assetId,
    required this.url,
    required this.contentType,
    required this.expiresAt,
  });
  final String assetId, contentType;
  final Uri url;
  final DateTime expiresAt;
  factory SocialVoiceGrant.fromJson(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('Invalid voice playback grant.');
    }
    final id = value['asset_id'],
        raw = value['url'],
        type = value['content_type'],
        expires = value['expires_at'];
    final url = raw is String ? Uri.tryParse(raw) : null;
    final expiry = expires is String
        ? DateTime.tryParse(expires)?.toUtc()
        : null;
    if (id is! String ||
        !RegExp(
          r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$',
        ).hasMatch(id) ||
        url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        !const {
          'audio/mp4',
          'audio/aac',
          'audio/m4a',
          'audio/x-m4a',
        }.contains(type) ||
        expiry == null) {
      throw const FormatException('Invalid voice playback grant.');
    }
    return SocialVoiceGrant(
      assetId: id,
      url: url,
      contentType: type! as String,
      expiresAt: expiry,
    );
  }
}

abstract interface class SocialVoicePlaybackRemote {
  Future<SocialVoiceGrant> resolveVoice(
    String conversationId,
    String messageId,
  );
}

enum SocialVoicePlayerEvent { ended, failed }

abstract interface class SocialVoicePlayer {
  Stream<SocialVoicePlayerEvent> get events;
  Future<void> play(Uri url);
  Future<void> dispose();
}

typedef SocialVoicePlayerFactory = SocialVoicePlayer Function();

/// Signed URLs live only in the active player. A new explicit Play always asks
/// the participant-authorized endpoint for a fresh grant, and never uses API
/// credentials to read object storage. Nothing in observable state contains URL.
final class SocialVoicePlaybackController extends ChangeNotifier {
  SocialVoicePlaybackController(
    this.remote,
    this.factory, {
    DateTime Function()? clock,
    VoidCallback? onDisposed,
  }) : _clock = clock ?? DateTime.now,
       _onDisposed = onDisposed;
  final SocialVoicePlaybackRemote remote;
  final SocialVoicePlayerFactory factory;
  final DateTime Function() _clock;
  final VoidCallback? _onDisposed;
  SocialVoicePlayer? _player;
  StreamSubscription<SocialVoicePlayerEvent>? _events;
  Timer? _expiry;
  int _generation = 0;
  bool _disposed = false, loading = false, playing = false;
  String? messageId, message;
  Future<void> play(String conversationId, String id) async {
    if (_disposed) return;
    final generation = ++_generation;
    await _release();
    if (_disposed || generation != _generation) return;
    loading = true;
    playing = false;
    messageId = id;
    message = null;
    notifyListeners();
    try {
      final grant = await remote.resolveVoice(conversationId, id);
      if (_disposed || generation != _generation) return;
      final remaining = grant.expiresAt.difference(_clock().toUtc());
      if (remaining <= Duration.zero ||
          remaining > const Duration(seconds: 65)) {
        throw const FormatException('Voice playback grant expired.');
      }
      final player = factory();
      _player = player;
      _events = player.events.listen((event) {
        if (_disposed || generation != _generation) return;
        if (event == SocialVoicePlayerEvent.failed) {
          message = 'The voice note could not be played. Try again.';
        }
        unawaited(stop());
      });
      _expiry = Timer(remaining, () {
        if (generation == _generation) unawaited(stop());
      });
      await player.play(grant.url);
      if (_disposed || generation != _generation) {
        await player.dispose();
        return;
      }
      loading = false;
      playing = true;
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      await _release();
      loading = false;
      playing = false;
      message = 'The voice note could not be played. Try again.';
      notifyListeners();
    }
  }

  Future<void> stop() async {
    ++_generation;
    loading = false;
    playing = false;
    messageId = null;
    if (!_disposed) notifyListeners();
    await _release();
  }

  Future<void> _release() async {
    _expiry?.cancel();
    _expiry = null;
    final events = _events;
    _events = null;
    final player = _player;
    _player = null;
    await events?.cancel();
    try {
      await player?.dispose();
    } catch (_) {
      /* Never expose native error text or signed URLs. */
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    ++_generation;
    unawaited(_release());
    _onDisposed?.call();
    super.dispose();
  }
}
