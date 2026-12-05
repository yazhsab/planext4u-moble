import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  test(
    'visual metadata rejects unsafe locations types and fabricated bounds',
    () {
      final now = DateTime.now().toUtc();
      final source = <String, Object?>{
        'asset_id': 'asset-001',
        'url': 'https://private.example.test/video',
        'content_type': 'video/mp4',
        'expires_at': now.add(const Duration(seconds: 30)).toIso8601String(),
        'width': 320,
        'height': 180,
        'duration_ms': 2000,
      };
      expect(
        SocialVisualPresentation.fromJson(source, 'asset-001').isVideo,
        isTrue,
      );
      for (final change in <Map<String, Object?>>[
        {'url': 'http://public.example.test/video'},
        {'url': 'https://user:secret@private.example.test/video'},
        {'content_type': 'application/vnd.apple.mpegurl'},
        {'asset_id': 'someone-elses-asset'},
        {'width': 0},
        {'height': 100000},
        {'duration_ms': 0},
        {'duration_ms': 120001},
      ]) {
        expect(
          () => SocialVisualPresentation.fromJson({
            ...source,
            ...change,
          }, 'asset-001'),
          throwsFormatException,
        );
      }
    },
  );

  testWidgets(
    'media stays lazy, video never autoplays, expiry disposes and reload reauthorizes',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final now = DateTime.now().toUtc();
      final remote = _VisualRemote(now, lifetime: const Duration(seconds: 2));
      final players = <_Playback>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialVisualMedia(
              remote: remote,
              postId: 'post-001',
              assetId: 'asset-001',
              clock: () => now,
              playbackFactory: (_) {
                final p = _Playback();
                players.add(p);
                return p;
              },
            ),
          ),
        ),
      );
      expect(remote.calls, isEmpty);
      await tester.tap(find.byKey(const ValueKey('social-visual-open')));
      await tester.pump();
      expect(remote.calls, ['post-001:asset-001']);
      expect(players.single.playing, isFalse);
      await tester.tap(find.byKey(const ValueKey('social-visual-play')));
      await tester.pump();
      expect(players.single.playing, isTrue);
      await tester.pump(const Duration(seconds: 3));
      expect(players.single.disposed, isTrue);
      expect(find.textContaining('access expired'), findsOneWidget);
      expect(remote.calls, hasLength(1));
      await tester.tap(find.byKey(const ValueKey('social-visual-open')));
      await tester.pump();
      expect(remote.calls, hasLength(2));
      expect(players.last.playing, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'hidden and background media dispose playback and do not fetch again automatically',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final now = DateTime.now().toUtc(),
          remote = _VisualRemote(DateTime.now().toUtc());
      final players = <_Playback>[];
      Widget page(bool visible) => MaterialApp(
        home: Scaffold(
          body: TickerMode(
            enabled: visible,
            child: SocialVisualMedia(
              remote: remote,
              postId: 'post-001',
              assetId: 'asset-001',
              clock: () => now,
              playbackFactory: (_) {
                final p = _Playback();
                players.add(p);
                return p;
              },
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(false));
      expect(remote.calls, isEmpty);
      await tester.pumpWidget(page(true));
      await tester.tap(find.byKey(const ValueKey('social-visual-open')));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(players.single.disposed, isTrue);
      expect(remote.calls, hasLength(1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(remote.calls, hasLength(1));
      await tester.tap(find.byKey(const ValueKey('social-visual-open')));
      await tester.pump();
      await tester.pumpWidget(page(false));
      expect(players.last.disposed, isTrue);
      expect(find.byKey(const ValueKey('social-visual-play')), findsNothing);
      await tester.pump(const Duration(seconds: 20));
      expect(remote.calls, hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a hidden route rejects in-flight media and clears a playing video',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final now = DateTime.now().toUtc(),
          remote = _VisualRemote(DateTime.now().toUtc());
      final deferred = Completer<SocialVisualPresentation>();
      remote.deferred = deferred.future;
      final players = <_Playback>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialVisualMedia(
              remote: remote,
              postId: 'post-001',
              assetId: 'asset-001',
              clock: () => now,
              playbackFactory: (_) {
                final p = _Playback();
                players.add(p);
                return p;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('social-visual-open')));
      await tester.pump();
      final navigation = Navigator.of(
        tester.element(find.byType(SocialVisualMedia)),
      );
      unawaited(
        navigation.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Another screen')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      deferred.complete(remote.presentation('asset-001'));
      await tester.pump();
      expect(players, isEmpty);
      remote.deferred = null;
      navigation.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('social-visual-open')));
      await tester.pump();
      expect(players, hasLength(1));
      unawaited(
        navigation.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Another screen')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(players.single.disposed, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'gallery resolves only the selected item and rejects overlong URLs before playback',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final remote = _VisualRemote(DateTime.now().toUtc());
      // Selective resolution can be observed without creating a native player by
      // using invalid TTL: the URL must be rejected before SDK initialization.
      remote.lifetime = const Duration(minutes: 5);
      await tester.pumpWidget(
        MaterialApp(
          home: SocialVisualGallery(
            remote: remote,
            postId: 'post-001',
            assetIds: const ['asset-001', 'asset-002', 'asset-003'],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(remote.calls, ['post-001:asset-001']);
      await tester.fling(find.byType(PageView), const Offset(-600, 0), 1000);
      await tester.pumpAndSettle();
      expect(remote.calls, ['post-001:asset-001', 'post-001:asset-002']);
      expect(find.textContaining('unavailable'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

final class _VisualRemote implements SocialVisualRemote {
  _VisualRemote(this.now, {this.lifetime = const Duration(seconds: 30)});
  final DateTime now;
  Duration lifetime;
  final List<String> calls = [];
  Future<SocialVisualPresentation>? deferred;
  SocialVisualPresentation presentation(String asset) =>
      SocialVisualPresentation(
        assetId: asset,
        url: Uri.parse('https://private.example.test/$asset'),
        contentType: 'video/mp4',
        expiresAt: now.add(lifetime),
        width: 320,
        height: 180,
        durationMs: 2000,
      );
  @override
  Future<SocialVisualPresentation> resolvePostVisual(
    String post,
    String asset,
  ) async {
    calls.add('$post:$asset');
    return deferred ?? Future.value(presentation(asset));
  }

  @override
  Future<SocialVisualPresentation> resolveEphemeralVisual(
    String content,
    String asset,
  ) async {
    calls.add('$content:$asset');
    return presentation(asset);
  }
}

final class _Playback implements SocialVisualPlayback {
  bool disposed = false;
  @override
  bool playing = false;
  @override
  Duration get duration => const Duration(seconds: 2);
  @override
  Size get size => const Size(320, 180);
  @override
  Future<void> initialize() async {}
  @override
  Future<void> play() async {
    playing = true;
  }

  @override
  Future<void> pause() async {
    playing = false;
  }

  @override
  Widget view() => const Text('Video surface');
  @override
  void dispose() {
    disposed = true;
    playing = false;
  }
}
