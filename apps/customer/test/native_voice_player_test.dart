import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_customer/voice_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'native audio-only player uses HTTPS with no API credentials and releases on dispose',
    () async {
      final original = VideoPlayerPlatform.instance;
      final backend = _Platform();
      VideoPlayerPlatform.instance = backend;
      addTearDown(() => VideoPlayerPlatform.instance = original);
      final player = NativeSocialVoicePlayer();
      await player.play(
        Uri.parse('https://private.example/object?signature=ephemeral'),
      );
      expect(backend.source!.httpHeaders, isEmpty);
      expect(backend.played, isTrue);
      await player.dispose();
      expect(backend.disposed, isTrue);
    },
  );
  test('native player rejects overlong media before playing', () async {
    final original = VideoPlayerPlatform.instance;
    final backend = _Platform()..duration = const Duration(seconds: 61);
    VideoPlayerPlatform.instance = backend;
    addTearDown(() => VideoPlayerPlatform.instance = original);
    final player = NativeSocialVoicePlayer();
    await expectLater(
      player.play(Uri.parse('https://private.example/object')),
      throwsStateError,
    );
    expect(backend.played, isFalse);
    await player.dispose();
  });
}

final class _Platform extends VideoPlayerPlatform {
  final stream = StreamController<VideoEvent>();
  DataSource? source;
  bool played = false, disposed = false;
  Duration duration = const Duration(seconds: 10);
  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    source = options.dataSource;
    stream.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: duration,
        size: Size.zero,
      ),
    );
    return 1;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int id) => stream.stream;
  @override
  Future<void> dispose(int id) async {
    disposed = true;
    await stream.close();
  }

  @override
  Future<void> play(int id) async {
    played = true;
  }

  @override
  Future<void> pause(int id) async {}
  @override
  Future<void> setLooping(int id, bool looping) async {}
  @override
  Future<void> setVolume(int id, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int id, double speed) async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<Duration> getPosition(int id) async => Duration.zero;
}
