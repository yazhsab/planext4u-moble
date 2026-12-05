import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

Map<String, Object?> _order({
  bool captured = false,
  String id = 'food-order',
  int? revision,
  String providerOrderId = 'order_provider',
}) => {
  'id': id,
  'revision': revision ?? (captured ? 2 : 1),
  'restaurant_id': 'kitchen',
  'status': captured ? 'PENDING_RESTAURANT' : 'PENDING_PAYMENT',
  'total': {'amount_minor': 10000, 'currency': 'INR'},
  'payment': {
    'method': 'RAZORPAY',
    'reference': 'payment-id',
    'status': captured ? 'CAPTURED' : 'AUTHORISATION_PENDING',
    if (!captured)
      'client_handoff': {
        'type': 'RAZORPAY_CHECKOUT',
        'public_key': 'rzp_test_public',
        'provider_order_id': providerOrderId,
      },
  },
  'pricing_version': 'v1',
  'accept_by': '2026-11-04T12:03:00Z',
  'updated_at': '2026-11-04T12:00:00Z',
  'allowed_actions': <String>[],
  'timeline': <Object?>[],
};

const _restaurant = FoodRestaurant(
  id: 'kitchen',
  name: 'Kitchen',
  cuisine: [],
  rating: 4,
  verified: true,
  open: true,
  preparationMinutes: 20,
  deliveryFee: CatalogMoney(amountMinor: 0, currency: 'INR'),
  minimumOrder: CatalogMoney(amountMinor: 100, currency: 'INR'),
);

const _otherRestaurant = FoodRestaurant(
  id: 'other-kitchen',
  name: 'Other Kitchen',
  cuisine: [],
  rating: 4,
  verified: true,
  open: true,
  preparationMinutes: 20,
  deliveryFee: CatalogMoney(amountMinor: 0, currency: 'INR'),
  minimumOrder: CatalogMoney(amountMinor: 100, currency: 'INR'),
);

FoodMenuItem _menuItem(FoodRestaurant restaurant, String name) => FoodMenuItem(
  id: '${restaurant.id}-meal',
  restaurantId: restaurant.id,
  name: name,
  description: 'Synthetic meal',
  category: 'MAINS',
  vegetarian: true,
  basePrice: const CatalogMoney(amountMinor: 10000, currency: 'INR'),
  available: true,
  optionGroups: const [],
);

void main() {
  test(
    'food handoff remains pending and menu carries selected postal code',
    () async {
      final transport = _Transport([
        {'items': <Object?>[]},
        {'items': <Object?>[]},
        _order(),
        _order(),
      ]);
      final api = FoodApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: const _Auth(),
          retryBudget: const ApiRetryBudget(maxAttempts: 1),
        ),
      );
      await api.restaurants('600001');
      await api.menu('kitchen');
      expect(
        transport.requests[1].url.queryParameters['postal_code'],
        '600001',
      );
      final order = await api.placeOrderWithKey(
        'cart',
        'RAZORPAY',
        'food-stable-command-001',
      );
      await api.placeOrderWithKey(
        'cart',
        'RAZORPAY',
        'food-stable-command-001',
      );
      expect(
        transport.requests[2].headers['Idempotency-Key'],
        transport.requests[3].headers['Idempotency-Key'],
      );
      expect(order.paymentPending, isTrue);
      expect(
        order.providerPayment!.clientHandoff!.providerOrderId,
        'order_provider',
      );
      expect(order.providerPayment!.successful, isFalse);
      expect(
        FoodOrder.fromJson(_order(captured: true)).providerPayment,
        isNull,
      );
    },
  );

  test('controller menu GET pins its selected postal code', () async {
    final transport = _Transport([
      {'items': <Object?>[]},
      {'items': <Object?>[]},
      {'items': <Object?>[]},
    ]);
    final api = FoodApi(
      ApiClient(
        baseUrl: Uri.parse('https://api.example.test'),
        transport: transport,
        authSession: const _Auth(),
      ),
    );
    final controller = FoodController(remote: api, postalCode: '600001');
    addTearDown(controller.dispose);
    await controller.loadRestaurants();
    await api.restaurants('400001');
    expect(await controller.openRestaurant(_restaurant), isEmpty);
    expect(
      transport.requests.last.url.queryParameters['postal_code'],
      '600001',
    );
  });

  testWidgets('menu keeps required choices independent across option groups', (
    tester,
  ) async {
    final controller = FoodController(remote: _Remote(), postalCode: '600001');
    addTearDown(controller.dispose);
    const price = CatalogMoney(amountMinor: 0, currency: 'INR');
    final item = FoodMenuItem(
      id: 'meal',
      restaurantId: _restaurant.id,
      name: 'Rice bowl',
      description: 'Rice with two choices',
      category: 'Mains',
      vegetarian: true,
      basePrice: price,
      available: true,
      optionGroups: [
        for (final name in ['Sauce', 'Topping'])
          FoodOptionGroup(
            id: name,
            name: name,
            minimum: 1,
            maximum: 1,
            options: [
              FoodOption(
                id: name,
                name: 'Choose $name',
                priceDelta: price,
                available: true,
              ),
            ],
          ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FoodMenuScreen(
          restaurant: _restaurant,
          menu: [item],
          controller: controller,
        ),
      ),
    );
    final review = find.byKey(const ValueKey('review-food-cart'));
    await tester.tap(find.byTooltip('Add one Rice bowl'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(review).onPressed, isNull);
    for (final name in ['Sauce', 'Topping']) {
      final choice = find.widgetWithText(CheckboxListTile, 'Choose $name');
      await tester.ensureVisible(choice);
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(choice).value, isTrue);
    }
    expect(tester.widget<FilledButton>(review).onPressed, isNotNull);
  });

  testWidgets(
    'food location action refreshes discovery when the postal code changes',
    (tester) async {
      final remote = _Remote();
      var postalCode = '';
      final controller = FoodController(
        remote: remote,
        postalCodeProvider: () => postalCode,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, update) => CustomerFoodScreen(
              controller: controller,
              deliveryPostalCode: postalCode,
              onChangeLocation: () => update(() => postalCode = '600001'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(remote.restaurantReads, 0);
      await tester.tap(find.text('Choose location manually'));
      await tester.pumpAndSettle();
      expect(remote.restaurantReads, 1);
      expect(find.text('Kitchen'), findsOneWidget);
    },
  );

  testWidgets(
    'failed and superseded menu responses cannot cross restaurant routes',
    (tester) async {
      final remote = _Remote()
        ..availableRestaurants = [_restaurant, _otherRestaurant];
      final controller = FoodController(remote: remote, postalCode: '600001');
      addTearDown(controller.dispose);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: CustomerFoodScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kitchen'));
      await tester.pumpAndSettle();
      expect(find.text('Meal'), findsOneWidget);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();

      remote.menuReply = (id) async => throw StateError('Menu is unavailable.');
      await tester.tap(find.text('Other Kitchen'));
      await tester.pumpAndSettle();
      expect(controller.state.menu.single.restaurantId, _restaurant.id);
      expect(find.byType(FoodMenuScreen), findsNothing);
      expect(find.text('Menu is unavailable.'), findsOneWidget);

      final first = Completer<List<FoodMenuItem>>();
      final second = Completer<List<FoodMenuItem>>();
      remote.menuReply = (id) =>
          id == _restaurant.id ? first.future : second.future;
      await tester.tap(find.text('Kitchen'));
      await tester.tap(find.text('Other Kitchen'));
      second.complete([_menuItem(_otherRestaurant, 'Other Meal')]);
      await tester.pumpAndSettle();
      expect(find.text('Other Meal'), findsOneWidget);
      first.complete([_menuItem(_restaurant, 'Late Meal')]);
      await tester.pumpAndSettle();
      expect(find.text('Late Meal'), findsNothing);
      expect(controller.state.menu.single.restaurantId, _otherRestaurant.id);

      await controller.openRestaurant(_restaurant);
      expect(controller.state.menu.single.restaurantId, _restaurant.id);
      await tester.tap(find.byTooltip('Add one Other Meal'));
      await tester.pumpAndSettle();
      expect(find.text('Other Meal'), findsOneWidget);
      expect(find.text('Review 1 item'), findsOneWidget);
      expect(find.text('Late Meal'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'back, refresh and pending recovery cannot re-enter a held food placement',
    (tester) async {
      final remote = _Remote()
        ..fail = true
        ..pending = Completer<void>();
      final store = MemoryFoodPendingPurchaseStore();
      final controller = FoodController(
        remote: remote,
        postalCode: '600001',
        pendingStore: store,
      );
      addTearDown(controller.dispose);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: CustomerFoodScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kitchen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add one Meal'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('review-food-cart')));
      await tester.pumpAndSettle();
      final place = find.byKey(const ValueKey('place-food-order'));
      await tester.ensureVisible(place);
      await tester.tap(place);
      await tester.pump();
      expect(remote.keys, hasLength(1));
      final originalKey = remote.keys.single;
      expect((await store.read())!.idempotencyKey, originalKey);

      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(FoodMenuScreen), findsOneWidget);
      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pump();
      expect(controller.submitting, isTrue);
      expect(remote.restaurantReads, 1);
      await tester.tap(find.byKey(const ValueKey('recover-food-purchase')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.widget<FilledButton>(place).onPressed, isNull);
      expect(remote.keys, [originalKey]);
      expect((await store.read())!.idempotencyKey, originalKey);

      remote.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Food order tracking'), findsNothing);
      expect((await store.read())!.idempotencyKey, originalKey);
      expect(tester.widget<FilledButton>(place).onPressed, isNotNull);
      remote.fail = false;
      await tester.ensureVisible(place);
      await tester.tap(place);
      await tester.pumpAndSettle();
      expect(remote.keys, [originalKey, originalKey]);
      expect(await store.read(), isNull);
      expect(find.text('Food order tracking'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('a late discovery read cannot release the placement lock', () async {
    final remote = _Remote();
    final controller = FoodController(remote: remote, postalCode: '600001');
    addTearDown(controller.dispose);
    await controller.loadRestaurants();
    final cart = (await controller.quote(_restaurant, const [
      FoodCartLineRequest(menuItemId: 'meal', quantity: 1),
    ]))!;
    final discovery = Completer<List<FoodRestaurant>>();
    remote.restaurantReply = discovery;
    final reading = controller.loadRestaurants();
    await Future<void>.delayed(Duration.zero);
    expect(remote.restaurantReads, 2);

    remote.pending = Completer<void>();
    final placing = controller.place(
      paymentMethod: 'RAZORPAY',
      expectedCart: cart,
    );
    await Future<void>.delayed(Duration.zero);
    expect(remote.keys, hasLength(1));
    discovery.complete(const []);
    await reading;
    expect(controller.state.status, FoodExperienceStatus.submitting);
    expect(controller.state.restaurants.single.id, _restaurant.id);
    expect(
      await controller.place(paymentMethod: 'RAZORPAY', expectedCart: cart),
      isNull,
    );
    expect(remote.keys, hasLength(1));
    remote.pending!.complete();
    expect((await placing)!.id, 'food-order');
  });

  testWidgets('a stale Food checkout cannot place a newer cart revision', (
    tester,
  ) async {
    final remote = _Remote();
    final store = MemoryFoodPendingPurchaseStore();
    final controller = FoodController(
      remote: remote,
      postalCode: '600001',
      pendingStore: store,
    );
    addTearDown(controller.dispose);
    await controller.loadRestaurants();
    const lines = [FoodCartLineRequest(menuItemId: 'meal', quantity: 1)];
    final displayed = (await controller.quote(_restaurant, lines))!;
    await tester.pumpWidget(
      MaterialApp(
        home: FoodCheckoutScreen(controller: controller, cart: displayed),
      ),
    );
    final place = find.byKey(const ValueKey('place-food-order'));
    final previousTap = tester.widget<FilledButton>(place).onPressed!;
    remote.cartRevision++;
    final current = (await controller.quote(_restaurant, lines))!;
    expect(current.id, displayed.id);
    expect(current.revision, isNot(displayed.revision));
    previousTap();
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(place).onPressed, isNull);
    expect(find.textContaining('This cart has changed'), findsOneWidget);
    expect(
      await controller.place(
        paymentMethod: 'RAZORPAY',
        expectedCart: displayed,
      ),
      isNull,
    );
    expect(remote.keys, isEmpty);
    expect(await store.read(), isNull);
    expect(find.text('Food order tracking'), findsNothing);
  });

  testWidgets('an acknowledged order does not navigate over a newer route', (
    tester,
  ) async {
    final remote = _Remote()..pending = Completer<void>();
    final controller = FoodController(remote: remote, postalCode: '600001');
    addTearDown(controller.dispose);
    await controller.loadRestaurants();
    final cart = (await controller.quote(_restaurant, const [
      FoodCartLineRequest(menuItemId: 'meal', quantity: 1),
    ]))!;
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: FoodCheckoutScreen(controller: controller, cart: cart),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('place-food-order')));
    await tester.pump();
    expect(remote.keys, hasLength(1));
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('New foreground route')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    remote.pending!.complete();
    await tester.pumpAndSettle();
    expect(controller.state.activeOrder?.id, 'food-order');
    expect(find.text('New foreground route'), findsOneWidget);
    expect(find.text('Food order tracking'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test(
    'ambiguous food order retries preserve key and concurrent taps submit once',
    () async {
      final remote = _Remote()..fail = true;
      final controller = FoodController(remote: remote, postalCode: '600001');
      await controller.loadRestaurants();
      await controller.quote(_restaurant, const [
        FoodCartLineRequest(menuItemId: 'meal', quantity: 1),
      ]);
      expect(await controller.place(paymentMethod: 'RAZORPAY'), isNull);
      remote.fail = false;
      remote.pending = Completer<void>();
      final retry = controller.place(paymentMethod: 'RAZORPAY');
      expect(await controller.place(paymentMethod: 'RAZORPAY'), isNull);
      // Recovery persists the original command before the repeated POST.
      await Future<void>.delayed(Duration.zero);
      expect(remote.keys, hasLength(2));
      expect(remote.keys[0], remote.keys[1]);
      remote.pending!.complete();
      expect((await retry)!.paymentPending, isTrue);
      await controller.place(paymentMethod: 'RAZORPAY');
      expect(remote.keys, hasLength(2));
      controller.dispose();
    },
  );

  testWidgets(
    'a restarted Food screen resumes an acknowledged order without location or a journal',
    (tester) async {
      final target = FoodOrder.fromJson(_order(providerOrderId: 'stale-list'));
      final unrelated = FoodOrder.fromJson(_order(id: 'unrelated-order'));
      final remote = _Remote()..historyOrders = [target, unrelated];
      final first = Completer<FoodOrder>();
      final tapped = Completer<FoodOrder>();
      remote.orderReply = (id) {
        expect(id, target.id);
        return switch (remote.orderReads.length) {
          1 => first.future,
          2 => tapped.future,
          _ => Future.value(
            FoodOrder.fromJson(_order(captured: true, revision: 3)),
          ),
        };
      };
      final store = MemoryFoodPendingPurchaseStore();
      final controller = FoodController(remote: remote, pendingStore: store);
      addTearDown(controller.dispose);
      final launcher = _Launcher();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerFoodScreen(
            controller: controller,
            paymentLauncher: launcher,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(await store.read(), isNull);
      expect(remote.restaurantReads, 0);
      expect(find.byKey(const ValueKey('food-pending-recovery')), findsNothing);
      expect(
        find.textContaining('Select a serviceable delivery location'),
        findsOneWidget,
      );
      await tester.tap(find.text('Resume order ${target.id}'));
      await tester.pumpAndSettle();
      final payment = find.byKey(const ValueKey('continue-food-payment'));
      expect(find.text('Order ${target.id}'), findsOneWidget);
      expect(find.text('Order ${unrelated.id}'), findsNothing);
      expect(payment, findsNothing);
      first.complete(
        FoodOrder.fromJson(
          _order(revision: 2, providerOrderId: 'fresh-before-tap'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(payment);
      await tester.pump();
      expect(launcher.calls, 0);
      tapped.complete(
        FoodOrder.fromJson(
          _order(revision: 2, providerOrderId: 'fresh-at-tap'),
        ),
      );
      await tester.pumpAndSettle();
      expect(launcher.providerOrders, ['fresh-at-tap']);
      expect(remote.orderReads, [target.id, target.id, target.id]);
      expect(remote.keys, isEmpty);
      expect(await store.read(), isNull);
      expect(find.text('PENDING RESTAURANT'), findsOneWidget);
      expect(payment, findsNothing);
    },
  );

  testWidgets('old food history action cannot cross a controller change', (
    tester,
  ) async {
    final firstRemote = _Remote()
      ..historyOrders = [FoodOrder.fromJson(_order())];
    final secondRemote = _Remote();
    final first = FoodController(remote: firstRemote);
    final second = FoodController(remote: secondRemote);
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await tester.pumpWidget(
      MaterialApp(home: CustomerFoodScreen(controller: first)),
    );
    await tester.pumpAndSettle();
    final tile = find.ancestor(
      of: find.text('Resume order food-order'),
      matching: find.byType(ListTile),
    );
    final priorAction = tester.widget<ListTile>(tile).onTap!;
    await tester.pumpWidget(
      MaterialApp(home: CustomerFoodScreen(controller: second)),
    );
    await tester.pumpAndSettle();
    priorAction();
    await tester.pumpAndSettle();
    expect(find.byType(FoodOrderTrackingScreen), findsNothing);
    expect(firstRemote.orderReads, isEmpty);
    expect(secondRemote.orderReads, isEmpty);
  });

  test(
    'same-order reads preserve the highest exact revision and reject another ID',
    () async {
      final remote = _Remote();
      final controller = FoodController(remote: remote);
      addTearDown(controller.dispose);
      final first = Completer<FoodOrder>();
      final second = Completer<FoodOrder>();
      remote.orderReply = (id) =>
          remote.orderReads.length == 1 ? first.future : second.future;
      final older = controller.refreshOrder('food-order', minimumRevision: 1);
      final newer = controller.refreshOrder('food-order', minimumRevision: 1);
      second.complete(FoodOrder.fromJson(_order(captured: true, revision: 4)));
      expect((await newer)?.revision, 4);
      first.complete(FoodOrder.fromJson(_order(revision: 2)));
      expect(await older, isNull);
      remote.orderReply = (id) async => FoodOrder.fromJson(_order(revision: 3));
      expect(
        await controller.refreshOrder('food-order', minimumRevision: 1),
        isNull,
      );
      remote.orderReply = (id) async =>
          FoodOrder.fromJson(_order(id: 'wrong', revision: 6));
      expect(
        await controller.refreshOrder('food-order', minimumRevision: 1),
        isNull,
      );
      expect(controller.orderById('wrong'), isNull);
      expect(controller.orderById('food-order')?.revision, 4);
    },
  );

  testWidgets(
    'native checkout return requires authoritative capture before restaurant release',
    (tester) async {
      final remote = _Remote();
      final controller = FoodController(remote: remote, postalCode: '600001');
      await controller.loadRestaurants();
      await controller.quote(_restaurant, const [
        FoodCartLineRequest(menuItemId: 'meal', quantity: 1),
      ]);
      final order = (await controller.place(paymentMethod: 'RAZORPAY'))!;
      final launcher = _Launcher();
      await tester.pumpWidget(
        MaterialApp(
          home: FoodOrderTrackingScreen(
            controller: controller,
            order: order,
            paymentLauncher: launcher,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('continue-food-payment')));
      await tester.pumpAndSettle();
      expect(launcher.calls, 1);
      expect(controller.state.activeOrder!.status, 'PENDING_PAYMENT');
      expect(find.text('PENDING PAYMENT'), findsOneWidget);
      remote.captured = true;
      await controller.refreshActiveOrder();
      await tester.pumpAndSettle();
      expect(find.text('PENDING RESTAURANT'), findsOneWidget);
      expect(find.byKey(const ValueKey('continue-food-payment')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}

final class _Launcher implements PaymentProviderLauncher {
  int calls = 0;
  final providerOrders = <String>[];
  @override
  Future<void> launch(CustomerPayment payment) async {
    calls++;
    expect(payment.clientHandoff!.isValid, isTrue);
    providerOrders.add(payment.clientHandoff!.providerOrderId!);
  }
}

final class _Remote implements FoodRemote, FoodCommandRemote {
  bool fail = false, captured = false;
  Completer<void>? pending;
  Completer<List<FoodRestaurant>>? restaurantReply;
  List<FoodRestaurant> availableRestaurants = [_restaurant];
  Future<List<FoodMenuItem>> Function(String)? menuReply;
  Future<FoodOrder> Function(String)? orderReply;
  List<FoodOrder> historyOrders = [];
  int restaurantReads = 0;
  int cartRevision = 1;
  final keys = <String>[];
  final orderReads = <String>[];
  @override
  Future<List<FoodRestaurant>> restaurants(String postalCode) async {
    restaurantReads++;
    if (restaurantReply case final reply?) return reply.future;
    return availableRestaurants;
  }

  @override
  Future<List<FoodMenuItem>> menu(String restaurantId) async =>
      menuReply?.call(restaurantId) ??
      const [
        FoodMenuItem(
          id: 'meal',
          restaurantId: 'kitchen',
          name: 'Meal',
          description: 'Synthetic meal',
          category: 'MAINS',
          vegetarian: true,
          basePrice: CatalogMoney(amountMinor: 10000, currency: 'INR'),
          available: true,
          optionGroups: [],
        ),
      ];
  @override
  Future<FoodCart> priceCart({
    required String restaurantId,
    required String postalCode,
    required List<FoodCartLineRequest> lines,
  }) async => FoodCart(
    id: 'cart',
    revision: cartRevision,
    restaurant: _restaurant,
    lines: const [
      {'name': 'Meal', 'quantity': 1},
    ],
    subtotal: const CatalogMoney(amountMinor: 10000, currency: 'INR'),
    deliveryFee: const CatalogMoney(amountMinor: 0, currency: 'INR'),
    tax: const CatalogMoney(amountMinor: 0, currency: 'INR'),
    total: const CatalogMoney(amountMinor: 10000, currency: 'INR'),
    pricingVersion: 'v1',
    expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 20)),
  );
  @override
  Future<FoodOrder> placeOrder(String cartId, String paymentMethod) =>
      throw StateError('Revision-safe command interface required.');
  @override
  Future<FoodOrder> placeOrderWithKey(
    String cartId,
    String paymentMethod,
    String key,
  ) async {
    keys.add(key);
    await pending?.future;
    if (fail) throw const ApiTransportFailure(correlationId: 'food-ambiguous');
    return FoodOrder.fromJson(_order(captured: captured));
  }

  @override
  Future<FoodOrder> order(String id) async {
    orderReads.add(id);
    if (orderReply case final reply?) return reply(id);
    return FoodOrder.fromJson(_order(captured: captured, id: id));
  }

  @override
  Future<List<FoodOrder>> orders() async => historyOrders;
}

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'test-token';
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
