import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

class _FranchiseRemote implements FranchiseBankRemote {
  bool eligible = true, available = true, fail = false;
  int starts = 0, reads = 0;
  BankVerificationSession? session;
  @override
  Future<FranchiseBankAccess> franchiseEligibility() async {
    if (fail) throw StateError('private provider failure');
    return FranchiseBankAccess(
      eligible: eligible,
      bankVerificationAvailable: available && eligible,
    );
  }

  @override
  Future<BankVerificationSession?> current() async {
    reads++;
    return session;
  }

  @override
  Future<BankVerificationSession> refresh(String id) async => session!;
  @override
  Future<BankVerificationSession> start(String name, String key) async {
    starts++;
    return session = BankVerificationSession(
      id: '11111111-1111-4111-8111-111111111111',
      status: 'PENDING',
      expectedHolderName: name,
      expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
      continueUrl: Uri.parse('https://bank.example.test/secure'),
    );
  }
}

Widget _app(_FranchiseRemote remote, {BankHostedLauncher? launcher}) =>
    FranchiseBankAccessScope(
      remote: remote,
      child: MaterialApp(
        theme: Planext4uTheme.light,
        home: Scaffold(
          body: launcher == null
              ? const FranchiseBankEntry()
              : FranchiseBankScreen(
                  remote: remote,
                  available: remote.available,
                  launcher: launcher,
                ),
        ),
      ),
    );

void main() {
  test('eligibility cannot claim bank access for an unlicensed account', () {
    expect(
      () => FranchiseBankAccess.fromJson({
        'eligible': false,
        'bank_verification_available': true,
      }),
      throwsFormatException,
    );
    expect(
      () => FranchiseBankAccess.fromJson({'eligible': true}),
      throwsFormatException,
    );
  });
  testWidgets(
    'ordinary accounts have no franchise entry or bank metadata reads',
    (tester) async {
      final remote = _FranchiseRemote()..eligible = false;
      await tester.pumpWidget(_app(remote));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('franchise-bank-account')),
        findsNothing,
      );
      expect(remote.reads, 0);
      expect(remote.starts, 0);
    },
  );
  testWidgets('eligibility outage does not expose a privileged bank entry', (
    tester,
  ) async {
    final remote = _FranchiseRemote()..fail = true;
    await tester.pumpWidget(_app(remote));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('franchise-bank-account')), findsNothing);
    expect(find.textContaining('private provider failure'), findsNothing);
  });
  testWidgets(
    'licensed holder sees an honest unavailable state without opening a provider',
    (tester) async {
      final remote = _FranchiseRemote()..available = false;
      await tester.pumpWidget(_app(remote));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('franchise-bank-account')));
      await tester.pumpAndSettle();
      expect(find.text('Bank verification unavailable'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(remote.starts, 0);
      expect(remote.reads, 0);
    },
  );
  testWidgets(
    'a verified account displays masked metadata without claiming a transfer',
    (tester) async {
      final remote = _FranchiseRemote()
        ..session = BankVerificationSession(
          id: '11111111-1111-4111-8111-111111111111',
          status: 'VERIFIED',
          expectedHolderName: 'Licensed Holder',
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
          account: const VerifiedOnboardingBankAccount(
            reference: 'bankref_11111111111141118111111111111111',
            holderName: 'Licensed Holder',
            last4: '4321',
            ifsc: 'HDFC0001234',
          ),
        );
      await tester.pumpWidget(_app(remote));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('franchise-bank-account')));
      await tester.pumpAndSettle();
      expect(find.text('Bank verified'), findsOneWidget);
      expect(find.text('Account ending 4321'), findsOneWidget);
      expect(
        find.text(
          'Payouts still require finance approval and bank confirmation.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('bankref_'), findsNothing);
      expect(remote.starts, 0);
    },
  );
  testWidgets(
    'hosted verification requires an explicit name and start action',
    (tester) async {
      final remote = _FranchiseRemote();
      final launched = <Uri>[];
      await tester.pumpWidget(
        _app(
          remote,
          launcher: (uri) async {
            launched.add(uri);
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verify bank account'));
      await tester.pumpAndSettle();
      expect(find.text('Enter the account holder name.'), findsOneWidget);
      expect(remote.starts, 0);
      await tester.enterText(find.byType(TextFormField), 'Licensed Holder');
      await tester.tap(find.text('Verify bank account'));
      await tester.pumpAndSettle();
      expect(remote.starts, 0);
      await tester.tap(find.byKey(const ValueKey('bank-start')));
      await tester.pumpAndSettle();
      expect(remote.starts, 1);
      expect(launched, isEmpty);
      await tester.tap(find.text('Continue securely'));
      await tester.pumpAndSettle();
      expect(launched.single.scheme, 'https');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    },
  );
  testWidgets('bank profile remains usable at 200 percent text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final remote = _FranchiseRemote();
    await tester.pumpWidget(_app(remote));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('franchise-bank-account')));
    await tester.pumpAndSettle();
    expect(find.text('Your payout account'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
