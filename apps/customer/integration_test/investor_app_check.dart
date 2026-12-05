import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:planext4u_identity/planext4u_identity.dart';

/// Exercises the normal application entrypoint and its real sign-in form.
/// The host injects dedicated staging credentials into private app storage.
void investorAppCheck({
  required Future<void> Function() launch,
  required String role,
  required Finder Function() authenticatedApp,
}) {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'normal $role app signs in to investor staging',
    (tester) async {
      const enabled = bool.fromEnvironment('P4U_RUN_INVESTOR_APP_CHECK');
      expect(enabled, isTrue);
      final file = File(
        '${Directory.systemTemp.path}/p4u-investor-ui/input.json',
      );
      Map<String, dynamic>? credentials;
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(seconds: 30));
        while (!await file.exists() && DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        credentials =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        expect(credentials!['role'], role);
        final store = PlatformSecureSessionStore(
          namespace: 'planext4u.$role.identity.v1',
        );
        final stored = await store.read();
        final ownedIdentity = switch (role) {
          'customer' => '2da29782-f277-40ba-a526-d153be421243',
          'vendor' => 'd5c667ab-3019-48f3-be65-bd742fa7bed2',
          'rider' => 'ce3a325d-3914-4d32-99cd-617e508e2171',
          _ => throw StateError('Unknown investor role'),
        };
        expect(
          stored == null || stored.identityId == ownedIdentity,
          isTrue,
          reason: 'Preserve unrelated application sessions.',
        );
        if (stored != null) await store.clear();
      });
      try {
        await launch();
        final signIn = find.text(
          role == 'customer' ? 'Sign in with email' : 'Sign in',
        );
        Future<void> waitFor(bool Function() condition) async {
          final deadline = DateTime.now().add(const Duration(seconds: 45));
          while (!condition() && DateTime.now().isBefore(deadline)) {
            await tester.pump(const Duration(milliseconds: 300));
          }
          expect(
            condition(),
            isTrue,
            reason: '$role staging screen did not load',
          );
        }

        await waitFor(
          () =>
              signIn.evaluate().isNotEmpty ||
              authenticatedApp().evaluate().isNotEmpty,
        );
        if (authenticatedApp().evaluate().isEmpty) {
          expect(find.text('Continue with Google'), findsOneWidget);
          await tester.enterText(
            find.byType(TextField).at(0),
            credentials!['email'] as String,
          );
          await tester.enterText(
            find.byType(TextField).at(1),
            credentials!['password'] as String,
          );
          await tester.ensureVisible(signIn);
          await tester.tap(signIn);
        }
        await waitFor(() => authenticatedApp().evaluate().isNotEmpty);
        expect(signIn, findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      } finally {
        if (await file.exists()) await file.delete();
      }
    },
    skip: !const bool.fromEnvironment('P4U_RUN_INVESTOR_APP_CHECK'),
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
