import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/src/bank_verification.dart';
import 'package:planext4u_experience/src/vendor_bank_replacement.dart';
import 'package:planext4u_experience/src/vendor_bank_replacement_panel.dart';

const _old = '11111111-1111-4111-8111-111111111111';
const _candidate = '22222222-2222-4222-8222-222222222222';
const _proposalId = '33333333-3333-4333-8333-333333333333';
const _holder = 'Local Vendor';

String _reference(String id) => 'bankref_${id.replaceAll('-', '')}';

BankVerificationSession _verified(String id, String last4) =>
    BankVerificationSession(
      id: id,
      status: 'VERIFIED',
      expectedHolderName: _holder,
      expiresAt: DateTime.utc(2030),
      account: VerifiedOnboardingBankAccount(
        reference: _reference(id),
        holderName: _holder,
        last4: last4,
        ifsc: 'HDFC0001234',
      ),
    );

VendorBankReplacement _proposal(String status) => VendorBankReplacement(
  id: _proposalId,
  verificationSessionId: _candidate,
  expectedRevision: 7,
  status: status,
  last4: '4321',
);

final class _Bank implements BankVerificationRemote {
  final refreshed = <String>[];
  BankVerificationSession latest = _verified(_old, '1234');
  @override
  Future<BankVerificationSession?> current() async => latest;
  @override
  Future<BankVerificationSession> start(
    String name,
    String idempotencyKey,
  ) async => latest = _verified(_candidate, '4321');
  @override
  Future<BankVerificationSession> refresh(String id) async {
    refreshed.add(id);
    return id == _candidate ? _verified(_candidate, '4321') : latest;
  }
}

final class _Replacement implements VendorBankReplacementRemote {
  final attempts = <({int revision, String reference, String key})>[];
  bool loseResponse = false;
  bool enabled = true;
  VendorBankReplacement? value;

  @override
  Future<VendorBankReplacement?> currentBankReplacement() async {
    if (value != null) return value;
    throw ApiUnknownFailure(
      code: enabled ? 'VENDOR_BANK_REPLACEMENT_NOT_FOUND' : 'HTTP_404',
      message: 'No proposal found.',
      correlationId: 'test',
      retryable: false,
      statusCode: 404,
    );
  }

  @override
  Future<VendorBankReplacement> proposeBankReplacement({
    required int expectedRevision,
    required String reference,
    required String idempotencyKey,
  }) async {
    attempts.add((
      revision: expectedRevision,
      reference: reference,
      key: idempotencyKey,
    ));
    if (loseResponse) throw const ApiTimeoutFailure(correlationId: 'test');
    return value = _proposal('PENDING_APPROVAL');
  }

  @override
  Future<VendorBankReplacement> cancelBankReplacement(String id) async {
    expect(id, _proposalId);
    return value = _proposal('CANCELLED');
  }
}

void main() {
  test(
    'disabled routes hide replacement and retry keeps the exact terms',
    () async {
      final remote = _Replacement()..enabled = false;
      final controller = VendorBankReplacementController(remote);
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.available, isFalse);
      await controller.propose(7, _reference(_candidate));
      expect(remote.attempts, isEmpty);

      remote.enabled = true;
      remote.loseResponse = true;
      await controller.load();
      expect(controller.available, isTrue);
      await controller.propose(7, _reference(_candidate));
      expect(controller.awaitingReceipt, isTrue);
      remote.loseResponse = false;
      await controller.propose(8, _reference(_old));
      expect(remote.attempts, hasLength(2));
      expect(remote.attempts.last, remote.attempts.first);
      expect(controller.awaitingReceipt, isFalse);
    },
  );

  testWidgets(
    'verify a new account, submit it, refresh exact proof and withdraw',
    (tester) async {
      final bank = _Bank();
      final verification = BankVerificationController(bank);
      final remote = _Replacement();
      final controller = VendorBankReplacementController(remote);
      addTearDown(controller.dispose);
      addTearDown(verification.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VendorBankReplacementPanel(
              controller: controller,
              bankVerification: verification,
              applicationRevision: 7,
              holderName: _holder,
              reloadApplication: () async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verify new account'));
      await tester.pumpAndSettle();
      const use = ValueKey('bank-use-verified');
      expect(find.byKey(use), findsNothing);
      await tester.tap(find.byKey(const ValueKey('bank-start')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(use));
      await tester.pumpAndSettle();
      expect(find.textContaining('account ending 4321'), findsOneWidget);
      await tester.tap(find.text('Submit request'));
      await tester.pumpAndSettle();
      expect(remote.attempts.single.reference, _reference(_candidate));
      expect(remote.attempts.single.revision, 7);
      expect(
        find.text('Awaiting review · account ending 4321'),
        findsOneWidget,
      );
      expect(find.text(_proposalId), findsOneWidget);

      bank.latest = _verified(_old, '1234');
      await tester.tap(find.text('Refresh bank verification'));
      await tester.pumpAndSettle();
      expect(bank.refreshed, [_candidate]);
      expect(find.textContaining('ready for review'), findsOneWidget);

      await tester.tap(find.text('Withdraw request'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Withdraw request'));
      await tester.pumpAndSettle();
      expect(find.text('Withdrawn · account ending 4321'), findsOneWidget);
    },
  );
}
