import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:record/record.dart';

/// Builds the device-side community capture stack around a production-owned
/// private uploader. The uploader remains an explicit dependency so captured
/// bytes can never fall back to a public or unmoderated endpoint.
CommunityMediaCoordinator createDeviceCommunityMediaCoordinator({
  required CommunityMediaUploader uploader,
  ImagePicker? imagePicker,
  AudioRecorder? audioRecorder,
}) => CommunityMediaCoordinator(
  visualSource: ImagePickerCommunityVisualSource(picker: imagePicker),
  voiceSource: RecordCommunityVoiceSource(recorder: audioRecorder),
  uploader: uploader,
);

/// Captures story/classified images and short reel video using the platform
/// camera. The selected file is read into memory and is never retained here.
final class ImagePickerCommunityVisualSource
    implements CommunityVisualCaptureSource {
  ImagePickerCommunityVisualSource({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<CommunityBinaryMedia?> capture(CommunityMediaKind kind) async {
    if (kind == CommunityMediaKind.voiceNote) {
      throw const CommunityCaptureException(
        CommunityCaptureIssue.invalidEvidence,
        'Voice notes must use the microphone recorder.',
      );
    }
    try {
      XFile? file = await _recoverInterruptedCapture(kind);
      file ??= switch (kind) {
        CommunityMediaKind.storyImage ||
        CommunityMediaKind.classifiedImage ||
        CommunityMediaKind.homeImage => await _picker.pickImage(
          source: ImageSource.camera,
          preferredCameraDevice: CameraDevice.rear,
          imageQuality: 85,
          maxWidth: 2048,
          maxHeight: 2048,
          requestFullMetadata: false,
        ),
        CommunityMediaKind.reelVideo => await _picker.pickVideo(
          source: ImageSource.camera,
          preferredCameraDevice: CameraDevice.rear,
          maxDuration: CommunityMediaCoordinator.maxReelDuration,
        ),
        CommunityMediaKind.voiceNote => null,
      };
      if (file == null) return null;
      return CommunityBinaryMedia(
        bytes: await file.readAsBytes(),
        contentType: _contentType(file, kind),
      );
    } on CommunityCaptureException {
      rethrow;
    } on PlatformException catch (error) {
      throw _platformFailure(error);
    } catch (_) {
      throw const CommunityCaptureException(
        CommunityCaptureIssue.unavailable,
        'The device camera is unavailable.',
      );
    }
  }

  Future<XFile?> _recoverInterruptedCapture(CommunityMediaKind kind) async {
    if (!Platform.isAndroid) return null;
    final result = await _picker.retrieveLostData();
    if (result.exception != null) throw result.exception!;
    if (result.isEmpty) return null;
    final expected = kind == CommunityMediaKind.reelVideo
        ? RetrieveType.video
        : RetrieveType.image;
    return result.type == expected ? result.file : null;
  }

  static String _contentType(XFile file, CommunityMediaKind kind) {
    final provided = file.mimeType?.split(';').first.trim().toLowerCase();
    if (provided != null && provided.isNotEmpty) return provided;
    final name = file.name.toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    if (name.endsWith('.mov')) return 'video/quicktime';
    if (name.endsWith('.mp4')) return 'video/mp4';
    return kind == CommunityMediaKind.reelVideo ? 'video/mp4' : 'image/jpeg';
  }
}

/// Injectable native boundary: tests exercise lifecycle/cleanup without ever
/// requesting a real microphone or manufacturing a production recording.
abstract interface class CommunityVoiceRecorder {
  Future<bool> hasPermission();
  Future<void> start(String path);
  Future<String?> stop();
  Future<void> cancel();
  Future<void> dispose();
}

final class NativeCommunityVoiceRecorder implements CommunityVoiceRecorder {
  NativeCommunityVoiceRecorder([AudioRecorder? recorder])
    : _recorder = recorder ?? AudioRecorder();
  final AudioRecorder _recorder;
  @override
  Future<bool> hasPermission() => _recorder.hasPermission();
  @override
  Future<void> start(String path) => _recorder.start(
    const RecordConfig(
      encoder: AudioEncoder.aacLc,
      bitRate: 64000,
      sampleRate: 24000,
      numChannels: 1,
      autoGain: true,
      echoCancel: true,
      noiseSuppress: true,
    ),
    path: path,
  );
  @override
  Future<String?> stop() => _recorder.stop();
  @override
  Future<void> cancel() => _recorder.cancel();
  @override
  Future<void> dispose() => _recorder.dispose();
}

/// Records AAC in an isolated app temporary directory. Size is checked before
/// reading bytes, and cancellation invalidates an in-flight permission/start/stop.
/// A native-side safety timer also cancels capture if the UI is backgrounded or
/// suspended before it can enforce its sixty-second recording limit.
final class RecordCommunityVoiceSource implements CommunityVoiceCaptureSource {
  RecordCommunityVoiceSource({
    AudioRecorder? recorder,
    CommunityVoiceRecorder? backend,
    Directory? temporaryRoot,
    Duration hardLimit = const Duration(seconds: 61),
    Duration Function()? elapsed,
  }) : _recorder = backend ?? NativeCommunityVoiceRecorder(recorder),
       _temporaryRoot = temporaryRoot ?? Directory.systemTemp,
       _hardLimit = hardLimit,
       _elapsedOverride = elapsed {
    if (hardLimit <= Duration.zero || hardLimit > const Duration(seconds: 61)) {
      throw const FormatException('Invalid voice capture limit.');
    }
  }
  final CommunityVoiceRecorder _recorder;
  final Directory _temporaryRoot;
  final Duration _hardLimit;
  final Duration Function()? _elapsedOverride;
  Directory? _activeDirectory;
  Stopwatch? _elapsed;
  Timer? _hardStop;
  bool _disposed = false,
      _starting = false,
      _stopping = false,
      _timedOut = false;
  int _generation = 0;

  @override
  Future<void> start() async {
    if (_disposed) {
      throw const CommunityCaptureException(
        CommunityCaptureIssue.unavailable,
        'The microphone recorder is no longer available.',
      );
    }
    if (_starting || _stopping || _activeDirectory != null) {
      throw const CommunityCaptureException(
        CommunityCaptureIssue.recordingConflict,
        'A voice recording is already active.',
      );
    }
    _starting = true;
    _timedOut = false;
    final generation = ++_generation;
    Directory? directory;
    try {
      if (!await _recorder.hasPermission()) {
        throw const CommunityCaptureException(
          CommunityCaptureIssue.permissionDenied,
          'Microphone permission is required to record a voice note.',
        );
      }
      if (_disposed || generation != _generation) {
        throw const CommunityCaptureException(
          CommunityCaptureIssue.recordingConflict,
          'Voice recording was cancelled.',
        );
      }
      directory = await _temporaryRoot.createTemp('planext4u-voice-');
      if (_disposed || generation != _generation) {
        throw const CommunityCaptureException(
          CommunityCaptureIssue.recordingConflict,
          'Voice recording was cancelled.',
        );
      }
      _activeDirectory = directory;
      await _recorder.start(
        '${directory.path}${Platform.pathSeparator}voice.m4a',
      );
      if (_disposed || generation != _generation) {
        await _recorder.cancel();
        throw const CommunityCaptureException(
          CommunityCaptureIssue.recordingConflict,
          'Voice recording was cancelled.',
        );
      }
      _elapsed = Stopwatch()..start();
      _hardStop = Timer(_hardLimit, () {
        if (generation != _generation) return;
        _timedOut = true;
        unawaited(
          cancel().catchError((Object _) {
            /* Cleanup remains in cancel's finally block. */
          }),
        );
      });
    } catch (error) {
      try {
        if (directory != null) await _recorder.cancel();
      } catch (_) {
        /* Release and cleanup are still attempted. */
      }
      if (identical(_activeDirectory, directory)) _activeDirectory = null;
      await _deleteDirectory(directory);
      if (error is CommunityCaptureException) rethrow;
      if (error is PlatformException) {
        throw _platformFailure(error, microphone: true);
      }
      throw const CommunityCaptureException(
        CommunityCaptureIssue.unavailable,
        'The device microphone is unavailable.',
      );
    } finally {
      _starting = false;
    }
  }

  @override
  Future<CommunityBinaryMedia?> stop() async {
    final directory = _activeDirectory, stopwatch = _elapsed;
    if (directory == null || stopwatch == null || _stopping) {
      throw CommunityCaptureException(
        CommunityCaptureIssue.recordingConflict,
        _timedOut
            ? 'The recording limit was reached. Record a new voice note.'
            : 'No voice recording is active.',
      );
    }
    final generation = _generation;
    final path = '${directory.path}${Platform.pathSeparator}voice.m4a';
    _stopping = true;
    _hardStop?.cancel();
    _hardStop = null;
    _activeDirectory = null;
    _elapsed = null;
    stopwatch.stop();
    try {
      final output = await _recorder.stop();
      if (output == null || generation != _generation || _disposed) return null;
      if (output != path) {
        throw const CommunityCaptureException(
          CommunityCaptureIssue.invalidEvidence,
          'The recorder returned an unexpected file.',
        );
      }
      final elapsed = _elapsedOverride?.call() ?? stopwatch.elapsed;
      final file = File(path);
      final size = await file.length();
      if (elapsed <= Duration.zero ||
          elapsed > CommunityMediaCoordinator.maxVoiceDuration ||
          size <= 0 ||
          size > CommunityMediaCoordinator.maxVoiceBytes) {
        throw const CommunityCaptureException(
          CommunityCaptureIssue.invalidEvidence,
          'Voice notes must be within sixty seconds and the upload size limit.',
        );
      }
      final bytes = await file.readAsBytes();
      if (generation != _generation || _disposed) return null;
      return CommunityBinaryMedia(
        bytes: bytes,
        contentType: 'audio/mp4',
        duration: elapsed,
      );
    } on CommunityCaptureException {
      rethrow;
    } on PlatformException catch (error) {
      throw _platformFailure(error, microphone: true);
    } catch (_) {
      throw const CommunityCaptureException(
        CommunityCaptureIssue.unavailable,
        'The voice recording could not be completed.',
      );
    } finally {
      _stopping = false;
      await _deleteDirectory(directory);
    }
  }

  @override
  Future<void> cancel() async {
    ++_generation;
    _hardStop?.cancel();
    _hardStop = null;
    final directory = _activeDirectory;
    _activeDirectory = null;
    _elapsed?.stop();
    _elapsed = null;
    try {
      if (directory != null || _stopping) await _recorder.cancel();
    } finally {
      await _deleteDirectory(directory);
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await cancel();
    } finally {
      await _recorder.dispose();
    }
  }

  static Future<void> _deleteDirectory(Directory? directory) async {
    if (directory != null && await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }
}

CommunityCaptureException _platformFailure(
  PlatformException error, {
  bool microphone = false,
}) {
  final code = error.code.toLowerCase().replaceAll('_', '');
  final permissionDenied =
      code.contains('permission') ||
      code.contains('accessdenied') ||
      code.contains('restricted');
  if (permissionDenied) {
    return CommunityCaptureException(
      CommunityCaptureIssue.permissionDenied,
      microphone
          ? 'Microphone permission is required to record a voice note.'
          : 'Camera permission is required to capture community media.',
    );
  }
  return CommunityCaptureException(
    CommunityCaptureIssue.unavailable,
    microphone
        ? 'The device microphone is unavailable.'
        : 'The device camera is unavailable.',
  );
}
