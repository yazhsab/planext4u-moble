import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const registration = RegistrationRewardOutcome(
  kind: 'REGISTRATION',
  state: 'NOT_STARTED',
);
const onboarding = RegistrationRewardOutcome(
  kind: 'ONBOARDING',
  state: 'NOT_STARTED',
);
const rewardStatus = RegistrationRewardStatus(
  configured: true,
  country: 'IN',
  registration: registration,
  onboarding: onboarding,
);
Map<String, Object?> outcomeJson(
  String kind, {
  String state = 'NOT_STARTED',
  int points = 0,
}) => {
  'event_kind': kind,
  'state': state,
  'welcome_points': points,
  'referral_points': 0,
  if (points > 0) 'welcome_expires_at': '2027-01-01T00:00:00Z',
};
Map<String, Object?> statusJson() => {
  'configured': true,
  'country': 'IN',
  'registration': outcomeJson('REGISTRATION'),
  'onboarding': outcomeJson('ONBOARDING'),
};

void main() {
  test(
    'reward decoder never treats pending or malformed points as awarded',
    () {
      for (final patch in <Map<String, Object?>>[
        {'state': 'PENDING', 'welcome_points': 10},
        {'state': 'PAID'},
        {'welcome_points': -1},
        {'welcome_points': 0.5},
        {'state': 'SETTLED', 'welcome_points': 1},
        {'welcome_expires_at': '2027-01-01'},
      ]) {
        expect(
          () => RegistrationRewardOutcome.fromJson({
            ...outcomeJson('REGISTRATION'),
            ...patch,
          }),
          throwsFormatException,
        );
      }
      final awarded = RegistrationRewardOutcome.fromJson(
        outcomeJson('REGISTRATION', state: 'SETTLED', points: 7),
      );
      expect(awarded.welcomePoints, 7);
      expect(awarded.welcomeExpiresAt, DateTime.utc(2027));
    },
  );
  test('status decoder binds event kinds and supported country', () {
    for (final patch in <Map<String, Object?>>[
      {'country': 'unknown'},
      {'configured': 'true'},
      {'registration': outcomeJson('ONBOARDING')},
      {'onboarding': outcomeJson('REGISTRATION')},
    ]) {
      expect(
        () => RegistrationRewardStatus.fromJson({...statusJson(), ...patch}),
        throwsFormatException,
      );
    }
  });
  test(
    'API reads status and submits no client completion, point or device authority',
    () async {
      final transport = _Transport([
        statusJson(),
        outcomeJson('REGISTRATION'),
        outcomeJson('REGISTRATION', state: 'PENDING'),
        outcomeJson('ONBOARDING'),
      ]);
      final api = RegistrationRewardApi(_client(transport));
      await api.status();
      await api.recoverRegistration();
      await api.recoverRegistration();
      await api.completeOnboarding();
      expect(transport.requests.first.method, 'GET');
      expect(transport.requests.map((r) => r.url.path), [
        '/v1/me/onboarding-rewards',
        '/v1/me/registration-rewards',
        '/v1/me/registration-rewards',
        '/v1/me/onboarding-rewards',
      ]);
      for (final r in transport.requests.skip(1)) {
        expect(jsonDecode(utf8.decode(r.body!)), <String, Object?>{});
      }
      expect(
        transport.requests[1].headers['Idempotency-Key'],
        transport.requests[2].headers['Idempotency-Key'],
      );
    },
  );
  test('command rejects a reward outcome for another event', () async {
    final api = RegistrationRewardApi(
      _client(_Transport([outcomeJson('ONBOARDING')])),
    );
    await expectLater(api.recoverRegistration(), throwsFormatException);
  });
  test('opening status performs no reward mutation', () async {
    final remote = _Remote();
    final c = RegistrationRewardsController(remote);
    await c.load();
    expect(remote.calls, ['status']);
    expect(c.status, rewardStatus);
    c.dispose();
  });
  test(
    'eligibility recovery reads independently confirmed status after both commands',
    () async {
      final remote = _Remote();
      final c = RegistrationRewardsController(remote);
      await c.checkEligibility();
      expect(remote.calls, ['registration', 'onboarding', 'status']);
      expect(c.status, rewardStatus);
      c.dispose();
    },
  );
  test('overlapping taps cannot start duplicate reward commands', () async {
    final remote = _Remote()..pending = Completer<RegistrationRewardOutcome>();
    final c = RegistrationRewardsController(remote);
    final work = c.checkEligibility();
    await c.checkEligibility();
    await c.load();
    expect(remote.calls, ['registration']);
    remote.pending!.complete(registration);
    await work;
    expect(remote.calls, ['registration', 'onboarding', 'status']);
    c.dispose();
  });
  test(
    'disposal during uncertain registration does not invoke another command',
    () async {
      final remote = _Remote()
        ..pending = Completer<RegistrationRewardOutcome>();
      final c = RegistrationRewardsController(remote);
      final work = c.checkEligibility();
      c.dispose();
      remote.pending!.complete(registration);
      await work;
      expect(remote.calls, ['registration']);
    },
  );
  test(
    'logout before or during a read prevents old scope results and later commands',
    () async {
      var active = false;
      final remote = _Remote();
      final scoped = scopedRegistrationRewards(remote, () => active);
      await expectLater(
        scoped.status(),
        throwsA(isA<ApiAuthenticationFailure>()),
      );
      expect(remote.calls, isEmpty);
      active = true;
      remote.statusPending = Completer<RegistrationRewardStatus>();
      final result = scoped.status();
      active = false;
      remote.statusPending!.complete(rewardStatus);
      await expectLater(result, throwsA(isA<ApiAuthenticationFailure>()));
      await expectLater(
        scoped.completeOnboarding(),
        throwsA(isA<ApiAuthenticationFailure>()),
      );
      expect(remote.calls, ['status']);
    },
  );
  test('logout during first command prevents onboarding handoff', () async {
    var active = true;
    final remote = _Remote()..pending = Completer<RegistrationRewardOutcome>();
    final c = RegistrationRewardsController(
      scopedRegistrationRewards(remote, () => active),
    );
    final work = c.checkEligibility();
    active = false;
    remote.pending!.complete(registration);
    await work;
    expect(remote.calls, ['registration']);
    expect(c.status, isNull);
    expect(c.message, contains('Sign in again'));
    c.dispose();
  });
  test(
    'dependency failure retains prior outcome without inventing an award',
    () async {
      final remote = _Remote();
      final c = RegistrationRewardsController(remote);
      await c.load();
      remote.failure = StateError('offline');
      await c.load();
      expect(c.status, rewardStatus);
      expect(c.message, contains('could not be confirmed'));
      c.dispose();
    },
  );
  testWidgets(
    'unconfigured screen shows no claimed award or eligibility mutation',
    (tester) async {
      final remote = _Remote()
        ..value = const RegistrationRewardStatus(
          configured: false,
          country: 'IN',
          registration: registration,
          onboarding: onboarding,
        );
      await tester.pumpWidget(
        MaterialApp(home: RegistrationRewardsScreen(remote: remote)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('not currently available'), findsOneWidget);
      expect(find.text('Check eligibility'), findsNothing);
      expect(remote.calls, ['status']);
    },
  );
  testWidgets(
    'reward screen remains scrollable and usable at 200 percent text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final remote = _Remote();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: RegistrationRewardsScreen(remote: remote),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Check eligibility').hitTestable(),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Check eligibility').hitTestable());
      await tester.pumpAndSettle();
      expect(remote.calls, ['status', 'registration', 'onboarding', 'status']);
      expect(tester.takeException(), isNull);
    },
  );
}

final class _Remote implements RegistrationRewardRemote {
  final calls = <String>[];
  RegistrationRewardStatus value = rewardStatus;
  Completer<RegistrationRewardOutcome>? pending;
  Completer<RegistrationRewardStatus>? statusPending;
  Object? failure;
  @override
  Future<RegistrationRewardStatus> status() async {
    calls.add('status');
    if (failure case final error?) throw error;
    return statusPending?.future ?? value;
  }

  @override
  Future<RegistrationRewardOutcome> recoverRegistration() async {
    calls.add('registration');
    return pending?.future ?? registration;
  }

  @override
  Future<RegistrationRewardOutcome> completeOnboarding() async {
    calls.add('onboarding');
    return onboarding;
  }
}

ApiClient _client(_Transport transport) => ApiClient(
  baseUrl: Uri.parse('https://api.example.test'),
  transport: transport,
  authSession: const _Auth(),
  retryBudget: const ApiRetryBudget(maxAttempts: 1),
);

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'synthetic-token';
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
