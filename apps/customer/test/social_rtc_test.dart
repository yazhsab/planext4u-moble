import 'dart:async';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_customer/social_rtc.dart';

class _Track implements MediaStreamTrack {
  bool stopped = false;
  @override
  Future<void> stop() async {
    stopped = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Stream implements MediaStream {
  final _Track track = _Track();
  bool disposed = false;
  @override
  List<MediaStreamTrack> getTracks() => [track];
  @override
  Future<void> dispose() async {
    disposed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Renderer implements RTCVideoRenderer {
  bool initialized = false, disposed = false;
  @override
  Future<void> initialize() async {
    initialized = true;
  }

  @override
  set srcObject(MediaStream? value) {}
  @override
  Future<void> dispose() async {
    disposed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Connection implements RTCPeerConnection {
  @override
  void Function(RTCPeerConnectionState)? onConnectionState;
  @override
  void Function(RTCIceCandidate)? onIceCandidate;
  @override
  void Function(RTCTrackEvent)? onTrack;
  bool closed = false, disposed = false;
  Map<String, dynamic>? configuration;
  final events = <String>[];
  @override
  Future<RTCRtpSender> addTrack(
    MediaStreamTrack track, [
    MediaStream? stream,
  ]) async => _Sender();
  @override
  Future<RTCSessionDescription> createOffer([
    Map<String, dynamic>? constraints,
  ]) async => RTCSessionDescription('native-offer', 'offer');
  @override
  Future<RTCSessionDescription> createAnswer([
    Map<String, dynamic>? constraints,
  ]) async => RTCSessionDescription('native-answer', 'answer');
  @override
  Future<void> setLocalDescription(RTCSessionDescription description) async {
    events.add('local:${description.type}');
  }

  @override
  Future<void> setRemoteDescription(RTCSessionDescription description) async {
    events.add('remote:${description.type}');
  }

  @override
  Future<void> addCandidate(RTCIceCandidate candidate) async {
    events.add('candidate:${candidate.candidate}');
  }

  @override
  Future<void> close() async {
    closed = true;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sender implements RTCRtpSender {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SocialCall _call() => SocialCall(
  id: 'call-native-test',
  conversationId: 'conversation-test',
  kind: 'AUDIO',
  status: 'RINGING',
  signalCount: 0,
  expiresAt: DateTime.now().add(const Duration(minutes: 2)),
);
void main() {
  test(
    'native peer buffers ICE until the remote description is installed',
    () async {
      final connection = _Connection(), stream = _Stream();
      final peer = NativeSocialRtcPeer(
        iceProvider: (_) async => SocialIceConfiguration([
          {
            'urls': ['turns:relay.example:5349'],
            'username': 'ephemeral',
            'credential': 'ephemeral',
          },
        ], DateTime.now().add(const Duration(minutes: 1))),
        peerFactory: (_) async => connection,
        mediaFactory: (_) async => stream,
        rendererFactory: _Renderer.new,
      );
      await peer.addCandidate(
        '{"candidate":"early-remote","sdpMid":"audio","sdpMLineIndex":0}',
      );
      expect(connection.events, isEmpty);
      final answer = await peer.answer(
        _call(),
        '{"type":"offer","sdp":"peer-offer"}',
      );
      expect(answer, contains('native-answer'));
      expect(connection.events, [
        'remote:offer',
        'candidate:early-remote',
        'local:answer',
      ]);
      await peer.addCandidate(
        '{"candidate":"late-remote","sdpMid":"audio","sdpMLineIndex":0}',
      );
      expect(connection.events.last, 'candidate:late-remote');
      await peer.close();
      expect(stream.track.stopped, isTrue);
    },
  );
  test(
    'expired relay credentials never request camera or microphone',
    () async {
      var mediaRequests = 0, peerRequests = 0;
      final peer = NativeSocialRtcPeer(
        iceProvider: (_) async => SocialIceConfiguration(
          [],
          DateTime.now().subtract(const Duration(seconds: 1)),
        ),
        peerFactory: (_) async {
          peerRequests++;
          return _Connection();
        },
        mediaFactory: (_) async {
          mediaRequests++;
          return _Stream();
        },
        rendererFactory: _Renderer.new,
      );
      await expectLater(peer.createOffer(_call()), throwsStateError);
      expect(mediaRequests, 0);
      expect(peerRequests, 0);
      await peer.close();
    },
  );
  test(
    'closing during permission prompt immediately invalidates late camera/microphone stream',
    () async {
      final connection = _Connection(),
          stream = _Stream(),
          renderers = <_Renderer>[];
      final permission = Completer<MediaStream>();
      final requested = Completer<void>();
      final peer = NativeSocialRtcPeer(
        iceProvider: (_) async => SocialIceConfiguration([
          {
            'urls': ['turns:relay.example:5349'],
            'username': 'ephemeral',
            'credential': 'ephemeral',
          },
        ], DateTime.now().add(const Duration(minutes: 1))),
        peerFactory: (config) async {
          connection.configuration = config;
          return connection;
        },
        mediaFactory: (_) {
          requested.complete();
          return permission.future;
        },
        rendererFactory: () {
          final renderer = _Renderer();
          renderers.add(renderer);
          return renderer;
        },
      );
      final offer = peer.createOffer(_call());
      final failed = expectLater(offer, throwsStateError);
      await requested.future.timeout(const Duration(seconds: 2));
      await peer.close();
      permission.complete(stream);
      await failed;
      expect(stream.track.stopped, isTrue);
      expect(stream.disposed, isTrue);
      expect(connection.closed, isTrue);
      expect(connection.disposed, isTrue);
      expect(connection.configuration!['iceTransportPolicy'], 'relay');
      expect(renderers.any((r) => r.initialized && !r.disposed), isFalse);
    },
  );
}
