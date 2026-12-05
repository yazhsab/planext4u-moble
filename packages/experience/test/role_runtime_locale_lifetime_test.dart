import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_identity/planext4u_identity.dart';

import '../../identity/test/account_privacy_session_test.dart'
    as identity_fixture;
import '../../identity/test/identity_session_test.dart' as session_fixture;
import 'account_exports_test.dart' as export_fixture;

final class _Preferences implements AppearancePreferencesStore {
  AppearancePreferences value = AppearancePreferences.defaults().copyWith(
    localeCode: 'en',
  );
  @override
  Future<AppearancePreferences?> read() async => value;
  @override
  Future<void> write(AppearancePreferences next) async {
    value = next;
  }
}

final class _BusinessController extends ChangeNotifier {
  final Object pendingState = Object();
  int disposals = 0;
  @override
  void dispose() {
    disposals++;
    super.dispose();
  }
}

void main() {
  for (final role in [AppRole.vendor, AppRole.rider]) {
    testWidgets(
      '${role.name} runtime language changes preserve its account controllers and authentication hook',
      (tester) async {
        tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        final now = DateTime.now().toUtc();
        final auth = identity_fixture.credential(
          now,
          roles: {role},
          originalRoles: [role == AppRole.vendor ? 'VENDOR' : 'RIDER'],
        );
        final sessionStore = MemorySecureSessionStore();
        await sessionStore.write(auth);
        final session = IdentitySessionController(
          remote: session_fixture.FakeRemote(auth),
          store: sessionStore,
          applicationRole: role,
          deviceId: 'synthetic-locale-device',
          country: 'IN',
          retainAccountPrivacySessions: true,
          clock: () => now,
        );
        final appearance = AppearancePreferencesController(_Preferences());
        final business = _BusinessController();
        final pending = business.pendingState;
        var factoryCalls = 0, authenticatedCalls = 0, builderCalls = 0;
        final controllers = <_BusinessController>[];
        final profiles = <IdentityProfileController>[];
        final exports = export_fixture.Fixture();
        await tester.pumpWidget(
          RoleApplicationRuntime<_BusinessController>(
            apiBaseUrl: Uri.parse('https://example.test'),
            applicationRole: role,
            environmentLabel: 'Test',
            development: true,
            developmentProviderToken: 'synthetic-provider',
            identitySession: session,
            appearancePreferences: appearance,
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
              factoryCalls++;
              return business;
            },
            onAuthenticatedSession: (_) async {
              authenticatedCalls++;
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
                  preferences,
                  privacy,
                ) {
                  builderCalls++;
                  controllers.add(controller);
                  profiles.add(profile);
                  expect(preferences, same(appearance));
                  return MaterialApp(
                    locale: preferences.state.preferences.locale,
                    localeListResolutionCallback: appLocaleListResolution,
                    supportedLocales: Planext4uLocalizations.supportedLocales,
                    localizationsDelegates:
                        Planext4uLocalizations.localizationsDelegates,
                    home: Scaffold(
                      body: Builder(
                        builder: (context) => Text(
                          Planext4uLocalizations.of(context).appLanguage,
                          key: const ValueKey('runtime-language-heading'),
                        ),
                      ),
                    ),
                  );
                },
          ),
        );
        await tester.pumpAndSettle();
        expect(factoryCalls, 1);
        expect(authenticatedCalls, 1);
        final originalProfile = profiles.first;
        final initialBuilds = builderCalls;
        for (final code in [
          'ta',
          'hi',
          'te',
          'kn',
          'ml',
          'mr',
          'bn',
          'gu',
          'en',
        ]) {
          await appearance.setLocale(code);
          await tester.pumpAndSettle();
          expect(
            find.text(Planext4uLocalizations(Locale(code)).appLanguage),
            findsOneWidget,
          );
          expect(factoryCalls, 1);
          expect(authenticatedCalls, 1);
          expect(
            controllers.every((value) => identical(value, business)),
            true,
          );
          expect(
            profiles.every((value) => identical(value, originalProfile)),
            true,
          );
          expect(business.pendingState, same(pending));
          expect(business.disposals, 0);
          expect(session.hasAuthorizedSession, true);
          expect(session.state.authentication?.session.id, auth.session.id);
        }
        expect(builderCalls, greaterThan(initialBuilds));

        // A system change cannot override an explicit app choice. Choosing
        // device language subsequently applies it without replacing the account.
        tester.platformDispatcher.localesTestValue = const [Locale('ta', 'IN')];
        await tester.pumpAndSettle();
        expect(find.text('App language'), findsOneWidget);
        await appearance.setLocale(null);
        await tester.pumpAndSettle();
        expect(
          find.text(const Planext4uLocalizations(Locale('ta')).appLanguage),
          findsOneWidget,
        );
        expect(factoryCalls, 1);
        expect(authenticatedCalls, 1);
        expect(business.pendingState, same(pending));
        expect(business.disposals, 0);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(business.disposals, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
