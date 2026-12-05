import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'bank_verification.dart';

final class VendorBankReplacement {
  const VendorBankReplacement({
    required this.id,
    required this.verificationSessionId,
    required this.expectedRevision,
    required this.status,
    required this.last4,
  });

  factory VendorBankReplacement.fromJson(Object? value) {
    if (value
        case {
          'id': final String id,
          'verification_session_id': final String session,
          'expected_application_revision': final int revision,
          'status': final String status,
          'candidate_last4': final String last4,
        }
        when _uuid.hasMatch(id) &&
            _uuid.hasMatch(session) &&
            revision > 0 &&
            const {
              'PENDING_APPROVAL',
              'CANCELLED',
              'APPLIED',
            }.contains(status) &&
            RegExp(r'^[0-9]{4}$').hasMatch(last4)) {
      return VendorBankReplacement(
        id: id,
        verificationSessionId: session,
        expectedRevision: revision,
        status: status,
        last4: last4,
      );
    }
    throw const FormatException('Invalid bank replacement proposal.');
  }

  static final _uuid = RegExp(
    r'^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$',
  );

  final String id, verificationSessionId, status, last4;
  final int expectedRevision;
  bool get pending => status == 'PENDING_APPROVAL';
}

abstract interface class VendorBankReplacementRemote {
  Future<VendorBankReplacement?> currentBankReplacement();
  Future<VendorBankReplacement> proposeBankReplacement({
    required int expectedRevision,
    required String reference,
    required String idempotencyKey,
  });
  Future<VendorBankReplacement> cancelBankReplacement(String id);
}

final class VendorBankReplacementController extends ChangeNotifier {
  VendorBankReplacementController(this._remote);
  final VendorBankReplacementRemote _remote;
  VendorBankReplacement? proposal;
  bool available = false;
  bool busy = false;
  String? message;
  bool _disposed = false;
  ({int revision, String reference, String key})? _attempt;
  bool get awaitingReceipt => _attempt != null;

  Future<void> load() => _run(() async {
    try {
      proposal = await _remote.currentBankReplacement();
      available = true;
      if (proposal?.pending ?? false) _attempt = null;
    } on ApiFailure catch (error) {
      if (error.statusCode != 404 &&
          error.code != 'VENDOR_BANK_REPLACEMENT_FORBIDDEN') {
        rethrow;
      }
      available = error.code == 'VENDOR_BANK_REPLACEMENT_NOT_FOUND';
      proposal = null;
    }
  });

  Future<void> propose(int revision, String reference) async {
    if (busy || !available || (proposal?.pending ?? false)) return;
    _attempt ??= (
      revision: revision,
      reference: reference,
      key: IdempotencyKey.generate(),
    );
    await retry();
  }

  Future<void> retry() => _run(() async {
    final attempt = _attempt;
    if (attempt == null || !available) return;
    try {
      proposal = await _remote.proposeBankReplacement(
        expectedRevision: attempt.revision,
        reference: attempt.reference,
        idempotencyKey: attempt.key,
      );
      _attempt = null;
    } on ApiFailure catch (error) {
      final status = error.statusCode;
      if (status != null && status < 500 && !error.retryable) _attempt = null;
      rethrow;
    }
  });

  Future<void> withdraw(String id) => _run(() async {
    if (proposal?.id == id && (proposal?.pending ?? false)) {
      proposal = await _remote.cancelBankReplacement(id);
    }
  });

  Future<void> refreshVerification(
    BankVerificationRemote bank,
  ) => _run(() async {
    final pending = proposal;
    if (pending == null || !pending.pending) return;
    final proof = await bank.refresh(pending.verificationSessionId);
    message =
        proof.id == pending.verificationSessionId &&
            proof.status == 'VERIFIED' &&
            proof.account?.last4 == pending.last4
        ? 'Bank verification refreshed. Your proposal is ready for review.'
        : 'This verification could not be renewed. Withdraw the proposal and verify the account again.';
  });

  Future<void> _run(Future<void> Function() action) async {
    if (_disposed || busy) return;
    busy = true;
    message = null;
    notifyListeners();
    try {
      await action();
    } on ApiFailure catch (error) {
      message = error.message;
    } catch (_) {
      message =
          'The bank replacement status could not be confirmed. Try again.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _attempt = null;
    super.dispose();
  }
}
