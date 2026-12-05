import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'catalog.dart';
import 'food_tender.dart';
import 'food_pending.dart';
import 'transactions.dart';

export 'food_tender.dart';

enum FoodExperienceStatus { idle, loading, ready, submitting, failure, offline }

final class FoodRestaurant {
  const FoodRestaurant({
    required this.id,
    required this.name,
    required this.cuisine,
    required this.rating,
    required this.verified,
    required this.open,
    required this.preparationMinutes,
    required this.deliveryFee,
    required this.minimumOrder,
  });

  factory FoodRestaurant.fromJson(Object? value) {
    final json = _object(value, 'restaurant');
    final rating = _number(json, 'rating');
    if (rating < 0 || rating > 5) {
      throw const FormatException('Restaurant rating is invalid.');
    }
    return FoodRestaurant(
      id: _string(json, 'id'),
      name: _string(json, 'name'),
      cuisine: _strings(json, 'cuisine'),
      rating: rating,
      verified: _boolean(json, 'verified'),
      open: _boolean(json, 'open'),
      preparationMinutes: _integer(json, 'preparation_minutes'),
      deliveryFee: CatalogMoney.fromJson(json['delivery_fee']),
      minimumOrder: CatalogMoney.fromJson(json['minimum_order']),
    );
  }

  final String id;
  final String name;
  final List<String> cuisine;
  final double rating;
  final bool verified;
  final bool open;
  final int preparationMinutes;
  final CatalogMoney deliveryFee;
  final CatalogMoney minimumOrder;
}

final class FoodOption {
  const FoodOption({
    required this.id,
    required this.name,
    required this.priceDelta,
    required this.available,
  });

  factory FoodOption.fromJson(Object? value) {
    final json = _object(value, 'food option');
    return FoodOption(
      id: _string(json, 'id'),
      name: _string(json, 'name'),
      priceDelta: CatalogMoney.fromJson(json['price_delta']),
      available: _boolean(json, 'available'),
    );
  }

  final String id;
  final String name;
  final CatalogMoney priceDelta;
  final bool available;
}

final class FoodOptionGroup {
  const FoodOptionGroup({
    required this.id,
    required this.name,
    required this.minimum,
    required this.maximum,
    required this.options,
  });

  factory FoodOptionGroup.fromJson(Object? value) {
    final json = _object(value, 'food option group');
    final minimum = _integer(json, 'minimum');
    final maximum = _integer(json, 'maximum');
    if (minimum < 0 || maximum < minimum) {
      throw const FormatException('Food option constraints are invalid.');
    }
    return FoodOptionGroup(
      id: _string(json, 'id'),
      name: _string(json, 'name'),
      minimum: minimum,
      maximum: maximum,
      options: List.unmodifiable(
        _list(json, 'options').map(FoodOption.fromJson),
      ),
    );
  }

  final String id;
  final String name;
  final int minimum;
  final int maximum;
  final List<FoodOption> options;
}

final class FoodMenuItem {
  const FoodMenuItem({
    required this.id,
    required this.restaurantId,
    required this.name,
    required this.description,
    required this.category,
    required this.vegetarian,
    required this.basePrice,
    required this.available,
    required this.optionGroups,
  });

  factory FoodMenuItem.fromJson(Object? value) {
    final json = _object(value, 'menu item');
    return FoodMenuItem(
      id: _string(json, 'id'),
      restaurantId: _string(json, 'restaurant_id'),
      name: _string(json, 'name'),
      description: _string(json, 'description'),
      category: _string(json, 'category'),
      vegetarian: _boolean(json, 'vegetarian'),
      basePrice: CatalogMoney.fromJson(json['base_price']),
      available: _boolean(json, 'available'),
      optionGroups: List.unmodifiable(
        _list(json, 'option_groups').map(FoodOptionGroup.fromJson),
      ),
    );
  }

  final String id;
  final String restaurantId;
  final String name;
  final String description;
  final String category;
  final bool vegetarian;
  final CatalogMoney basePrice;
  final bool available;
  final List<FoodOptionGroup> optionGroups;
}

final class FoodCartLineRequest {
  const FoodCartLineRequest({
    required this.menuItemId,
    required this.quantity,
    this.optionIds = const [],
    this.note = '',
  });

  final String menuItemId;
  final int quantity;
  final List<String> optionIds;
  final String note;

  Map<String, Object?> toJson() => {
    'menu_item_id': menuItemId,
    'quantity': quantity,
    'option_ids': optionIds,
    if (note.trim().isNotEmpty) 'note': note.trim(),
  };
}

final class FoodCart {
  const FoodCart({
    required this.id,
    required this.revision,
    required this.restaurant,
    required this.lines,
    required this.subtotal,
    required this.deliveryFee,
    required this.tax,
    required this.total,
    required this.pricingVersion,
    required this.expiresAt,
    this.tenderReviewAvailable = false,
  });

  factory FoodCart.fromJson(Object? value) {
    final json = _object(value, 'food cart');
    final expiresAt = _instant(json, 'expires_at');
    final lines = _list(json, 'lines');
    if (lines.isEmpty) throw const FormatException('Food cart is empty.');
    return FoodCart(
      id: _string(json, 'id'),
      revision: _integer(json, 'revision'),
      restaurant: FoodRestaurant.fromJson(json['restaurant']),
      lines: List.unmodifiable(lines.cast<Map<String, Object?>>()),
      subtotal: CatalogMoney.fromJson(json['subtotal']),
      deliveryFee: CatalogMoney.fromJson(json['delivery_fee']),
      tax: CatalogMoney.fromJson(json['tax']),
      total: CatalogMoney.fromJson(json['total']),
      pricingVersion: _string(json, 'pricing_version'),
      expiresAt: expiresAt,
      tenderReviewAvailable: json['tender_review_available'] == true,
    );
  }

  final String id;
  final int revision;
  final FoodRestaurant restaurant;
  final List<Map<String, Object?>> lines;
  final CatalogMoney subtotal;
  final CatalogMoney deliveryFee;
  final CatalogMoney tax;
  final CatalogMoney total;
  final String pricingVersion;
  final DateTime expiresAt;
  final bool tenderReviewAvailable;

  bool expiredAt(DateTime now) => !expiresAt.isAfter(now.toUtc());
}

final class FoodOrder {
  const FoodOrder({
    required this.id,
    required this.revision,
    required this.restaurantId,
    required this.status,
    required this.total,
    required this.paymentStatus,
    required this.refundState,
    required this.pricingVersion,
    required this.acceptBy,
    required this.allowedActions,
    required this.timeline,
    this.paymentReference = '',
    this.paymentMethod = 'WALLET',
    this.clientHandoff,
    this.updatedAt,
    this.tender,
  });

  factory FoodOrder.fromJson(Object? value) {
    final json = _object(value, 'food order');
    final payment = _object(json['payment'], 'food payment');
    final total = CatalogMoney.fromJson(json['total']);
    final tender = json['tender'] == null
        ? null
        : FoodTenderSummary.fromJson(json['tender'], total);
    if (tender != null &&
        payment['method'] !=
            (tender.externalDue.amountMinor == 0
                ? 'WALLET'
                : total.currency == 'INR'
                ? 'RAZORPAY'
                : 'PAYSTACK')) {
      throw const FormatException(
        'Food payment method does not match the breakdown.',
      );
    }
    return FoodOrder(
      id: _string(json, 'id'),
      revision: _integer(json, 'revision'),
      restaurantId: _string(json, 'restaurant_id'),
      status: _string(json, 'status'),
      total: total,
      paymentStatus: _string(payment, 'status'),
      refundState: payment['refund_state'] as String? ?? '',
      pricingVersion: _string(json, 'pricing_version'),
      acceptBy: _instant(json, 'accept_by'),
      allowedActions: Set.unmodifiable(_strings(json, 'allowed_actions')),
      timeline: List.unmodifiable(_list(json, 'timeline')),
      paymentReference: _string(payment, 'reference'),
      paymentMethod: _string(payment, 'method'),
      clientHandoff: payment['client_handoff'] == null
          ? null
          : PaymentClientHandoff.fromJson(payment['client_handoff']),
      updatedAt: _instant(json, 'updated_at'),
      tender: tender,
    );
  }

  final String id;
  final int revision;
  final String restaurantId;
  final String status;
  final CatalogMoney total;
  final String paymentStatus;
  final String refundState;
  final String pricingVersion;
  final DateTime acceptBy;
  final Set<String> allowedActions;
  final List<Object?> timeline;
  final String paymentReference;
  final String paymentMethod;
  final PaymentClientHandoff? clientHandoff;
  final DateTime? updatedAt;
  final FoodTenderSummary? tender;

  bool get paymentPending => status == 'PENDING_PAYMENT';
  CustomerPayment? get providerPayment {
    final method = switch (paymentMethod) {
      'RAZORPAY' => CustomerPaymentMethod.razorpay,
      'PAYSTACK' => CustomerPaymentMethod.paystack,
      _ => null,
    };
    if (!paymentPending ||
        paymentReference.isEmpty ||
        clientHandoff == null ||
        method == null ||
        updatedAt == null) {
      return null;
    }
    return CustomerPayment(
      id: paymentReference,
      orderReference: id,
      method: method,
      status: paymentStatus,
      amount: tender?.externalDue ?? total,
      allowedActions: const {},
      updatedAt: updatedAt!,
      clientHandoff: clientHandoff,
    );
  }

  bool get isRefunded => refundState == 'REFUNDED';
}

abstract interface class FoodRemote {
  Future<List<FoodRestaurant>> restaurants(String postalCode);
  Future<List<FoodMenuItem>> menu(String restaurantId);
  Future<FoodCart> priceCart({
    required String restaurantId,
    required String postalCode,
    required List<FoodCartLineRequest> lines,
  });
  Future<FoodOrder> placeOrder(String cartId, String paymentMethod);
  Future<List<FoodOrder>> orders();
  Future<FoodOrder> order(String id);
}

abstract interface class FoodCommandRemote {
  Future<FoodOrder> placeOrderWithKey(
    String cartId,
    String paymentMethod,
    String key,
  );
}

abstract interface class ReviewedFoodRemote {
  Future<FoodTenderQuote> tenderQuote(
    String cartId, {
    required int walletPoints,
    required int cashWalletMinor,
  });
  Future<FoodOrder> placeReviewedOrder(
    String cartId,
    FoodTenderQuote quote,
    String key,
  );
}

final class FoodApi
    implements FoodRemote, FoodCommandRemote, ReviewedFoodRemote {
  FoodApi(this._client);
  final ApiClient _client;
  String? _menuPostalCode;

  @override
  Future<List<FoodRestaurant>> restaurants(String postalCode) async {
    final response = await _client.send(
      ApiRequest.get(
        operation: 'food.list_restaurants',
        path: '/v1/restaurants',
        query: {
          'postal_code': [postalCode],
        },
      ),
      (json) => _decodeWrappedList(json, 'items', FoodRestaurant.fromJson),
    );
    _menuPostalCode = postalCode;
    return response.value;
  }

  @override
  Future<List<FoodMenuItem>> menu(String restaurantId) async {
    final postalCode = _menuPostalCode;
    if (postalCode == null) {
      throw StateError('Select a delivery location before opening the menu.');
    }
    return _menuAtPostalCode(restaurantId, postalCode);
  }

  Future<List<FoodMenuItem>> _menuAtPostalCode(
    String restaurantId,
    String postalCode,
  ) async {
    final response = await _client.send(
      ApiRequest.get(
        operation: 'food.get_menu',
        path: '/v1/restaurants/${Uri.encodeComponent(restaurantId)}/menu',
        query: {
          'postal_code': [postalCode],
        },
      ),
      (json) => _decodeWrappedList(json, 'items', FoodMenuItem.fromJson),
    );
    return response.value;
  }

  @override
  Future<FoodCart> priceCart({
    required String restaurantId,
    required String postalCode,
    required List<FoodCartLineRequest> lines,
  }) async {
    final response = await _client.send(
      ApiRequest.command(
        operation: 'food.price_cart',
        method: 'POST',
        path: '/v1/food-carts',
        body: {
          'restaurant_id': restaurantId,
          'postal_code': postalCode,
          'lines': lines.map((line) => line.toJson()).toList(),
        },
      ),
      FoodCart.fromJson,
    );
    return response.value;
  }

  @override
  Future<FoodOrder> placeOrder(String cartId, String paymentMethod) =>
      placeOrderWithKey(cartId, paymentMethod, IdempotencyKey.generate());

  @override
  Future<FoodOrder> placeOrderWithKey(
    String cartId,
    String paymentMethod,
    String key,
  ) async {
    final response = await _client.send(
      ApiRequest.command(
        operation: 'food.create_order',
        method: 'POST',
        path: '/v1/food-orders',
        idempotencyKey: key,
        body: {'cart_id': cartId, 'payment_method': paymentMethod},
      ),
      FoodOrder.fromJson,
    );
    return response.value;
  }

  @override
  Future<FoodTenderQuote> tenderQuote(
    String cartId, {
    required int walletPoints,
    required int cashWalletMinor,
  }) async {
    final response = await _client.send(
      ApiRequest.command(
        operation: 'food.review_tender',
        method: 'POST',
        path: '/v1/food-carts/${Uri.encodeComponent(cartId)}/tender-quote',
        idempotencyKey: IdempotencyKey.generate(),
        body: {
          'wallet_points': walletPoints,
          'cash_wallet_minor': cashWalletMinor,
        },
      ),
      FoodTenderQuote.fromJson,
    );
    return response.value;
  }

  @override
  Future<FoodOrder> placeReviewedOrder(
    String cartId,
    FoodTenderQuote quote,
    String key,
  ) async {
    final response = await _client.send(
      ApiRequest.command(
        operation: 'food.create_order',
        method: 'POST',
        path: '/v1/food-orders',
        idempotencyKey: key,
        body: {
          'cart_id': cartId,
          'payment_method': quote.paymentMethod,
          'cart_revision': quote.sourceRevision,
          'wallet_points': quote.summary.walletPoints,
          'cash_wallet_minor': quote.summary.cashWalletApplied.amountMinor,
          'tender_fingerprint': quote.fingerprint,
        },
      ),
      FoodOrder.fromJson,
    );
    return response.value;
  }

  @override
  Future<List<FoodOrder>> orders() async {
    final response = await _client.send(
      ApiRequest.get(operation: 'food.list_orders', path: '/v1/food-orders'),
      (json) => _decodeWrappedList(json, 'items', FoodOrder.fromJson),
    );
    return response.value;
  }

  @override
  Future<FoodOrder> order(String id) async {
    final response = await _client.send(
      ApiRequest.get(
        operation: 'food.get_order',
        path: '/v1/food-orders/${Uri.encodeComponent(id)}',
      ),
      FoodOrder.fromJson,
    );
    return response.value;
  }
}

final class FoodExperienceState {
  const FoodExperienceState({
    this.status = FoodExperienceStatus.idle,
    this.restaurants = const [],
    this.menu = const [],
    this.orders = const [],
    this.cart,
    this.activeOrder,
    this.message,
  });

  final FoodExperienceStatus status;
  final List<FoodRestaurant> restaurants;
  final List<FoodMenuItem> menu;
  final List<FoodOrder> orders;
  final FoodCart? cart;
  final FoodOrder? activeOrder;
  final String? message;

  FoodExperienceState copyWith({
    FoodExperienceStatus? status,
    List<FoodRestaurant>? restaurants,
    List<FoodMenuItem>? menu,
    List<FoodOrder>? orders,
    FoodCart? cart,
    FoodOrder? activeOrder,
    String? message,
    bool clearMessage = false,
  }) => FoodExperienceState(
    status: status ?? this.status,
    restaurants: restaurants ?? this.restaurants,
    menu: menu ?? this.menu,
    orders: orders ?? this.orders,
    cart: cart ?? this.cart,
    activeOrder: activeOrder ?? this.activeOrder,
    message: clearMessage ? null : message ?? this.message,
  );
}

final class FoodController extends ChangeNotifier {
  FoodController({
    required FoodRemote remote,
    String postalCode = '',
    String? Function()? postalCodeProvider,
    FoodPendingPurchaseStore? pendingStore,
  }) : _pendingStore = pendingStore ?? MemoryFoodPendingPurchaseStore(),
       _remote = remote,
       _postalCodeProvider = postalCodeProvider ?? (() => postalCode);

  final FoodPendingPurchaseStore _pendingStore;
  FoodPendingPurchase? _pendingPurchase;
  bool _pendingLoaded = false;
  Future<void>? _pendingLoad;
  final FoodRemote _remote;
  final String? Function() _postalCodeProvider;
  String get postalCode => _postalCodeProvider()?.trim() ?? '';
  String? _cartPostalCode;
  String? _discoveryPostalCode;
  (String, int)? _placedCartRevision;
  final Map<String, String> _orderKeys = {};
  FoodTenderQuote? _tenderQuote;
  FoodTenderQuote? _pendingTender;
  FoodCart? _pendingTenderCart;
  String? _tenderCartId;
  bool get supportsReviewedTender =>
      _remote is ReviewedFoodRemote &&
      (_pendingPurchase != null
          ? _pendingPurchase!.quote != null
          : (_pendingTender != null ||
                (_state.cart?.tenderReviewAvailable ?? false)));
  FoodTenderQuote? get tenderQuote => _pendingTender ?? _tenderQuote;
  bool get recoveringTender =>
      _pendingPurchase != null || _pendingTender != null;
  FoodCart? get pendingPurchaseCart => _pendingTenderCart;
  bool _disposed = false;
  bool _submissionInFlight = false;
  int _submissionGeneration = 0;
  int _menuRequestGeneration = 0;
  int _historyRequestGeneration = 0;
  final _orderRequests = <String, Object>{};
  bool _loadingOrderHistory = false;
  String? _orderHistoryMessage;

  bool get submitting => _submissionInFlight;
  bool get loadingOrderHistory => _loadingOrderHistory;
  String? get orderHistoryMessage => _orderHistoryMessage;

  bool isCurrentCart(FoodCart expected) {
    final current = _pendingTenderCart ?? _state.cart;
    return !_disposed &&
        current != null &&
        current.id == expected.id &&
        current.revision == expected.revision &&
        current.restaurant.id == expected.restaurant.id &&
        current.pricingVersion == expected.pricingVersion &&
        current.expiresAt.isAtSameMomentAs(expected.expiresAt) &&
        current.tenderReviewAvailable == expected.tenderReviewAvailable &&
        _sameAmount(current.subtotal, expected.subtotal) &&
        _sameAmount(current.deliveryFee, expected.deliveryFee) &&
        _sameAmount(current.tax, expected.tax) &&
        _sameAmount(current.total, expected.total);
  }

  bool _sameAmount(CatalogMoney current, CatalogMoney expected) =>
      current.amountMinor == expected.amountMinor &&
      current.currency == expected.currency;

  Future<void> restorePendingPurchase() async {
    if (_pendingLoaded) return;
    if (_pendingLoad case final loading?) return loading;
    final loading = _readPendingPurchase();
    _pendingLoad = loading;
    try {
      await loading;
    } finally {
      _pendingLoad = null;
    }
  }

  Future<void> _readPendingPurchase() async {
    final pending = await _pendingStore.read();
    if (_disposed) throw StateError('Your food session has ended.');
    if (pending != null) {
      _pendingPurchase = pending;
      _pendingTender = pending.quote;
      _pendingTenderCart = pending.cart;
      _tenderCartId = pending.cart.id;
      _cartPostalCode = pending.postalCode;
      final key = pending.quote == null
          ? '${pending.cart.id}:${pending.paymentMethod}'
          : '${pending.cart.id}:reviewed:${pending.quote!.fingerprint}';
      _orderKeys[key] = pending.idempotencyKey;
      _state = _state.copyWith(cart: pending.cart);
    }
    _pendingLoaded = true;
  }

  Future<void> _rememberPurchase(FoodPendingPurchase value) async {
    _pendingPurchase = value;
    _pendingTenderCart = value.cart;
    await _pendingStore.save(value);
    if (_disposed) throw StateError('Your food session has ended.');
  }

  Future<void> _clearPendingPurchase(FoodPendingPurchase expected) async {
    if (_disposed || !identical(_pendingPurchase, expected)) {
      throw StateError('Your original food request has changed.');
    }
    await _pendingStore.clear();
    if (_disposed) throw StateError('Your food session has ended.');
    _pendingPurchase = null;
    _pendingTender = null;
    _pendingTenderCart = null;
  }

  String _requirePostalCode() {
    final value = postalCode;
    if (!RegExp(r'^[A-Za-z0-9-]{3,12}$').hasMatch(value)) {
      throw StateError(
        'Select a serviceable delivery location before ordering food.',
      );
    }
    return value;
  }

  FoodExperienceState _state = const FoodExperienceState();
  FoodExperienceState get state => _state;

  Future<void> loadRestaurants() => _run((isCurrent) async {
    await restorePendingPurchase();
    if (!isCurrent()) return;
    final selected = _requirePostalCode();
    if (_discoveryPostalCode != selected && !recoveringTender) {
      _cartPostalCode = null;
      _state = FoodExperienceState(
        orders: _state.orders,
        activeOrder: _state.activeOrder,
      );
    }
    final values = await _remote.restaurants(selected);
    if (!isCurrent() || selected != postalCode) return;
    _discoveryPostalCode = selected;
    _state = _state.copyWith(restaurants: values);
  });

  Future<List<FoodMenuItem>?> openRestaurant(FoodRestaurant restaurant) async {
    final generation = ++_menuRequestGeneration;
    final submission = _submissionGeneration;
    final selected = postalCode;
    bool requestCurrent() =>
        !_disposed &&
        generation == _menuRequestGeneration &&
        submission == _submissionGeneration &&
        selected == postalCode;
    List<FoodMenuItem>? menu;
    await _run((isCurrent) async {
      _requirePostalCode();
      if (_discoveryPostalCode != selected) {
        throw StateError('Your delivery location changed. Reload restaurants.');
      }
      final remote = _remote;
      final values = await (remote is FoodApi
          ? remote._menuAtPostalCode(restaurant.id, selected)
          : remote.menu(restaurant.id));
      if (!isCurrent()) return;
      if (values.any((item) => item.restaurantId != restaurant.id)) {
        throw StateError('This restaurant menu could not be verified.');
      }
      menu = List.unmodifiable(values);
      _state = _state.copyWith(menu: menu);
    }, stillCurrent: requestCurrent);
    return requestCurrent() ? menu : null;
  }

  Future<FoodCart?> quote(
    FoodRestaurant restaurant,
    List<FoodCartLineRequest> lines,
  ) async {
    if (lines.isEmpty || lines.any((line) => line.quantity < 1)) return null;
    return _submit(() async {
      await restorePendingPurchase();
      if (recoveringTender) {
        throw StateError(
          'Recover your pending food order before starting another cart.',
        );
      }
      final selected = _requirePostalCode();
      if (_discoveryPostalCode != selected) {
        throw StateError('Your delivery location changed. Reload restaurants.');
      }
      final cart = await _remote.priceCart(
        restaurantId: restaurant.id,
        postalCode: selected,
        lines: lines,
      );
      if (_disposed || selected != postalCode) {
        throw StateError(
          'Your delivery location changed. Review the cart again.',
        );
      }
      _cartPostalCode = selected;
      _tenderQuote = null;
      _pendingTender = null;
      _tenderCartId = null;
      _state = _state.copyWith(cart: cart);
      return cart;
    });
  }

  void clearTenderReview() {
    if (!recoveringTender) _tenderQuote = null;
  }

  Future<FoodTenderQuote?> reviewTender({
    int walletPoints = 0,
    int cashWalletMinor = 0,
    FoodCart? expectedCart,
  }) async {
    final remote = _remote;
    final cart = _pendingTenderCart ?? _state.cart;
    if (!supportsReviewedTender ||
        remote is! ReviewedFoodRemote ||
        cart == null ||
        (expectedCart != null && !isCurrentCart(expectedCart)) ||
        recoveringTender) {
      return null;
    }
    return _submit(() async {
      await restorePendingPurchase();
      if (_disposed || !isCurrentCart(cart) || recoveringTender) {
        throw StateError('Recover your pending order before changing payment.');
      }
      _tenderQuote = null;
      _tenderCartId = null;
      if (walletPoints < 0 ||
          cashWalletMinor < 0 ||
          cart.expiredAt(DateTime.now()) ||
          _cartPostalCode != postalCode) {
        throw StateError('Review a current food cart before choosing payment.');
      }
      final quote = await (remote as ReviewedFoodRemote).tenderQuote(
        cart.id,
        walletPoints: walletPoints,
        cashWalletMinor: cashWalletMinor,
      );
      if (!isCurrentCart(cart) ||
          _cartPostalCode != postalCode ||
          quote.sourceRevision != cart.revision ||
          quote.summary.gross.amountMinor != cart.total.amountMinor ||
          quote.summary.gross.currency != cart.total.currency ||
          quote.summary.walletPoints != walletPoints ||
          quote.summary.cashWalletApplied.amountMinor != cashWalletMinor ||
          quote.expiresAt.isAfter(cart.expiresAt) ||
          quote.expiredAt(DateTime.now())) {
        throw StateError(
          'Payment details changed. Review the food cart again.',
        );
      }
      _tenderQuote = quote;
      _tenderCartId = cart.id;
      return quote;
    });
  }

  Future<FoodOrder?> place({
    String paymentMethod = 'WALLET',
    FoodCart? expectedCart,
  }) async {
    if (_disposed || _submissionInFlight) return null;
    try {
      await restorePendingPurchase();
    } catch (_) {
      if (_disposed || _submissionInFlight) return null;
      _fail(
        'Your pending food purchase needs recovery before another payment.',
      );
      _notify();
      return null;
    }
    if (_disposed ||
        _submissionInFlight ||
        (expectedCart != null && !isCurrentCart(expectedCart))) {
      return null;
    }
    final cart = _pendingTenderCart ?? _state.cart;
    if (cart != null &&
        _placedCartRevision == (cart.id, cart.revision) &&
        _state.activeOrder != null) {
      return _state.activeOrder;
    }
    if (cart == null ||
        (_cartPostalCode != postalCode && !recoveringTender) ||
        (cart.expiredAt(DateTime.now()) && !recoveringTender)) {
      _fail('The restaurant price expired. Review the cart again.');
      notifyListeners();
      return null;
    }
    return _submit(() async {
      if (supportsReviewedTender) {
        final review = _pendingTender ?? _tenderQuote;
        if (review == null ||
            _tenderCartId != cart.id ||
            (_pendingTender == null && review.expiredAt(DateTime.now()))) {
          throw StateError(
            'Review your payment breakdown before placing this order.',
          );
        }
        _pendingTender = review;
        _pendingTenderCart = cart;
        final key = _orderKeys.putIfAbsent(
          '${cart.id}:reviewed:${review.fingerprint}',
          IdempotencyKey.generate,
        );
        final attempt =
            _pendingPurchase ??
            FoodPendingPurchase(
              cart: cart,
              quote: review,
              paymentMethod: review.paymentMethod,
              idempotencyKey: key,
              postalCode: _cartPostalCode!,
            );
        await _rememberPurchase(attempt);
        FoodOrder order;
        try {
          order = await (_remote as ReviewedFoodRemote).placeReviewedOrder(
            cart.id,
            review,
            attempt.idempotencyKey,
          );
        } on ApiConflictFailure catch (failure) {
          if (failure.code == 'FOOD_TENDER_CHANGED' ||
              failure.code == 'FOOD_PLACEMENT_CANCELLED') {
            await _clearPendingPurchase(attempt);
            _tenderQuote = null;
            throw StateError(
              'Payment terms changed. Review the breakdown again.',
            );
          }
          rethrow;
        }
        if (order.restaurantId != cart.restaurant.id ||
            order.total.amountMinor != cart.total.amountMinor ||
            order.total.currency != cart.total.currency ||
            order.paymentMethod != review.paymentMethod ||
            order.tender == null ||
            !order.tender!.sameAmounts(review.summary)) {
          throw StateError(
            'The order payment needs review. Recover this same request before paying again.',
          );
        }
        await _clearPendingPurchase(attempt);
        _placedCartRevision = (cart.id, cart.revision);
        _state = _state.copyWith(
          activeOrder: order,
          orders: [
            order,
            ..._state.orders.where((item) => item.id != order.id),
          ],
        );
        return order;
      }
      final originalMethod = _pendingPurchase?.paymentMethod ?? paymentMethod;
      final key = _orderKeys.putIfAbsent(
        '${cart.id}:$originalMethod',
        IdempotencyKey.generate,
      );
      final attempt =
          _pendingPurchase ??
          FoodPendingPurchase(
            cart: cart,
            paymentMethod: originalMethod,
            idempotencyKey: key,
            postalCode: _cartPostalCode!,
          );
      await _rememberPurchase(attempt);
      final remote = _remote;
      FoodOrder order;
      try {
        order = remote is FoodCommandRemote
            ? await (remote as FoodCommandRemote).placeOrderWithKey(
                cart.id,
                originalMethod,
                attempt.idempotencyKey,
              )
            : await remote.placeOrder(cart.id, originalMethod);
      } on ApiConflictFailure catch (failure) {
        if (failure.code == 'FOOD_PLACEMENT_CANCELLED') {
          await _clearPendingPurchase(attempt);
          throw StateError(
            'Payment authorization ended. Review a new food cart.',
          );
        }
        rethrow;
      }
      if (order.restaurantId != cart.restaurant.id ||
          order.total.amountMinor != cart.total.amountMinor ||
          order.total.currency != cart.total.currency ||
          order.paymentMethod != originalMethod) {
        throw StateError(
          'The order payment needs review. Recover this same request before paying again.',
        );
      }
      await _clearPendingPurchase(attempt);
      _placedCartRevision = (cart.id, cart.revision);
      _state = _state.copyWith(
        activeOrder: order,
        orders: [order, ..._state.orders.where((item) => item.id != order.id)],
      );
      return order;
    });
  }

  Future<void> loadOrders() async {
    if (_disposed) return;
    final generation = ++_historyRequestGeneration;
    bool isCurrent() => !_disposed && generation == _historyRequestGeneration;
    _loadingOrderHistory = true;
    _orderHistoryMessage = null;
    _notify();
    try {
      final values = await _remote.orders();
      if (!isCurrent()) return;
      final current = {for (final order in _state.orders) order.id: order};
      final orders = <String, FoodOrder>{};
      for (final order in values) {
        final prior = orders[order.id] ?? current[order.id];
        orders[order.id] = prior != null && prior.revision >= order.revision
            ? prior
            : order;
      }
      final active = _state.activeOrder;
      if (active != null) orders.putIfAbsent(active.id, () => active);
      _state = _state.copyWith(orders: orders.values.toList(growable: false));
    } catch (_) {
      if (isCurrent()) {
        _orderHistoryMessage = 'Food orders could not be loaded.';
      }
    } finally {
      if (isCurrent()) {
        _loadingOrderHistory = false;
        _notify();
      }
    }
  }

  FoodOrder? orderById(String id) {
    for (final order in _state.orders) {
      if (order.id == id) return order;
    }
    return _state.activeOrder?.id == id ? _state.activeOrder : null;
  }

  Future<FoodOrder?> refreshOrder(
    String id, {
    required int minimumRevision,
  }) async {
    if (_disposed) return null;
    final request = Object();
    _orderRequests[id] = request;
    try {
      final value = await _remote.order(id);
      final current = orderById(id);
      if (_disposed ||
          !identical(_orderRequests[id], request) ||
          value.id != id ||
          value.revision < minimumRevision ||
          (current != null && value.revision < current.revision)) {
        return null;
      }
      _state = _state.copyWith(
        activeOrder: _state.activeOrder?.id == id ? value : null,
        orders: [
          if (!_state.orders.any((order) => order.id == id)) value,
          for (final order in _state.orders)
            if (order.id == id) value else order,
        ],
      );
      _notify();
      return value;
    } catch (_) {
      return null;
    } finally {
      if (identical(_orderRequests[id], request)) _orderRequests.remove(id);
    }
  }

  Future<void> refreshActiveOrder() async {
    final active = _state.activeOrder;
    if (active == null) return;
    await refreshOrder(active.id, minimumRevision: active.revision);
  }

  Future<void> _run(
    Future<void> Function(bool Function()) action, {
    bool Function()? stillCurrent,
  }) async {
    if (_disposed || _submissionInFlight) return;
    final generation = _submissionGeneration;
    bool isCurrent() =>
        !_disposed &&
        generation == _submissionGeneration &&
        (stillCurrent?.call() ?? true);
    _state = _state.copyWith(
      status: FoodExperienceStatus.loading,
      clearMessage: true,
    );
    _notify();
    try {
      await action(isCurrent);
      if (isCurrent()) {
        _state = _state.copyWith(status: FoodExperienceStatus.ready);
      }
    } on ApiTransportFailure {
      if (!isCurrent()) return;
      _state = _state.copyWith(
        status: FoodExperienceStatus.offline,
        message:
            'You appear to be offline. Saved order details remain visible.',
      );
    } on StateError catch (error) {
      if (isCurrent()) _fail(error.message.toString());
    } catch (_) {
      if (isCurrent()) _fail('Food service is unavailable. Try again.');
    } finally {
      if (isCurrent()) _notify();
    }
  }

  Future<T?> _submit<T>(Future<T> Function() action) async {
    if (_disposed || _submissionInFlight) {
      return null;
    }
    _submissionInFlight = true;
    _submissionGeneration++;
    _state = _state.copyWith(
      status: FoodExperienceStatus.submitting,
      clearMessage: true,
    );
    _notify();
    try {
      final result = await action();
      if (_disposed) return null;
      _state = _state.copyWith(status: FoodExperienceStatus.ready);
      return result;
    } on StateError catch (error) {
      if (!_disposed) _fail(error.message.toString());
      return null;
    } on ApiFailure catch (failure) {
      if (_disposed) return null;
      _fail(
        recoveringTender
            ? 'Your order is being checked. Recover the pending order before trying another payment.'
            : switch (failure.code) {
                'FOOD_POINTS_CAP' =>
                  'Use fewer reward points to stay within this restaurant’s limit.',
                'FOOD_POINTS_UNAVAILABLE' =>
                  'Reward points are unavailable here. Review a payment without points.',
                'FOOD_CASH_INSUFFICIENT' =>
                  'Your money wallet balance changed. Choose a smaller amount and review again.',
                'FOOD_TENDER_CHANGED' =>
                  'Payment details changed. Review the breakdown again.',
                _ => 'Payment details are unavailable. Try again.',
              },
      );
      return null;
    } catch (_) {
      if (!_disposed) {
        _fail('The request could not be completed safely. Try again.');
      }
      return null;
    } finally {
      _submissionInFlight = false;
      _notify();
    }
  }

  void _fail(String message) {
    _state = _state.copyWith(
      status: FoodExperienceStatus.failure,
      message: message,
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _orderKeys.clear();
    super.dispose();
  }
}

Map<String, Object?> _object(Object? value, String label) {
  if (value is! Map<String, Object?>) {
    throw FormatException('$label contract is invalid.');
  }
  return value;
}

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('$key is invalid.');
  }
  return value;
}

int _integer(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int) throw FormatException('$key is invalid.');
  return value;
}

double _number(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! num) throw FormatException('$key is invalid.');
  return value.toDouble();
}

bool _boolean(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! bool) throw FormatException('$key is invalid.');
  return value;
}

List<Object?> _list(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! List<Object?>) throw FormatException('$key is invalid.');
  return value;
}

List<String> _strings(Map<String, Object?> json, String key) =>
    List.unmodifiable(_list(json, key).cast<String>());

DateTime _instant(Map<String, Object?> json, String key) {
  final value = DateTime.tryParse(_string(json, key));
  if (value == null) throw FormatException('$key is invalid.');
  return value.toUtc();
}

List<T> _decodeList<T>(Object? value, T Function(Object?) decode) {
  if (value is! List<Object?>) throw const FormatException('List is invalid.');
  return List.unmodifiable(value.map(decode));
}

List<T> _decodeWrappedList<T>(
  Object? value,
  String key,
  T Function(Object?) decode,
) => _decodeList(_object(value, 'list response')[key], decode);
