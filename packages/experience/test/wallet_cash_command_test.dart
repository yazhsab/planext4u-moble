import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

import 'payment_recovery_test.dart' as encrypted;

const _topupId = '77777777-7777-4777-8777-777777777777';
const _paymentId = '88888888-8888-4888-8888-888888888888';

CashWalletTopup _topup({
  int amount = 10000,
  String status = 'PROVIDER_ORDER_CREATED',
}) => CashWalletTopup.fromJson({
  'id': _topupId,
  'amount': {'amount_minor': amount, 'currency': 'INR'},
  'state': 'PAYMENT_PENDING',
  'credited_minor': 0,
  'refunded_minor': 0,
  'expires_at': '2026-11-06T10:00:00Z',
  'created_at': '2026-11-05T10:00:00Z',
  'payment': {
    'id': _paymentId,
    'order_reference': 'cash-topup-$_topupId',
    'method': 'RAZORPAY',
    'status': status,
    'amount': {'amount_minor': amount, 'currency': 'INR'},
    'allowed_actions': [
      status == 'FAILED_RETRYABLE' ? 'RETRY' : 'CHECK_STATUS',
    ],
    'updated_at': '2026-11-05T10:00:00Z',
    'client_handoff': {
      'type': 'RAZORPAY_CHECKOUT',
      'public_key': 'rzp_test_synthetic',
      'provider_order_id': 'order_synthetic',
    },
  },
});

void main() {
  test(
    'encrypted original survives lost ID, empty discovery and restart; changed amount cannot replace it',
    () async {
      final records = encrypted.Fixture();
      final remote = _Remote()..failCreate = true;
      final store = records.store(encrypted.customerA);
      final a = CashWalletController(remote: remote, commandStore: store);
      await a.load();
      expect(await a.addMoney(amountMinor: 10000, consent: true), isNull);
      final original = await store.readCommand();
      expect(original, isNotNull);
      a.dispose();
      store.close();
      final nextStore = records.store(encrypted.customerA);
      final b = CashWalletController(remote: remote, commandStore: nextStore);
      await b.load(); // Server has not materialized the original ID yet.
      expect(remote.listed, isEmpty);
      expect(b.recoveryRequired, isTrue);
      expect(await b.addMoney(amountMinor: 20000, consent: true), isNull);
      expect(remote.keys, [original!.key]);
      remote.failCreate = false;
      expect((await b.recoverOriginalTopup())?.id, _topupId);
      expect(remote.keys, [original.key, original.key]);
      expect(await nextStore.readCommand(), isNull);
      expect(
        await nextStore.read(),
        _paymentId,
      ); // ID saved before command release.
      b.dispose();
      nextStore.close();
    },
  );

  test(
    'journal save precedes effect and concurrent taps cannot replace consent',
    () async {
      final journal = _Journal()..saveGate = Completer<void>();
      final remote = _Remote();
      final c = CashWalletController(remote: remote, commandStore: journal);
      await c.load();
      final first = c.addMoney(amountMinor: 10000, consent: true);
      await _turn();
      expect(c.busy, isTrue);
      expect(remote.keys, isEmpty);
      expect(await c.addMoney(amountMinor: 20000, consent: true), isNull);
      journal.saveGate!.complete();
      expect((await first)?.id, _topupId);
      expect(remote.amounts, [10000]);
      expect(journal.events, ['save', 'clear']);
      c.dispose();
    },
  );

  test(
    'write failure, mismatched ACK and clear failure retain original command',
    () async {
      for (final failure in ['write', 'amount', 'clear']) {
        final journal = _Journal()
          ..failSave = failure == 'write'
          ..failClear = failure == 'clear';
        final remote = _Remote()
          ..response = _topup(amount: failure == 'amount' ? 9999 : 10000);
        final c = CashWalletController(remote: remote, commandStore: journal);
        await c.load();
        expect(
          await c.addMoney(amountMinor: 10000, consent: true),
          isNull,
          reason: failure,
        );
        expect(remote.keys.length, failure == 'write' ? 0 : 1);
        if (failure != 'write') expect(journal.value, isNotNull);
        expect(c.recoveryRequired, isTrue);
        c.dispose();
      }
    },
  );

  test(
    'dispose while POST pending yields no handoff, late reads or journal clear',
    () async {
      final journal = _Journal();
      final remote = _Remote()..createGate = Completer<CashWalletTopup>();
      final c = CashWalletController(remote: remote, commandStore: journal);
      await c.load();
      final first = c.addMoney(amountMinor: 10000, consent: true);
      await _turn();
      final reads = remote.accountReads;
      c.dispose();
      remote.createGate!.complete(_topup());
      expect(await first, isNull);
      expect(remote.accountReads, reads);
      expect(journal.value, isNotNull);
      expect(c.recoveryBlocked, isTrue);
      await c.load();
      await c.refreshTopup();
      expect(await c.recoverOriginalTopup(), isNull);
      expect(remote.accountReads, reads);
    },
  );

  test(
    'retry command survives restart and disposed retry never fetches original source',
    () async {
      final records = encrypted.Fixture();
      final store = records.store(encrypted.customerA);
      final remote = _Remote()
        ..listed = [_topup(status: 'FAILED_RETRYABLE')]
        ..failRetry = true;
      final a = CashWalletController(remote: remote, commandStore: store);
      await a.load();
      expect(await a.continuePayment(), isNull);
      final attempt = await store.readCommand();
      expect(attempt!.terms['operation'], 'RETRY');
      a.dispose();
      store.close();
      final second = records.store(encrypted.customerA);
      final b = CashWalletController(remote: remote, commandStore: second);
      await b.load();
      remote.failRetry = false;
      remote.retryGate = Completer<CustomerPayment>();
      final replay = b.recoverOriginalTopup();
      await _turn();
      expect(remote.retryKeys, [attempt.key, attempt.key]);
      final reads = remote.topupReads;
      b.dispose();
      remote.retryGate!.complete(_topup().payment!);
      expect(await replay, isNull);
      expect(remote.topupReads, reads);
      expect(await second.readCommand(), isNotNull);
      second.close();
    },
  );

  test(
    'foreign pending purchase and unreadable journal block new funding without effects',
    () async {
      final journal = _Journal()
        ..value = PaymentCommandAttempt(
          kind: 'POINTS_REFILL',
          key: 'other-key',
          terms: {'points': 10},
        );
      final remote = _Remote();
      final c = CashWalletController(remote: remote, commandStore: journal);
      await c.load();
      expect(c.recoveryBlocked, isTrue);
      expect(await c.addMoney(amountMinor: 10000, consent: true), isNull);
      expect(remote.keys, isEmpty);
      journal.failRead = true;
      expect(await c.recoverOriginalTopup(), isNull);
      expect(journal.value!.key, 'other-key');
      c.dispose();
    },
  );

  testWidgets(
    'cash screen controller replacement ignores late authorization and requires fresh consent',
    (tester) async {
      final aRemote = _Remote()..createGate = Completer<CashWalletTopup>();
      final bRemote = _Remote();
      final a = CashWalletController(remote: aRemote);
      final b = CashWalletController(remote: bRemote);
      final launcher = _Launcher();
      Future<void> show(CashWalletController c) => tester.pumpWidget(
        MaterialApp(
          home: CashWalletTopupScreen(controller: c, paymentLauncher: launcher),
        ),
      );
      await show(a);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '100');
      await tester.pump();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.text('Add ₹100.00'));
      await tester.pump();
      expect(aRemote.keys.length, 1);
      await show(b);
      await tester.pumpAndSettle();
      aRemote.createGate!.complete(_topup());
      await tester.pumpAndSettle();
      expect(launcher.calls, 0);
      expect(find.byType(TextField), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isFalse,
      );
      expect(bRemote.keys, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      a.dispose();
      b.dispose();
    },
  );
}

Future<void> _turn() => Future<void>.delayed(Duration.zero);

final class _Journal implements PaymentCommandJournalStore {
  PaymentCommandAttempt? value;
  Completer<void>? saveGate;
  bool failRead = false, failSave = false, failClear = false;
  final events = <String>[];
  @override
  Future<PaymentCommandAttempt?> readCommand() async {
    if (failRead) throw StateError('unreadable');
    return value;
  }

  @override
  Future<void> saveCommand(PaymentCommandAttempt attempt) async {
    events.add('save');
    await saveGate?.future;
    if (failSave) throw StateError('write unavailable');
    if (value != null && !value!.sameAs(attempt)) {
      throw const PaymentCommandConflict();
    }
    value = attempt;
  }

  @override
  Future<void> clearCommand(String exactKey) async {
    if (failClear) throw StateError('write unavailable');
    expect(value?.key, exactKey);
    events.add('clear');
    value = null;
  }
}

final class _Remote implements CashWalletRemote {
  List<CashWalletTopup> listed = [];
  CashWalletTopup? response;
  Completer<CashWalletTopup>? createGate;
  Completer<CustomerPayment>? retryGate;
  bool failCreate = false, failRetry = false;
  int accountReads = 0, topupReads = 0;
  final keys = <String>[], retryKeys = <String>[];
  final amounts = <int>[];
  @override
  Future<CashWalletAccount> cashAccount() async {
    accountReads++;
    return CashWalletAccount.fromJson({
      'currency': 'INR',
      'balance_minor': 0,
      'reserved_minor': 0,
      'available_minor': 0,
      'funding_hold_minor': 0,
      'debt_minor': 0,
      'revision': 1,
      'requires_reconciliation': false,
      'entries': <Object?>[],
    });
  }

  @override
  Future<List<CashWalletTopup>> cashTopups() async => listed;
  @override
  Future<CashWalletTopup> cashTopup(String id) async {
    topupReads++;
    return listed.firstOrNull ?? response ?? _topup();
  }

  @override
  Future<CashWalletTopup> createCashTopup({
    required int amountMinor,
    required String currency,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    amounts.add(amountMinor);
    if (failCreate) throw StateError('lost ACK before ID');
    return createGate == null ? response ?? _topup() : createGate!.future;
  }

  @override
  Future<CustomerPayment> retryCashPayment(
    String id, {
    required String idempotencyKey,
  }) async {
    retryKeys.add(idempotencyKey);
    if (failRetry) throw StateError('lost retry ACK');
    return retryGate == null ? _topup().payment! : retryGate!.future;
  }
}

final class _Launcher implements PaymentProviderLauncher {
  int calls = 0;
  @override
  Future<void> launch(CustomerPayment payment) async {
    calls++;
  }
}
