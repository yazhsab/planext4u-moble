import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_customer/community_capture.dart';

void main() {
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('p4u-voice-test-');
  });
  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });
  RecordCommunityVoiceSource source(
    _Recorder backend, {
    Duration duration = const Duration(seconds: 1),
    Duration hardLimit = const Duration(seconds: 61),
  }) => RecordCommunityVoiceSource(
    backend: backend,
    temporaryRoot: root,
    elapsed: () => duration,
    hardLimit: hardLimit,
  );
  test(
    'permission denial never creates a recording or temporary file',
    () async {
      final recorder = _Recorder()..permission = false;
      final capture = source(recorder);
      await expectLater(
        capture.start(),
        throwsA(isA<CommunityCaptureException>()),
      );
      expect(recorder.starts, 0);
      expect(await root.list().toList(), isEmpty);
      await capture.dispose();
    },
  );
  test(
    'real recorder boundary returns only bounded bytes and removes raw file',
    () async {
      final recorder = _Recorder();
      final capture = source(recorder);
      await capture.start();
      final result = await capture.stop();
      expect(result!.contentType, 'audio/mp4');
      expect(result.duration, const Duration(seconds: 1));
      expect(result.bytes, [1, 2, 3, 4]);
      expect(await root.list().toList(), isEmpty);
      await capture.dispose();
    },
  );
  test(
    'oversized or overlong recording is rejected before upload and cleaned',
    () async {
      for (final oversized in [true, false]) {
        final recorder = _Recorder()..oversized = oversized;
        final capture = source(
          recorder,
          duration: Duration(seconds: oversized ? 1 : 62),
        );
        await capture.start();
        await expectLater(
          capture.stop(),
          throwsA(isA<CommunityCaptureException>()),
        );
        expect(await root.list().toList(), isEmpty);
        await capture.dispose();
      }
    },
  );
  test(
    'dispose while permission is pending prevents a late microphone start',
    () async {
      final recorder = _Recorder()..permissionPending = Completer<bool>();
      final capture = source(recorder);
      final pending = capture.start();
      await capture.dispose();
      recorder.permissionPending!.complete(true);
      await expectLater(pending, throwsA(isA<CommunityCaptureException>()));
      expect(recorder.starts, 0);
      expect(recorder.disposals, 1);
      expect(await root.list().toList(), isEmpty);
    },
  );
  test(
    'cancel during native start releases a late successful recording',
    () async {
      final recorder = _Recorder()..startPending = Completer<void>();
      final capture = source(recorder);
      final starting = capture.start();
      await recorder.enteredStart.future;
      await capture.cancel();
      recorder.startPending!.complete();
      await expectLater(starting, throwsA(isA<CommunityCaptureException>()));
      expect(recorder.cancels, greaterThanOrEqualTo(2));
      expect(await root.list().toList(), isEmpty);
      await capture.dispose();
    },
  );
  test(
    'native safety deadline cancels even if recording UI stops ticking',
    () async {
      final recorder = _Recorder();
      final capture = source(
        recorder,
        hardLimit: const Duration(milliseconds: 5),
      );
      await capture.start();
      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(recorder.cancels, 1);
      expect(await root.list().toList(), isEmpty);
      await expectLater(
        capture.stop(),
        throwsA(isA<CommunityCaptureException>()),
      );
      await capture.dispose();
    },
  );
  test('unexpected output paths are neither read nor deleted', () async {
    final foreign = File('${root.path}/outside.m4a');
    await foreign.writeAsBytes([9, 8, 7]);
    final recorder = _Recorder()..foreign = foreign.path;
    final capture = source(recorder);
    await capture.start();
    await expectLater(
      capture.stop(),
      throwsA(isA<CommunityCaptureException>()),
    );
    expect(await foreign.readAsBytes(), [9, 8, 7]);
    expect((await root.list().toList()).length, 1);
    await capture.dispose();
  });
}

final class _Recorder implements CommunityVoiceRecorder {
  bool permission = true, oversized = false;
  int starts = 0, cancels = 0, disposals = 0;
  String? path, foreign;
  Completer<bool>? permissionPending;
  Completer<void>? startPending;
  final enteredStart = Completer<void>();
  @override
  Future<bool> hasPermission() async =>
      permissionPending == null ? permission : await permissionPending!.future;
  @override
  Future<void> start(String path) async {
    this.path = path;
    starts++;
    final file = File(path);
    await file.writeAsBytes([1, 2, 3, 4]);
    if (oversized) {
      final opened = await file.open(mode: FileMode.append);
      await opened.truncate(CommunityMediaCoordinator.maxVoiceBytes + 1);
      await opened.close();
    }
    enteredStart.complete();
    await startPending?.future;
  }

  @override
  Future<String?> stop() async => foreign ?? path;
  @override
  Future<void> cancel() async {
    cancels++;
  }

  @override
  Future<void> dispose() async {
    disposals++;
  }
}
