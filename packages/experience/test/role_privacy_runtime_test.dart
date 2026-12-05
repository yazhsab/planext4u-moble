import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_identity/planext4u_identity.dart';

import '../../identity/test/account_privacy_session_test.dart'
    as identity_fixture;
import '../../identity/test/identity_session_test.dart' as session_fixture;
import 'account_exports_test.dart' as export_fixture;

final class Preferences implements AppearancePreferencesStore {
  @override
  Future<AppearancePreferences?> read() async => null;
  @override
  Future<void> write(AppearancePreferences value) async {}
}

void main() {
  for (final role in [AppRole.vendor, AppRole.rider]) {
    for (final emptyMetadata in [false, true]) {
      testWidgets(
        '${role.name} unsupported role metadata builds only privacy and sign-out, with no business/push factory',
        (tester) async {
          final now = DateTime.now().toUtc();
          final auth = identity_fixture.credential(
            now,
            roles: emptyMetadata ? const {} : const {AppRole.customer},
            originalRoles: const ['CUSTOMER'],
          );
          final store = MemorySecureSessionStore();
          await store.write(auth);
          final session = IdentitySessionController(
            remote: session_fixture.FakeRemote(auth),
            store: store,
            applicationRole: role,
            deviceId: 'synthetic-device',
            country: 'IN',
            retainAccountPrivacySessions: true,
            clock: () => now,
          );
          var business = 0, push = 0, privacy = 0;
          bool Function()? bound;
          final exports = export_fixture.Fixture();
          await tester.pumpWidget(
            RoleApplicationRuntime<ChangeNotifier>(
              apiBaseUrl: Uri.parse('https://example.test'),
              applicationRole: role,
              environmentLabel: 'Test',
              development: true,
              developmentProviderToken: 'synthetic-provider',
              identitySession: session,
              appearancePreferences: AppearancePreferencesController(
                Preferences(),
              ),
              accountPrivacyFactory:
                  ({
                    required client,
                    required tenantId,
                    required country,
                    required identityId,
                    required isScopeActive,
                  }) {
                    privacy++;
                    bound = isScopeActive;
                    return AccountPrivacyController(
                      export_fixture.SummaryRemote(),
                      exports: exports.controller(),
                    );
                  },
              controllerFactory: (_) {
                business++;
                return ChangeNotifier();
              },
              onAuthenticatedSession: (_) async {
                push++;
              },
              authenticatedBuilder:
                  (
                    context,
                    controller,
                    roles,
                    signOut,
                    profile,
                    sessions,
                    notifications,
                    support,
                    appearance,
                    accountPrivacy,
                  ) => const MaterialApp(
                    home: Scaffold(body: Text('BUSINESS ROOT')),
                  ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(AccountPrivacyScreen), findsOneWidget);
          expect(find.text('BUSINESS ROOT'), findsNothing);
          expect(
            find.byKey(const ValueKey('open-data-export-jobs')),
            findsOneWidget,
          );
          expect(business, 0);
          expect(push, 0);
          expect(privacy, 1);
          expect(bound!(), isTrue);
          await tester.tap(
            find.byKey(const ValueKey('account-privacy-sign-out')),
          );
          await tester.pumpAndSettle();
          expect(session.hasAccountPrivacySession, isFalse);
          expect(session.hasAuthorizedSession, isFalse);
          expect(bound!(), isFalse);
          expect(find.byType(AccountPrivacyScreen), findsNothing);
          expect(business, 0);
          expect(exports.saver.closes, 1);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'normal vendor role still constructs operational root exactly once',
    (tester) async {
      final now = DateTime.now().toUtc(),
          auth = identity_fixture.credential(
            DateTime.now().toUtc(),
            roles: const {AppRole.vendor},
            originalRoles: const ['VENDOR'],
          );
      final store = MemorySecureSessionStore();
      await store.write(auth);
      final session = IdentitySessionController(
        remote: session_fixture.FakeRemote(auth),
        store: store,
        applicationRole: AppRole.vendor,
        deviceId: 'synthetic-device',
        country: 'IN',
        retainAccountPrivacySessions: true,
        clock: () => now,
      );
      var business = 0, push = 0;
      final exports = export_fixture.Fixture();
      await tester.pumpWidget(
        RoleApplicationRuntime<ChangeNotifier>(
          apiBaseUrl: Uri.parse('https://example.test'),
          applicationRole: AppRole.vendor,
          environmentLabel: 'Test',
          development: true,
          developmentProviderToken: 'synthetic-provider',
          identitySession: session,
          appearancePreferences: AppearancePreferencesController(Preferences()),
          accountPrivacyFactory:
              ({
                required client,
                required tenantId,
                required country,
                required identityId,
                required isScopeActive,
              }) => AccountPrivacyController(
                export_fixture.SummaryRemote(),
                exports: exports.controller(),
              ),
          controllerFactory: (_) {
            business++;
            return ChangeNotifier();
          },
          onAuthenticatedSession: (_) async {
            push++;
          },
          authenticatedBuilder:
              (
                context,
                controller,
                roles,
                signOut,
                profile,
                sessions,
                notifications,
                support,
                appearance,
                accountPrivacy,
              ) => const MaterialApp(
                home: Scaffold(body: Text('BUSINESS ROOT')),
              ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('BUSINESS ROOT'), findsOneWidget);
      expect(business, 1);
      expect(push, 1);
      expect(session.hasAuthorizedSession, isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'guest credential never constructs privacy or operational factories',
    (tester) async {
      final now = DateTime.now().toUtc(),
          auth = identity_fixture.credential(
            DateTime.now().toUtc(),
            roles: const {},
            originalRoles: const ['GUEST'],
          );
      final session = IdentitySessionController(
        remote: session_fixture.FakeRemote(auth),
        store: identity_fixture.DirectStore(auth),
        applicationRole: AppRole.rider,
        deviceId: 'synthetic-device',
        country: 'IN',
        retainAccountPrivacySessions: true,
        clock: () => now,
      );
      var business = 0, privacy = 0;
      await tester.pumpWidget(
        RoleApplicationRuntime<ChangeNotifier>(
          apiBaseUrl: Uri.parse('https://example.test'),
          applicationRole: AppRole.rider,
          environmentLabel: 'Test',
          development: true,
          developmentProviderToken: 'synthetic-provider',
          identitySession: session,
          appearancePreferences: AppearancePreferencesController(Preferences()),
          accountPrivacyFactory:
              ({
                required client,
                required tenantId,
                required country,
                required identityId,
                required isScopeActive,
              }) {
                privacy++;
                return AccountPrivacyController(export_fixture.SummaryRemote());
              },
          controllerFactory: (_) {
            business++;
            return ChangeNotifier();
          },
          authenticatedBuilder:
              (
                context,
                controller,
                roles,
                signOut,
                profile,
                sessions,
                notifications,
                support,
                appearance,
                accountPrivacy,
              ) => const MaterialApp(
                home: Scaffold(body: Text('BUSINESS ROOT')),
              ),
        ),
      );
      await tester.pumpAndSettle();
      expect(business, 0);
      expect(privacy, 0);
      expect(find.byType(AccountPrivacyScreen), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
