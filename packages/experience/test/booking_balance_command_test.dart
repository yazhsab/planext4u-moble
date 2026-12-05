import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

import 'booking_balance_test.dart' as data;
import 'payment_recovery_test.dart' as encrypted;

BookingBalance _response({int revision = 7, int balance = 40000}) =>
    BookingBalance.fromJson({
      ...data.balanceJson(state: 'AUTHORIZED'),
      'booking_revision': revision,
      'price': {'amount_minor': balance + 10000, 'currency': 'INR'},
      'balance': {'amount_minor': balance, 'currency': 'INR'},
    });

void main() {
  test(
    'lost authorization ID stays saved through encrypted restart and empty current balance',
    () async {
      final records = encrypted.Fixture();
      final store = records.store(encrypted.customerA);
      final remote = _Remote()..failCollect = true;
      final a = ServiceBookingController(remote: remote, commandStore: store);
      await a.refreshBalance(data.bookingId);
      expect(
        await a.collectBalance(data.bookingId, CustomerPaymentMethod.razorpay),
        isNull,
      );
      final original = await store.readCommand();
      expect(original, isNotNull);
      a.dispose();
      store.close();
      final next = records.store(encrypted.customerA);
      final b = ServiceBookingController(remote: remote, commandStore: next);
      // A later GET cannot cancel a POST still materializing at the server.
      remote.value = BookingBalance.fromJson({
        ...data.balanceJson(),
        'booking_revision': 9,
      });
      await b.refreshBalance(data.bookingId);
      expect(b.balanceRecoveryPending(data.bookingId), isTrue);
      expect(
        await b.collectBalance(data.bookingId, CustomerPaymentMethod.paystack),
        isNull,
      );
      expect(remote.keys, [original!.key]);
      remote.failCollect = false;
      expect(
        (await b.recoverBalanceCommand(data.bookingId))?.intentId,
        data.intentId,
      );
      expect(remote.keys, [original.key, original.key]);
      expect(remote.revisions, [
        7,
        7,
      ]); // Never silently accept the new revision.
      expect(await next.readCommand(), isNull);
      b.dispose();
      next.close();
    },
  );

  test(
    'latch and encrypted write finish before collection; concurrent taps have no effect',
    () async {
      final journal = _Journal()..saveGate = Completer<void>();
      final remote = _Remote();
      final c = ServiceBookingController(remote: remote, commandStore: journal);
      await c.refreshBalance(data.bookingId);
      final pending = c.collectBalance(
        data.bookingId,
        CustomerPaymentMethod.razorpay,
      );
      await _turn();
      expect(c.balanceBusy(data.bookingId), isTrue);
      expect(remote.keys, isEmpty);
      expect(
        await c.collectBalance(data.bookingId, CustomerPaymentMethod.razorpay),
        isNull,
      );
      journal.saveGate!.complete();
      expect((await pending)?.intentId, data.intentId);
      expect(remote.keys.length, 1);
      expect(journal.events, ['save', 'clear']);
      c.dispose();
    },
  );

  test(
    'invalid terms ACK or storage failure keeps original authorization locked',
    () async {
      for (final failure in ['write', 'amount', 'clear']) {
        final journal = _Journal()
          ..failSave = failure == 'write'
          ..failClear = failure == 'clear';
        final remote = _Remote()
          ..response = _response(balance: failure == 'amount' ? 39000 : 40000);
        final c = ServiceBookingController(
          remote: remote,
          commandStore: journal,
        );
        await c.refreshBalance(data.bookingId);
        expect(
          await c.collectBalance(
            data.bookingId,
            CustomerPaymentMethod.razorpay,
          ),
          isNull,
          reason: failure,
        );
        expect(remote.keys.length, failure == 'write' ? 0 : 1);
        expect(c.balanceRecoveryBlocked, isTrue);
        if (failure != 'write') expect(journal.value, isNotNull);
        c.dispose();
      }
    },
  );

  test(
    'validated payment ID is durably recorded before exact original command clears',
    () async {
      final records = encrypted.Fixture();
      final store = records.store(encrypted.customerA);
      final remote = _Remote()
        ..response = BookingBalance.fromJson(
          data.balanceJson(state: 'PAYMENT_PENDING', withPayment: true),
        );
      final c = ServiceBookingController(remote: remote, commandStore: store);
      await c.refreshBalance(data.bookingId);
      final value = await c.collectBalance(
        data.bookingId,
        CustomerPaymentMethod.razorpay,
      );
      expect(value?.payment?.id, data.paymentId);
      expect(await store.readCommand(), isNull);
      expect(await store.read(), data.paymentId);
      c.dispose();
      store.close();
    },
  );

  test(
    'disposed collection returns no native handoff or journal clear; all later entries inert',
    () async {
      final journal = _Journal();
      final remote = _Remote()..collectGate = Completer<BookingBalance>();
      final c = ServiceBookingController(remote: remote, commandStore: journal);
      await c.refreshBalance(data.bookingId);
      final pending = c.collectBalance(
        data.bookingId,
        CustomerPaymentMethod.razorpay,
      );
      await _turn();
      c.dispose();
      remote.collectGate!.complete(_response());
      expect(await pending, isNull);
      expect(journal.value, isNotNull);
      expect(c.balanceRecoveryBlocked, isTrue);
      final reads = remote.reads;
      await c.refreshBalance(data.bookingId);
      expect(await c.recoverBalanceCommand(data.bookingId), isNull);
      expect(
        await c.collectBalance(data.bookingId, CustomerPaymentMethod.razorpay),
        isNull,
      );
      expect(await c.retryBalancePayment(data.bookingId), isNull);
      expect(remote.reads, reads);
    },
  );

  test(
    'retry survives restart and late retry ACK after disposal cannot start another GET',
    () async {
      final records = encrypted.Fixture();
      final store = records.store(encrypted.customerA);
      final remote = _Remote()
        ..value = _retryable()
        ..failRetry = true;
      final a = ServiceBookingController(remote: remote, commandStore: store);
      await a.refreshBalance(data.bookingId);
      expect(await a.retryBalancePayment(data.bookingId), isNull);
      final original = await store.readCommand();
      expect(original!.terms['operation'], 'RETRY');
      a.dispose();
      store.close();
      final next = records.store(encrypted.customerA);
      final b = ServiceBookingController(remote: remote, commandStore: next);
      await b.refreshBalance(data.bookingId);
      remote.failRetry = false;
      remote.retryGate = Completer<CustomerPayment>();
      final pending = b.recoverBalanceCommand(data.bookingId);
      await _turn();
      expect(remote.retryKeys, [original.key, original.key]);
      final reads = remote.reads;
      b.dispose();
      remote.retryGate!.complete(_retryable().payment!);
      expect(await pending, isNull);
      expect(remote.reads, reads);
      expect(await next.readCommand(), isNotNull);
      next.close();
    },
  );

  test(
    'closed original account cannot clear replacement account command on a late ACK',
    () async {
      final records = encrypted.Fixture();
      final oldStore = records.store(encrypted.customerA);
      final remote = _Remote()..collectGate = Completer<BookingBalance>();
      final a = ServiceBookingController(
        remote: remote,
        commandStore: oldStore,
      );
      await a.refreshBalance(data.bookingId);
      final pending = a.collectBalance(
        data.bookingId,
        CustomerPaymentMethod.razorpay,
      );
      await _turn();
      final old = await oldStore.readCommand();
      oldStore.close();
      final replacement = records.store(encrypted.customerA);
      remote.collectGate!.complete(_response());
      expect(await pending, isNull);
      expect((await replacement.readCommand())!.sameAs(old!), isTrue);
      a.dispose();
      replacement.close();
    },
  );

  test(
    'another pending purchase or corrupt journal never creates new balance payment',
    () async {
      final journal = _Journal()
        ..value = PaymentCommandAttempt(
          kind: 'CASH_TOPUP',
          key: 'other-payment',
          terms: {'operation': 'CREATE'},
        );
      final remote = _Remote();
      final c = ServiceBookingController(remote: remote, commandStore: journal);
      await c.refreshBalance(data.bookingId);
      expect(
        await c.collectBalance(data.bookingId, CustomerPaymentMethod.razorpay),
        isNull,
      );
      expect(remote.keys, isEmpty);
      journal.failRead = true;
      expect(await c.recoverBalanceCommand(data.bookingId), isNull);
      expect(c.balanceRecoveryBlocked, isTrue);
      expect(journal.value!.key, 'other-payment');
      c.dispose();
    },
  );
}

Future<void> _turn() => Future<void>.delayed(Duration.zero);
BookingBalance _retryable() {
  final json = data.balanceJson(state: 'PAYMENT_PENDING', withPayment: true);
  json['payment'] = {
    ...json['payment']! as Map<String, Object?>,
    'status': 'FAILED_RETRYABLE',
    'allowed_actions': ['RETRY'],
  };
  return BookingBalance.fromJson(json);
}

final class _Journal implements PaymentCommandJournalStore {
  PaymentCommandAttempt? value;
  Completer<void>? saveGate;
  bool failSave = false, failClear = false, failRead = false;
  final events = <String>[];
  @override
  Future<PaymentCommandAttempt?> readCommand() async {
    if (failRead) throw StateError('unreadable');
    return value;
  }

  @override
  Future<void> saveCommand(PaymentCommandAttempt command) async {
    events.add('save');
    await saveGate?.future;
    if (failSave) throw StateError('save unavailable');
    if (value != null && !value!.sameAs(command)) {
      throw const PaymentCommandConflict();
    }
    value = command;
  }

  @override
  Future<void> clearCommand(String key) async {
    if (failClear) throw StateError('clear unavailable');
    expect(value?.key, key);
    events.add('clear');
    value = null;
  }
}

final class _Remote
    implements ServiceBookingRemote, ServiceBookingBalanceRemote {
  BookingBalance value = BookingBalance.fromJson(data.balanceJson());
  BookingBalance? response;
  Completer<BookingBalance>? collectGate;
  Completer<CustomerPayment>? retryGate;
  bool failCollect = false, failRetry = false;
  int reads = 0;
  final keys = <String>[], retryKeys = <String>[];
  final revisions = <int>[];
  @override
  Future<BookingBalance> balance(String id) async {
    reads++;
    return value;
  }

  @override
  Future<BookingBalance> collectBalance({
    required String bookingId,
    required int expectedRevision,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    revisions.add(expectedRevision);
    if (failCollect) throw StateError('lost original ACK');
    return collectGate == null ? response ?? _response() : collectGate!.future;
  }

  @override
  Future<CustomerPayment> retryBalancePayment(
    String id, {
    required String idempotencyKey,
  }) async {
    retryKeys.add(idempotencyKey);
    if (failRetry) throw StateError('lost retry ACK');
    return retryGate == null ? value.payment! : retryGate!.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(invocation.memberName.toString());
}
