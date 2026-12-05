import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

const _restaurant = FoodRestaurant(
  id: 'kitchen',
  name: 'Neighbourhood Kitchen',
  cuisine: ['Local favourites'],
  rating: 4.8,
  verified: true,
  open: true,
  preparationMinutes: 20,
  deliveryFee: CatalogMoney(amountMinor: 0, currency: 'INR'),
  minimumOrder: CatalogMoney(amountMinor: 100, currency: 'INR'),
);
Map<String, Object?> _money(int n) => {'amount_minor': n, 'currency': 'INR'};
Map<String, Object?> _quote({int points = 20, int cash = 3000}) => {
  'fingerprint': List.filled(64, 'a').join(),
  'source_revision': 1,
  'gross': _money(10000),
  'wallet_points': points,
  'wallet_applied': _money(points * 100),
  'cash_wallet_applied': _money(cash),
  'external_due': _money(10000 - points * 100 - cash),
  'payment_method': 10000 - points * 100 - cash == 0 ? 'WALLET' : 'RAZORPAY',
  'expires_at': '2099-01-01T12:00:00Z',
};
Map<String, Object?> _order(FoodTenderQuote q) => {
  'id': 'food-order',
  'revision': 1,
  'restaurant_id': 'kitchen',
  'status': 'PENDING_PAYMENT',
  'total': _money(10000),
  'payment': {
    'method': q.paymentMethod,
    'reference': 'payment-id',
    'status': 'AUTHORISATION_PENDING',
    'client_handoff': {
      'type': 'RAZORPAY_CHECKOUT',
      'public_key': 'rzp_test_public',
      'provider_order_id': 'provider-order',
    },
  },
  'pricing_version': 'internal-pricing-version',
  'accept_by': '2099-01-01T12:03:00Z',
  'updated_at': '2099-01-01T12:00:00Z',
  'allowed_actions': <String>[],
  'timeline': <Object?>[],
  'tender': {
    'wallet_points': q.summary.walletPoints,
    'wallet_applied': _money(q.summary.walletApplied.amountMinor),
    'cash_wallet_applied': _money(q.summary.cashWalletApplied.amountMinor),
    'external_due': _money(q.summary.externalDue.amountMinor),
  },
};
FoodCart _cart(bool enabled, {int revision = 1}) => FoodCart(
  id: 'cart',
  revision: revision,
  restaurant: _restaurant,
  lines: const [
    {'quantity': 1},
  ],
  subtotal: const CatalogMoney(amountMinor: 10000, currency: 'INR'),
  deliveryFee: const CatalogMoney(amountMinor: 0, currency: 'INR'),
  tax: const CatalogMoney(amountMinor: 0, currency: 'INR'),
  total: const CatalogMoney(amountMinor: 10000, currency: 'INR'),
  pricingVersion: 'internal-pricing-version',
  expiresAt: DateTime.utc(2099, 1, 1, 12),
  tenderReviewAvailable: enabled,
);

Future<FoodController> _controller(
  _Remote remote, {
  FoodPendingPurchaseStore? pendingStore,
}) async {
  final c = FoodController(
    remote: remote,
    postalCode: '600001',
    pendingStore: pendingStore,
  );
  await c.loadRestaurants();
  await c.quote(_restaurant, const [
    FoodCartLineRequest(menuItemId: 'meal', quantity: 1),
  ]);
  return c;
}

void main() {
  test(
    'a newer food cart revision cannot be reviewed from old terms',
    () async {
      final remote = _Remote();
      final controller = await _controller(remote);
      addTearDown(controller.dispose);
      final displayed = controller.state.cart!;
      remote.cartRevision++;
      final current = (await controller.quote(_restaurant, const [
        FoodCartLineRequest(menuItemId: 'meal', quantity: 1),
      ]))!;
      expect(current.id, displayed.id);
      expect(current.revision, isNot(displayed.revision));
      expect(
        await controller.reviewTender(
          walletPoints: 20,
          cashWalletMinor: 3000,
          expectedCart: displayed,
        ),
        isNull,
      );
      expect(remote.reviewCalls, 0);
      expect(controller.tenderQuote, isNull);
    },
  );

  test(
    'review rejects unbalanced money, unsupported method and unsafe points',
    () {
      final q = FoodTenderQuote.fromJson(_quote());
      expect(q.summary.externalDue.amountMinor, 5000);
      for (final changed in <Map<String, Object?>>[
        {..._quote(), 'external_due': _money(5001)},
        {..._quote(), 'payment_method': 'WALLET'},
        {..._quote(), 'wallet_points': 9007199254740992},
        {..._quote(), 'fingerprint': 'short'},
        {
          ..._quote(),
          'cash_wallet_applied': {'amount_minor': 3000, 'currency': 'NGN'},
        },
      ]) {
        expect(() => FoodTenderQuote.fromJson(changed), throwsFormatException);
      }
    },
  );
  test('hosted checkout uses the reviewed external remainder, never gross', () {
    final order = FoodOrder.fromJson(
      _order(FoodTenderQuote.fromJson(_quote())),
    );
    expect(order.total.amountMinor, 10000);
    expect(order.providerPayment!.amount.amountMinor, 5000);
    expect(order.providerPayment!.successful, isFalse);
  });
  test(
    'API echoes the exact reviewed fingerprint and amounts with stable command',
    () async {
      final quote = FoodTenderQuote.fromJson(_quote());
      final transport = _Transport([_quote(), _order(quote), _order(quote)]);
      final api = FoodApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: const _Auth(),
          retryBudget: const ApiRetryBudget(maxAttempts: 1),
        ),
      );
      final review = await api.tenderQuote(
        'cart',
        walletPoints: 20,
        cashWalletMinor: 3000,
      );
      await api.placeReviewedOrder(
        'cart',
        review,
        'food-reviewed-stable-command',
      );
      await api.placeReviewedOrder(
        'cart',
        review,
        'food-reviewed-stable-command',
      );
      expect(
        transport.requests.first.url.path,
        '/v1/food-carts/cart/tender-quote',
      );
      final body = jsonDecode(utf8.decode(transport.requests[1].body!));
      expect(body, {
        'cart_id': 'cart',
        'payment_method': 'RAZORPAY',
        'cart_revision': 1,
        'wallet_points': 20,
        'cash_wallet_minor': 3000,
        'tender_fingerprint': review.fingerprint,
      });
      expect(
        transport.requests[1].headers['Idempotency-Key'],
        transport.requests[2].headers['Idempotency-Key'],
      );
      expect(body.containsKey('amount_minor'), isFalse);
    },
  );
  test(
    'unknown placement keeps original consent and key for recovery',
    () async {
      final remote = _Remote()..loseACK = true;
      final c = await _controller(remote);
      addTearDown(c.dispose);
      expect(
        await c.reviewTender(walletPoints: 20, cashWalletMinor: 3000),
        isNotNull,
      );
      expect(await c.place(), isNull);
      expect(c.recoveringTender, isTrue);
      expect(await c.reviewTender(walletPoints: 0, cashWalletMinor: 0), isNull);
      expect(
        await c.quote(_restaurant, const [
          FoodCartLineRequest(menuItemId: 'meal', quantity: 1),
        ]),
        isNull,
      );
      final recovered = await c.place();
      expect(recovered, isNotNull);
      expect(c.recoveringTender, isFalse);
      expect(remote.keys.length, 2);
      expect(remote.keys.toSet().length, 1);
      expect(
        remote.requests.every(
          (q) => q.summary.cashWalletApplied.amountMinor == 3000,
        ),
        isTrue,
      );
    },
  );
  test(
    'changed response stays in review and cannot launch a new payment',
    () async {
      final remote = _Remote()..wrongOrder = true;
      final c = await _controller(remote);
      addTearDown(c.dispose);
      await c.reviewTender(walletPoints: 20, cashWalletMinor: 3000);
      expect(await c.place(), isNull);
      expect(c.state.activeOrder, isNull);
      expect(c.recoveringTender, isTrue);
      expect(c.state.message, contains('needs review'));
    },
  );
  test(
    'encrypted pending consent survives app kill and returns the original single purchase',
    () async {
      final rows = MemoryBinaryRecordStore(), keys = MemoryCacheKeyProvider();
      final remote = _Remote()..loseACK = true;
      final first = await _controller(
        remote,
        pendingStore: _pendingStore(rows, keys),
      );
      await first.reviewTender(walletPoints: 20, cashWalletMinor: 3000);
      expect(await first.place(), isNull);
      final originalKey = remote.keys.single;
      first.dispose();
      final store = _pendingStore(rows, keys);
      final restarted = FoodController(
        remote: remote,
        postalCode: '700001',
        pendingStore: store,
      );
      addTearDown(restarted.dispose);
      await restarted.loadRestaurants();
      expect(restarted.recoveringTender, isTrue);
      expect(
        await restarted.reviewTender(walletPoints: 0, cashWalletMinor: 0),
        isNull,
      );
      expect(
        await restarted.quote(_restaurant, const [
          FoodCartLineRequest(menuItemId: 'meal', quantity: 1),
        ]),
        isNull,
      );
      final order = await restarted.place();
      expect(order, isNotNull);
      expect(remote.keys, [originalKey, originalKey]);
      expect(remote.ordersByKey.length, 1);
      expect(order!.tender!.cashWalletApplied.amountMinor, 3000);
      expect(await store.read(), isNull);
    },
  );

  test(
    'expired unknown consent remains recoverable without a fresh quote',
    () async {
      final rows = MemoryBinaryRecordStore(), keys = MemoryCacheKeyProvider();
      final store = _pendingStore(rows, keys), remote = _Remote();
      final original = FoodPendingPurchase(
        cart: remote.cart,
        quote: FoodTenderQuote.fromJson(_quote()),
        paymentMethod: 'RAZORPAY',
        idempotencyKey: 'food-expired-original-command',
        postalCode: '600001',
      ).toJson();
      final expiry = DateTime.now()
          .toUtc()
          .subtract(const Duration(days: 2))
          .toIso8601String();
      (original['cart']! as Map<String, Object?>)['expires_at'] = expiry;
      (original['quote']! as Map<String, Object?>)['expires_at'] = expiry;
      final pending = FoodPendingPurchase.fromJson(original);
      await store.save(pending);
      remote.ordersByKey[pending.idempotencyKey] = _order(pending.quote!);
      final restarted = FoodController(
        remote: remote,
        postalCode: '',
        pendingStore: _pendingStore(rows, keys),
      );
      addTearDown(restarted.dispose);
      await restarted.loadRestaurants();
      expect(restarted.pendingPurchaseCart!.expiredAt(DateTime.now()), isTrue);
      expect(await restarted.place(), isNotNull);
      expect(remote.keys, [pending.idempotencyKey]);
      expect(remote.reviewCalls, 0);
    },
  );

  test(
    'unreadable encrypted purchase stays blocked across independent app restarts',
    () async {
      final rows = MemoryBinaryRecordStore(), keys = MemoryCacheKeyProvider();
      final remote = _Remote()..loseACK = true;
      final first = await _controller(
        remote,
        pendingStore: _pendingStore(rows, keys),
      );
      await first.reviewTender(walletPoints: 20, cashWalletMinor: 3000);
      await first.place();
      first.dispose();
      rows.corrupt(_pendingKey);
      for (var i = 0; i < 2; i++) {
        final restarted = FoodController(
          remote: remote,
          postalCode: '600001',
          pendingStore: _pendingStore(rows, keys),
        );
        await restarted.loadRestaurants();
        expect(
          await restarted.quote(_restaurant, const [
            FoodCartLineRequest(menuItemId: 'meal', quantity: 1),
          ]),
          isNull,
        );
        expect(await restarted.place(), isNull);
        expect(rows.contains(_pendingKey), isTrue);
        restarted.dispose();
      }
      expect(remote.keys.length, 1);
    },
  );

  test('account scope cannot restore another customer purchase', () async {
    final rows = MemoryBinaryRecordStore(), keys = MemoryCacheKeyProvider();
    final owner = _pendingStore(rows, keys);
    await owner.save(
      FoodPendingPurchase(
        cart: _cart(true),
        quote: FoodTenderQuote.fromJson(_quote()),
        paymentMethod: 'RAZORPAY',
        idempotencyKey: 'food-original-private-command',
        postalCode: '600001',
      ),
    );
    final other = EncryptedFoodPendingPurchaseStore(
      EncryptedRecordStore(
        records: rows,
        keyProvider: keys,
        namespace: 'food-purchase-test',
      ),
      tenantId: _pendingTenant,
      country: 'IN',
      customerId: '99999999-9999-4999-8999-999999999999',
    );
    expect(await other.read(), isNull);
    expect(await owner.read(), isNotNull);
  });

  test(
    'logout queues purge after an in-flight encrypted write and prevents its POST',
    () async {
      final rows = _DelayedRecords(), keys = MemoryCacheKeyProvider();
      final store = _pendingStore(rows, keys), remote = _Remote();
      final controller = await _controller(remote, pendingStore: store);
      await controller.reviewTender(walletPoints: 20, cashWalletMinor: 3000);
      final placing = controller.place();
      await rows.started.future;
      final purge = store.closeAndPurge();
      rows.release.complete();
      expect(await placing, isNull);
      await purge;
      expect(remote.keys, isEmpty);
      expect(rows.records.contains(_pendingKey), isFalse);
      controller.dispose();
    },
  );

  test(
    'late old-session acknowledgement cannot clear a new session journal',
    () async {
      final rows = MemoryBinaryRecordStore(), keys = MemoryCacheKeyProvider();
      final oldStore = _pendingStore(rows, keys);
      final remote = _Remote()..replyGate = Completer<void>();
      final oldController = await _controller(remote, pendingStore: oldStore);
      await oldController.reviewTender(walletPoints: 20, cashWalletMinor: 3000);
      final oldPlacement = oldController.place();
      await remote.postStarted.future;
      await oldStore.closeAndPurge();
      final newStore = _pendingStore(rows, keys);
      await newStore.save(
        FoodPendingPurchase(
          cart: remote.cart,
          quote: FoodTenderQuote.fromJson(_quote()),
          paymentMethod: 'RAZORPAY',
          idempotencyKey: 'new-session-food-original-command',
          postalCode: '600001',
        ),
      );
      remote.replyGate!.complete();
      expect(await oldPlacement, isNull);
      expect(
        (await newStore.read())!.idempotencyKey,
        'new-session-food-original-command',
      );
      oldController.dispose();
    },
  );

  test('general revision conflicts retain unknown original consent', () async {
    final store = MemoryFoodPendingPurchaseStore();
    final remote = _Remote()..failureCode = 'FOOD_REVISION_CONFLICT';
    final controller = await _controller(remote, pendingStore: store);
    addTearDown(controller.dispose);
    await controller.reviewTender(walletPoints: 20, cashWalletMinor: 3000);
    expect(await controller.place(), isNull);
    expect(controller.recoveringTender, isTrue);
    expect(await store.read(), isNotNull);
  });

  test(
    'explicit server cancellation clears the acknowledged original authorization',
    () async {
      final store = MemoryFoodPendingPurchaseStore();
      final remote = _Remote()..failureCode = 'FOOD_PLACEMENT_CANCELLED';
      final controller = await _controller(remote, pendingStore: store);
      addTearDown(controller.dispose);
      await controller.reviewTender(walletPoints: 20, cashWalletMinor: 3000);
      expect(await controller.place(), isNull);
      expect(controller.recoveringTender, isFalse);
      expect(await store.read(), isNull);
    },
  );

  testWidgets('released backend uses clear bank-only checkout at large text', (
    tester,
  ) async {
    final remote = _Remote()..enabled = false;
    final c = await _controller(remote);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: FoodCheckoutScreen(controller: c, cart: remote.cart),
      ),
    );
    expect(find.text('Total'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Pay online'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Pay online'), findsOneWidget);
    expect(find.text('Wallet'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('Pricing'), findsNothing);
    expect(find.textContaining('Server-confirmed'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('reviewed flow separates points, money and online remainder', (
    tester,
  ) async {
    final remote = _Remote();
    final c = await _controller(remote);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCheckoutScreen(controller: c, cart: remote.cart),
      ),
    );
    final place = find.byKey(const ValueKey('place-food-order'));
    expect(tester.widget<FilledButton>(place).onPressed, isNull);
    await tester.enterText(
      find.byKey(const ValueKey('food-reward-points')),
      '20',
    );
    await tester.enterText(
      find.byKey(const ValueKey('food-money-wallet')),
      '30.00',
    );
    final review = find.byKey(const ValueKey('review-food-tender'));
    await tester.scrollUntilVisible(
      review,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(c.tenderQuote!.summary.externalDue.amountMinor, 5000);
    await tester.scrollUntilVisible(
      find.text('Payment breakdown'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Reward points (20)'), findsOneWidget);
    expect(find.text('Money wallet'), findsOneWidget);
    expect(tester.widget<FilledButton>(place).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });
}

final class _Remote implements FoodRemote, ReviewedFoodRemote {
  bool enabled = true, loseACK = false, wrongOrder = false;
  final keys = <String>[];
  final requests = <FoodTenderQuote>[];
  final ordersByKey = <String, Map<String, Object?>>{};
  int reviewCalls = 0;
  int cartRevision = 1;
  String? failureCode;
  Completer<void>? replyGate;
  final postStarted = Completer<void>();
  FoodCart get cart => _cart(enabled, revision: cartRevision);
  @override
  Future<List<FoodRestaurant>> restaurants(String postalCode) async => [
    _restaurant,
  ];
  @override
  Future<List<FoodMenuItem>> menu(String restaurantId) async => [];
  @override
  Future<FoodCart> priceCart({
    required String restaurantId,
    required String postalCode,
    required List<FoodCartLineRequest> lines,
  }) async => cart;
  @override
  Future<FoodOrder> placeOrder(String cartId, String paymentMethod) =>
      throw UnimplementedError();
  @override
  Future<List<FoodOrder>> orders() async => [];
  @override
  Future<FoodOrder> order(String id) => throw UnimplementedError();
  @override
  Future<FoodTenderQuote> tenderQuote(
    String cartId, {
    required int walletPoints,
    required int cashWalletMinor,
  }) async {
    reviewCalls++;
    return FoodTenderQuote.fromJson(
      _quote(points: walletPoints, cash: cashWalletMinor),
    );
  }

  @override
  Future<FoodOrder> placeReviewedOrder(
    String cartId,
    FoodTenderQuote quote,
    String key,
  ) async {
    keys.add(key);
    requests.add(quote);
    if (failureCode case final code?) {
      throw ApiConflictFailure(
        code: code,
        message: 'Synthetic original request outcome',
        correlationId: 'food-test-conflict',
        retryable: false,
      );
    }
    final original = ordersByKey.putIfAbsent(
      key,
      () => _order(
        wrongOrder
            ? FoodTenderQuote.fromJson(_quote(points: 0, cash: 0))
            : quote,
      ),
    );
    if (loseACK) {
      loseACK = false;
      throw const ApiTransportFailure(correlationId: 'lost-order-ack');
    }
    if (!postStarted.isCompleted) postStarted.complete();
    if (replyGate case final gate?) await gate.future;
    return FoodOrder.fromJson(original);
  }
}

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'synthetic-token';
  @override
  Future<bool> refresh() async => false;
}

final class _Transport implements ApiTransport {
  _Transport(this.values);
  final List<Object> values;
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    return TransportResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(values.removeAt(0)))),
    );
  }
}

const _pendingTenant = '11111111-1111-4111-8111-111111111111';
const _pendingCustomer = '22222222-2222-4222-8222-222222222222';
const _pendingKey = 'food-$_pendingTenant-in-$_pendingCustomer';
EncryptedFoodPendingPurchaseStore _pendingStore(
  BinaryRecordStore rows,
  CacheKeyProvider keys,
) => EncryptedFoodPendingPurchaseStore(
  EncryptedRecordStore(
    records: rows,
    keyProvider: keys,
    namespace: 'food-purchase-test',
  ),
  tenantId: _pendingTenant,
  country: 'IN',
  customerId: _pendingCustomer,
);

final class _DelayedRecords implements BinaryRecordStore {
  final records = MemoryBinaryRecordStore();
  final started = Completer<void>(), release = Completer<void>();
  @override
  Future<Uint8List?> read(String key) => records.read(key);
  @override
  Future<void> writeAtomic(String key, Uint8List value) async {
    if (!started.isCompleted) started.complete();
    await release.future;
    await records.writeAtomic(key, value);
  }

  @override
  Future<void> delete(String key) => records.delete(key);
  @override
  Future<void> clear() => records.clear();
}
