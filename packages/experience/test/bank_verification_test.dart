import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _id = '11111111-1111-4111-8111-111111111111';
const _account = VerifiedOnboardingBankAccount(
  reference: 'bankref_11111111111141118111111111111111',
  holderName: 'Local Vendor',
  last4: '1234',
  ifsc: 'HDFC0001234',
);
BankVerificationSession _session(
  String status, {
  String name = 'Local Vendor',
}) => BankVerificationSession(
  id: _id,
  status: status,
  expectedHolderName: name,
  expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
  continueUrl: status == 'PENDING'
      ? Uri.parse('https://bank.example/secure')
      : null,
  account: status == 'VERIFIED' ? _account : null,
);

class _Remote implements BankVerificationRemote {
  BankVerificationSession? value;
  bool fail = false;
  final keys = <String>[];
  @override
  Future<BankVerificationSession?> current() async => value;
  @override
  Future<BankVerificationSession> start(String name, String key) async {
    keys.add(key);
    if (fail) throw StateError('provider secret must never be displayed');
    return value = _session('PENDING', name: name);
  }

  @override
  Future<BankVerificationSession> refresh(String id) async => value!;
}

void main() {
  test(
    'ambiguous start retries preserve idempotency and sanitize errors',
    () async {
      final remote = _Remote()..fail = true;
      final controller = BankVerificationController(remote);
      await controller.start('Local Vendor');
      expect(controller.message, isNot(contains('secret')));
      remote.fail = false;
      await controller.start('Local Vendor');
      expect(remote.keys[0], remote.keys[1]);
      expect(controller.session!.status, 'PENDING');
      await controller.start('Local Vendor');
      expect(remote.keys[2], isNot(remote.keys[1]));
      controller.dispose();
    },
  );
  test('decoder rejects unverified accounts and insecure hosted links', () {
    final json = <String, Object?>{
      'id': _id,
      'status': 'PENDING',
      'expected_holder_name': 'Local Vendor',
      'expires_at': '2026-11-03T12:00:00Z',
      'continue_url': 'http://bank.example',
    };
    expect(() => BankVerificationSession.fromJson(json), throwsFormatException);
    json['continue_url'] = 'https://bank.example';
    json['status'] = 'VERIFIED';
    expect(() => BankVerificationSession.fromJson(json), throwsFormatException);
    json['account'] = {
      'reference': _account.reference,
      'holder_name': 'Local Vendor',
      'last4': '1234',
      'ifsc': 'HDFC0001234',
    };
    expect(BankVerificationSession.fromJson(json).account!.last4, '1234');
    json['status'] = 'PENDING';
    expect(() => BankVerificationSession.fromJson(json), throwsFormatException);
  });
  testWidgets(
    'resume pending hosted flow, handle launch failure, refresh and use verified result',
    (tester) async {
      final remote = _Remote()..value = _session('PENDING');
      final controller = BankVerificationController(remote);
      VerifiedOnboardingBankAccount? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showOnboardingBankVerification(
                    context,
                    controller: controller,
                    holderName: 'Local Vendor',
                    launcher: (_) async => false,
                  );
                },
                child: const Text('Verify'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Verify'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bank-use-verified')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('bank-open-hosted')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Could not open verification'),
        findsOneWidget,
      );
      remote.value = _session('VERIFIED');
      await tester.tap(find.byKey(const ValueKey('bank-refresh')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-use-verified')));
      await tester.pumpAndSettle();
      expect(result!.reference, _account.reference);
      controller.dispose();
    },
  );
  testWidgets('verified session for another onboarding name cannot be used', (
    tester,
  ) async {
    final remote = _Remote()
      ..value = _session('VERIFIED', name: 'Other Person');
    final controller = BankVerificationController(remote);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showOnboardingBankVerification(
                context,
                controller: controller,
                holderName: 'Local Vendor',
              ),
              child: const Text('Verify'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bank-use-verified')), findsNothing);
    expect(find.textContaining('different onboarding name'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    controller.dispose();
  });
}
