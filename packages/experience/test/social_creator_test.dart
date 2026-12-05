import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const source = '10000000-0000-4000-8000-000000000001';
const viewId = '20000000-0000-4000-8000-000000000001';
Map<String, Object?> enrollment({int revision = 0, bool enrolled = false}) => {
  'revision': revision,
  'enrolled': enrolled,
  'updated_at': '2026-11-05T00:00:00Z',
};
Map<String, Object?> eligible({
  bool available = true,
  bool allowed = true,
  int revision = 0,
  bool enrolled = false,
}) => {
  'available': available,
  'eligible': allowed,
  'enrollment': enrollment(revision: revision, enrolled: enrolled),
  'snapshot_at': '2026-11-06T00:00:00Z',
  if (available)
    'program': {
      'id': '40000000-0000-4000-8000-000000000001',
      'revision': 1,
      'published_at': '2026-11-05T00:00:00Z',
      'minimum_view_seconds': 1,
      'reward_expiry_seconds': 259200,
      'creator_daily_points_cap': 20,
      'daily_limit_timezone': 'UTC',
      'rules': [
        {
          'id': '50000000-0000-4000-8000-000000000001',
          'source_kind': 'POST',
          'metric': 'QUALIFIED_VIEW',
          'unique_actor_threshold': 2,
          'points': 10,
        },
      ],
    },
};
Map<String, Object?> reward({String state = 'PENDING'}) => {
  'id': viewId,
  'source_kind': 'POST',
  'source_id': source,
  'rule_id': '30000000-0000-4000-8000-000000000001',
  'metric': 'QUALIFIED_VIEW',
  'threshold': 2,
  'qualified_actor_count': 2,
  'points': 10,
  'state': state,
  'earned_at': '2026-11-05T00:00:00Z',
  'expires_at': '2026-11-08T00:00:00Z',
};
Map<String, Object?> sessionJson({int sequence = 0, String id = viewId}) => {
  'id': id,
  'token': 'encrypted-private-token',
  'sequence': sequence,
  'source_kind': 'POST',
  'source_id': source,
  'qualify_after': '2026-11-05T00:00:02Z',
  'expires_at': '2026-11-05T00:01:00Z',
};
void main() {
  test(
    'creator decoders reject invented eligibility awards and unsafe history',
    () {
      expect(SocialCreatorEligibility.fromJson(eligible()).eligible, isTrue);
      expect(
        () => SocialCreatorEligibility.fromJson(eligible(available: false)),
        throwsFormatException,
      );
      for (final patch in <Map<String, Object?>>[
        {'points': -1},
        {'points': 1000000001},
        {'threshold': 0},
        {'qualified_actor_count': 1},
        {'state': 'PAID'},
        {'source_id': 'unsafe/id'},
        {'expires_at': '2026-11-04T00:00:00Z'},
      ]) {
        expect(
          () => SocialCreatorReward.fromJson({...reward(), ...patch}),
          throwsFormatException,
        );
      }
      expect(
        () => SocialCreatorRewardPage.fromJson({
          'program_available': true,
          'enrollment': enrollment(),
          'items': [reward(), reward()],
          'has_more': false,
        }),
        throwsFormatException,
      );
      expect(
        () => SocialCreatorRewardPage.fromJson({
          'program_available': true,
          'enrollment': enrollment(),
          'items': <Object?>[],
          'has_more': true,
        }),
        throwsFormatException,
      );
    },
  );
  test(
    'creator API sends exact reviewed enrollment and original encrypted pulse authority',
    () async {
      final t = _Transport([
        enrollment(revision: 1, enrolled: true),
        sessionJson(),
        {
          'qualified': false,
          'replayed': false,
          'session': sessionJson(sequence: 1),
        },
      ]);
      final api = SocialCreatorApi(_client(t));
      await api.enroll(
        const SocialCreatorEnrollment(revision: 0, enrolled: false),
        true,
        'reviewed-enrollment-command',
      );
      final started = await api.startView(
        'POST',
        source,
        'original-view-start-key',
      );
      await api.pulseView(
        started,
        key: 'original-pulse-command',
        foreground: true,
        playing: false,
        positionMs: 0,
      );
      expect(jsonDecode(utf8.decode(t.requests[0].body!)), {
        'expected_revision': 0,
        'enrolled': true,
      });
      expect(
        t.requests[0].headers['Idempotency-Key'],
        'reviewed-enrollment-command',
      );
      expect(jsonDecode(utf8.decode(t.requests[2].body!)), {
        'token': 'encrypted-private-token',
        'sequence': 1,
        'foreground': true,
        'playing': false,
        'position_ms': 0,
      });
      expect(
        t.requests[2].url.path,
        '/v1/social/telemetry/views/$viewId/pulses',
      );
    },
  );
  test(
    'pulse response cannot rebind source sequence or extend original expiry',
    () async {
      final t = _Transport([
        {
          'qualified': true,
          'session': {
            ...sessionJson(sequence: 1),
            'expires_at': '2026-11-05T01:00:00Z',
          },
        },
      ]);
      await expectLater(
        SocialCreatorApi(_client(t)).pulseView(
          SocialQualifiedViewSession.fromJson(sessionJson()),
          key: 'bounded-original-pulse-key',
          foreground: true,
          playing: false,
          positionMs: 0,
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'closed creator scope prevents enrollment and all view commands',
    () async {
      final remote = _Remote();
      bool active = true;
      final scoped = scopedSocialCreatorRewards(remote, () => active);
      await scoped.eligibility();
      active = false;
      await expectLater(
        scoped.enroll(
          const SocialCreatorEnrollment(revision: 0, enrolled: false),
          true,
          'stable-enroll-command',
        ),
        throwsA(isA<ApiAuthenticationFailure>()),
      );
      await expectLater(
        scoped.startView('POST', source, 'closed-view-start-key'),
        throwsA(isA<ApiAuthenticationFailure>()),
      );
      expect(remote.enrolls, 0);
      expect(remote.starts, 0);
    },
  );
  test(
    'creator controller never mutates on GET refresh or accepts stale disposed results',
    () async {
      final remote = _Remote();
      final c = SocialCreatorRewardsController(remote);
      await c.load();
      expect(remote.enrolls, 0);
      expect(c.items.single.applied, isFalse);
      final pending = Completer<SocialCreatorEligibility>();
      remote.eligibilityFuture = pending.future;
      final future = c.load();
      c.dispose();
      pending.complete(SocialCreatorEligibility.fromJson(eligible()));
      await future;
      expect(remote.enrolls, 0);
    },
  );
  test(
    'ambiguous enrollment outcome performs read-only reconciliation',
    () async {
      final remote = _Remote()..failEnrollment = true;
      final c = SocialCreatorRewardsController(remote);
      await c.load();
      await c.setEnrolled(true);
      expect(remote.enrolls, 1);
      expect(remote.eligibilityReads, 2);
      expect(c.eligibility!.enrollment.enrolled, isTrue);
      c.dispose();
    },
  );
  test(
    'view tracker uses baseline and actual positions, not elapsed-time fabrication',
    () async {
      final remote = _Remote();
      var evidence = const SocialViewEvidence(
        visible: false,
        video: true,
        playing: false,
        positionMs: 0,
      );
      final tracker = SocialQualifiedViewTracker(
        remote: remote,
        sourceKind: 'POST',
        sourceId: source,
        evidence: () => evidence,
        clock: () => DateTime.utc(2026, 11, 5),
      );
      await tracker.sample();
      expect(remote.starts, 0);
      evidence = const SocialViewEvidence(
        visible: true,
        video: true,
        playing: false,
        positionMs: 500,
      );
      await tracker.sample();
      expect(remote.starts, 0);
      evidence = const SocialViewEvidence(
        visible: true,
        video: true,
        playing: true,
        positionMs: 500,
      );
      await tracker.sample();
      expect(remote.starts, 1);
      expect(remote.positions, [500]);
      expect(tracker.qualified, isFalse);
      evidence = const SocialViewEvidence(
        visible: true,
        video: true,
        playing: true,
        positionMs: 1700,
      );
      await tracker.sample();
      expect(remote.positions, [500, 1700]);
      expect(tracker.qualified, isTrue);
      tracker.dispose();
    },
  );
  test(
    'unknown or out-of-scope view outcome stops tracking without replacement writes',
    () async {
      final remote = _Remote()..failPulse = true;
      final tracker = SocialQualifiedViewTracker(
        remote: remote,
        sourceKind: 'POST',
        sourceId: source,
        evidence: () => const SocialViewEvidence(
          visible: true,
          video: false,
          playing: false,
          positionMs: 0,
        ),
        clock: () => DateTime.utc(2026, 11, 5),
      );
      await tracker.sample();
      await tracker.sample();
      expect(remote.starts, 1);
      expect(remote.pulses, 1);
      expect(tracker.qualified, isFalse);
      tracker.dispose();
    },
  );
  testWidgets(
    'history distinguishes actual credits from pending points and never shows money',
    (tester) async {
      final remote = _Remote();
      await tester.pumpWidget(
        MaterialApp(home: SocialCreatorRewardsScreen(remote: remote)),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('creator-reward-$viewId')),
        350,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 50,
      );
      expect(find.text('Awaiting verification'), findsOneWidget);
      expect(find.textContaining('Awaiting verification'), findsOneWidget);
      expect(find.text('10 points'), findsOneWidget);
      expect(find.textContaining('Added to your points wallet'), findsNothing);
      final join = find.text('Join program');
      await tester.scrollUntilVisible(
        join.hitTestable(),
        -350,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 50,
      );
      await tester.tap(join);
      await tester.pumpAndSettle();
      expect(remote.enrolls, 1);
      expect(find.text('You are enrolled'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'unconfigured creator screen offers no enrollment or fabricated reward',
    (tester) async {
      final remote = _Remote()..available = false;
      await tester.pumpWidget(
        MaterialApp(home: SocialCreatorRewardsScreen(remote: remote)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Program currently unavailable'), findsOneWidget);
      expect(find.text('Join program'), findsNothing);
      expect(remote.enrolls, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test(
    'revoked creator session clears cached history and eligibility',
    () async {
      for (final failure in <ApiFailure>[
        const ApiAuthenticationFailure(
          code: 'SESSION_CHANGED',
          message: 'PRIVATE',
          correlationId: 'synthetic',
        ),
        const ApiAuthorizationFailure(
          code: 'SCOPE_REVOKED',
          message: 'PRIVATE',
          correlationId: 'synthetic',
        ),
      ]) {
        final remote = _Remote();
        final controller = SocialCreatorRewardsController(remote);
        await controller.load();
        expect(controller.items, hasLength(1));
        remote.eligibilityFuture = Future.error(failure);
        await controller.load();
        expect(controller.eligibility, isNull);
        expect(controller.items, isEmpty);
        expect(controller.cursor, isEmpty);
        expect(controller.hasMore, isFalse);
        expect(controller.notice, SocialCreatorNotice.sessionRequired);
        controller.dispose();
      }
    },
  );
  testWidgets('replaced creator account discards a delayed old history read', (
    tester,
  ) async {
    final delayed = Completer<SocialCreatorEligibility>();
    final old = _Remote()..eligibilityFuture = delayed.future;
    final current = _Remote()..available = false;
    await tester.pumpWidget(
      MaterialApp(home: SocialCreatorRewardsScreen(remote: old)),
    );
    await tester.pump();
    await tester.pumpWidget(
      MaterialApp(home: SocialCreatorRewardsScreen(remote: current)),
    );
    await tester.pumpAndSettle();
    delayed.complete(SocialCreatorEligibility.fromJson(eligible()));
    await tester.pumpAndSettle();
    expect(find.text('Program currently unavailable'), findsOneWidget);
    expect(find.text('10 points'), findsNothing);
    expect(find.text('Join program'), findsNothing);
    expect(old.eligibilityReads, 1);
    expect(current.eligibilityReads, 1);
    expect(old.enrolls, 0);
    expect(current.enrolls, 0);
  });
  testWidgets('creator enrollment action uses only the replacement account', (
    tester,
  ) async {
    final old = _Remote()..enrolled = true;
    final current = _Remote();
    await tester.pumpWidget(
      MaterialApp(home: SocialCreatorRewardsScreen(remote: old)),
    );
    await tester.pumpAndSettle();
    expect(find.text('You are enrolled'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(home: SocialCreatorRewardsScreen(remote: current)),
    );
    await tester.pumpAndSettle();
    expect(find.text('You are enrolled'), findsNothing);
    await tester.ensureVisible(find.text('Join program'));
    await tester.tap(find.text('Join program').hitTestable());
    await tester.pumpAndSettle();
    expect(old.enrolls, 0);
    expect(current.enrolls, 1);
    expect(find.text('You are enrolled'), findsOneWidget);
  });
}

final class _Remote implements SocialCreatorRemote {
  int enrolls = 0, starts = 0, pulses = 0, eligibilityReads = 0;
  bool enrolled = false,
      available = true,
      failPulse = false,
      failEnrollment = false;
  Future<SocialCreatorEligibility>? eligibilityFuture;
  final positions = <int>[];
  @override
  Future<SocialCreatorEligibility> eligibility() {
    eligibilityReads++;
    return eligibilityFuture ??
        Future.value(
          SocialCreatorEligibility.fromJson(
            eligible(
              available: available,
              allowed: available,
              revision: enrolled ? 1 : 0,
              enrolled: enrolled,
            ),
          ),
        );
  }

  @override
  Future<SocialCreatorRewardPage> history({String cursor = ''}) async =>
      SocialCreatorRewardPage.fromJson({
        'program_available': available,
        'enrollment': enrollment(
          revision: enrolled ? 1 : 0,
          enrolled: enrolled,
        ),
        'items': available ? [reward()] : <Object?>[],
        'has_more': false,
      });
  @override
  Future<SocialCreatorEnrollment> enroll(
    SocialCreatorEnrollment current,
    bool target,
    String key,
  ) async {
    enrolls++;
    enrolled = target;
    if (failEnrollment) throw StateError('ack lost');
    return SocialCreatorEnrollment(
      revision: current.revision + 1,
      enrolled: target,
    );
  }

  @override
  Future<SocialQualifiedViewSession> startView(
    String kind,
    String id,
    String key,
  ) async {
    starts++;
    return SocialQualifiedViewSession.fromJson(sessionJson());
  }

  @override
  Future<SocialViewPulseResult> pulseView(
    SocialQualifiedViewSession session, {
    required String key,
    required bool foreground,
    required bool playing,
    required int positionMs,
  }) async {
    pulses++;
    positions.add(positionMs);
    if (failPulse) throw StateError('outcome unavailable');
    return SocialViewPulseResult(
      qualified: pulses >= 2,
      session: SocialQualifiedViewSession.fromJson(
        sessionJson(sequence: session.sequence + 1),
      ),
    );
  }
}

ApiClient _client(_Transport t) => ApiClient(
  baseUrl: Uri.parse('https://api.example.test'),
  transport: t,
  authSession: const _Auth(),
  retryBudget: const ApiRetryBudget(maxAttempts: 1),
);

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'synthetic-session-token';
  @override
  Future<bool> refresh() async => false;
}

final class _Transport implements ApiTransport {
  _Transport(this.responses);
  final List<Object> responses;
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    return TransportResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(responses.removeAt(0)))),
    );
  }
}
