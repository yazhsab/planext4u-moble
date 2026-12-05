import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _post = '10000000-0000-4000-8000-000000000001';
const _view = '20000000-0000-4000-8000-000000000001';
void main() {
  testWidgets(
    'actual media stays lazy and paused video creates no view until explicit playback',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final now = DateTime.now().toUtc(), tracking = _Tracking();
      final visual = _Visual(now, tracking);
      final player = _Player();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialVisualMedia(
              remote: visual,
              postId: _post,
              assetId: 'asset-one',
              clock: () => now,
              playbackFactory: (_) => player,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(tracking.starts, 0);
      expect(visual.resolves, 0);
      await tester.tap(find.byKey(const ValueKey('social-visual-open')));
      await tester.pump();
      expect(visual.resolves, 1);
      expect(player.playing, isFalse);
      expect(tracking.starts, 0);
      await tester.tap(find.byKey(const ValueKey('social-visual-play')));
      await tester.pump();
      await tester.pump();
      expect(tracking.starts, 1);
      expect(tracking.positions, [0]);
      player.actualPosition = const Duration(milliseconds: 1400);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(tracking.positions, [0, 1400]);
      await tester.tap(find.byKey(const ValueKey('social-visual-play')));
      await tester.pump();
      final count = tracking.positions.length;
      await tester.pump(const Duration(seconds: 3));
      expect(tracking.positions.length, count);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'covered route and app background cancel all subsequent playback pulses',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final now = DateTime.now().toUtc(), tracking = _Tracking();
      final visual = _Visual(now, tracking);
      final players = <_Player>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialVisualMedia(
              remote: visual,
              postId: _post,
              assetId: 'asset-one',
              clock: () => now,
              playbackFactory: (_) {
                final p = _Player();
                players.add(p);
                return p;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('social-visual-open')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('social-visual-play')));
      await tester.pump();
      await tester.pump();
      expect(tracking.starts, 1);
      final nav = Navigator.of(tester.element(find.byType(SocialVisualMedia)));
      unawaited(
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Covered')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final count = tracking.positions.length;
      await tester.pump(const Duration(seconds: 3));
      expect(tracking.positions.length, count);
      expect(players.single.disposed, isTrue);
      nav.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('social-visual-open')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('social-visual-play')));
      await tester.pump();
      await tester.pump();
      expect(tracking.starts, 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      final before = tracking.positions.length;
      await tester.pump(const Duration(seconds: 3));
      expect(tracking.positions.length, before);
      expect(players.last.disposed, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(tracking.starts, 2);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('offscreen media receives no background view pulses', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final now = DateTime.now().toUtc(), tracking = _Tracking();
    final visual = _Visual(now, tracking);
    final player = _Player();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 900),
                SocialVisualMedia(
                  remote: visual,
                  postId: _post,
                  assetId: 'asset-one',
                  clock: () => now,
                  playbackFactory: (_) => player,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tracking.starts, 0);
    await tester.ensureVisible(
      find.byKey(const ValueKey('social-visual-open')),
    );
    await tester.tap(find.byKey(const ValueKey('social-visual-open')));
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('social-visual-play')),
    );
    await tester.tap(find.byKey(const ValueKey('social-visual-play')));
    await tester.pump();
    await tester.pump();
    expect(tracking.starts, 1);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, 1000),
    );
    await tester.pumpAndSettle();
    final count = tracking.positions.length;
    await tester.pump(const Duration(seconds: 2));
    expect(tracking.positions.length, count);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('image failure is never counted as a displayed photo', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final now = DateTime.now().toUtc(), tracking = _Tracking();
    final visual = _Visual(now, tracking, image: true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SocialVisualMedia(
            remote: visual,
            postId: _post,
            assetId: 'asset-one',
            clock: () => now,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('social-visual-open')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(tracking.starts, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

final class _Tracking implements SocialQualifiedViewRemote {
  int starts = 0;
  final positions = <int>[];
  @override
  Future<SocialQualifiedViewSession> startView(
    String kind,
    String id,
    String key,
  ) async {
    starts++;
    return _session(kind, id, 0);
  }

  @override
  Future<SocialViewPulseResult> pulseView(
    SocialQualifiedViewSession s, {
    required String key,
    required bool foreground,
    required bool playing,
    required int positionMs,
  }) async {
    positions.add(positionMs);
    return SocialViewPulseResult(
      qualified: false,
      session: SocialQualifiedViewSession(
        id: s.id,
        token: 'rotating-${s.sequence + 1}',
        sequence: s.sequence + 1,
        sourceKind: s.sourceKind,
        sourceId: s.sourceId,
        qualifyAfter: s.qualifyAfter,
        expiresAt: s.expiresAt,
      ),
    );
  }

  SocialQualifiedViewSession _session(String kind, String id, int sequence) =>
      SocialQualifiedViewSession(
        id: _view,
        token: 'private-capability',
        sequence: sequence,
        sourceKind: kind,
        sourceId: id,
        qualifyAfter: DateTime.now().toUtc().add(const Duration(seconds: 2)),
        expiresAt: DateTime.now().toUtc().add(const Duration(seconds: 45)),
      );
}

final class _Visual implements SocialVisualRemote, SocialTelemetryProvider {
  _Visual(this.now, this.socialTelemetry, {this.image = false});
  final DateTime now;
  final bool image;
  int resolves = 0;
  @override
  final SocialQualifiedViewRemote socialTelemetry;
  @override
  Future<SocialVisualPresentation> resolvePostVisual(
    String postId,
    String assetId,
  ) async {
    resolves++;
    return SocialVisualPresentation(
      assetId: assetId,
      url: Uri.parse('https://private.example.test/synthetic'),
      contentType: image ? 'image/png' : 'video/mp4',
      expiresAt: now.add(const Duration(seconds: 30)),
      width: 320,
      height: 180,
      durationMs: image ? 0 : 10000,
    );
  }

  @override
  Future<SocialVisualPresentation> resolveEphemeralVisual(
    String contentId,
    String assetId,
  ) => resolvePostVisual(contentId, assetId);
}

final class _Player
    implements SocialVisualPlayback, SocialVisualPlaybackPosition {
  bool _playing = false, disposed = false;
  Duration actualPosition = Duration.zero;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> play() async {
    _playing = true;
  }

  @override
  Future<void> pause() async {
    _playing = false;
  }

  @override
  bool get playing => _playing;
  @override
  Duration get position => actualPosition;
  @override
  Duration get duration => const Duration(seconds: 10);
  @override
  Size get size => const Size(320, 180);
  @override
  Widget view() => const ColoredBox(color: Colors.black);
  @override
  void dispose() {
    disposed = true;
  }
}
