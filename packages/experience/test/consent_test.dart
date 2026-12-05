import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  for (final purpose in [
    ConsentPurpose.termsOfService,
    ConsentPurpose.privacyPolicy,
    ConsentPurpose.advertising,
  ]) {
    test('consent evidence supports explicit ${purpose.wireValue} choices', () {
      expect(
        ConsentEvidence.fromJson({
          'evidence_id': 'consent-1',
          'purpose': purpose.wireValue,
          'granted': false,
          'policy_version': 'published-v1',
          'recorded_at': '2026-11-05T00:00:00Z',
          'version': 1,
        }).purpose,
        purpose,
      );
    });
  }
  test(
    'an older consent read cannot overwrite an acknowledged withdrawal',
    () async {
      final remote = ControlledConsentRemote()
        ..readPending = Completer<List<ConsentEvidence>>();
      final c = ConsentController(remote);
      final read = c.load();
      await c.setConsent(
        purpose: ConsentPurpose.analytics,
        granted: false,
        policyVersion: 'published-v1',
      );
      remote.readPending!.complete([evidence(ConsentPurpose.analytics, true)]);
      await read;
      expect(c.granted(ConsentPurpose.analytics, 'published-v1'), isFalse);
      c.dispose();
    },
  );
  test(
    'logout during a consent acknowledgement cannot grant the old session',
    () async {
      final remote = ControlledConsentRemote()
        ..writePending = Completer<ConsentEvidence>();
      final c = ConsentController(remote);
      final work = c.setConsent(
        purpose: ConsentPurpose.advertising,
        granted: true,
        policyVersion: 'published-v1',
      );
      final rejected = expectLater(
        work,
        throwsA(isA<ApiAuthenticationFailure>()),
      );
      c.dispose();
      remote.writePending!.complete(evidence(ConsentPurpose.advertising, true));
      await rejected;
      expect(c.granted(ConsentPurpose.advertising, 'published-v1'), isFalse);
      await expectLater(c.load(), throwsA(isA<ApiAuthenticationFailure>()));
      expect(remote.reads, 0);
    },
  );
  test(
    'logout during consent loading rejects stale evidence without notification',
    () async {
      final remote = ControlledConsentRemote()
        ..readPending = Completer<List<ConsentEvidence>>();
      final c = ConsentController(remote);
      final work = c.load();
      final rejected = expectLater(
        work,
        throwsA(isA<ApiAuthenticationFailure>()),
      );
      c.dispose();
      remote.readPending!.complete([evidence(ConsentPurpose.analytics, true)]);
      await rejected;
      expect(c.evidence, isEmpty);
    },
  );
  test(
    'a repeated pending choice does not issue a second consent command',
    () async {
      final remote = ControlledConsentRemote()
        ..writePending = Completer<ConsentEvidence>();
      final c = ConsentController(remote);
      final work = c.setConsent(
        purpose: ConsentPurpose.analytics,
        granted: false,
        policyVersion: 'published-v1',
      );
      await expectLater(
        c.setConsent(
          purpose: ConsentPurpose.analytics,
          granted: true,
          policyVersion: 'published-v1',
        ),
        throwsStateError,
      );
      expect(remote.updates, 1);
      remote.writePending!.complete(evidence(ConsentPurpose.analytics, false));
      await work;
      c.dispose();
    },
  );
  test(
    'a mismatched receipt cannot unlock another privacy permission',
    () async {
      final remote = ControlledConsentRemote()
        ..receipt = evidence(ConsentPurpose.marketing, true);
      final c = ConsentController(remote);
      await expectLater(
        c.setConsent(
          purpose: ConsentPurpose.analytics,
          granted: true,
          policyVersion: 'published-v1',
        ),
        throwsFormatException,
      );
      expect(c.evidence, isEmpty);
      c.dispose();
    },
  );
  testWidgets(
    'published mandatory account policies require an explicit choice; tracking stays optional',
    (tester) async {
      final remote = ControlledConsentRemote();
      final controller = ConsentController(remote),
          bootstrap = bootstrapController(const [
            ConsentPolicy(
              purpose: 'TERMS_OF_SERVICE',
              policyVersion: 'published-v1',
              required: true,
            ),
            ConsentPolicy(
              purpose: 'ANALYTICS',
              policyVersion: 'published-v1',
              required: false,
            ),
          ]);
      await tester.pumpWidget(
        MaterialApp(
          home: ConsentPreferencesScreen(
            controller: controller,
            bootstrap: bootstrap,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(remote.updates, 0);
      await tester.tap(find.text('Terms of service'));
      await tester.pumpAndSettle();
      expect(remote.updates, 1);
      expect(
        controller.granted(ConsentPurpose.termsOfService, 'published-v1'),
        isTrue,
      );
      expect(
        controller.granted(ConsentPurpose.analytics, 'published-v1'),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      bootstrap.dispose();
    },
  );
  testWidgets(
    'a required tracking policy does not become mandatory consent UI',
    (tester) async {
      final remote = ControlledConsentRemote();
      final c = ConsentController(remote),
          bootstrap = bootstrapController(const [
            ConsentPolicy(
              purpose: 'ANALYTICS',
              policyVersion: 'published-v1',
              required: true,
            ),
          ]);
      await tester.pumpWidget(
        MaterialApp(
          home: ConsentPreferencesScreen(controller: c, bootstrap: bootstrap),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Current policy choices are unavailable'),
        findsOneWidget,
      );
      expect(find.byType(SwitchListTile), findsNothing);
      expect(remote.updates, 0);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      bootstrap.dispose();
    },
  );
  test('consent grants require the current policy version', () async {
    final remote = FakeConsentRemote();
    final controller = ConsentController(remote);

    await controller.load();
    expect(
      controller.granted(
        ConsentPurpose.locationServiceability,
        'privacy-2026-01',
      ),
      isFalse,
    );

    await controller.setConsent(
      purpose: ConsentPurpose.locationServiceability,
      granted: true,
      policyVersion: 'privacy-2026-01',
    );

    expect(
      controller.granted(
        ConsentPurpose.locationServiceability,
        'privacy-2026-01',
      ),
      isTrue,
    );
    expect(
      controller.granted(
        ConsentPurpose.locationServiceability,
        'privacy-2026-02',
      ),
      isFalse,
    );
    expect(remote.updates, 1);
  });

  test('consent evidence rejects unknown purposes', () {
    expect(
      () => ConsentEvidence.fromJson({
        'evidence_id': 'evidence-1',
        'purpose': 'UNREVIEWED_PURPOSE',
        'granted': true,
        'policy_version': 'privacy-1',
        'recorded_at': '2026-08-27T10:00:00Z',
        'version': 1,
      }),
      throwsFormatException,
    );
  });
}

ConsentEvidence evidence(ConsentPurpose purpose, bool granted) =>
    ConsentEvidence(
      evidenceId: 'consent-1',
      purpose: purpose,
      granted: granted,
      policyVersion: 'published-v1',
      recordedAt: DateTime.utc(2026, 11, 5),
      version: 1,
    );

final class ControlledConsentRemote implements ConsentRemote {
  int reads = 0, updates = 0;
  Completer<List<ConsentEvidence>>? readPending;
  Completer<ConsentEvidence>? writePending;
  ConsentEvidence? receipt;
  @override
  Future<List<ConsentEvidence>> list() async {
    reads++;
    return readPending?.future ?? <ConsentEvidence>[];
  }

  @override
  Future<ConsentEvidence> record({
    required ConsentPurpose purpose,
    required bool granted,
    required String policyVersion,
  }) async {
    updates++;
    return writePending?.future ?? receipt ?? evidence(purpose, granted);
  }
}

BootstrapController bootstrapController(List<ConsentPolicy> policies) =>
    BootstrapController(
      remote: PolicyBootstrap(policies),
      cache: MemoryBootstrapCache(),
      platform: MobilePlatform.ios,
      appVersion: '1.0.0',
      locale: 'en',
    );

final class PolicyBootstrap implements BootstrapRemote {
  PolicyBootstrap(this.policies);
  final List<ConsentPolicy> policies;
  @override
  Future<BootstrapConfig> fetch({
    required MobilePlatform platform,
    required String appVersion,
    required String locale,
  }) async => BootstrapConfig(
    revision: 1,
    publishedAt: DateTime.utc(2026, 11, 5),
    updateGate: UpdateGate.none,
    latestVersion: '1.0.0',
    maintenance: false,
    locale: 'en',
    supportedLocales: const ['en'],
    consentPolicies: policies,
    flags: const {},
    homeSections: const [],
  );
}

final class FakeConsentRemote implements ConsentRemote {
  int updates = 0;
  ConsentEvidence? evidence;

  @override
  Future<List<ConsentEvidence>> list() async => [?evidence];

  @override
  Future<ConsentEvidence> record({
    required ConsentPurpose purpose,
    required bool granted,
    required String policyVersion,
  }) async {
    updates++;
    return evidence = ConsentEvidence(
      evidenceId: 'evidence-$updates',
      purpose: purpose,
      granted: granted,
      policyVersion: policyVersion,
      recordedAt: DateTime.utc(2026, 8, 27, 10),
      version: updates,
    );
  }
}
