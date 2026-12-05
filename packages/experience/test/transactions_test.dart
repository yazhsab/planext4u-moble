import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_storage/planext4u_storage.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'payment_recovery_test.dart' as recovery_fixture;

void main() {
  test('pinned Phase 3 quote, payment, order and wallet fixtures decode', () {
    final root = _workspaceRoot().path;
    final quote = CheckoutQuote.fromJson(
      jsonDecode(
        File(
          '$root/packages/api_client/contracts/checkout_quote.fixture.json',
        ).readAsStringSync(),
      ),
    );
    final payment = CustomerPayment.fromJson(
      jsonDecode(
        File(
          '$root/packages/api_client/contracts/payment.fixture.json',
        ).readAsStringSync(),
      ),
    );
    final order = CustomerOrder.fromJson(
      jsonDecode(
        File(
          '$root/packages/api_client/contracts/order.fixture.json',
        ).readAsStringSync(),
      ),
    );
    final wallet = WalletAccount.fromJson(
      jsonDecode(
        File(
          '$root/packages/api_client/contracts/wallet.fixture.json',
        ).readAsStringSync(),
      ),
    );
    expect(quote.total.display(), '₹147.85');
    expect(quote.paymentMethods, contains(CustomerPaymentMethod.cod));
    expect(payment.pending, isTrue);
    expect(order.status, 'PLACED');
    expect(wallet.balance, 24000);
    expect(wallet.reconciles, isTrue);
  });

  test(
    'controller uses only server quote totals and persists pending recovery',
    () async {
      final remote = _TransactionRemote();
      final recovery = MemoryPaymentRecoveryStore();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: recovery,
      );
      await controller.loadCheckout();
      expect(
        await controller.createQuote(
          cartRevision: 7,
          addressId: 'address-1',
          slotId: 'slot-1',
          promotionCode: 'local10',
          walletPoints: 25,
        ),
        isTrue,
      );
      expect(controller.state.quote?.total.amountMinor, 98765);
      final result = await controller.place(CustomerPaymentMethod.razorpay);
      expect(result?.payment.pending, isTrue);
      expect(await recovery.read(), 'payment-1');
      await controller.recoverPayment();
      expect(controller.state.status, TransactionStatus.success);
      expect(await recovery.read(), isNull);
    },
  );

  test(
    'COD needs an accepted source order and never claims collected cash',
    () async {
      for (final orderStatus in [
        'PLACED',
        'PENDING_PAYMENT',
        'CANCELLED',
        'MISMATCHED',
      ]) {
        final remote = _TransactionRemote()
          ..placementMethod = 'COD'
          ..placementStatus = 'AUTHORISED'
          ..placementOrderStatus = orderStatus == 'MISMATCHED'
              ? 'PLACED'
              : orderStatus
          ..placementPaymentId = orderStatus == 'MISMATCHED'
              ? 'other-payment'
              : 'payment-1';
        final recovery = MemoryPaymentRecoveryStore();
        final controller = TransactionController(
          remote: remote,
          recoveryStore: recovery,
        );
        await controller.loadCheckout();
        await controller.createQuote(
          cartRevision: 7,
          addressId: 'address-1',
          slotId: 'slot-1',
        );
        final placed = await controller.place(CustomerPaymentMethod.cod);
        if (orderStatus == 'MISMATCHED') {
          expect(placed, isNull);
          expect(controller.paymentRecoveryBlocked, isTrue);
          expect(await recovery.read(), isNull);
          controller.dispose();
          continue;
        }
        expect(placed?.payment.successful, isFalse);
        expect(placed?.payment.pending, isTrue);
        expect(
          controller.state.paymentConfirmationPending,
          orderStatus != 'PLACED',
        );
        expect(
          controller.state.status,
          orderStatus == 'PLACED'
              ? TransactionStatus.success
              : TransactionStatus.paymentPending,
        );
        expect(
          await recovery.read(),
          orderStatus == 'PLACED' ? isNull : 'payment-1',
        );
        controller.dispose();
      }
    },
  );

  test(
    'restarting an authorised COD payment finds its exact accepted order',
    () async {
      final remote = _TransactionRemote()
        ..placementMethod = 'COD'
        ..placementOrderStatus = 'PLACED'
        ..recoveryStatus = 'AUTHORISATION_PENDING';
      final recovery = MemoryPaymentRecoveryStore();
      await recovery.save('payment-1');
      final controller = TransactionController(
        remote: remote,
        recoveryStore: recovery,
      );
      await controller.recoverPayment();
      expect(controller.state.status, TransactionStatus.success);
      expect(controller.state.order?.paymentId, 'payment-1');
      expect(controller.state.payment?.successful, isFalse);
      expect(controller.state.paymentConfirmationPending, isFalse);
      expect(await recovery.read(), isNull);
      controller.dispose();
    },
  );

  test(
    'captured cash checkout cannot confirm a cancelled source on restart',
    () async {
      final remote = _TransactionRemote()
        ..placementOrderStatus = 'CANCELLED'
        ..hasCashTender = true;
      final recovery = MemoryPaymentRecoveryStore();
      await recovery.save('payment-1');
      final controller = TransactionController(
        remote: remote,
        recoveryStore: recovery,
      );
      addTearDown(controller.dispose);
      await controller.recoverPayment();
      expect(controller.state.status, TransactionStatus.failure);
      expect(controller.state.message, contains('refund status'));
      expect(controller.state.payment?.successful, isTrue);
      expect(controller.state.order?.status, 'CANCELLED');
    },
  );

  test('terminal payment failures are never reported as success', () async {
    for (final status in const ['FAILED_FINAL', 'CANCELLED']) {
      final remote = _TransactionRemote()..recoveryStatus = status;
      final recovery = MemoryPaymentRecoveryStore();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: recovery,
      );
      await controller.loadCheckout();
      await controller.createQuote(
        cartRevision: 7,
        addressId: 'address-1',
        slotId: 'slot-1',
      );
      await controller.place(CustomerPaymentMethod.razorpay);
      await controller.recoverPayment();
      expect(controller.state.status, TransactionStatus.failure);
      expect(controller.state.payment?.status, status);
      expect(controller.state.message, contains('not completed'));
      expect(await recovery.read(), isNull);
      controller.dispose();
    }
  });

  test('ambiguous placement retries the same accepted command key', () async {
    final remote = _TransactionRemote()..failPlaceOnce = true;
    final controller = TransactionController(remote: remote);
    addTearDown(controller.dispose);
    await controller.createQuote(
      cartRevision: 7,
      addressId: 'address-1',
      slotId: 'slot-1',
    );
    expect(await controller.place(CustomerPaymentMethod.razorpay), isNull);
    final originalQuote = controller.state.quote;
    await controller.deleteAddress((await remote.addresses()).first);
    expect(controller.state.quote, same(originalQuote));
    expect(
      await controller.createQuote(
        cartRevision: 8,
        addressId: 'other-address',
        slotId: 'other-slot',
      ),
      isFalse,
    );
    expect(await controller.place(CustomerPaymentMethod.cod), isNull);
    expect(remote.placeKeys.length, 1);
    expect(await controller.place(CustomerPaymentMethod.razorpay), isNotNull);
    expect(remote.placeKeys.length, 2);
    expect(remote.placeKeys[0], isNotNull);
    expect(remote.placeKeys.toSet().length, 1);
  });
  test(
    'unrelated activity failures and address/order edits retain unknown-payment barrier',
    () async {
      final remote = _ActivityFailureRemote()..recoveryStatus = 'REFUND_FAILED';
      final store = MemoryPaymentRecoveryStore();
      await store.save('payment-1');
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      addTearDown(controller.dispose);
      await controller.recoverPayment();
      final payment = controller.state.payment;
      await controller.loadActivity();
      expect(controller.state.payment, same(payment));
      expect(controller.state.paymentConfirmationPending, isTrue);
      await controller.deleteAddress((await remote.addresses()).first);
      await controller.cancel(remote.orderValue, 'Changed plans');
      expect(await controller.applyReferral('INVALID'), isFalse);
      await controller.loadCheckout();
      expect(controller.state.payment, same(payment));
      expect(controller.state.paymentConfirmationPending, isTrue);
      expect(await store.read(), 'payment-1');
      expect(
        await controller.createQuote(
          cartRevision: 7,
          addressId: 'address-1',
          slotId: 'slot-1',
        ),
        isFalse,
      );
      expect(await controller.place(CustomerPaymentMethod.razorpay), isNull);
      expect(remote.placeKeys, isEmpty);
    },
  );

  test('older quote failure cannot replace newer reviewed consent', () async {
    final remote = _TransactionRemote()..holdQuotes = true;
    final controller = TransactionController(remote: remote);
    addTearDown(controller.dispose);
    final old = controller.createQuote(
      cartRevision: 7,
      addressId: 'address-1',
      slotId: 'slot-1',
    );
    await Future<void>.delayed(Duration.zero);
    final latest = controller.createQuote(
      cartRevision: 7,
      addressId: 'address-1',
      slotId: 'slot-1',
    );
    await Future<void>.delayed(Duration.zero);
    expect(remote.quoteWaiters.length, 2);
    remote.quoteWaiters[1].complete(remote.quoteValue);
    expect(await latest, isTrue);
    remote.quoteWaiters[0].completeError(
      StateError('Old quote request failed'),
    );
    expect(await old, isFalse);
    expect(controller.state.status, TransactionStatus.ready);
    expect(controller.state.quote?.id, remote.quoteValue.id);
  });

  test(
    'checkout rejects quotes for a different cart, address, or slot',
    () async {
      final remote = _TransactionRemote();
      final controller = TransactionController(remote: remote);
      addTearDown(controller.dispose);
      for (final (revision, address, slot) in const [
        (8, 'address-1', 'slot-1'),
        (7, 'other-address', 'slot-1'),
        (7, 'address-1', 'other-slot'),
      ]) {
        expect(
          await controller.createQuote(
            cartRevision: revision,
            addressId: address,
            slotId: slot,
          ),
          isFalse,
        );
        expect(controller.state.quote, isNull);
        expect(await controller.place(CustomerPaymentMethod.razorpay), isNull);
      }
      expect(remote.placeKeys, isEmpty);
    },
  );

  test(
    'checkout cannot place the old quote while a replacement is pricing',
    () async {
      final remote = _TransactionRemote();
      final controller = TransactionController(remote: remote);
      addTearDown(controller.dispose);
      Future<bool> quote() => controller.createQuote(
        cartRevision: 7,
        addressId: 'address-1',
        slotId: 'slot-1',
      );
      expect(await quote(), isTrue);
      remote.holdQuotes = true;
      final pending = quote();
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.status, TransactionStatus.quoting);
      expect(await controller.place(CustomerPaymentMethod.razorpay), isNull);
      expect(remote.placeKeys, isEmpty);
      remote.quoteWaiters.single.complete(remote.quoteValue);
      expect(await pending, isTrue);
    },
  );

  test('payment outcome classification is webhook-authoritative', () {
    final remote = _TransactionRemote();
    expect(remote.paymentValue('FAILED_RETRYABLE').pending, isTrue);
    expect(remote.paymentValue('CAPTURED').successful, isTrue);
    expect(remote.paymentValue('RECONCILED').successful, isTrue);
    expect(remote.paymentValue('REFUNDED').successful, isFalse);
    expect(remote.paymentValue('FAILED_FINAL').terminal, isTrue);
  });
  test(
    'unknown/refunding payments cannot reopen a stale hosted handoff or retry',
    () {
      for (final status in [
        'INITIALIZING',
        'REFUND_REQUESTED',
        'REFUND_SUBMITTED',
        'REFUND_FAILED',
        'SIGNATURE_INVALID',
        'FUTURE_UNKNOWN',
      ]) {
        final value = CustomerPayment.fromJson({
          'id': 'payment-1',
          'order_reference': 'checkout-1',
          'method': 'RAZORPAY',
          'status': status,
          'amount': _money(10000),
          'allowed_actions': ['RETRY'],
          'updated_at': '2026-08-27T10:00:00Z',
          'client_handoff': {
            'type': 'RAZORPAY_CHECKOUT',
            'public_key': 'rzp_test_review',
            'provider_order_id': 'order_review',
          },
        });
        expect(value.pending, isTrue, reason: status);
        expect(value.needsReview, isTrue, reason: status);
        expect(value.canContinuePayment, isFalse, reason: status);
        expect(value.canRetryPayment, isFalse, reason: status);
        expect(
          TransactionState(
            status: TransactionStatus.failure,
            payment: value,
          ).paymentConfirmationPending,
          isTrue,
          reason: status,
        );
      }
    },
  );

  test(
    'unknown and refund-reconciliation states never clear unresolved payment hints',
    () async {
      for (final status in [
        'INITIALIZING',
        'REFUND_REQUESTED',
        'REFUND_SUBMITTED',
        'REFUND_FAILED',
        'SIGNATURE_INVALID',
        'FUTURE_UNKNOWN',
      ]) {
        final remote = _ControlledTransactionRemote()..recoveryStatus = status;
        final store = _RecoverySpy();
        final controller = TransactionController(
          remote: remote,
          recoveryStore: store,
        );
        await controller.recoverPayment();
        expect(remote.paymentValue(status).terminal, isFalse, reason: status);
        expect(
          controller.state.status,
          TransactionStatus.paymentPending,
          reason: status,
        );
        expect(store.clears, isEmpty, reason: status);
        controller.dispose();
      }
    },
  );

  test(
    'disposed transaction cannot use a late recovery read or start another request',
    () async {
      final remote = _ControlledTransactionRemote();
      final store = _RecoverySpy()..readWait = Completer<void>();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      final recovery = controller.recoverPayment();
      await store.readEntered.future;
      controller.dispose();
      store.readWait!.complete();
      await recovery;
      await controller.recoverPayment();
      expect(remote.paymentReads, 0);
      expect(store.reads, 1);
      expect(store.closed, isTrue);
      expect(
        await controller.createQuote(
          cartRevision: 7,
          addressId: 'address-1',
          slotId: 'slot-1',
        ),
        isFalse,
      );
    },
  );
  test(
    'late payment status after disposal cannot clear or display recovery state',
    () async {
      final remote = _ControlledTransactionRemote()
        ..paymentWait = Completer<CustomerPayment>();
      final store = _RecoverySpy();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      final recovery = controller.recoverPayment();
      await remote.paymentEntered.future;
      controller.dispose();
      remote.paymentWait!.complete(remote.paymentValue('RECONCILED'));
      await recovery;
      expect(store.clears, isEmpty);
      expect(store.unqualifiedClears, 0);
      expect(controller.state.status, TransactionStatus.idle);
    },
  );
  test(
    'late pending placement local save cannot deliver a result after disposal',
    () async {
      final remote = _ControlledTransactionRemote(),
          store = _RecoverySpy()..saveWait = Completer<void>();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      await controller.createQuote(
        cartRevision: 7,
        addressId: 'address-1',
        slotId: 'slot-1',
      );
      final placing = controller.place(CustomerPaymentMethod.razorpay);
      await store.saveEntered.future;
      controller.dispose();
      store.saveWait!.complete();
      expect(await placing, isNull);
      expect(remote.paymentReads, 0);
      expect(store.closed, isTrue);
    },
  );
  test(
    'late retry acknowledgement cannot save into a replacement lifetime journal',
    () async {
      final remote = _ControlledTransactionRemote()
        ..recoveryStatus = 'FAILED_RETRYABLE';
      final store = _RecoverySpy();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      await controller.recoverPayment();
      remote.retryWait = Completer<CustomerPayment>();
      final retrying = controller.retryPayment();
      await remote.retryEntered.future;
      controller.dispose();
      remote.retryWait!.complete(remote.paymentValue('PROVIDER_ORDER_CREATED'));
      expect(await retrying, isNull);
      expect(store.saves, isEmpty);
    },
  );
  test(
    'recovery clear acknowledges only exact response and is single flight across local awaits',
    () async {
      final remote = _ControlledTransactionRemote();
      final store = _RecoverySpy()..clearWait = Completer<void>();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      final first = controller.recoverPayment();
      await store.clearEntered.future;
      await controller.recoverPayment();
      expect(remote.paymentReads, 1);
      expect(store.unqualifiedClears, 0);
      controller.dispose();
      store.clearWait!.complete();
      await first;
      expect(store.clears, ['payment-1']);
      expect(controller.state.status, TransactionStatus.idle);
    },
  );
  test(
    'sibling payment response never acknowledges the original recovery reference',
    () async {
      final remote = _ControlledTransactionRemote();
      final original = remote.paymentValue('CAPTURED');
      remote.paymentWait = Completer<CustomerPayment>()
        ..complete(
          CustomerPayment(
            id: 'other-payment',
            orderReference: original.orderReference,
            method: original.method,
            status: original.status,
            amount: original.amount,
            allowedActions: original.allowedActions,
            updatedAt: original.updatedAt,
          ),
        );
      final store = _RecoverySpy();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      await controller.recoverPayment();
      expect(store.clears, isEmpty);
      expect(controller.state.status, TransactionStatus.paymentPending);
      controller.dispose();
    },
  );
  test(
    'legacy quarantine never sends a foreign payment ID and shows only device review',
    () async {
      final remote = _ControlledTransactionRemote();
      final store = _RecoverySpy()..quarantine = true;
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      await controller.recoverPayment();
      expect(remote.paymentReads, 0);
      expect(store.clears, isEmpty);
      expect(controller.state.message, contains('on this device needs review'));
      expect(controller.state.payment, isNull);
      controller.dispose();
    },
  );
  test(
    'catalog command is durable before effect and restart replays original key/terms before empty discovery',
    () async {
      final f = recovery_fixture.Fixture();
      final remote = _CommandRemote()..failCommands = 2;
      final old = TransactionController(
        remote: remote,
        recoveryStore: f.store(recovery_fixture.customerA),
      );
      await old.createQuote(
        cartRevision: 7,
        addressId: 'address-1',
        slotId: 'slot-1',
      );
      expect(await old.place(CustomerPaymentMethod.razorpay), isNull);
      final pending = await f.store(recovery_fixture.customerA).readCommand();
      expect(pending?.kind, 'CATALOG_ORDER');
      expect(remote.placeKeys, [pending!.key]);
      old.dispose();
      final restarted = TransactionController(
        remote: remote,
        recoveryStore: f.store(recovery_fixture.customerA),
      );
      addTearDown(restarted.dispose);
      await restarted.recoverPayment();
      expect(restarted.paymentRecoveryBlocked, isTrue);
      expect(
        (await f.store(recovery_fixture.customerA).readCommand())!.key,
        pending.key,
      );
      expect(remote.cursors, ['']);
      await restarted.recoverPayment();
      expect(remote.placeKeys.toSet(), {pending.key});
      expect(remote.placeKeys.length, 3);
      expect(await f.store(recovery_fixture.customerA).readCommand(), isNull);
      expect(await f.store(recovery_fixture.customerA).read(), _ownedId);
      expect(restarted.state.paymentConfirmationPending, isTrue);
    },
  );
  test(
    'points refill unknown command rejects changed terms and replays same key after restart',
    () async {
      final f = recovery_fixture.Fixture();
      final remote = _CommandRemote()..failCommands = 2;
      final first = TransactionController(
        remote: remote,
        recoveryStore: f.store(recovery_fixture.customerA),
      );
      await first.recoverPayment();
      expect(
        await first.createWalletRefill(
          _CommandRemote.offer,
          CustomerPaymentMethod.razorpay,
        ),
        isNull,
      );
      final pending = await f.store(recovery_fixture.customerA).readCommand();
      expect(pending?.kind, 'POINTS_REFILL');
      expect(
        await first.createWalletRefill(
          _CommandRemote.otherOffer,
          CustomerPaymentMethod.razorpay,
        ),
        isNull,
      );
      expect(remote.refillKeys.length, 1);
      first.dispose();
      final next = TransactionController(
        remote: remote,
        recoveryStore: f.store(recovery_fixture.customerA),
      );
      addTearDown(next.dispose);
      await next.recoverPayment();
      expect(next.paymentRecoveryBlocked, isTrue);
      expect(remote.cursors, ['']);
      await next.recoverPayment();
      expect(remote.refillKeys.toSet(), {pending!.key});
      expect(remote.refillKeys.length, 3);
      expect(await f.store(recovery_fixture.customerA).readCommand(), isNull);
      expect(await f.store(recovery_fixture.customerA).read(), _ownedId);
    },
  );
  test(
    'failed command journal write prevents catalog and refill external submission',
    () async {
      final f = recovery_fixture.Fixture();
      final remote = _CommandRemote();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: f.store(recovery_fixture.customerA),
      );
      addTearDown(controller.dispose);
      await controller.createQuote(
        cartRevision: 7,
        addressId: 'address-1',
        slotId: 'slot-1',
      );
      f.bytes(recovery_fixture.customerA).failWrite = true;
      expect(await controller.place(CustomerPaymentMethod.razorpay), isNull);
      expect(remote.placeKeys, isEmpty);
      expect(
        await controller.createWalletRefill(
          _CommandRemote.offer,
          CustomerPaymentMethod.razorpay,
        ),
        isNull,
      );
      expect(remote.refillKeys, isEmpty);
    },
  );

  test(
    'noncash mismatched payment amount cannot acknowledge the original catalog command',
    () async {
      final f = recovery_fixture.Fixture();
      final remote = _CommandRemote()..wrongAmount = true;
      final controller = TransactionController(
        remote: remote,
        recoveryStore: f.store(recovery_fixture.customerA),
      );
      addTearDown(controller.dispose);
      await controller.createQuote(
        cartRevision: 7,
        addressId: 'address-1',
        slotId: 'slot-1',
      );
      expect(await controller.place(CustomerPaymentMethod.razorpay), isNull);
      final saved = await f.store(recovery_fixture.customerA).readCommand();
      expect(saved?.kind, 'CATALOG_ORDER');
      expect(controller.paymentRecoveryBlocked, isTrue);
      await controller.recoverPayment();
      expect(
        (await f.store(recovery_fixture.customerA).readCommand())!.key,
        saved!.key,
      );
      expect(remote.placeKeys.toSet(), {saved.key});
    },
  );

  test(
    'only explicit durable cancellation releases original command; generic conflicts keep it',
    () async {
      for (final code in [
        'CHECKOUT_STATE_CONFLICT',
        'CHECKOUT_PLACEMENT_CANCELLED',
      ]) {
        final f = recovery_fixture.Fixture();
        final remote = _CommandRemote()..failCommands = 1;
        final controller = TransactionController(
          remote: remote,
          recoveryStore: f.store(recovery_fixture.customerA),
        );
        await controller.recoverPayment();
        await controller.createWalletRefill(
          _CommandRemote.offer,
          CustomerPaymentMethod.razorpay,
        );
        remote.commandError = ApiConflictFailure(
          code: code,
          message: 'authorization changed',
          correlationId: 'test',
          retryable: false,
        );
        await controller.recoverPayment();
        expect(
          await f.store(recovery_fixture.customerA).readCommand(),
          code == 'CHECKOUT_PLACEMENT_CANCELLED' ? isNull : isNotNull,
        );
        controller.dispose();
      }
    },
  );

  test(
    'fresh full current-user recovery discovers unknown IDs after restart without a legacy-ID query',
    () async {
      final remote = _DiscoveryRemote()
        ..pages = [
          _recoveryPage([_entry(_ownedId, 'INITIALIZING')]),
        ];
      final store = _ownedRecovery(legacy: true);
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      await controller.recoverPayment();
      expect(remote.paymentIds, [_ownedId]);
      expect(await store.read(), _ownedId);
      expect(controller.state.paymentConfirmationPending, isTrue);
      expect(controller.state.message, contains('needs review'));
      controller.dispose();
    },
  );
  test(
    'complete empty own enumeration suppresses device legacy review without adopting or clearing its bytes',
    () async {
      final remote = _DiscoveryRemote()..pages = [_recoveryPage([])];
      var legacyChecks = 0;
      final store = _ownedRecovery(
        hasLegacy: () async {
          legacyChecks++;
          return true;
        },
      );
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      await controller.recoverPayment();
      expect(remote.paymentIds, isEmpty);
      expect(await store.read(), isNull);
      expect(legacyChecks, 0);
      expect(controller.paymentRecoveryBlocked, isFalse);
      controller.dispose();
    },
  );
  test(
    'COD confirmation releases each exact discovery hint only after the complete scan',
    () async {
      const second = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
      final remote = _DiscoveryRemote()
        ..placementMethod = 'COD'
        ..detailStatus = 'AUTHORISATION_PENDING'
        ..pages = [
          _recoveryPage([_entry(_ownedId, 'AUTHORISATION_PENDING')]),
          _recoveryPage([
            _entry(_ownedId, 'COD_ORDER_CONFIRMED'),
          ], next: 'next'),
          StateError('unavailable'),
          _recoveryPage([
            _entry(_ownedId, 'COD_ORDER_CONFIRMED'),
          ], next: 'next'),
          _recoveryPage([_entry(second, 'COD_ORDER_CONFIRMED')]),
        ];
      final store = _ownedRecovery();
      await store.save(_ownedId);
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      addTearDown(controller.dispose);

      await controller.recoverPayment();
      expect(controller.state.paymentConfirmationPending, isTrue);
      expect(controller.state.payment?.status, 'AUTHORISATION_PENDING');
      await store.save(second);

      await controller.recoverPayment();
      expect(await store.read(), _ownedId);
      expect(controller.paymentRecoveryBlocked, isTrue);
      expect(remote.paymentIds, [_ownedId, _ownedId]);

      await controller.recoverPayment();
      expect(await store.read(), isNull);
      expect(controller.paymentRecoveryBlocked, isFalse);
      expect(controller.state.payment, isNull);
      expect(controller.state.status, TransactionStatus.ready);
      expect(remote.paymentIds, [_ownedId, _ownedId]);
      expect(remote.placeKeys, isEmpty);
    },
  );

  test(
    'a placed COD order cannot clear a separate unresolved refund',
    () async {
      const other = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
      final remote = _DiscoveryRemote()
        ..detailStatus = 'CAPTURED'
        ..pages = [
          _recoveryPage([
            _entry(_ownedId, 'COD_ORDER_CONFIRMED'),
            _entry(other, 'REFUNDING'),
          ]),
        ];
      final store = _ownedRecovery();
      await store.save(_ownedId);
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      addTearDown(controller.dispose);
      await controller.recoverPayment();
      expect(await store.read(), other);
      expect(remote.paymentIds, [other]);
      expect(controller.paymentRecoveryBlocked, isTrue);
      expect(await controller.place(CustomerPaymentMethod.razorpay), isNull);
      expect(remote.placeKeys, isEmpty);
    },
  );

  test(
    'partial recovery and source outage never release held membership from terminal detail alone',
    () async {
      final remote = _DiscoveryRemote()
        ..detailStatus = 'CAPTURED'
        ..pages = [
          _recoveryPage([_entry(_ownedId, 'REFUNDING')], next: 'next'),
          StateError('source unavailable'),
        ];
      final store = _ownedRecovery();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      await controller.recoverPayment();
      expect(await store.read(), _ownedId);
      expect(controller.state.paymentConfirmationPending, isTrue);
      remote.pages = [
        _recoveryPage([_entry(_ownedId, 'REFUNDING')]),
      ];
      remote.pageIndex = 0;
      await controller.recoverPayment();
      expect(await store.read(), _ownedId);
      expect(controller.state.paymentConfirmationPending, isTrue);
      remote.pages = [
        _recoveryPage([_entry(_ownedId, 'REFUNDED')]),
      ];
      remote.pageIndex = 0;
      remote.detailStatus = 'REFUNDED';
      await controller.recoverPayment();
      expect(await store.read(), isNull);
      expect(controller.state.paymentConfirmationPending, isFalse);
      controller.dispose();
    },
  );
  test(
    'owned unresolved operation cannot retry from stale retryable detail or release its hint',
    () async {
      final remote = _DiscoveryRemote()
        ..detailStatus = 'FAILED_RETRYABLE'
        ..pages = [
          _recoveryPage([_entry(_ownedId, 'INITIALIZING')]),
        ];
      final store = _ownedRecovery();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      addTearDown(controller.dispose);
      await controller.recoverPayment();
      expect(controller.state.payment?.canRetryPayment, isTrue);
      expect(await controller.retryPayment(), isNull);
      expect(remote.retryCalls, 0);
      expect(await store.read(), _ownedId);
      expect(controller.paymentRecoveryBlocked, isTrue);
      expect(await controller.place(CustomerPaymentMethod.razorpay), isNull);
      expect(remote.placeKeys, isEmpty);
    },
  );

  test(
    'matching retryable recovery can retry but terminal ACK awaits a fresh complete operation snapshot',
    () async {
      final remote = _DiscoveryRemote()
        ..detailStatus = 'FAILED_RETRYABLE'
        ..pages = [
          _recoveryPage([_entry(_ownedId, 'FAILED_RETRYABLE')]),
        ];
      final store = _ownedRecovery();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      addTearDown(controller.dispose);
      await controller.recoverPayment();
      expect((await controller.retryPayment())?.status, 'CAPTURED');
      expect(remote.retryCalls, 1);
      expect(await store.read(), _ownedId);
      expect(controller.paymentRecoveryBlocked, isTrue);
      remote.pages = [
        _recoveryPage([_entry(_ownedId, 'CAPTURED')]),
      ];
      remote.pageIndex = 0;
      remote.detailStatus = 'CAPTURED';
      await controller.recoverPayment();
      expect(await store.read(), isNull);
      expect(controller.paymentRecoveryBlocked, isFalse);
    },
  );

  test(
    'source failure is never interpreted as empty ownership or permission for a new checkout',
    () async {
      final remote = _DiscoveryRemote()
        ..pages = [StateError('missing cursor key')];
      final store = _ownedRecovery(legacy: true);
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      await controller.loadCheckout();
      expect(controller.state.paymentConfirmationPending, isTrue);
      expect(remote.paymentIds, isEmpty);
      expect(
        await controller.createQuote(
          cartRevision: 7,
          addressId: 'address-1',
          slotId: 'slot-1',
        ),
        isFalse,
      );
      controller.dispose();
    },
  );
  test(
    'bounded recovery continuation resumes exact original cursor before accepting absence',
    () async {
      final remote = _DiscoveryRemote()
        ..pages = [
          for (var i = 0; i < 4; i++) _recoveryPage([], next: 'cursor-$i'),
          _recoveryPage([]),
        ];
      final store = _ownedRecovery(legacy: true);
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      await controller.recoverPayment();
      expect(controller.paymentRecoveryBlocked, isTrue);
      expect(remote.cursors, ['', 'cursor-0', 'cursor-1', 'cursor-2']);
      await controller.recoverPayment();
      expect(remote.cursors.last, 'cursor-3');
      expect(controller.paymentRecoveryBlocked, isFalse);
      expect(remote.paymentIds, isEmpty);
      controller.dispose();
    },
  );
  test(
    'late own enumeration after logout cannot hydrate or query receipts in a replacement lifetime',
    () async {
      final remote = _DiscoveryRemote()
        ..waiting = Completer<CustomerPaymentRecoveryPage>();
      final store = _ownedRecovery();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      final recovering = controller.recoverPayment();
      await remote.entered.future;
      controller.dispose();
      remote.waiting!.complete(
        _recoveryPage([_entry(_ownedId, 'INITIALIZING')]),
      );
      await recovering;
      expect(remote.paymentIds, isEmpty);
    },
  );
  test(
    'repeated recovery cursors fail closed without losing already-owned hints',
    () async {
      final remote = _DiscoveryRemote()
        ..pages = [
          _recoveryPage([], next: 'loop'),
          _recoveryPage([], next: 'loop'),
        ];
      final store = _ownedRecovery(legacy: true);
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      await controller.recoverPayment();
      expect(controller.state.paymentConfirmationPending, isTrue);
      expect(remote.paymentIds, isEmpty);
      controller.dispose();
    },
  );
}

Directory _workspaceRoot() {
  var directory = Directory.current.absolute;
  while (directory.parent.path != directory.path) {
    if (File(
      '${directory.path}/packages/api_client/contracts/transaction.openapi.json',
    ).existsSync()) {
      return directory;
    }
    directory = directory.parent;
  }
  throw StateError('Workspace not found.');
}

class _TransactionRemote implements TransactionRemote {
  bool failPlaceOnce = false;
  bool holdQuotes = false;
  final placeKeys = <String?>[];
  final quoteWaiters = <Completer<CheckoutQuote>>[];
  final now = DateTime.utc(2026, 8, 27, 10);
  String recoveryStatus = 'RECONCILED';
  String placementMethod = 'RAZORPAY';
  String placementStatus = 'PROVIDER_ORDER_CREATED';
  String placementOrderStatus = 'PENDING_PAYMENT';
  String placementPaymentId = 'payment-1';
  bool hasCashTender = false;
  late final quoteValue = CheckoutQuote.fromJson({
    'id': 'quote-1',
    'cart_revision': 7,
    'items': [_line],
    'address': {
      'id': 'address-1',
      'label': 'Home',
      'postal_code': '600001',
      'locality': 'Chennai',
    },
    'delivery': {
      'id': 'slot-1',
      'country': 'IN',
      'window_start': '2026-08-28T10:00:00Z',
      'window_end': '2026-08-28T14:00:00Z',
      'fee': {'amount_minor': 1000, 'currency': 'INR'},
      'capacity': 10,
    },
    'subtotal': _money(100000),
    'discount': _money(5000),
    'tax': _money(4000),
    'fees': _money(1000),
    'wallet_applied': _money(1235),
    'wallet_points_redeemed': 1235,
    'total': _money(98765),
    'promotion_code': 'LOCAL10',
    'pricing_policy_version': 'pricing-v1',
    'payment_methods': ['RAZORPAY', 'COD'],
    'warnings': <String>[],
    'allowed_actions': ['PLACE_ORDER'],
    'expires_at': '2026-08-27T10:10:00Z',
    'created_at': '2026-08-27T10:00:00Z',
  });
  late final orderValue = CustomerOrder.fromJson({
    'id': 'order-1',
    'revision': 1,
    'status': placementOrderStatus,
    'snapshot': {
      if (hasCashTender)
        'cash_tender': {'amount': _money(1000), 'debit_id': 'cash-debit-1'},
      'total': _money(98765),
      'payment_method': placementMethod,
      'payment_id': placementPaymentId,
      'lines': [_line],
      'delivery': {
        'window_start': '2026-08-28T10:00:00Z',
        'window_end': '2026-08-28T14:00:00Z',
      },
    },
    'allowed_actions': ['CHECK_PAYMENT'],
    'timeline': [
      {
        'status': 'PENDING_PAYMENT',
        'actor': 'PLATFORM',
        'created_at': '2026-08-27T10:00:00Z',
      },
    ],
    'created_at': '2026-08-27T10:00:00Z',
    'updated_at': '2026-08-27T10:00:00Z',
  });
  CustomerPayment paymentValue(String status) => CustomerPayment.fromJson({
    'id': 'payment-1',
    'order_reference': 'checkout-1',
    'method': placementMethod,
    'status': status,
    'amount': _money(98765),
    'provider_reference': 'provider-1',
    'allowed_actions': switch (status) {
      'RECONCILED' || 'CAPTURED' => ['VIEW_ORDER'],
      'FAILED_RETRYABLE' => ['RETRY'],
      _ => ['CHECK_STATUS'],
    },
    'created_at': '2026-08-27T10:00:00Z',
    'updated_at': '2026-08-27T10:00:00Z',
  });
  @override
  Future<List<CustomerAddress>> addresses() async => [
    CustomerAddress.fromJson({
      'id': 'address-1',
      'label': 'Home',
      'postal_code': '600001',
      'locality': 'Chennai',
    }),
  ];
  @override
  Future<CustomerAddress> createAddress(
    CustomerAddressDraft value, {
    String? idempotencyKey,
  }) async => (await addresses()).first;
  @override
  Future<CustomerAddress> updateAddress(
    CustomerAddress current,
    CustomerAddressDraft value, {
    String? idempotencyKey,
  }) async => current;
  @override
  Future<void> deleteAddress(
    CustomerAddress value, {
    String? idempotencyKey,
  }) async {}
  @override
  Future<List<CustomerDeliverySlot>> deliverySlots() async => [
    quoteValue.delivery,
  ];
  @override
  Future<WalletAccount> wallet() async =>
      WalletAccount.fromJson({'balance': 0, 'entries': <Object?>[]});
  @override
  Future<WalletExperience> walletExperience() async => WalletExperience(
    account: await wallet(),
    referral: const ReferralProfile(
      code: 'P4UTEST001',
      shareUrl: 'https://planext4u.net/referral/P4UTEST001',
      senderPoints: 500,
      recipientPoints: 250,
      rewarded: false,
    ),
    refills: const [],
    campaigns: const [],
  );
  @override
  Future<ReferralProfile> applyReferral(String code) async => ReferralProfile(
    code: 'P4UTEST001',
    shareUrl: 'https://planext4u.net/referral/P4UTEST001',
    senderPoints: 500,
    recipientPoints: 250,
    pendingCode: code,
    rewarded: false,
  );
  @override
  Future<WalletRefillResult> createWalletRefill({
    required String offerId,
    required CustomerPaymentMethod method,
  }) async => throw UnimplementedError();
  @override
  Future<CheckoutQuote> quote({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    String? idempotencyKey,
  }) async {
    if (holdQuotes) {
      final pending = Completer<CheckoutQuote>();
      quoteWaiters.add(pending);
      return pending.future;
    }
    return quoteValue;
  }

  @override
  Future<PlaceOrderResult> place({
    required String quoteId,
    required CustomerPaymentMethod method,
    String? idempotencyKey,
  }) async {
    placeKeys.add(idempotencyKey);
    if (failPlaceOnce) {
      failPlaceOnce = false;
      throw StateError('Lost placement acknowledgement');
    }
    return PlaceOrderResult(
      quote: quoteValue,
      payment: paymentValue(placementStatus),
      order: orderValue,
    );
  }

  @override
  Future<CustomerPayment> payment(String id) async =>
      paymentValue(recoveryStatus);
  @override
  Future<CustomerPayment> retryPayment(
    String id, {
    String? idempotencyKey,
  }) async => paymentValue('PROVIDER_ORDER_CREATED');
  @override
  Future<List<CustomerOrder>> orders() async => [orderValue];
  @override
  Future<CustomerOrder> order(String id) async => orderValue;
  @override
  Future<CustomerOrder> cancel({
    required CustomerOrder order,
    required String reason,
  }) async => order;
  @override
  Future<CustomerOrder> confirmDelivery(CustomerOrder order) async => order;
  @override
  Future<CustomerOrder> requestReturn({
    required CustomerOrder order,
    required List<Map<String, Object?>> lines,
    required String reason,
  }) async => order;
  @override
  Future<CustomerOrder> rate({
    required CustomerOrder order,
    required int score,
    required String comment,
  }) async => order;
}

const _line = {
  'variant_id': 'variant-1',
  'item_id': 'item-1',
  'vendor_id': 'vendor-1',
  'item_name': 'Local item',
  'variant_name': 'Standard',
  'quantity': 1,
  'unit_price': {'amount_minor': 100000, 'currency': 'INR'},
  'line_total': {'amount_minor': 100000, 'currency': 'INR'},
  'available': true,
  'price_changed': false,
};
Map<String, Object?> _money(int value) => {
  'amount_minor': value,
  'currency': 'INR',
};

class _ControlledTransactionRemote extends _TransactionRemote {
  int paymentReads = 0;
  final paymentEntered = Completer<void>(), retryEntered = Completer<void>();
  Completer<CustomerPayment>? paymentWait, retryWait;
  @override
  Future<CustomerPayment> payment(String id) async {
    paymentReads++;
    if (!paymentEntered.isCompleted) paymentEntered.complete();
    return paymentWait == null ? super.payment(id) : paymentWait!.future;
  }

  @override
  Future<CustomerPayment> retryPayment(
    String id, {
    String? idempotencyKey,
  }) async {
    if (!retryEntered.isCompleted) retryEntered.complete();
    return retryWait == null
        ? super.retryPayment(id, idempotencyKey: idempotencyKey)
        : retryWait!.future;
  }
}

final class _RecoverySpy implements PaymentRecoveryReferenceStore {
  Completer<void>? readWait, saveWait, clearWait;
  final readEntered = Completer<void>(),
      saveEntered = Completer<void>(),
      clearEntered = Completer<void>();
  int reads = 0, unqualifiedClears = 0;
  bool closed = false, quarantine = false;
  final saves = <String>[], clears = <String>[];
  @override
  Future<String?> read() async {
    reads++;
    if (!readEntered.isCompleted) readEntered.complete();
    await readWait?.future;
    if (quarantine) throw const PaymentRecoveryQuarantined();
    return 'payment-1';
  }

  @override
  Future<void> save(String id) async {
    if (!saveEntered.isCompleted) saveEntered.complete();
    await saveWait?.future;
    saves.add(id);
  }

  @override
  Future<void> clearPayment(String id) async {
    if (!clearEntered.isCompleted) clearEntered.complete();
    await clearWait?.future;
    clears.add(id);
  }

  @override
  Future<void> clear() async {
    unqualifiedClears++;
  }

  @override
  void close() => closed = true;
}

const _ownedId = '77777777-7777-4777-8777-777777777777';
ScopedEncryptedPaymentRecoveryStore _ownedRecovery({
  bool legacy = false,
  Future<bool> Function()? hasLegacy,
}) {
  const tenant = '11111111-1111-4111-8111-111111111111',
      customer = '22222222-2222-4222-8222-222222222222';
  final namespace = ScopedEncryptedPaymentRecoveryStore.namespaceFor(
    tenant,
    'IN',
    customer,
  );
  return ScopedEncryptedPaymentRecoveryStore(
    EncryptedRecordStore(
      records: MemoryBinaryRecordStore(),
      keyProvider: MemoryCacheKeyProvider(),
      namespace: namespace,
    ),
    tenantId: tenant,
    country: 'IN',
    customerId: customer,
    isScopeActive: () => true,
    hasLegacyUnscopedRecovery: hasLegacy ?? () => Future.value(legacy),
  );
}

CustomerPaymentRecoveryEntry _entry(String id, String status) =>
    CustomerPaymentRecoveryEntry(
      paymentId: id,
      status: status,
      createdAt: DateTime.utc(2026, 8, 27),
    );
CustomerPaymentRecoveryPage _recoveryPage(
  List<CustomerPaymentRecoveryEntry> items, {
  String next = '',
}) => CustomerPaymentRecoveryPage(
  items: items,
  asOf: DateTime.utc(2026, 11, 5),
  terminalSince: DateTime.utc(2026, 10, 29),
  nextCursor: next,
);

class _DiscoveryRemote extends _TransactionRemote
    implements PaymentRecoveryDiscoveryRemote {
  List<Object> pages = [];
  int pageIndex = 0;
  String detailStatus = 'PROVIDER_ORDER_CREATED';
  int retryCalls = 0;
  final cursors = <String>[], paymentIds = <String>[];
  Completer<CustomerPaymentRecoveryPage>? waiting;
  final entered = Completer<void>();
  @override
  Future<CustomerPayment> retryPayment(
    String id, {
    String? idempotencyKey,
  }) async {
    retryCalls++;
    final original = paymentValue('CAPTURED');
    return CustomerPayment(
      id: id,
      orderReference: original.orderReference,
      method: original.method,
      status: original.status,
      amount: original.amount,
      allowedActions: original.allowedActions,
      updatedAt: original.updatedAt,
    );
  }

  @override
  Future<CustomerPaymentRecoveryPage> paymentRecovery({
    String cursor = '',
  }) async {
    cursors.add(cursor);
    if (!entered.isCompleted) entered.complete();
    if (waiting != null) return waiting!.future;
    final page = pages[pageIndex++];
    if (page is! CustomerPaymentRecoveryPage) throw page;
    return page;
  }

  @override
  Future<CustomerPayment> payment(String id) async {
    paymentIds.add(id);
    final original = paymentValue(detailStatus);
    return CustomerPayment(
      id: id,
      orderReference: original.orderReference,
      method: original.method,
      status: original.status,
      amount: original.amount,
      allowedActions: original.allowedActions,
      updatedAt: original.updatedAt,
    );
  }
}

final class _ActivityFailureRemote extends _TransactionRemote {
  @override
  Future<List<CustomerOrder>> orders() async =>
      throw StateError('source outage');
  @override
  Future<ReferralProfile> applyReferral(String code) async =>
      throw StateError('invalid code');
}

final class _CommandRemote extends _DiscoveryRemote
    implements WalletRefillCommandRemote {
  _CommandRemote() {
    pages = [_recoveryPage([])];
  }
  int failCommands = 0;
  bool wrongAmount = false;
  Object? commandError;
  final refillKeys = <String>[];
  static const offer = WalletRefillOffer(
    id: 'offer-1',
    country: 'IN',
    points: 100,
    bonusPoints: 10,
    price: CatalogMoney(amountMinor: 500, currency: 'INR'),
    paymentMethods: [CustomerPaymentMethod.razorpay],
  );
  static const otherOffer = WalletRefillOffer(
    id: 'offer-2',
    country: 'IN',
    points: 100,
    bonusPoints: 10,
    price: CatalogMoney(amountMinor: 500, currency: 'INR'),
    paymentMethods: [CustomerPaymentMethod.razorpay],
  );
  @override
  Future<PlaceOrderResult> place({
    required String quoteId,
    required CustomerPaymentMethod method,
    String? idempotencyKey,
  }) async {
    placeKeys.add(idempotencyKey);
    if (failCommands > 0) {
      failCommands--;
      throw StateError('lost ACK before ID');
    }
    final base = orderValue;
    final actual = await this.payment(_ownedId);
    final payment = wrongAmount
        ? CustomerPayment(
            id: actual.id,
            orderReference: actual.orderReference,
            method: actual.method,
            status: actual.status,
            amount: CatalogMoney(
              amountMinor: actual.amount.amountMinor + 1,
              currency: actual.amount.currency,
            ),
            allowedActions: actual.allowedActions,
            updatedAt: actual.updatedAt,
          )
        : actual;
    final order = CustomerOrder(
      id: base.id,
      revision: base.revision,
      status: base.status,
      total: base.total,
      paymentMethod: base.paymentMethod,
      lines: base.lines,
      deliveryWindowStart: base.deliveryWindowStart,
      deliveryWindowEnd: base.deliveryWindowEnd,
      allowedActions: base.allowedActions,
      timeline: base.timeline,
      createdAt: base.createdAt,
      paymentId: payment.id,
    );
    return PlaceOrderResult(quote: quoteValue, payment: payment, order: order);
  }

  @override
  Future<WalletRefillResult> createWalletRefillCommand({
    required String offerId,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  }) async {
    refillKeys.add(idempotencyKey);
    if (commandError != null) throw commandError!;
    if (failCommands > 0) {
      failCommands--;
      throw StateError('lost refill ACK');
    }
    return WalletRefillResult(
      offer: offer,
      payment: CustomerPayment(
        id: _ownedId,
        orderReference: 'refill-1',
        method: method,
        status: 'PROVIDER_ORDER_CREATED',
        amount: offer.price,
        allowedActions: {'CHECK_STATUS'},
        updatedAt: DateTime.utc(2026, 11, 5),
      ),
    );
  }
}
