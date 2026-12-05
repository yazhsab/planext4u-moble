import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'catalog.dart';
import 'payment_command_journal.dart';
import 'transactions.dart';

const _cashLimit = 9007199254740991;

Map<String, Object?> _object(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const FormatException('Invalid money wallet response.');
  }
  return value;
}

int _minor(Map<String, Object?> value, String key, {bool signed = false}) {
  final number = value[key];
  if (number is! int ||
      number > _cashLimit ||
      number < (signed ? -_cashLimit : 0)) {
    throw const FormatException('Invalid monetary amount.');
  }
  return number;
}

String _text(Map<String, Object?> value, String key) {
  final text = value[key];
  if (text is! String || text.isEmpty) {
    throw const FormatException('Invalid money wallet reference.');
  }
  return text;
}

String _currency(Map<String, Object?> value) {
  final currency = _text(value, 'currency');
  if (!{'INR', 'NGN'}.contains(currency)) {
    throw const FormatException('Unsupported monetary wallet currency.');
  }
  return currency;
}

DateTime _instant(Map<String, Object?> value, String key) {
  final time = DateTime.tryParse(_text(value, key));
  if (time == null) throw const FormatException('Invalid money wallet time.');
  return time.toUtc();
}

final class CashWalletEntry {
  const CashWalletEntry({
    required this.id,
    required this.type,
    required this.deltaMinor,
    required this.balanceAfterMinor,
    required this.currency,
    required this.createdAt,
  });
  factory CashWalletEntry.fromJson(Object? value) {
    final json = _object(value);
    final type = _text(json, 'type');
    final delta = _minor(json, 'delta_minor', signed: true);
    if (!{'FUNDING', 'DEBIT', 'REFUND', 'FUNDING_REVERSAL'}.contains(type) ||
        delta == 0 ||
        ({'FUNDING', 'REFUND'}.contains(type) != (delta > 0))) {
      throw const FormatException('Invalid money ledger direction.');
    }
    return CashWalletEntry(
      id: _text(json, 'id'),
      type: type,
      deltaMinor: delta,
      balanceAfterMinor: _minor(json, 'balance_after_minor', signed: true),
      currency: _currency(json),
      createdAt: _instant(json, 'created_at'),
    );
  }
  final String id;
  final String type;
  final int deltaMinor;
  final int balanceAfterMinor;
  final String currency;
  final DateTime createdAt;
  String get label => switch (type) {
    'FUNDING' => 'Money added',
    'DEBIT' => 'Used for a purchase',
    'REFUND' => 'Purchase refund',
    _ => 'Funding refund',
  };
}

final class CashWalletAccount {
  const CashWalletAccount({
    required this.currency,
    required this.balanceMinor,
    required this.reservedMinor,
    required this.availableMinor,
    required this.fundingHoldMinor,
    required this.debtMinor,
    required this.revision,
    required this.requiresReconciliation,
    required this.entries,
  });
  factory CashWalletAccount.fromJson(Object? value) {
    final json = _object(value);
    final currency = _currency(json);
    final balance = _minor(json, 'balance_minor', signed: true);
    final reserved = _minor(json, 'reserved_minor');
    final available = _minor(json, 'available_minor');
    final hold = _minor(json, 'funding_hold_minor');
    final debt = _minor(json, 'debt_minor');
    final review = json['requires_reconciliation'];
    final rawEntries = json['entries'];
    if (review is! bool || rawEntries is! List<Object?>) {
      throw const FormatException('Invalid money account state.');
    }
    final expectedDebt = balance < 0 ? -balance : 0;
    final expectedAvailable = review
        ? 0
        : (balance - reserved).clamp(0, _cashLimit);
    final expectedHold = review ? balance.clamp(0, _cashLimit) : 0;
    if (debt != expectedDebt ||
        debt > 0 && !review ||
        available != expectedAvailable ||
        hold != expectedHold) {
      throw const FormatException('Money balances do not reconcile.');
    }
    final entries = rawEntries.map(CashWalletEntry.fromJson).toList();
    if (entries.any((entry) => entry.currency != currency) ||
        entries.map((entry) => entry.id).toSet().length != entries.length) {
      throw const FormatException('Money ledger references do not reconcile.');
    }
    return CashWalletAccount(
      currency: currency,
      balanceMinor: balance,
      reservedMinor: reserved,
      availableMinor: available,
      fundingHoldMinor: hold,
      debtMinor: debt,
      revision: _minor(json, 'revision'),
      requiresReconciliation: review,
      entries: List.unmodifiable(entries),
    );
  }
  final String currency;
  final int balanceMinor;
  final int reservedMinor;
  final int availableMinor;
  final int fundingHoldMinor;
  final int debtMinor;
  final int revision;
  final bool requiresReconciliation;
  final List<CashWalletEntry> entries;
  CatalogMoney get available =>
      CatalogMoney(amountMinor: availableMinor, currency: currency);
  CustomerPaymentMethod get fundingMethod => currency == 'INR'
      ? CustomerPaymentMethod.razorpay
      : CustomerPaymentMethod.paystack;
}

enum CashTopupStatus {
  authorized('AUTHORIZED'),
  paymentPending('PAYMENT_PENDING'),
  credited('CREDITED'),
  expired('EXPIRED'),
  cancelled('CANCELLED'),
  failed('FAILED'),
  refundPending('REFUND_PENDING'),
  refunded('REFUNDED'),
  reviewRequired('REQUIRES_REVIEW');

  const CashTopupStatus(this.wireValue);
  final String wireValue;
}

final class CashWalletTopup {
  const CashWalletTopup({
    required this.id,
    required this.amount,
    required this.status,
    required this.creditedMinor,
    required this.refundedMinor,
    required this.expiresAt,
    required this.createdAt,
    this.payment,
  });
  factory CashWalletTopup.fromJson(Object? value) {
    final json = _object(value);
    final id = _text(json, 'id');
    final amount = CatalogMoney.fromJson(json['amount']);
    final status = CashTopupStatus.values
        .where((s) => s.wireValue == json['state'])
        .firstOrNull;
    final credited = _minor(json, 'credited_minor');
    final refunded = _minor(json, 'refunded_minor');
    final payment = json['payment'] == null
        ? null
        : CustomerPayment.fromJson(json['payment']);
    if (status == null ||
        amount.amountMinor < 1 ||
        amount.amountMinor > _cashLimit ||
        !{'INR', 'NGN'}.contains(amount.currency) ||
        (credited != 0 && credited != amount.amountMinor) ||
        refunded > amount.amountMinor ||
        status == CashTopupStatus.credited &&
            (credited != amount.amountMinor ||
                refunded == amount.amountMinor) ||
        status == CashTopupStatus.refunded && refunded != amount.amountMinor) {
      throw const FormatException('Money funding amounts do not reconcile.');
    }
    if (payment != null &&
        (payment.orderReference != 'cash-topup-$id' ||
            payment.amount.amountMinor != amount.amountMinor ||
            payment.amount.currency != amount.currency ||
            payment.method !=
                (amount.currency == 'INR'
                    ? CustomerPaymentMethod.razorpay
                    : CustomerPaymentMethod.paystack))) {
      throw const FormatException(
        'Funding payment does not match its original consent.',
      );
    }
    if (status == CashTopupStatus.credited &&
        payment != null &&
        !(payment.successful || payment.status == 'REFUNDED' && refunded > 0)) {
      throw const FormatException('Money funding has no verified capture.');
    }
    return CashWalletTopup(
      id: id,
      amount: amount,
      status: status,
      creditedMinor: credited,
      refundedMinor: refunded,
      expiresAt: _instant(json, 'expires_at'),
      createdAt: _instant(json, 'created_at'),
      payment: payment,
    );
  }
  final String id;
  final CatalogMoney amount;
  final CashTopupStatus status;
  final int creditedMinor;
  final int refundedMinor;
  final DateTime expiresAt;
  final DateTime createdAt;
  final CustomerPayment? payment;
  bool get awaitingFunding =>
      status == CashTopupStatus.authorized ||
      status == CashTopupStatus.paymentPending ||
      status == CashTopupStatus.reviewRequired && creditedMinor == 0;
  bool get confirmedFunding =>
      status == CashTopupStatus.credited &&
      payment != null &&
      (payment!.successful ||
          payment!.status == 'REFUNDED' && refundedMinor > 0);
}

abstract interface class CashWalletRemote {
  Future<CashWalletAccount> cashAccount();
  Future<List<CashWalletTopup>> cashTopups();
  Future<CashWalletTopup> cashTopup(String id);
  Future<CashWalletTopup> createCashTopup({
    required int amountMinor,
    required String currency,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  });
  Future<CustomerPayment> retryCashPayment(
    String id, {
    required String idempotencyKey,
  });
}

abstract interface class CashTenderRemote {
  Future<CheckoutQuote> quoteWithCash({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    required int cashWalletMinor,
    String? idempotencyKey,
  });
}

final class CashWalletApi implements CashWalletRemote, CashTenderRemote {
  const CashWalletApi(this._client);
  final ApiClient _client;
  @override
  Future<CashWalletAccount> cashAccount() async => (await _client.send(
    ApiRequest.get(
      operation: 'transaction.get_cash_wallet',
      path: '/v1/wallet/cash',
    ),
    CashWalletAccount.fromJson,
  )).value;
  @override
  Future<List<CashWalletTopup>> cashTopups() async => (await _client.send(
    ApiRequest.get(
      operation: 'transaction.list_cash_wallet_topups',
      path: '/v1/wallet/cash/topups',
    ),
    (value) {
      final raw = _object(value)['topups'];
      if (raw is! List<Object?>) {
        throw const FormatException('Invalid funding history.');
      }
      return List<CashWalletTopup>.unmodifiable(
        raw.map(CashWalletTopup.fromJson),
      );
    },
  )).value;
  @override
  Future<CashWalletTopup> cashTopup(String id) async => (await _client.send(
    ApiRequest.get(
      operation: 'transaction.get_cash_wallet_topup',
      path: '/v1/wallet/cash/topups/${Uri.encodeComponent(id)}',
    ),
    CashWalletTopup.fromJson,
  )).value;
  @override
  Future<CashWalletTopup> createCashTopup({
    required int amountMinor,
    required String currency,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'transaction.create_cash_wallet_topup',
      method: 'POST',
      path: '/v1/wallet/cash/topups',
      body: {
        'amount_minor': amountMinor,
        'currency': currency,
        'payment_method': method.wireValue,
      },
      idempotencyKey: idempotencyKey,
    ),
    CashWalletTopup.fromJson,
  )).value;
  @override
  Future<CustomerPayment> retryCashPayment(
    String id, {
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'transaction.retry_payment',
      method: 'POST',
      path: '/v1/payments/${Uri.encodeComponent(id)}/retry',
      body: const <String, Object?>{},
      idempotencyKey: idempotencyKey,
    ),
    CustomerPayment.fromJson,
  )).value;
  @override
  Future<CheckoutQuote> quoteWithCash({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    required int cashWalletMinor,
    String? idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'transaction.create_quote',
      method: 'POST',
      path: '/v1/checkout/quotes',
      body: {
        'cart_revision': cartRevision,
        'address_id': addressId,
        'delivery_slot_id': deliverySlotId,
        if (promotionCode.isNotEmpty) 'promotion_code': promotionCode,
        'wallet_points': walletPoints,
        'cash_wallet_minor': cashWalletMinor,
      },
      idempotencyKey: idempotencyKey,
    ),
    CheckoutQuote.fromJson,
  )).value;
}

final class CashWalletController extends ChangeNotifier {
  CashWalletController({
    required CashWalletRemote remote,
    PaymentCommandJournalStore? commandStore,
  }) : _remote = remote,
       _commandStore = commandStore ?? MemoryPaymentCommandJournalStore();
  final CashWalletRemote _remote;
  final PaymentCommandJournalStore _commandStore;
  CashWalletAccount? account;
  List<CashWalletTopup> topups = const [];
  CashWalletTopup? current;
  bool busy = false,
      loading = false,
      _disposed = false,
      _journalUnavailable = false,
      _otherCommand = false;
  String? message;
  PaymentCommandAttempt? _pendingCommand;
  bool get recoveryRequired => _pendingCommand?.kind == 'CASH_TOPUP';
  bool get recoveryBlocked => _disposed || _journalUnavailable || _otherCommand;
  CatalogMoney? get originalTopupAmount {
    final pending = _pendingCommand;
    if (pending == null || pending.kind != 'CASH_TOPUP') return null;
    try {
      final c = _CashCommandTerms(pending);
      return CatalogMoney(amountMinor: c.amount, currency: c.currency);
    } catch (_) {
      return null;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    super.dispose();
  }

  Future<PaymentCommandAttempt?> _readOriginalCommand() async {
    try {
      final value = await _commandStore.readCommand();
      if (_disposed) return null;
      _otherCommand = value != null && value.kind != 'CASH_TOPUP';
      if (value?.kind == 'CASH_TOPUP') _CashCommandTerms(value!);
      _pendingCommand = value;
      _journalUnavailable = false;
      return value;
    } catch (_) {
      if (!_disposed) _journalUnavailable = true;
      rethrow;
    }
  }

  Future<void> load() async {
    if (_disposed || loading || busy) return;
    loading = true;
    message = null;
    _notify();
    try {
      await _readOriginalCommand();
      if (_disposed) return;
      final listed = await _remote.cashTopups();
      if (_disposed) return;
      final pending = listed.where((t) => t.awaitingFunding).firstOrNull;
      final selected = pending?.id ?? current?.id;
      var next = current;
      if (selected != null) {
        next = await _remote.cashTopup(selected);
        if (_disposed) return;
        if (next.id != selected) {
          throw const FormatException('Top-up reference changed.');
        }
      }
      final balance = await _remote.cashAccount();
      if (_disposed) return;
      topups = List.unmodifiable(listed);
      current = next;
      account = balance;
      if (recoveryRequired) {
        message =
            'Your original top-up request is saved. Recover it before starting another.';
      }
      if (_otherCommand) {
        message = 'Another payment request needs review before adding money.';
      }
    } catch (_) {
      if (!_disposed) {
        message =
            'Couldn’t refresh your money balance. Your saved payment request is retained.';
      }
    } finally {
      if (!_disposed) {
        loading = false;
        _notify();
      }
    }
  }

  Future<CashWalletTopup?> addMoney({
    required int amountMinor,
    required bool consent,
  }) async {
    final owned = account;
    if (_disposed ||
        busy ||
        loading ||
        owned == null ||
        !consent ||
        amountMinor < 1 ||
        amountMinor > _cashLimit) {
      return null;
    }
    busy = true;
    message = null;
    _notify();
    try {
      final saved = await _readOriginalCommand();
      if (_disposed) return null;
      if (saved != null && saved.kind != 'CASH_TOPUP') {
        throw const PaymentCommandConflict();
      }
      if (saved == null && current?.awaitingFunding == true) {
        message =
            'Finish or check your existing top-up before adding more money.';
        return null;
      }
      final terms = <String, Object?>{
        'operation': 'CREATE',
        'amount_minor': amountMinor,
        'currency': owned.currency,
        'payment_method': owned.fundingMethod.wireValue,
        'consented': true,
      };
      final attempt =
          saved ??
          PaymentCommandAttempt(
            kind: 'CASH_TOPUP',
            key: IdempotencyKey.generate(),
            terms: terms,
          );
      final original = _CashCommandTerms(attempt);
      if (original.operation != 'CREATE' ||
          original.amount != amountMinor ||
          original.currency != owned.currency ||
          original.method != owned.fundingMethod) {
        message =
            'Recover the original top-up request before changing its amount.';
        return null;
      }
      _pendingCommand = attempt;
      await _commandStore.saveCommand(attempt);
      if (_disposed) return null;
      return await _submitOriginal(attempt);
    } catch (_) {
      if (!_disposed) {
        message =
            'We couldn’t confirm the top-up. Your original request is saved; recover it before trying another.';
      }
      return null;
    } finally {
      if (!_disposed) {
        busy = false;
        _notify();
      }
    }
  }

  Future<CashWalletTopup?> recoverOriginalTopup() async {
    if (_disposed || busy || loading) return null;
    busy = true;
    message = null;
    _notify();
    try {
      final attempt = await _readOriginalCommand();
      if (_disposed) return null;
      if (attempt == null) return null;
      if (attempt.kind != 'CASH_TOPUP') throw const PaymentCommandConflict();
      return await _submitOriginal(attempt);
    } catch (_) {
      if (!_disposed) {
        message =
            'Your original top-up could not be confirmed. Its saved request is retained.';
      }
      return null;
    } finally {
      if (!_disposed) {
        busy = false;
        _notify();
      }
    }
  }

  Future<CashWalletTopup?> _submitOriginal(
    PaymentCommandAttempt attempt,
  ) async {
    if (_disposed) return null;
    final terms = _CashCommandTerms(attempt);
    CashWalletTopup result;
    if (terms.operation == 'CREATE') {
      result = await _remote.createCashTopup(
        amountMinor: terms.amount,
        currency: terms.currency,
        method: terms.method,
        idempotencyKey: attempt.key,
      );
      if (_disposed) return null;
    } else {
      final retried = await _remote.retryCashPayment(
        terms.paymentId!,
        idempotencyKey: attempt.key,
      );
      if (_disposed) return null;
      if (retried.id != terms.paymentId ||
          retried.amount.amountMinor != terms.amount ||
          retried.amount.currency != terms.currency ||
          retried.method != terms.method) {
        throw const FormatException('Original payment changed.');
      }
      result = await _remote.cashTopup(terms.topupId!);
      if (_disposed) return null;
      if (result.id != terms.topupId || result.payment?.id != terms.paymentId) {
        throw const FormatException('Original top-up changed.');
      }
    }
    if (!_cashReference(result.id) ||
        result.amount.amountMinor != terms.amount ||
        result.amount.currency != terms.currency ||
        result.payment != null &&
            (result.payment!.method != terms.method ||
                result.payment!.orderReference != 'cash-topup-${result.id}' ||
                result.payment!.amount.amountMinor != terms.amount ||
                result.payment!.amount.currency != terms.currency)) {
      throw const FormatException('Funding consent changed.');
    }
    final store = _commandStore;
    if (result.payment != null && store is PaymentRecoveryStore) {
      await (store as PaymentRecoveryStore).save(result.payment!.id);
      if (_disposed) return null;
    }
    if (_disposed) return null;
    await _commandStore.clearCommand(attempt.key);
    if (_disposed) return null;
    _pendingCommand = null;
    _otherCommand = false;
    _journalUnavailable = false;
    current = result;
    try {
      final balance = await _remote.cashAccount();
      if (_disposed) return null;
      account = balance;
    } catch (_) {
      if (_disposed) return null;
      message =
          'Your top-up request is confirmed. Refresh to check your money balance.';
    }
    return _disposed ? null : result;
  }

  Future<void> refreshTopup() async {
    if (_disposed || busy || loading) return;
    busy = true;
    message = null;
    _notify();
    try {
      await _readOriginalCommand();
      if (_disposed) return;
      var next = current;
      if (next != null) {
        final originalId = next.id;
        next = await _remote.cashTopup(originalId);
        if (_disposed) return;
        if (next.id != originalId) {
          throw const FormatException('Top-up reference changed.');
        }
      }
      final listed = await _remote.cashTopups();
      if (_disposed) return;
      if (next == null) {
        final candidate = listed.where((t) => t.awaitingFunding).firstOrNull;
        if (candidate != null) {
          next = await _remote.cashTopup(candidate.id);
          if (_disposed) return;
          if (next.id != candidate.id) {
            throw const FormatException('Top-up reference changed.');
          }
        }
      }
      final balance = await _remote.cashAccount();
      if (_disposed) return;
      current = next;
      topups = List.unmodifiable(listed);
      account = balance;
      if (recoveryRequired) {
        message =
            'The original request still needs confirmation. Recover that saved request; an empty history does not cancel it.';
      }
    } catch (_) {
      if (!_disposed) {
        message =
            'The payment status is unavailable. Your original top-up is retained.';
      }
    } finally {
      if (!_disposed) {
        busy = false;
        _notify();
      }
    }
  }

  Future<CustomerPayment?> continuePayment() async {
    if (_disposed || busy || loading || current == null) return null;
    final initial = current!;
    final old = initial.payment;
    if (old == null) return null;
    busy = true;
    message = null;
    _notify();
    try {
      final saved = await _readOriginalCommand();
      if (_disposed) return null;
      if (saved != null) {
        message =
            'Recover the saved original request before opening another payment window.';
        return null;
      }
      if (old.canContinuePayment) return old;
      if (!old.canRetryPayment) return null;
      final attempt = PaymentCommandAttempt(
        kind: 'CASH_TOPUP',
        key: IdempotencyKey.generate(),
        terms: {
          'operation': 'RETRY',
          'topup_id': initial.id,
          'payment_id': old.id,
          'amount_minor': initial.amount.amountMinor,
          'currency': initial.amount.currency,
          'payment_method': old.method.wireValue,
        },
      );
      _pendingCommand = attempt;
      await _commandStore.saveCommand(attempt);
      if (_disposed) return null;
      final result = await _submitOriginal(attempt);
      if (_disposed) return null;
      final actual = result?.payment;
      return actual != null && actual.canContinuePayment ? actual : null;
    } catch (_) {
      if (!_disposed) {
        message =
            'The payment window is unavailable. Recover your original top-up request.';
      }
      return null;
    } finally {
      if (!_disposed) {
        busy = false;
        _notify();
      }
    }
  }
}

bool _cashReference(String value) =>
    RegExp(r'^[A-Za-z0-9._:-]{1,128}$').hasMatch(value);

final class _CashCommandTerms {
  _CashCommandTerms(PaymentCommandAttempt attempt) {
    final t = attempt.terms;
    final rawAmount = t['amount_minor'];
    final rawCurrency = t['currency'];
    final rawMethod = t['payment_method'];
    final op = t['operation'];
    if (attempt.kind != 'CASH_TOPUP' ||
        rawAmount is! int ||
        rawAmount < 1 ||
        rawAmount > _cashLimit ||
        rawCurrency is! String ||
        !{'INR', 'NGN'}.contains(rawCurrency) ||
        rawMethod != (rawCurrency == 'INR' ? 'RAZORPAY' : 'PAYSTACK') ||
        !{'CREATE', 'RETRY'}.contains(op)) {
      throw const FormatException('Saved top-up request is invalid.');
    }
    amount = rawAmount;
    currency = rawCurrency;
    method = rawCurrency == 'INR'
        ? CustomerPaymentMethod.razorpay
        : CustomerPaymentMethod.paystack;
    operation = op! as String;
    if (operation == 'CREATE') {
      if (t.length != 5 || t['consented'] != true) {
        throw const FormatException('Saved top-up consent is invalid.');
      }
    } else {
      final topup = t['topup_id'], payment = t['payment_id'];
      if (t.length != 6 ||
          topup is! String ||
          !_cashReference(topup) ||
          payment is! String ||
          !_cashReference(payment)) {
        throw const FormatException('Saved top-up retry is invalid.');
      }
      topupId = topup;
      paymentId = payment;
    }
  }
  late final int amount;
  late final String currency, operation;
  late final CustomerPaymentMethod method;
  String? topupId, paymentId;
}

int? cashAmountMinor(String input) {
  final match = RegExp(
    r'^(0|[1-9]\d*)(?:\.(\d{1,2}))?$',
  ).firstMatch(input.trim());
  if (match == null) return null;
  final minor =
      BigInt.parse(match.group(1)!) * BigInt.from(100) +
      BigInt.parse((match.group(2) ?? '').padRight(2, '0'));
  return minor > BigInt.zero && minor <= BigInt.from(_cashLimit)
      ? minor.toInt()
      : null;
}
