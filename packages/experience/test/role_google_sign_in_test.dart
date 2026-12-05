import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_identity/planext4u_identity.dart';
import '../../identity/test/account_privacy_session_test.dart' as credentials;
import '../../identity/test/identity_session_test.dart' as sessions;
import 'role_privacy_runtime_test.dart' as preferences;

void main() {
  testWidgets(
    'sign-in methods preserve input and prevent overlapping attempts',
    (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now().toUtc();
      final remote = sessions.FakeRemote(
        credentials.credential(
          now,
          roles: {AppRole.customer},
          originalRoles: ['CUSTOMER'],
        ),
      );
      final session = IdentitySessionController(
        remote: remote,
        store: MemorySecureSessionStore(),
        applicationRole: AppRole.customer,
        deviceId: 'access-test',
        clock: () => now,
        country: 'IN',
      );
      final phone = _Phone();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Planext4uSignInScreen(
            session: session,
            role: AppRole.customer,
            development: false,
            developmentProviderToken: '',
            emailProvider: _Email(),
            phoneProvider: phone,
            onAuthenticated: () async {},
          ),
        ),
      );

      Future<void> activate(Finder finder, {bool settle = true}) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        if (settle) {
          await tester.pumpAndSettle();
        } else {
          await tester.pump();
        }
      }

      final emailField = find.byKey(const ValueKey('role-email'));
      final phoneField = find.byKey(const ValueKey('role-phone'));
      final codeField = find.byKey(const ValueKey('role-otp'));
      final requestCode = find.byKey(const ValueKey('role-request-otp'));

      await tester.enterText(emailField, 'person@example.test');
      await activate(find.byTooltip('Show password'));
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('role-secret')))
            .obscureText,
        isFalse,
      );

      await activate(find.text('Phone'));
      expect(emailField, findsNothing);
      await tester.enterText(phoneField, '+919876543210');
      await activate(requestCode, settle: false);
      expect(phone.number, '+919876543210');
      await activate(find.text('Email'), settle: false);
      expect(emailField, findsNothing);
      phone.request.complete('pending-otp');
      await tester.pumpAndSettle();

      expect(codeField, findsOneWidget);
      expect(phoneField, findsNothing);
      await activate(find.text('Email'));
      expect(
        tester.widget<TextField>(emailField).controller!.text,
        'person@example.test',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('role-secret')))
            .obscureText,
        isTrue,
      );

      await activate(find.text('Phone'));
      expect(codeField, findsOneWidget);
      await activate(find.text('Change phone number'));
      expect(phoneField, findsOneWidget);
      expect(codeField, findsNothing);
      expect(remote.exchanges, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  for (final role in [AppRole.vendor, AppRole.rider]) {
    for (final allowed in [true, false]) {
      testWidgets(
        '${role.name} Google sign-in respects backend role: $allowed',
        (tester) async {
          final now = DateTime.now().toUtc();
          final remote = sessions.FakeRemote(
            credentials.credential(
              now,
              roles: {allowed ? role : AppRole.customer},
              originalRoles: [allowed ? role.name.toUpperCase() : 'CUSTOMER'],
            ),
          );
          final store = MemorySecureSessionStore();
          final session = IdentitySessionController(
            remote: remote,
            store: store,
            applicationRole: role,
            deviceId: 'role-google-test',
            country: 'IN',
            clock: () => now,
          );
          final oauth = _Google();
          await tester.pumpWidget(
            RoleApplicationRuntime<ChangeNotifier>(
              apiBaseUrl: Uri.parse('https://example.test'),
              applicationRole: role,
              environmentLabel: 'Test',
              development: false,
              developmentProviderToken: '',
              identitySession: session,
              oauthProvider: oauth,
              appearancePreferences: AppearancePreferencesController(
                preferences.Preferences(),
              ),
              controllerFactory: (_) => ChangeNotifier(),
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
                    privacy,
                  ) => const MaterialApp(
                    home: Scaffold(body: Text('Authorized workspace')),
                  ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Continue with Google'));
          await tester.pumpAndSettle();
          expect(oauth.vendors, [OAuthVendor.google]);
          expect(
            remote.exchanges.single.provider,
            IdentityProviderKind.firebase,
          );
          expect(
            find.text('Authorized workspace'),
            allowed ? findsOneWidget : findsNothing,
          );
          expect(session.hasAuthorizedSession, allowed);
          if (!allowed) expect(store.hasSession, isFalse);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

class _Google implements OAuthIdentityProvider {
  final vendors = <OAuthVendor>[];
  @override
  Future<ProviderAssertion> authenticate(OAuthVendor vendor) async {
    vendors.add(vendor);
    return ProviderAssertion(
      provider: IdentityProviderKind.firebase,
      token: 'synthetic-google-firebase-token',
    );
  }
}

class _Phone implements PhoneOtpProvider {
  final request = Completer<String>();
  String? number;

  @override
  Future<String> requestCode({required String phoneNumber}) {
    number = phoneNumber;
    return request.future;
  }

  @override
  Future<ProviderAssertion> verifyCode({
    required String challengeId,
    required String code,
  }) async => throw StateError('This test does not submit a code.');
}

class _Email implements EmailIdentityProvider {
  @override
  Future<ProviderAssertion> authenticate({
    required String email,
    required String secret,
  }) async => throw StateError('This test does not submit email credentials.');
}
