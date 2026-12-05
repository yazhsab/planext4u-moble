import 'package:planext4u_storage/planext4u_storage.dart';

import 'food.dart';
import 'catalog.dart';

/// Original consent for a request whose server outcome may be unknown.
/// Its expiry prevents new authorization; it never deletes pending recovery.
final class FoodPendingPurchase {
  const FoodPendingPurchase({
    required this.cart,
    this.quote,
    required this.paymentMethod,
    required this.idempotencyKey,
    required this.postalCode,
  });

  factory FoodPendingPurchase.fromJson(Object? value) {
    if (value is! Map<String, Object?> || value['schema'] != 1) {
      throw const FormatException('Pending food purchase is invalid.');
    }
    final cart = FoodCart.fromJson(value['cart']);
    final quote = value['quote'] == null
        ? null
        : FoodTenderQuote.fromJson(value['quote']);
    final method = value['payment_method'];
    final key = value['idempotency_key'];
    final postal = value['postal_code'];
    if (key is! String ||
        !RegExp(r'^[a-zA-Z0-9._-]{16,128}$').hasMatch(key) ||
        postal is! String ||
        !RegExp(r'^[A-Za-z0-9-]{3,12}$').hasMatch(postal) ||
        method is! String ||
        !{'WALLET', 'RAZORPAY', 'PAYSTACK'}.contains(method) ||
        (quote != null &&
            (quote.sourceRevision != cart.revision ||
                quote.summary.gross.amountMinor != cart.total.amountMinor ||
                quote.summary.gross.currency != cart.total.currency ||
                quote.paymentMethod != method ||
                quote.expiresAt.isAfter(cart.expiresAt)))) {
      throw const FormatException('Pending food consent does not match.');
    }
    return FoodPendingPurchase(
      cart: cart,
      quote: quote,
      paymentMethod: method,
      idempotencyKey: key,
      postalCode: postal,
    );
  }

  final FoodCart cart;
  final FoodTenderQuote? quote;
  final String paymentMethod;
  final String idempotencyKey;
  final String postalCode;

  Map<String, Object?> toJson() {
    Map<String, Object?> money(CatalogMoney m) => {
      'amount_minor': m.amountMinor,
      'currency': m.currency,
    };
    final restaurant = cart.restaurant;
    final review = quote;
    return {
      'schema': 1,
      'idempotency_key': idempotencyKey,
      'postal_code': postalCode,
      'payment_method': paymentMethod,
      'cart': {
        'id': cart.id,
        'revision': cart.revision,
        'lines': cart.lines,
        'restaurant': {
          'id': restaurant.id,
          'name': restaurant.name,
          'cuisine': restaurant.cuisine,
          'rating': restaurant.rating,
          'verified': restaurant.verified,
          'open': restaurant.open,
          'preparation_minutes': restaurant.preparationMinutes,
          'delivery_fee': money(restaurant.deliveryFee),
          'minimum_order': money(restaurant.minimumOrder),
        },
        'subtotal': money(cart.subtotal),
        'delivery_fee': money(cart.deliveryFee),
        'tax': money(cart.tax),
        'total': money(cart.total),
        'pricing_version': cart.pricingVersion,
        'expires_at': cart.expiresAt.toUtc().toIso8601String(),
        'tender_review_available': quote != null,
      },
      'quote': review == null
          ? null
          : {
              'fingerprint': review.fingerprint,
              'source_revision': review.sourceRevision,
              'gross': money(review.summary.gross),
              'wallet_points': review.summary.walletPoints,
              'wallet_applied': money(review.summary.walletApplied),
              'cash_wallet_applied': money(review.summary.cashWalletApplied),
              'external_due': money(review.summary.externalDue),
              'payment_method': review.paymentMethod,
              'expires_at': review.expiresAt.toUtc().toIso8601String(),
            },
    };
  }
}

abstract interface class FoodPendingPurchaseStore {
  Future<FoodPendingPurchase?> read();
  Future<void> save(FoodPendingPurchase value);
  Future<void> clear();
  Future<void> closeAndPurge();
}

final class MemoryFoodPendingPurchaseStore implements FoodPendingPurchaseStore {
  FoodPendingPurchase? _value;
  bool _closed = false;
  @override
  Future<FoodPendingPurchase?> read() async {
    if (_closed) throw StateError('Food recovery session has ended.');
    return _value;
  }

  @override
  Future<void> save(FoodPendingPurchase value) async {
    if (_closed) throw StateError('Food recovery session has ended.');
    _value = FoodPendingPurchase.fromJson(value.toJson());
  }

  @override
  Future<void> clear() async {
    if (_closed) throw StateError('Food recovery session has ended.');
    _value = null;
  }

  @override
  Future<void> closeAndPurge() async {
    _closed = true;
    _value = null;
  }
}

/// Bind to the authenticated session, never to an editable profile or preference.
/// The provided record store must use platform encryption and scoped namespaces.
final class EncryptedFoodPendingPurchaseStore
    implements FoodPendingPurchaseStore {
  EncryptedFoodPendingPurchaseStore(
    this._records, {
    required this.tenantId,
    required this.country,
    required this.customerId,
  }) {
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    );
    if (!uuid.hasMatch(tenantId) ||
        !uuid.hasMatch(customerId) ||
        !{'IN', 'NG'}.contains(country)) {
      throw const FormatException('Food recovery account scope is invalid.');
    }
  }
  final EncryptedRecordStore _records;
  final String tenantId, country, customerId;
  String get _key => 'food-$tenantId-${country.toLowerCase()}-$customerId';
  Future<void> _tail = Future.value();
  bool _closed = false;

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace trace) {},
    );
    return result;
  }

  @override
  Future<FoodPendingPurchase?> read() => _serial(() async {
    if (_closed) throw StateError('Food recovery session has ended.');
    final result = await _records.get<FoodPendingPurchase>(_key, (value) {
      if (value is! Map<String, Object?> ||
          value['tenant_id'] != tenantId ||
          value['country'] != country ||
          value['customer_id'] != customerId) {
        throw const FormatException('Food recovery account does not match.');
      }
      final original = FoodPendingPurchase.fromJson(value['purchase']);
      if (original.cart.total.currency != (country == 'IN' ? 'INR' : 'NGN')) {
        throw const FormatException(
          'Food recovery currency does not match the account.',
        );
      }
      return original;
    }, retainUnreadable: true);
    if (_closed) throw StateError('Food recovery session has ended.');
    if (result.freshness == CacheFreshness.missing) return null;
    if (result.value == null) {
      throw StateError(
        'Your pending food purchase needs recovery before another payment.',
      );
    }
    return result.value;
  });

  @override
  Future<void> save(FoodPendingPurchase value) => _serial(() async {
    if (_closed) throw StateError('Food recovery session has ended.');
    final exact = FoodPendingPurchase.fromJson(value.toJson());
    if (exact.cart.total.currency != (country == 'IN' ? 'INR' : 'NGN')) {
      throw const FormatException(
        'Food recovery currency does not match the account.',
      );
    }
    await _records.put(
      _key,
      {
        'tenant_id': tenantId,
        'country': country,
        'customer_id': customerId,
        'purchase': exact.toJson(),
      },
      expiresAt: DateTime.utc(9999),
      staleUntil: DateTime.utc(9999),
    );
    if (_closed) throw StateError('Food recovery session has ended.');
  });
  @override
  Future<void> clear() => _serial(() async {
    if (_closed) throw StateError('Food recovery session has ended.');
    await _records.delete(_key);
  });
  @override
  Future<void> closeAndPurge() {
    _closed = true;
    return _serial(() => _records.delete(_key));
  }
}
