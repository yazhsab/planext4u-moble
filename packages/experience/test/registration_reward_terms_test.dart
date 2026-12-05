import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _registration = RegistrationRewardOutcome(
  kind: 'REGISTRATION',
  state: 'NOT_STARTED',
);
const _onboarding = RegistrationRewardOutcome(
  kind: 'ONBOARDING',
  state: 'PENDING',
);
final _program = RegistrationRewardProgram.fromJson(_programJson());
final _status = RegistrationRewardStatus(
  configured: true,
  country: 'IN',
  registration: _registration,
  onboarding: _onboarding,
  program: _program,
  snapshotAt: DateTime.utc(2026, 11, 9),
);

Map<String, Object?> _programJson() => {
  'version': 'approved-program-v2',
  'revision': 2,
  'published_at': '2026-11-08T00:00:00Z',
  'eligible_created_from': '2026-10-01T00:00:00Z',
  'welcome_points': 77,
  'referral_sender_points': 40,
  'referral_recipient_points': 30,
  'welcome_expiry_seconds': 86400,
  'referral_expiry_seconds': 172800,
  'welcome_device_account_limit': 1,
  'require_distinct_referral_device': true,
};
Map<String, Object?> _outcomeJson(String kind) => {
  'event_kind': kind,
  'state': 'NOT_STARTED',
  'welcome_points': 0,
  'referral_points': 0,
};
Map<String, Object?> _statusJson() => {
  'configured': true,
  'country': 'IN',
  'program': _programJson(),
  'snapshot_at': '2026-11-09T00:00:00Z',
  'registration': _outcomeJson('REGISTRATION'),
  'onboarding': _outcomeJson('ONBOARDING'),
};
const _failure = ApiDependencyFailure(
  code: 'REWARD_PROVIDER_OFFLINE',
  message: 'PRIVATE provider account and device details',
  correlationId: 'synthetic',
  retryable: true,
  statusCode: 503,
);

void main() {
  test(
    'current terms are distinct from receipts and accept a retained cutoff',
    () {
      final status = RegistrationRewardStatus.fromJson(_statusJson());
      expect(status.program!.welcomePoints, 77);
      expect(status.registration.welcomePoints, 0);
      expect(
        status.program!.eligibleFrom.isBefore(status.program!.publishedAt),
        isTrue,
      );
      expect(status.program!.welcomeExpirySeconds, 86400);
      expect(status.program!.distinctReferralDevice, isTrue);
      expect(status.snapshotAt, DateTime.utc(2026, 11, 9));
    },
  );

  test('invalid or disabled policy data cannot become a displayed offer', () {
    for (final patch in <Map<String, Object?>>[
      {'version': 'unapproved text'},
      {'revision': 0},
      {'revision': 0.5},
      {'published_at': '2026-11-08'},
      {'eligible_created_from': null},
      {'welcome_points': -1},
      {'welcome_points': 9007199254740992},
      {'welcome_points': 9007199254740991},
      {'referral_sender_points': 0},
      {'welcome_expiry_seconds': 0},
      {'welcome_expiry_seconds': 94608001},
      {'referral_expiry_seconds': 0},
      {'welcome_device_account_limit': 0},
      {'welcome_device_account_limit': 101},
      {'require_distinct_referral_device': 'true'},
    ]) {
      expect(
        () => RegistrationRewardProgram.fromJson({..._programJson(), ...patch}),
        throwsFormatException,
        reason: '$patch',
      );
    }
    for (final patch in <Map<String, Object?>>[
      {'country': 'NG'},
      {'configured': false},
      {'snapshot_at': null},
      {'snapshot_at': '2026-11-07T00:00:00Z'},
    ]) {
      expect(
        () => RegistrationRewardStatus.fromJson({..._statusJson(), ...patch}),
        throwsFormatException,
        reason: '$patch',
      );
    }
    final oldServer = _statusJson()
      ..remove('program')
      ..remove('snapshot_at');
    expect(RegistrationRewardStatus.fromJson(oldServer).program, isNull);
  });

  test(
    'welcome-only and referral-only programs require matching expiry terms',
    () {
      final welcome = RegistrationRewardProgram.fromJson({
        ..._programJson(),
        'referral_sender_points': 0,
        'referral_recipient_points': 0,
        'referral_expiry_seconds': 0,
      });
      expect(welcome.recipientPoints, 0);
      final referral = RegistrationRewardProgram.fromJson({
        ..._programJson(),
        'welcome_points': 0,
        'welcome_expiry_seconds': 0,
        'welcome_device_account_limit': 0,
      });
      expect(referral.welcomePoints, 0);
      expect(
        () => RegistrationRewardProgram.fromJson({
          ..._programJson(),
          'welcome_points': 0,
        }),
        throwsFormatException,
      );
    },
  );

  test(
    'controller maps failures without exposing server details and clears revoked scope',
    () async {
      final remote = _Remote();
      final controller = RegistrationRewardsController(remote);
      await controller.load();
      remote.failure = _failure;
      await controller.load();
      expect(controller.status, _status);
      expect(controller.notice, RegistrationRewardNotice.unavailable);
      expect(controller.message, isNot(contains('PRIVATE')));
      remote.failure = const ApiAuthorizationFailure(
        code: 'FORBIDDEN',
        message: 'PRIVATE',
        correlationId: 'synthetic',
        statusCode: 403,
      );
      await controller.load();
      expect(controller.status, isNull);
      controller.dispose();
    },
  );

  testWidgets(
    'program offers never replace original confirmed award or India expiry',
    (tester) async {
      final remote = _Remote()
        ..value = RegistrationRewardStatus(
          configured: true,
          country: 'IN',
          program: _program,
          snapshotAt: DateTime.utc(2026, 11, 9),
          onboarding: _onboarding,
          registration: RegistrationRewardOutcome(
            kind: 'REGISTRATION',
            state: 'SETTLED',
            welcomePoints: 10,
            welcomeExpiresAt: DateTime.utc(2026, 12, 31, 23, 40),
          ),
        );
      await tester.pumpWidget(_app(remote, const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('Welcome: 10 points awarded'), findsOneWidget);
      expect(find.textContaining('January 1, 2027'), findsOneWidget);
      expect(
        find.textContaining(
          'Original expiry: Friday, January 1, 2027 · 5:10 AM IST',
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('One-time welcome award: 77 points'),
        200,
      );
      expect(find.text('Welcome: 77 points awarded'), findsNothing);
      expect(remote.calls, ['status']);
    },
  );

  testWidgets('replacement account cannot receive delayed old status', (
    tester,
  ) async {
    final old = _Remote()..pending = Completer<RegistrationRewardStatus>();
    final current = _Remote()
      ..value = const RegistrationRewardStatus(
        configured: false,
        country: 'IN',
        registration: _registration,
        onboarding: _onboarding,
      );
    await tester.pumpWidget(_app(old, const Locale('en')));
    await tester.pump();
    await tester.pumpWidget(_app(current, const Locale('en')));
    await tester.pumpAndSettle();
    old.pending!.complete(_status);
    await tester.pumpAndSettle();
    expect(find.textContaining('not currently available'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('registration-reward-program')),
      findsNothing,
    );
    expect(old.calls, ['status']);
    expect(current.calls, ['status']);
  });

  for (final locale in Planext4uLocalizations.supportedLocales) {
    final labels = Planext4uLocalizations(locale);
    final copy = labels.registrationReward;
    test(
      '${locale.languageCode} provides every rule and resolves its placeholders',
      () {
        expect(Planext4uLocalizations.hasCompleteTranslation(locale), isTrue);
        for (final key in RegistrationRewardText.values) {
          final text = copy(
            key,
            values: {'value': '77', 'version': 'approved-v2', 'revision': '2'},
          );
          expect(text, isNot(contains('{')), reason: '$key');
          expect(text, isNotEmpty, reason: '$key');
          if (locale.languageCode != 'en') {
            expect(
              text,
              isNot(
                const Planext4uLocalizations(Locale('en')).registrationReward(
                  key,
                  values: {
                    'value': '77',
                    'version': 'approved-v2',
                    'revision': '2',
                  },
                ),
              ),
            );
          }
        }
      },
    );

    testWidgets(
      '${locale.languageCode} rules and failures work at 320px and 200 percent text',
      (tester) async {
        _smallView(tester);
        final remote = _Remote();
        await tester.pumpWidget(_app(remote, locale, large: true));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text(
            copy(RegistrationRewardText.welcomeOffer, values: {'value': '77'}),
          ),
          300,
          maxScrolls: 100,
        );
        expect(tester.takeException(), isNull);
        expect(remote.calls, ['status']);
        await tester.scrollUntilVisible(
          find
              .byKey(const ValueKey('check-registration-reward-eligibility'))
              .hitTestable(),
          300,
          maxScrolls: 100,
        );
        remote.failure = _failure;
        await tester.tap(
          find
              .byKey(const ValueKey('check-registration-reward-eligibility'))
              .hitTestable(),
        );
        await tester.pumpAndSettle();
        expect(remote.calls, [
          'status',
          'registration',
          'onboarding',
          'status',
        ]);
        expect(
          find.text(copy(RegistrationRewardText.failure)).hitTestable(),
          findsOneWidget,
        );
        expect(find.textContaining('PRIVATE'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '${locale.languageCode} unconfigured rewards never offer an award command',
      (tester) async {
        _smallView(tester);
        final remote = _Remote()
          ..value = const RegistrationRewardStatus(
            configured: false,
            country: 'IN',
            registration: _registration,
            onboarding: _onboarding,
          );
        await tester.pumpWidget(_app(remote, locale, large: true));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find
              .byKey(const ValueKey('refresh-registration-rewards'))
              .hitTestable(),
          300,
          maxScrolls: 100,
        );
        expect(
          find
              .byKey(const ValueKey('check-registration-reward-eligibility'))
              .hitTestable(),
          findsNothing,
        );
        await tester.tap(
          find
              .byKey(const ValueKey('refresh-registration-rewards'))
              .hitTestable(),
        );
        await tester.pumpAndSettle();
        expect(remote.calls, ['status', 'status']);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '${locale.languageCode} initial errors remain scrollable and retryable at large text',
      (tester) async {
        _smallView(tester);
        final remote = _Remote()..failure = _failure;
        await tester.pumpWidget(_app(remote, locale, large: true));
        await tester.pumpAndSettle();
        expect(find.textContaining('PRIVATE'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text(copy(RegistrationRewardText.retry)).hitTestable(),
          200,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 100,
        );
        remote.failure = null;
        await tester.tap(find.text(copy(RegistrationRewardText.retry)));
        await tester.pumpAndSettle();
        expect(remote.calls, ['status', 'status']);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Widget _app(_Remote remote, Locale locale, {bool large = false}) => MaterialApp(
  locale: locale,
  supportedLocales: Planext4uLocalizations.supportedLocales,
  localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
    child: child!,
  ),
  home: RegistrationRewardsScreen(remote: remote),
);
void _smallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

final class _Remote implements RegistrationRewardRemote {
  RegistrationRewardStatus value = _status;
  Completer<RegistrationRewardStatus>? pending;
  Object? failure;
  final calls = <String>[];
  @override
  Future<RegistrationRewardStatus> status() async {
    calls.add('status');
    if (failure case final error?) throw error;
    return pending?.future ?? value;
  }

  @override
  Future<RegistrationRewardOutcome> recoverRegistration() async {
    calls.add('registration');
    return _registration;
  }

  @override
  Future<RegistrationRewardOutcome> completeOnboarding() async {
    calls.add('onboarding');
    return _onboarding;
  }
}
