import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

/// A native foreground peer. Relay credentials are fetched per call and retained
/// only in memory; no public STUN/TURN defaults or background capture are used.
final class NativeSocialRtcPeer implements SocialRtcPeer {
  NativeSocialRtcPeer({
    required this.iceProvider,
    Future<RTCPeerConnection> Function(Map<String, dynamic>)? peerFactory,
    Future<MediaStream> Function(Map<String, dynamic>)? mediaFactory,
    RTCVideoRenderer Function()? rendererFactory,
  }) : _peerFactory =
           peerFactory ??
           ((configuration) => createPeerConnection(configuration)),
       _mediaFactory =
           mediaFactory ??
           ((constraints) => navigator.mediaDevices.getUserMedia(constraints)),
       _localRenderer = (rendererFactory ?? RTCVideoRenderer.new)(),
       _remoteRenderer = (rendererFactory ?? RTCVideoRenderer.new)();
  final Future<SocialIceConfiguration> Function(String callId) iceProvider;
  final _states = StreamController<SocialPeerState>.broadcast();
  final _candidates = StreamController<String>.broadcast();
  final Future<RTCPeerConnection> Function(Map<String, dynamic>) _peerFactory;
  final Future<MediaStream> Function(Map<String, dynamic>) _mediaFactory;
  final RTCVideoRenderer _localRenderer, _remoteRenderer;
  RTCPeerConnection? _peer;
  MediaStream? _local;
  bool _closed = false,
      _localReady = false,
      _remoteReady = false,
      _remoteDescription = false;
  final _pendingRemote = <RTCIceCandidate>[];
  Timer? _credentialExpiry;
  @override
  Stream<SocialPeerState> get states => _states.stream;
  @override
  Stream<String> get candidates => _candidates.stream;
  @override
  Widget? get localVideo => _localReady && !_closed
      ? RTCVideoView(
          _localRenderer,
          mirror: true,
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
        )
      : null;
  @override
  Widget? get remoteVideo => _remoteReady && !_closed
      ? RTCVideoView(
          _remoteRenderer,
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
        )
      : null;
  void _state(SocialPeerState state) {
    if (!_closed && !_states.isClosed) _states.add(state);
  }

  Future<RTCPeerConnection> _initialize(SocialCall call) async {
    if (_closed) throw StateError('Call closed.');
    final config = await iceProvider(call.id);
    if (_closed) throw StateError('Call closed.');
    if (!config.expiresAt.isAfter(DateTime.now().toUtc())) {
      throw StateError('Relay credentials expired.');
    }
    _credentialExpiry = Timer(
      config.expiresAt.difference(DateTime.now().toUtc()),
      () {
        _state(SocialPeerState.failed);
        unawaited(close());
      },
    );
    final peer = await _peerFactory({
      'iceServers': config.servers,
      'iceTransportPolicy': 'relay',
      'sdpSemantics': 'unified-plan',
    });
    _peer = peer;
    if (_closed) {
      await _cleanup();
      throw StateError('Call closed.');
    }
    peer.onConnectionState = (state) {
      _state(switch (state) {
        RTCPeerConnectionState.RTCPeerConnectionStateConnected =>
          SocialPeerState.connected,
        RTCPeerConnectionState.RTCPeerConnectionStateFailed =>
          SocialPeerState.failed,
        RTCPeerConnectionState.RTCPeerConnectionStateClosed =>
          SocialPeerState.closed,
        _ => SocialPeerState.connecting,
      });
    };
    peer.onIceCandidate = (candidate) {
      if (!_closed &&
          candidate.candidate?.isNotEmpty == true &&
          !_candidates.isClosed) {
        _candidates.add(
          jsonEncode({
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          }),
        );
      }
    };
    peer.onTrack = (event) {
      if (!_closed && _remoteReady && event.streams.isNotEmpty) {
        _remoteRenderer.srcObject = event.streams.first;
      }
    };
    if (call.kind == 'VIDEO') {
      await _localRenderer.initialize();
      _localReady = true;
      if (_closed) {
        await _cleanup();
        throw StateError('Call closed.');
      }
    }
    await _remoteRenderer.initialize();
    _remoteReady = true;
    if (_closed) {
      await _cleanup();
      throw StateError('Call closed.');
    }
    final stream = await _mediaFactory({
      'audio': true,
      'video': call.kind == 'VIDEO'
          ? {
              'facingMode': 'user',
              'width': {'ideal': 640},
              'height': {'ideal': 480},
              'frameRate': {'ideal': 24},
            }
          : false,
    });
    _local = stream;
    if (_closed) {
      await _cleanup();
      throw StateError('Call closed.');
    }
    if (_localReady) _localRenderer.srcObject = stream;
    for (final track in stream.getTracks()) {
      await peer.addTrack(track, stream);
      if (_closed) {
        await _cleanup();
        throw StateError('Call closed.');
      }
    }
    _state(SocialPeerState.connecting);
    return peer;
  }

  String _encode(RTCSessionDescription value) {
    final sdp = value.sdp;
    if (sdp == null || utf8.encode(sdp).length > 15000) {
      throw const FormatException('Session description unavailable.');
    }
    final payload = jsonEncode({'type': value.type, 'sdp': sdp});
    if (utf8.encode(payload).length > 16384) {
      throw const FormatException('Session description exceeds relay limits.');
    }
    return payload;
  }

  RTCSessionDescription _decode(String payload, String type) {
    final value = jsonDecode(payload);
    if (value is! Map<String, dynamic> ||
        value['type'] != type ||
        value['sdp'] is! String ||
        utf8.encode(value['sdp'] as String).length > 15000) {
      throw const FormatException('Invalid peer description.');
    }
    return RTCSessionDescription(value['sdp'] as String, type);
  }

  @override
  Future<String> createOffer(SocialCall call) async {
    final peer = await _initialize(call);
    final offer = await peer.createOffer();
    await peer.setLocalDescription(offer);
    if (_closed) throw StateError('Call closed.');
    return _encode(offer);
  }

  @override
  Future<String> answer(SocialCall call, String offer) async {
    final peer = await _initialize(call);
    await peer.setRemoteDescription(_decode(offer, 'offer'));
    _remoteDescription = true;
    await _flushRemote();
    final answer = await peer.createAnswer();
    await peer.setLocalDescription(answer);
    if (_closed) throw StateError('Call closed.');
    return _encode(answer);
  }

  @override
  Future<void> acceptAnswer(String answer) async {
    final peer = _peer;
    if (_closed || peer == null) throw StateError('Call closed.');
    await peer.setRemoteDescription(_decode(answer, 'answer'));
    _remoteDescription = true;
    await _flushRemote();
  }

  @override
  Future<void> addCandidate(String payload) async {
    if (_closed) return;
    final value = jsonDecode(payload);
    if (value is! Map<String, dynamic> ||
        value['candidate'] is! String ||
        (value['candidate'] as String).length > 8192 ||
        (value['sdpMid'] != null && value['sdpMid'] is! String) ||
        (value['sdpMLineIndex'] != null &&
            (value['sdpMLineIndex'] is! int ||
                (value['sdpMLineIndex'] as int) < 0 ||
                (value['sdpMLineIndex'] as int) > 64))) {
      throw const FormatException('Invalid ICE candidate.');
    }
    final candidate = RTCIceCandidate(
      value['candidate'] as String,
      value['sdpMid'] as String?,
      value['sdpMLineIndex'] as int?,
    );
    if (!_remoteDescription) {
      if (_pendingRemote.length >= 64) {
        throw const FormatException('Too many ICE candidates.');
      }
      _pendingRemote.add(candidate);
    } else {
      await _peer?.addCandidate(candidate);
    }
  }

  Future<void> _flushRemote() async {
    while (_pendingRemote.isNotEmpty && !_closed) {
      await _peer?.addCandidate(_pendingRemote.removeAt(0));
    }
  }

  Future<void> _cleanup() async {
    final stream = _local;
    _local = null;
    final peer = _peer;
    _peer = null;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        try {
          await track.stop();
        } catch (_) {}
      }
      try {
        await stream.dispose();
      } catch (_) {}
    }
    if (peer != null) {
      peer.onIceCandidate = null;
      peer.onTrack = null;
      peer.onConnectionState = null;
      try {
        await peer.close();
      } catch (_) {}
      try {
        await peer.dispose();
      } catch (_) {}
    }
    if (_localReady) {
      _localReady = false;
      try {
        _localRenderer.srcObject = null;
        await _localRenderer.dispose();
      } catch (_) {}
    }
    if (_remoteReady) {
      _remoteReady = false;
      try {
        _remoteRenderer.srcObject = null;
        await _remoteRenderer.dispose();
      } catch (_) {}
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _credentialExpiry?.cancel();
    _pendingRemote.clear();
    await _cleanup();
    await _states.close();
    await _candidates.close();
  }
}
