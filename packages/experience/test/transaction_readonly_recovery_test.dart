import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

import 'booking_balance_test.dart' as booking;
import 'payment_recovery_test.dart' as encrypted;

void main() {
  test(
    'saved booking recovery opens saved address metadata without another financial command',
    () async {
      final records = encrypted.Fixture();
      final store = records.store(encrypted.customerA);
      final original = BookingBalanceCommand.collect(
        BookingBalance.fromJson(booking.balanceJson()),
        CustomerPaymentMethod.razorpay,
        'original-booking-command',
      );
      await store.saveCommand(original);
      final remote = _DiscoveryMetadataRemote();
      final c = TransactionController(remote: remote, recoveryStore: store);
      addTearDown(c.dispose);
      await c.loadCheckout();
      expect(c.state.addresses.single.label, 'Demo Home');
      expect(c.state.status, TransactionStatus.paymentPending);
      expect(c.paymentRecoveryBlocked, isTrue);
      expect((await store.readCommand())!.sameAs(original), isTrue);
      expect(remote.calls, ['addresses']);
      expect(
        await c.createQuote(cartRevision: 1, addressId: 'home', slotId: 'slot'),
        isFalse,
      );
      expect(await c.place(CustomerPaymentMethod.razorpay), isNull);
      expect(
        await c.createWalletRefill(_offer, CustomerPaymentMethod.razorpay),
        isNull,
      );
      expect(remote.calls, ['addresses']);
      expect(c.paymentRecoveryBlocked, isTrue);
      expect((await store.readCommand())!.sameAs(original), isTrue);
    },
  );

  test(
    'ambiguous catalog placement retains its complete original quote while only addresses refresh',
    () async {
      final records = encrypted.Fixture();
      final store = records.store(encrypted.customerA);
      final remote = _MetadataRemote();
      final c = TransactionController(remote: remote, recoveryStore: store);
      addTearDown(c.dispose);
      expect(
        await c.createQuote(
          cartRevision: remote.quoteValue.cartRevision,
          addressId: remote.quoteValue.address.id,
          slotId: remote.quoteValue.delivery.id,
        ),
        isTrue,
      );
      expect(await c.place(CustomerPaymentMethod.razorpay), isNull);
      final old = c.state;
      final original = await store.readCommand();
      remote.calls.clear();
      await c.loadCheckout();
      expect(remote.calls, ['addresses']);
      expect(c.state.addresses.single.label, 'Demo Home');
      expect(identical(c.state.quote, old.quote), isTrue);
      expect(c.state.status, old.status);
      expect(c.state.payment, old.payment);
      expect(c.state.order, old.order);
      expect(c.state.message, old.message);
      expect(c.paymentRecoveryBlocked, isTrue);
      expect((await store.readCommand())!.sameAs(original!), isTrue);
    },
  );

  test(
    'failed metadata read cannot acknowledge or replace an unresolved command',
    () async {
      final records = encrypted.Fixture();
      final store = records.store(encrypted.customerA);
      final original = BookingBalanceCommand.collect(
        BookingBalance.fromJson(booking.balanceJson()),
        CustomerPaymentMethod.razorpay,
        'retained-booking-command',
      );
      await store.saveCommand(original);
      final remote = _DiscoveryMetadataRemote()..failAddresses = true;
      final c = TransactionController(remote: remote, recoveryStore: store);
      addTearDown(c.dispose);
      await c.loadCheckout();
      expect(c.state.addresses, isEmpty);
      expect(c.paymentRecoveryBlocked, isTrue);
      expect(c.state.status, TransactionStatus.paymentPending);
      expect((await store.readCommand())!.sameAs(original), isTrue);
      expect(remote.calls, ['addresses']);
    },
  );

  test(
    'late metadata response cannot update a disposed account or clear its journal',
    () async {
      final records = encrypted.Fixture();
      final store = records.store(encrypted.customerA);
      final original = BookingBalanceCommand.collect(
        BookingBalance.fromJson(booking.balanceJson()),
        CustomerPaymentMethod.razorpay,
        'closed-account-command',
      );
      await store.saveCommand(original);
      final remote = _DiscoveryMetadataRemote()
        ..waitAddresses = Completer<List<CustomerAddress>>();
      final c = TransactionController(remote: remote, recoveryStore: store);
      final pending = c.loadCheckout();
      await remote.entered.future;
      final old = c.state;
      expect(c.isDisposed, isFalse);
      c.dispose();
      expect(c.isDisposed, isTrue);
      remote.waitAddresses!.complete([_address]);
      await pending;
      expect(identical(c.state, old), isTrue);
      expect(remote.calls, ['addresses']);
      final reopened = records.store(encrypted.customerA);
      expect((await reopened.readCommand())!.sameAs(original), isTrue);
      reopened.close();
    },
  );
}

const _offer = WalletRefillOffer(
  id: 'offer',
  country: 'IN',
  points: 100,
  bonusPoints: 0,
  price: CatalogMoney(amountMinor: 100, currency: 'INR'),
  paymentMethods: [CustomerPaymentMethod.razorpay],
);
final _address = CustomerAddress.fromJson({
  'id': 'saved-home',
  'label': 'Demo Home',
  'postal_code': '600001',
  'locality': 'Chennai',
});

class _MetadataRemote implements TransactionRemote {
  final calls = <String>[];
  late final quoteValue = CheckoutQuote.fromJson(
    jsonDecode(
      File(
        '../api_client/contracts/checkout_quote.fixture.json',
      ).readAsStringSync(),
    ),
  );
  final entered = Completer<void>();
  Completer<List<CustomerAddress>>? waitAddresses;
  bool failAddresses = false;
  @override
  Future<List<CustomerAddress>> addresses() async {
    calls.add('addresses');
    if (!entered.isCompleted) entered.complete();
    if (failAddresses) throw StateError('metadata unavailable');
    return waitAddresses == null ? [_address] : waitAddresses!.future;
  }

  @override
  Future<CheckoutQuote> quote({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    String? idempotencyKey,
  }) async {
    calls.add('quote');
    return quoteValue;
  }

  @override
  Future<PlaceOrderResult> place({
    required String quoteId,
    required CustomerPaymentMethod method,
    String? idempotencyKey,
  }) async {
    calls.add('place');
    throw StateError('lost original authorization acknowledgement');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls.add(invocation.memberName.toString());
    throw StateError('unexpected non-address operation');
  }
}

final class _DiscoveryMetadataRemote extends _MetadataRemote
    implements PaymentRecoveryDiscoveryRemote {
  @override
  Future<CustomerPaymentRecoveryPage> paymentRecovery({
    String cursor = '',
  }) async {
    calls.add('discovery');
    return CustomerPaymentRecoveryPage(
      items: const [],
      asOf: DateTime.utc(2026, 11, 5),
      terminalSince: DateTime.utc(2026, 10, 29),
    );
  }
}
