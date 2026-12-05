import 'dart:async';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:video_player/video_player.dart';

/// Uses the platform's AVPlayer/ExoPlayer for AAC audio-only playback. There is
/// no video surface, external browser handoff, download cache, or API header.
final class NativeSocialVoicePlayer implements SocialVoicePlayer {
  VideoPlayerController? _controller;
  final _events = StreamController<SocialVoicePlayerEvent>.broadcast();
  bool _disposed = false, _terminal = false;
  @override
  Stream<SocialVoicePlayerEvent> get events => _events.stream;
  @override
  Future<void> play(Uri url) async {
    if (_disposed ||
        _controller != null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasFragment) {
      throw StateError('Private voice playback is unavailable.');
    }
    final controller = VideoPlayerController.networkUrl(
      url,
      httpHeaders: const {},
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: false,
        allowBackgroundPlayback: false,
      ),
    );
    _controller = controller;
    controller.addListener(_changed);
    try {
      await controller.initialize();
      if (_disposed) return;
      if (controller.value.duration >
              CommunityMediaCoordinator.maxVoiceDuration ||
          controller.value.duration <= Duration.zero) {
        throw StateError('Invalid voice duration.');
      }
      await controller.setLooping(false);
      if (_disposed) return;
      await controller.play();
    } catch (_) {
      if (!_disposed && !_terminal) {
        _terminal = true;
        _events.add(SocialVoicePlayerEvent.failed);
      }
      throw StateError('The private voice note could not be played.');
    }
  }

  void _changed() {
    final value = _controller?.value;
    if (_disposed || _terminal || value == null) return;
    if (value.hasError) {
      _terminal = true;
      _events.add(SocialVoicePlayerEvent.failed);
    } else if (value.isCompleted) {
      _terminal = true;
      _events.add(SocialVoicePlayerEvent.ended);
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final controller = _controller;
    _controller = null;
    controller?.removeListener(_changed);
    try {
      await controller?.dispose();
    } finally {
      await _events.close();
    }
  }
}
