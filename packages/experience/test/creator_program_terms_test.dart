import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _programId = '10000000-0000-4000-8000-000000000001';
const _ruleId = '20000000-0000-4000-8000-000000000001';
const _rewardId = '30000000-0000-4000-8000-000000000001';
Map<String, Object?> _rule() => {
  'id': _ruleId,
  'source_kind': 'POST',
  'metric': 'QUALIFIED_VIEW',
  'unique_actor_threshold': 2,
  'points': 10,
};
Map<String, Object?> _program() => {
  'id': _programId,
  'revision': 2,
  'published_at': '2026-11-05T18:30:00Z',
  'minimum_view_seconds': 1,
  'reward_expiry_seconds': 259200,
  'creator_daily_points_cap': 20,
  'daily_limit_timezone': 'UTC',
  'subscriber_conversion': 'ACCEPTED_FOLLOW',
  'rules': [
    _rule(),
    {
      ..._rule(),
      'id': '20000000-0000-4000-8000-000000000002',
      'source_kind': 'CREATOR',
      'metric': 'SUBSCRIBER_CONVERSION',
      'unique_actor_threshold': 1,
    },
  ],
};
Map<String, Object?> _eligibility({
  bool available = true,
  bool allowed = true,
  bool enrolled = false,
  int revision = 0,
  bool legacy = false,
  String reason = '',
}) => {
  'available': available,
  'eligible': allowed,
  'reason': reason,
  'enrollment': {'revision': revision, 'enrolled': enrolled},
  if (!legacy) 'snapshot_at': '2026-11-06T00:00:00Z',
  if (available && !legacy) 'program': _program(),
};
Map<String, Object?> _reward({
  String state = 'PENDING',
  String id = _rewardId,
}) => {
  'id': id,
  'source_kind': 'POST',
  'source_id': _programId,
  'metric': 'QUALIFIED_VIEW',
  'threshold': 2,
  'qualified_actor_count': 2,
  'points': 7,
  'state': state,
  'earned_at': '2026-11-05T18:30:00Z',
  'expires_at': '2026-11-06T18:30:00Z',
};

void main() {
  test(
    'valid current rules retain server amounts, immutable history and exact instants',
    () {
      final e = SocialCreatorEligibility.fromJson(_eligibility());
      expect(e.program!.revision, 2);
      expect(e.program!.dailyPointsCap, 20);
      expect(e.program!.rules.first.points, 10);
      expect(e.program!.expirySeconds, 259200);
      expect(e.program!.publishedAt, DateTime.utc(2026, 11, 5, 18, 30));
      final reward = SocialCreatorReward.fromJson(_reward(state: 'APPLIED'));
      expect(reward.points, 7);
      expect(reward.expiresAt, DateTime.utc(2026, 11, 6, 18, 30));
      expect(() => e.program!.rules.clear(), throwsUnsupportedError);
    },
  );
  final badPrograms = <String, Map<String, Object?>>{
    'fractional revision': {'revision': 1.0},
    'zero revision': {'revision': 0},
    'invented ID': {'id': 'unsafe/id'},
    'unbounded viewing': {'minimum_view_seconds': 301},
    'no viewing': {'minimum_view_seconds': 0},
    'too short expiry': {'reward_expiry_seconds': 86399},
    'too long expiry': {'reward_expiry_seconds': 94608001},
    'zero cap': {'creator_daily_points_cap': 0},
    'oversized cap': {'creator_daily_points_cap': 1000000001},
    'unknown reset timezone': {'daily_limit_timezone': 'Asia/Kolkata'},
    'invented conversion': {'subscriber_conversion': 'PAID_SUBSCRIPTION'},
    'no rules': {'rules': <Object?>[]},
    'too many rules': {'rules': List.generate(17, (_) => _rule())},
    'duplicate rules': {
      'rules': [_rule(), _rule()],
    },
    'award exceeds cap': {'creator_daily_points_cap': 5},
    'invalid source': {
      'rules': [
        {..._rule(), 'source_kind': 'STORY'},
      ],
    },
    'invalid metric': {
      'rules': [
        {..._rule(), 'metric': 'RAW_VIEW'},
      ],
    },
    'invalid threshold': {
      'rules': [
        {..._rule(), 'unique_actor_threshold': 10001},
      ],
    },
    'invalid points': {
      'rules': [
        {..._rule(), 'points': 0},
      ],
    },
    'unbound conversion': {
      'subscriber_conversion': '',
      'rules': [
        {
          ..._rule(),
          'source_kind': 'CREATOR',
          'metric': 'SUBSCRIBER_CONVERSION',
        },
      ],
    },
    'naive publication': {'published_at': '2026-11-05T18:30:00'},
  };
  for (final entry in badPrograms.entries) {
    test('creator decoder rejects ${entry.key}', () {
      expect(
        () => SocialCreatorProgram.fromJson({..._program(), ...entry.value}),
        throwsFormatException,
      );
    });
  }
  test(
    'program authority requires active setup, a current observation and consistent eligibility',
    () {
      for (final patch in <Map<String, Object?>>[
        {'snapshot_at': null},
        {'snapshot_at': '2026-11-01T00:00:00Z'},
        {'available': false, 'eligible': false},
        {'reason': 'UNKNOWN_AWARD_AUTHORITY'},
        {'reason': 'ENROLLMENT_REFRESH_REQUIRED'},
      ]) {
        expect(
          () =>
              SocialCreatorEligibility.fromJson({..._eligibility(), ...patch}),
          throwsFormatException,
        );
      }
      final legacy = SocialCreatorEligibility.fromJson(
        _eligibility(legacy: true),
      );
      expect(legacy.program, isNull);
      expect(legacy.snapshotAt, isNull);
    },
  );
  test('empty history cannot claim another available page', () {
    expect(
      () => SocialCreatorRewardPage.fromJson({
        'program_available': true,
        'enrollment': {'revision': 0, 'enrolled': false},
        'items': <Object?>[],
        'has_more': true,
        'next_cursor': 'unchanged',
      }),
      throwsFormatException,
    );
  });
  test(
    'a conflicting history read never partially replaces current program authority',
    () async {
      final remote = _Remote();
      final controller = SocialCreatorRewardsController(remote);
      await controller.load();
      final previous = controller.eligibility;
      remote.historyRevision = 99;
      await controller.load();
      expect(controller.eligibility, same(previous));
      expect(controller.items, hasLength(6));
      expect(controller.items.first.points, 7);
      expect(controller.authorityFresh, isFalse);
      expect(controller.notice, SocialCreatorNotice.detailsChanged);
      await controller.setEnrolled(true);
      expect(remote.enrolls, isEmpty);
      controller.dispose();
    },
  );
  test(
    'legacy rules never enable joining and disabled membership can still be left',
    () async {
      final remote = _Remote()..legacy = true;
      final controller = SocialCreatorRewardsController(remote);
      await controller.load();
      expect(controller.canJoin, isFalse);
      await controller.setEnrolled(true);
      expect(remote.enrolls, isEmpty);
      remote
        ..legacy = false
        ..available = false
        ..enrolled = true
        ..revision = 1;
      await controller.load();
      expect(controller.canChangeEnrollment, isTrue);
      await controller.setEnrolled(false);
      expect(remote.enrolls, [false]);
      expect(controller.eligibility!.enrollment.enrolled, isFalse);
      controller.dispose();
    },
  );
  test(
    'external refresh and repeated commands cannot overtake an enrollment in flight',
    () async {
      final remote = _Remote()..enrollGate = Completer<void>();
      final controller = SocialCreatorRewardsController(remote);
      await controller.load();
      final updating = controller.setEnrolled(true);
      await remote.enrollStarted.future;
      await controller.load();
      await controller.setEnrolled(false);
      expect(remote.reads, 1);
      expect(remote.enrolls, [true]);
      remote.enrollGate!.complete();
      await updating;
      expect(remote.reads, 2);
      expect(controller.authorityFresh, isTrue);
      expect(controller.eligibility!.enrollment.enrolled, isTrue);
      controller.dispose();
    },
  );
  test(
    'a failed refresh makes all enrollment changes wait for a successful read',
    () async {
      final remote = _Remote();
      final controller = SocialCreatorRewardsController(remote);
      await controller.load();
      remote.failure = StateError('PRIVATE SERVER DETAILS');
      await controller.load();
      expect(controller.canJoin, isFalse);
      expect(controller.notice, SocialCreatorNotice.loadFailed);
      await controller.setEnrolled(true);
      expect(remote.enrolls, isEmpty);
      remote.failure = null;
      await controller.load();
      expect(controller.canJoin, isTrue);
      controller.dispose();
    },
  );
  for (final scenario in ['duplicate reward', 'repeated cursor']) {
    test(
      'creator pagination rejects $scenario without replacing current data',
      () async {
        final remote = _Remote()..hasMore = true;
        final controller = SocialCreatorRewardsController(remote);
        await controller.load();
        final previous = controller.eligibility;
        remote.overrideItems = [
          _reward(
            id: scenario == 'duplicate reward'
                ? _ids['PENDING']!
                : '30000000-0000-4000-8000-000000000007',
          ),
        ];
        if (scenario == 'duplicate reward') remote.nextCursor = 'page-2';
        await controller.load(more: true);
        expect(controller.notice, SocialCreatorNotice.detailsChanged);
        expect(controller.eligibility, same(previous));
        expect(controller.items, hasLength(6));
        expect(controller.cursor, 'page-1');
        expect(controller.canJoin, isFalse);
        expect(remote.enrolls, isEmpty);
        controller.dispose();
      },
    );
  }
  testWidgets(
    'creator receipts show original IST instants rather than the new program expiry',
    (tester) async {
      final remote = _Remote();
      await tester.pumpWidget(_app(remote, const Locale('en')));
      await tester.pumpAndSettle();
      await _reveal(
        tester,
        find.byKey(const ValueKey('creator-program-rules')),
        300,
      );
      expect(
        find.text('Points remain valid for 3 days after earning'),
        findsOneWidget,
      );
      final record = find.byKey(ValueKey('creator-reward-${_ids['APPLIED']!}'));
      await _reveal(tester, record, 350);
      final material = MaterialLocalizations.of(
        tester.element(find.byType(SocialCreatorRewardsScreen)),
      );
      final midnight = material.formatTimeOfDay(
        const TimeOfDay(hour: 0, minute: 0),
        alwaysUse24HourFormat: true,
      );
      final expectedExpiry =
          'Original expiry: ${material.formatFullDate(DateTime(2026, 11, 7))} · $midnight IST';
      final expectedEarned =
          'Qualification recorded ${material.formatFullDate(DateTime(2026, 11, 6))} · $midnight IST';
      expect(
        find.descendant(of: record, matching: find.text(expectedExpiry)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: record, matching: find.text(expectedEarned)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: record, matching: find.text('7 points')),
        findsOneWidget,
      );
      expect(remote.enrolls, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  for (final locale in Planext4uLocalizations.supportedLocales) {
    final strings = Planext4uLocalizations(locale);
    final copy = strings.creatorReward;
    test(
      '${locale.languageCode} has all Creator reward resources and placeholders',
      () {
        expect(Planext4uLocalizations.hasCompleteTranslation(locale), isTrue);
        for (final key in CreatorRewardText.values) {
          final value = copy(key, values: {'value': '123'});
          expect(value, isNotEmpty);
          expect(value, isNot(contains('{value}')));
          if (locale.languageCode != 'en') {
            expect(
              value,
              isNot(
                Planext4uLocalizations(
                  const Locale('en'),
                ).creatorReward(key, values: {'value': '123'}),
              ),
            );
          }
        }
      },
    );
    testWidgets(
      '${locale.languageCode} current rules and original receipts fit 320px at 200 percent text',
      (tester) async {
        _small(tester);
        final remote = _Remote();
        await tester.pumpWidget(_app(remote, locale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(remote.enrolls, isEmpty);
        await _reveal(
          tester,
          find.byKey(const ValueKey('creator-program-rules')),
          300,
        );
        final material = MaterialLocalizations.of(
          tester.element(find.byType(SocialCreatorRewardsScreen)),
        );
        expect(
          find.text(
            copy(
              CreatorRewardText.revision,
              values: {'value': material.formatDecimal(2)},
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            copy(
              CreatorRewardText.minimumView,
              values: {
                'value': copy(
                  CreatorRewardText.second,
                  values: {'value': material.formatDecimal(1)},
                ),
              },
            ),
          ),
          findsOneWidget,
        );
        for (final state in [
          'WAITING_BUDGET',
          'PENDING',
          'APPLIED',
          'REJECTED',
          'EXPIRED',
          'REQUIRES_REVIEW',
        ]) {
          await _reveal(
            tester,
            find.byKey(ValueKey('creator-reward-${_ids[state]!}')),
            350,
          );
          expect(tester.takeException(), isNull);
        }
        expect(remote.enrolls, isEmpty);
        await _reveal(
          tester,
          find.text(copy(CreatorRewardText.join)).hitTestable(),
          -400,
        );
        await tester.tap(find.text(copy(CreatorRewardText.join)).hitTestable());
        await tester.pumpAndSettle();
        expect(remote.enrolls, [true]);
        expect(find.text(copy(CreatorRewardText.enrolled)), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      '${locale.languageCode} inactive enrolled creator can explicitly leave at large text',
      (tester) async {
        _small(tester);
        final remote = _Remote()
          ..available = false
          ..enrolled = true
          ..revision = 1;
        await tester.pumpWidget(_app(remote, locale));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('creator-program-rules')),
          findsNothing,
        );
        expect(
          find.text(
            copy(CreatorRewardText.possibleAward, values: {'value': '10'}),
          ),
          findsNothing,
        );
        await _reveal(
          tester,
          find.byKey(const ValueKey('leave-creator-enrollment')).hitTestable(),
          250,
        );
        await tester.tap(
          find.byKey(const ValueKey('leave-creator-enrollment')).hitTestable(),
        );
        await tester.pumpAndSettle();
        expect(remote.enrolls, [false]);
        expect(find.text(copy(CreatorRewardText.join)), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      '${locale.languageCode} scrolled refresh failure stays visible and hides unconfirmed rules',
      (tester) async {
        _small(tester);
        final remote = _Remote();
        await tester.pumpWidget(_app(remote, locale));
        await tester.pumpAndSettle();
        await _reveal(
          tester,
          find.byKey(ValueKey('creator-reward-${_ids['REQUIRES_REVIEW']!}')),
          350,
        );
        remote.failure = StateError('PRIVATE SERVER DETAILS');
        await tester.tap(find.byKey(const ValueKey('refresh-creator-rewards')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('creator-reward-notice')).hitTestable(),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('creator-program-rules')),
          findsNothing,
        );
        expect(find.textContaining('PRIVATE'), findsNothing);
        expect(remote.enrolls, isEmpty);
        await _reveal(
          tester,
          find.byKey(const ValueKey('change-creator-enrollment')),
          250,
        );
        final button = tester.widget<FilledButton>(
          find.byKey(const ValueKey('change-creator-enrollment')),
        );
        expect(button.onPressed, isNull);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

const _ids = {
  'WAITING_BUDGET': '30000000-0000-4000-8000-000000000001',
  'PENDING': '30000000-0000-4000-8000-000000000002',
  'APPLIED': '30000000-0000-4000-8000-000000000003',
  'REJECTED': '30000000-0000-4000-8000-000000000004',
  'EXPIRED': '30000000-0000-4000-8000-000000000005',
  'REQUIRES_REVIEW': '30000000-0000-4000-8000-000000000006',
};
void _small(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Widget _app(_Remote remote, Locale locale) => MaterialApp(
  locale: locale,
  supportedLocales: Planext4uLocalizations.supportedLocales,
  localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
    child: child!,
  ),
  home: SocialCreatorRewardsScreen(remote: remote),
);
Future<void> _reveal(WidgetTester tester, Finder target, double delta) =>
    tester.scrollUntilVisible(
      target,
      delta,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 150,
    );

final class _Remote implements SocialCreatorRemote {
  bool available = true, enrolled = false, legacy = false;
  int revision = 0, reads = 0;
  int? historyRevision;
  bool hasMore = false;
  String nextCursor = 'page-1';
  List<Map<String, Object?>>? overrideItems;
  Object? failure;
  final enrolls = <bool>[];
  Completer<void>? enrollGate;
  final enrollStarted = Completer<void>();
  @override
  Future<SocialCreatorEligibility> eligibility() async {
    reads++;
    if (failure != null) throw failure!;
    return SocialCreatorEligibility.fromJson(
      _eligibility(
        available: available,
        allowed: available,
        enrolled: enrolled,
        revision: revision,
        legacy: legacy,
        reason: available ? '' : 'PROGRAM_DISABLED',
      ),
    );
  }

  @override
  Future<SocialCreatorRewardPage> history({String cursor = ''}) async =>
      SocialCreatorRewardPage.fromJson({
        'program_available': available,
        'enrollment': {
          'revision': historyRevision ?? revision,
          'enrolled': enrolled,
        },
        'items':
            overrideItems ??
            (available || revision > 0
                ? [
                    for (final row in _ids.entries)
                      _reward(state: row.key, id: row.value),
                  ]
                : <Object?>[]),
        'has_more': hasMore,
        if (hasMore) 'next_cursor': nextCursor,
      });
  @override
  Future<SocialCreatorEnrollment> enroll(
    SocialCreatorEnrollment current,
    bool target,
    String key,
  ) async {
    enrolls.add(target);
    if (!enrollStarted.isCompleted) enrollStarted.complete();
    await enrollGate?.future;
    expect(current.revision, revision);
    revision++;
    enrolled = target;
    return SocialCreatorEnrollment(revision: revision, enrolled: enrolled);
  }

  @override
  Future<SocialQualifiedViewSession> startView(
    String kind,
    String id,
    String key,
  ) => throw StateError('no view commands');
  @override
  Future<SocialViewPulseResult> pulseView(
    SocialQualifiedViewSession session, {
    required String key,
    required bool foreground,
    required bool playing,
    required int positionMs,
  }) => throw StateError('no view commands');
}
