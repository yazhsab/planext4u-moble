import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

import 'payment_recovery_test.dart' as recovery_fixture;

Map<String, Object?> _fixture(String name) {
  var d = Directory.current.absolute;
  while (d.parent.path != d.path) {
    final p = File('${d.path}/packages/api_client/contracts/$name');
    if (p.existsSync()) {
      return jsonDecode(p.readAsStringSync()) as Map<String, Object?>;
    }
    d = d.parent;
  }
  throw StateError('Fixture not found');
}

Object? _currency(Object? value, String currency) {
  if (value is Map<String, Object?>) {
    return {
      for (final entry in value.entries)
        entry.key: entry.key == 'currency'
            ? currency
            : _currency(entry.value, currency),
    };
  }
  if (value is List<Object?>) {
    return value.map((v) => _currency(v, currency)).toList();
  }
  return value;
}

Future<void> _mount(
  WidgetTester tester,
  _Remote remote,
  TransactionController controller,
) async {
  final cart = CustomerCart.fromJson(
    _currency(_fixture('commerce_cart.fixture.json'), remote.currency),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: CheckoutReviewScreen(cart: cart, controller: controller),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String code) async {
  final field = find.byKey(const ValueKey('checkout-promotion-code'));
  await tester.ensureVisible(field);
  await tester.enterText(field, code);
  await tester.pump();
}

Future<void> _apply(WidgetTester tester, String code) async {
  await _type(tester, code);
  await tester.tap(find.byTooltip('Apply promotion'));
  await tester.pumpAndSettle();
}

Future<void> _remove(WidgetTester tester) async {
  final remove = find.text('Remove promotion');
  if (remove.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      remove,
      -120,
      scrollable: find.byType(Scrollable).first,
    );
  } else {
    await tester.ensureVisible(remove);
  }
  await tester.tap(remove);
  await tester.pumpAndSettle();
}

void main() {
  for (final currency in ['INR', 'NGN']) {
    testWidgets(
      'Apply and Remove show exact server-capped promotion and total in $currency',
      (tester) async {
        final remote = _Remote(currency: currency);
        final owned = TransactionController(remote: remote);
        addTearDown(owned.dispose);
        await _mount(tester, remote, owned);
        await _apply(tester, ' save ');
        expect(remote.codes.last, 'SAVE');
        expect(owned.state.quote!.discount.amountMinor, 1234);
        expect(find.text('Applied code: SAVE'), findsOneWidget);
        await tester.ensureVisible(find.text('Order review'));
        await tester.pump();
        final symbol = currency == 'INR' ? '₹' : 'NGN ';
        expect(find.text('- ${symbol}12.34'), findsOneWidget);
        expect(find.textContaining('${symbol}92.66'), findsWidgets);
        await _remove(tester);
        expect(remote.codes.last, '');
        expect(
          find.byKey(const ValueKey('checkout-applied-promotion')),
          findsNothing,
        );
        expect(owned.state.quote!.discount.amountMinor, 0);
        expect(owned.state.quote!.total.amountMinor, 10500);
        expect(remote.placeKeys, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'pending original command without payment ID keeps checkout read-only and shows recovery instead of calculating',
    (tester) async {
      final fixture = recovery_fixture.Fixture();
      final store = fixture.store(recovery_fixture.customerA);
      final attempt = PaymentCommandAttempt(
        kind: 'CASH_TOPUP',
        key: 'original-topup-review',
        terms: const {
          'amount_minor': 10000,
          'currency': 'INR',
          'method': 'RAZORPAY',
        },
      );
      await store.saveCommand(attempt);
      final remote = _Remote();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      addTearDown(controller.dispose);
      await controller.recoverPayment();
      await _mount(tester, remote, controller);
      expect(controller.state.status, TransactionStatus.paymentPending);
      expect(controller.state.payment, isNull);
      expect(controller.state.quote, isNull);
      expect(controller.state.addresses, isNotEmpty);
      expect(controller.paymentRecoveryBlocked, isTrue);
      expect(find.text('Review payment'), findsOneWidget);
      expect(find.text('Calculating total'), findsNothing);
      expect(find.text('Order review'), findsNothing);
      expect(
        tester
            .widgetList<Planext4uStatePanel>(find.byType(Planext4uStatePanel))
            .any((p) => p.state == Planext4uViewState.loading),
        isFalse,
      );
      final recover = find.text('Check payment status').hitTestable();
      expect(recover, findsOneWidget);
      await tester.tap(recover);
      await tester.pumpAndSettle();
      expect(remote.codes, isEmpty);
      expect(remote.placeKeys, isEmpty);
      expect((await store.readCommand())!.sameAs(attempt), isTrue);
      expect(await store.read(), isNull);
      expect(controller.paymentRecoveryBlocked, isTrue);
      expect(find.text('Calculating total'), findsNothing);
      final promotion = find.byKey(const ValueKey('checkout-promotion-code'));
      await tester.scrollUntilVisible(
        promotion,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.widget<TextField>(promotion).enabled, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'editing an unsubmitted code keeps the accepted server code and discount distinct',
    (tester) async {
      final remote = _Remote();
      final owned = TransactionController(remote: remote);
      addTearDown(owned.dispose);
      await _mount(tester, remote, owned);
      await _apply(tester, 'SAVE');
      final calls = remote.codes.length;
      await _type(tester, 'NEXT');
      expect(remote.codes.length, calls);
      expect(find.text('Applied code: SAVE'), findsOneWidget);
      expect(find.text('Applied code: NEXT'), findsNothing);
      expect(
        find.text('This edited code has not been applied.'),
        findsOneWidget,
      );
      expect(owned.state.quote!.promotionCode, 'SAVE');
      expect(owned.state.quote!.discount.amountMinor, 1234);
      expect(remote.placeKeys, isEmpty);
    },
  );
  testWidgets(
    'pending promotion calculation freezes input and never displays an unapplied code as accepted',
    (tester) async {
      final remote = _Remote();
      final controller = TransactionController(remote: remote);
      addTearDown(controller.dispose);
      await _mount(tester, remote, controller);
      remote.wait = Completer<CheckoutQuote>();
      await _type(tester, 'SAVE');
      await tester.tap(find.byTooltip('Apply promotion'));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('checkout-promotion-code')),
            )
            .enabled,
        isFalse,
      );
      expect(find.text('Applied code: SAVE'), findsNothing);
      expect(find.text('Order total'), findsOneWidget);
      expect(find.text('₹105.00'), findsWidgets);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Place order'),
            )
            .onPressed,
        isNull,
      );
      remote.wait!.complete(remote.makeQuote('SAVE'));
      await tester.pumpAndSettle();
      expect(find.text('Applied code: SAVE'), findsOneWidget);
      expect(remote.codes.last, 'SAVE');
      expect(remote.placeKeys, isEmpty);
    },
  );
  for (final rejected in ['PAUSED', 'EXPIRED', 'MINIMUM', 'SCOPE']) {
    testWidgets(
      '$rejected quote refusal shows review instead of perpetual loading or stale amounts',
      (tester) async {
        final remote = _Remote();
        final controller = TransactionController(remote: remote);
        addTearDown(controller.dispose);
        await _mount(tester, remote, controller);
        await _apply(tester, 'SAVE');
        await _apply(tester, rejected);
        expect(controller.state.status, TransactionStatus.conflict);
        expect(controller.state.quote, isNull);
        expect(find.text('Review checkout'), findsOneWidget);
        expect(find.text('Calculating total'), findsNothing);
        expect(
          find.byKey(const ValueKey('checkout-applied-promotion')),
          findsNothing,
        );
        expect(find.text('Order review'), findsNothing);
        expect(
          tester
              .widgetList<Planext4uStatePanel>(find.byType(Planext4uStatePanel))
              .any((p) => p.state == Planext4uViewState.loading),
          isFalse,
        );
        expect(remote.placeKeys, isEmpty);
        expect(tester.takeException(), isNull);
        await _remove(tester);
        expect(controller.state.quote!.promotionCode, '');
        expect(controller.state.quote!.discount.amountMinor, 0);
      },
    );
  }
  testWidgets(
    'server repricing updates the discount and total and asks for review',
    (tester) async {
      final remote = _Remote();
      final controller = TransactionController(remote: remote);
      addTearDown(controller.dispose);
      await _mount(tester, remote, controller);
      await _apply(tester, 'SAVE');
      remote.discountMinor = 500;
      remote.repriced = true;
      await _apply(tester, 'SAVE');
      expect(controller.state.quote!.discount.amountMinor, 500);
      expect(controller.state.quote!.total.amountMinor, 10000);
      await tester.scrollUntilVisible(
        find.text('Prices changed. Review the latest total.'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Prices changed. Review the latest total.'),
        findsOneWidget,
      );
      final applied = find.byKey(const ValueKey('checkout-applied-promotion'));
      await tester.scrollUntilVisible(
        applied,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Applied code: SAVE'), findsOneWidget);
      expect(remote.placeKeys, isEmpty);
    },
  );
  test(
    'lost ACK prevents new-code quoting and restart recovers the original discounted quote/key',
    () async {
      final f = recovery_fixture.Fixture(), remote = _Remote()..lostAck = true;
      final first = TransactionController(
        remote: remote,
        recoveryStore: f.store(recovery_fixture.customerA),
      );
      await first.createQuote(
        cartRevision: 1,
        addressId: 'address-synthetic-001',
        slotId: 'slot-synthetic-001',
        promotionCode: 'SAVE',
      );
      final original = first.state.quote!;
      expect(await first.place(CustomerPaymentMethod.razorpay), isNull);
      final command = await f.store(recovery_fixture.customerA).readCommand();
      final quotes = remote.codes.length;
      expect(
        await first.createQuote(
          cartRevision: 1,
          addressId: original.address.id,
          slotId: original.delivery.id,
          promotionCode: 'NEXT',
        ),
        isFalse,
      );
      expect(remote.codes.length, quotes);
      first.dispose();
      remote.discountMinor = 999;
      remote.lostAck = false;
      final restarted = TransactionController(
        remote: remote,
        recoveryStore: f.store(recovery_fixture.customerA),
      );
      addTearDown(restarted.dispose);
      await restarted.recoverPayment();
      expect(remote.placeKeys.toSet(), {command!.key});
      expect(restarted.state.quote!.id, original.id);
      expect(restarted.state.quote!.promotionCode, 'SAVE');
      expect(restarted.state.quote!.discount.amountMinor, 1234);
      expect(restarted.state.quote!.total.amountMinor, 9266);
      expect(await f.store(recovery_fixture.customerA).readCommand(), isNull);
      expect(
        await f.store(recovery_fixture.customerA).read(),
        recovery_fixture.paymentA,
      );
    },
  );
  test(
    'only precise durable cancellation permits a fresh code; generic409 keeps original intent',
    () async {
      for (final code in [
        'CHECKOUT_STATE_CONFLICT',
        'CHECKOUT_PLACEMENT_CANCELLED',
      ]) {
        final f = recovery_fixture.Fixture(),
            remote = _Remote()..placeError = code;
        final controller = TransactionController(
          remote: remote,
          recoveryStore: f.store(recovery_fixture.customerA),
        );
        addTearDown(controller.dispose);
        await controller.createQuote(
          cartRevision: 1,
          addressId: 'address-synthetic-001',
          slotId: 'slot-synthetic-001',
          promotionCode: 'SAVE',
        );
        expect(await controller.place(CustomerPaymentMethod.razorpay), isNull);
        final cancelled = code == 'CHECKOUT_PLACEMENT_CANCELLED';
        expect(
          await f.store(recovery_fixture.customerA).readCommand(),
          cancelled ? isNull : isNotNull,
        );
        expect(
          await controller.createQuote(
            cartRevision: 1,
            addressId: 'address-synthetic-001',
            slotId: 'slot-synthetic-001',
            promotionCode: 'NEXT',
          ),
          cancelled,
        );
      }
    },
  );
}

final class _Remote implements TransactionRemote {
  _Remote({this.currency = 'INR'});
  final String currency;
  final codes = <String>[], placeKeys = <String?>[];
  final quotes = <String, CheckoutQuote>{};
  int discountMinor = 1234, index = 0;
  bool repriced = false, lostAck = false;
  String? placeError;
  Completer<CheckoutQuote>? wait;
  CheckoutQuote makeQuote(String code) {
    final raw = Map<String, Object?>.from(
      _currency(_fixture('checkout_quote.fixture.json'), currency)! as Map,
    );
    final discount = code.isEmpty ? 0 : discountMinor;
    final line = Map<String, Object?>.from(
      (_fixture('commerce_cart.fixture.json')['items']! as List).first as Map,
    );
    line['unit_price'] = {'amount_minor': 10000, 'currency': currency};
    line['line_total'] = {'amount_minor': 10000, 'currency': currency};
    line['quantity'] = 1;
    final delivery = Map<String, Object?>.from(raw['delivery']! as Map);
    delivery['fee'] = {'amount_minor': 500, 'currency': currency};
    raw['delivery'] = delivery;
    raw.addAll({
      'id': 'quote-promo-${++index}',
      'cart_revision': 1,
      'items': [line],
      'subtotal': {'amount_minor': 10000, 'currency': currency},
      'discount': {'amount_minor': discount, 'currency': currency},
      'tax': {'amount_minor': 0, 'currency': currency},
      'fees': {'amount_minor': 500, 'currency': currency},
      'wallet_applied': {'amount_minor': 0, 'currency': currency},
      'wallet_points_redeemed': 0,
      'total': {'amount_minor': 10500 - discount, 'currency': currency},
      'promotion_code': code,
      'payment_methods': [currency == 'INR' ? 'RAZORPAY' : 'PAYSTACK'],
      'warnings': repriced ? ['CART_REPRICED'] : [],
    });
    final value = CheckoutQuote.fromJson(raw);
    quotes[value.id] = value;
    return value;
  }

  @override
  Future<List<CustomerAddress>> addresses() async => [
    CheckoutQuote.fromJson(_fixture('checkout_quote.fixture.json')).address,
  ];
  @override
  Future<List<CustomerDeliverySlot>> deliverySlots() async => [
    CheckoutQuote.fromJson(
      _currency(_fixture('checkout_quote.fixture.json'), currency),
    ).delivery,
  ];
  @override
  Future<WalletExperience> walletExperience() async => WalletExperience(
    account: WalletAccount.fromJson({'balance': 0, 'entries': <Object?>[]}),
    referral: const ReferralProfile(
      code: 'P4UTEST',
      shareUrl: '',
      senderPoints: 0,
      recipientPoints: 0,
      rewarded: false,
    ),
    refills: const [],
    campaigns: const [],
  );
  @override
  Future<CheckoutQuote> quote({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    String? idempotencyKey,
  }) async {
    codes.add(promotionCode);
    if (const {
      'PAUSED',
      'EXPIRED',
      'MINIMUM',
      'SCOPE',
    }.contains(promotionCode)) {
      throw const ApiConflictFailure(
        code: 'CHECKOUT_STATE_CONFLICT',
        message: 'Checkout changed.',
        correlationId: 'promotion-test',
        retryable: false,
      );
    }
    if (wait != null) return wait!.future;
    return makeQuote(promotionCode);
  }

  @override
  Future<PlaceOrderResult> place({
    required String quoteId,
    required CustomerPaymentMethod method,
    String? idempotencyKey,
  }) async {
    placeKeys.add(idempotencyKey);
    if (placeError != null) {
      throw ApiConflictFailure(
        code: placeError!,
        message: 'Original authorization ended.',
        correlationId: 'promotion-test',
        retryable: false,
      );
    }
    if (lostAck) throw StateError('Original response unavailable');
    final quote = quotes[quoteId]!;
    final payment = CustomerPayment(
      id: recovery_fixture.paymentA,
      orderReference: 'checkout-promo',
      method: method,
      status: 'PROVIDER_ORDER_CREATED',
      amount: quote.total,
      allowedActions: {'CHECK_STATUS'},
      updatedAt: DateTime.utc(2026, 11, 5),
    );
    final raw = _fixture('order.fixture.json');
    final snapshot = Map<String, Object?>.from(raw['snapshot']! as Map);
    snapshot.addAll({
      'total': {'amount_minor': quote.total.amountMinor, 'currency': currency},
      'payment_id': payment.id,
      'payment_method': method.wireValue,
      'promotion_code': quote.promotionCode,
    });
    return PlaceOrderResult(
      quote: quote,
      payment: payment,
      order: CustomerOrder.fromJson({...raw, 'snapshot': snapshot}),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(invocation.memberName.toString());
}
