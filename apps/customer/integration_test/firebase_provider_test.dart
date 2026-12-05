import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:planext4u_identity/firebase_identity.dart';

/// Runs only against staging with credentials injected into the app's private
/// cache at runtime. No credentials or device tokens enter the build defines.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('P4U_RUN_PROVIDER_ACCEPTANCE');
  const nonce = String.fromEnvironment('P4U_PROVIDER_PROBE_NONCE');
  const requirePush = bool.fromEnvironment(
    'P4U_REQUIRE_PUSH_DELIVERY',
    defaultValue: true,
  );
  testWidgets(
    requirePush
        ? 'native Firebase password authentication and foreground push delivery'
        : 'native Firebase password authentication without APNs qualification',
    (tester) async {
      expect(RegExp(r'^[a-f0-9]{32}$').hasMatch(nonce), isTrue);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: Text('Validating staging Firebase providers')),
          ),
        ),
      );
      await tester.runAsync(() async {
        final app = await Firebase.initializeApp();
        expect(app.options.projectId, 'planext4u-staging');
        final auth = FirebaseAuth.instance;
        final directory = Directory(
          '${Directory.systemTemp.path}/p4u-provider-probe',
        );
        final input = File('${directory.path}/input.json');
        final ready = File('${directory.path}/ready.json');
        final receipt = File('${directory.path}/receipt.json');
        final deadline = DateTime.now().add(const Duration(seconds: 30));
        while (!await input.exists() && DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        final credentials =
            jsonDecode(await input.readAsString()) as Map<String, Object?>;
        expect(credentials['nonce'], nonce);
        expect(credentials['project_id'], 'planext4u-staging');
        if (auth.currentUser?.uid == credentials['uid']) await auth.signOut();
        expect(
          auth.currentUser,
          isNull,
          reason: 'Preserve unrelated sessions.',
        );
        final received = Completer<RemoteMessage>();
        final subscription = FirebaseMessaging.onMessage.listen((message) {
          if (message.data['p4u_acceptance_nonce'] == nonce &&
              !received.isCompleted) {
            received.complete(message);
          }
        });
        try {
          if (const bool.fromEnvironment('P4U_VALIDATE_PHONE')) {
            // Staging's reserved fictional numbers exercise Firebase's real
            // phone provider without sending a billable SMS. Never in main().
            await auth.setSettings(appVerificationDisabledForTesting: true);
            final provider = FirebasePhoneProvider(auth);
            final challenge = await provider.requestCode(
              phoneNumber: credentials['phone_number']! as String,
            );
            await provider.verifyCode(
              challengeId: challenge,
              code: credentials['phone_code']! as String,
            );
          } else {
            await auth.signInWithEmailAndPassword(
              email: credentials['email']! as String,
              password: credentials['password']! as String,
            );
          }
          expect(auth.currentUser?.uid, credentials['uid']);
          final idToken = await auth.currentUser!.getIdToken(true);
          expect(idToken, isNotEmpty);
          if (const bool.fromEnvironment('P4U_VALIDATE_BACKEND')) {
            const origin = String.fromEnvironment('API_BASE_URL');
            expect(origin, 'https://staging-api.planext4u.com');
            final client = HttpClient();
            try {
              final exchange = await client.postUrl(
                Uri.parse('$origin/v1/auth/exchange'),
              );
              exchange.headers.contentType = ContentType.json;
              exchange.write(
                jsonEncode({
                  'provider': 'firebase',
                  'provider_token': idToken,
                  'device_id': 'android-investor-${credentials['role']}',
                  'country': 'IN',
                }),
              );
              final response = await exchange.close();
              final body = await utf8.decoder.bind(response).join();
              expect(response.statusCode, 201);
              final session = jsonDecode(body) as Map<String, dynamic>;
              final role = credentials['role']! as String;
              expect(session['roles'], contains(role.toUpperCase()));
              final access = session['tokens']['access_token'] as String;
              final workspace = switch (role) {
                'customer' => '/v1/catalog/items',
                'vendor' => '/v1/vendor/queue',
                'rider' => '/v1/rider/tasks',
                _ => throw StateError('Unknown investor role'),
              };
              for (final path in [
                '/v1/bootstrap?platform=android&app_version=0.1.0&locale=en',
                workspace,
              ]) {
                final request = await client.getUrl(Uri.parse('$origin$path'));
                request.headers.set(
                  HttpHeaders.authorizationHeader,
                  'Bearer $access',
                );
                final response = await request.close();
                await response.drain<void>();
                expect(
                  response.statusCode,
                  200,
                  reason: 'Staging $role workspace',
                );
              }
            } finally {
              client.close(force: true);
            }
          }
          final token = requirePush
              ? await FirebaseMessaging.instance.getToken()
              : null;
          if (requirePush) expect(token, isNotEmpty);
          await ready.writeAsString(
            jsonEncode({
              'nonce': nonce,
              'project_id': app.options.projectId,
              'firebase_id_token': idToken,
              'registration_token': token,
            }),
            flush: true,
          );
          if (!requirePush) {
            final acknowledgement = File('${directory.path}/ack.json');
            final deadline = DateTime.now().add(const Duration(seconds: 30));
            while (!await acknowledgement.exists() &&
                DateTime.now().isBefore(deadline)) {
              await Future<void>.delayed(const Duration(milliseconds: 100));
            }
            final ack =
                jsonDecode(await acknowledgement.readAsString())
                    as Map<String, Object?>;
            expect(ack['nonce'], nonce);
            expect(ack['backend_exchange_verified'], isTrue);
            await receipt.writeAsString(
              jsonEncode({
                'nonce': nonce,
                'firebase_auth': 'passed',
                'foreground_push_received': false,
                'push_status': 'not_requested_apns_pending',
              }),
              flush: true,
            );
            return;
          }
          final message = await received.future.timeout(
            const Duration(seconds: 120),
          );
          expect(message.data['p4u_acceptance_nonce'], nonce);
          await receipt.writeAsString(
            jsonEncode({
              'nonce': nonce,
              'firebase_auth': 'passed',
              'foreground_push_received': true,
            }),
            flush: true,
          );
        } finally {
          await subscription.cancel();
          await auth.signOut();
          if (input.existsSync()) await input.delete();
          if (ready.existsSync()) await ready.delete();
        }
      });
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
