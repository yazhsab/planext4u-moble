import 'package:planext4u_storage/planext4u_storage.dart';
import 'service_booking.dart';
import 'catalog.dart';

final class ServiceBookingPendingPurchase {
  const ServiceBookingPendingPurchase({
    required this.hold,
    required this.addressId,
    required this.paymentMethod,
    required this.idempotencyKey,
    this.quote,
  });
  final ServiceSlotHold hold;
  final String addressId, paymentMethod, idempotencyKey;
  final ServiceTenderQuote? quote;
  factory ServiceBookingPendingPurchase.fromJson(Object? value) {
    if (value is! Map<String, Object?> || value['schema'] != 1) {
      throw const FormatException('Pending booking is invalid.');
    }
    final hold = ServiceSlotHold.fromJson(value['hold']);
    final quote = value['quote'] == null
        ? null
        : ServiceTenderQuote.fromJson(value['quote']);
    final key = value['idempotency_key'];
    final address = value['address_id'];
    final method = value['payment_method'];
    if (key is! String ||
        !RegExp(r'^[a-zA-Z0-9._-]{16,128}$').hasMatch(key) ||
        address is! String ||
        address.isEmpty ||
        address.length > 128 ||
        !{'WALLET', 'RAZORPAY', 'PAYSTACK'}.contains(method) ||
        (hold.tenderReviewAvailable && quote == null) ||
        (quote != null &&
            (hold.priceQuote == null ||
                quote.paymentMethod != method ||
                quote.summary.gross.amountMinor !=
                    hold.priceQuote!.due.amountMinor ||
                quote.summary.gross.currency != hold.priceQuote!.due.currency ||
                quote.expiresAt != hold.expiresAt))) {
      throw const FormatException('Pending booking consent does not match.');
    }
    return ServiceBookingPendingPurchase(
      hold: hold,
      addressId: address,
      paymentMethod: method! as String,
      idempotencyKey: key,
      quote: quote,
    );
  }
  Map<String, Object?> toJson() {
    Map<String, Object?> money(CatalogMoney m) => {
      'amount_minor': m.amountMinor,
      'currency': m.currency,
    };
    final price = hold.priceQuote;
    final q = quote;
    return {
      'schema': 1,
      'address_id': addressId,
      'payment_method': paymentMethod,
      'idempotency_key': idempotencyKey,
      'hold': {
        'id': hold.id,
        'slot_id': hold.slotId,
        'offering_id': hold.offeringId,
        'status': hold.status,
        'expires_at': hold.expiresAt.toUtc().toIso8601String(),
        'created_at': hold.createdAt.toUtc().toIso8601String(),
        'allowed_actions': hold.allowedActions.toList(),
        'tender_review_available': hold.tenderReviewAvailable,
        if (price != null)
          'price_quote': {
            'fingerprint': price.fingerprint,
            'offering_revision': price.offeringRevision,
            'price': money(price.price),
            'advance': money(price.advance),
            'payment_mode': price.paymentMode,
          },
      },
      if (q != null)
        'quote': {
          'fingerprint': q.fingerprint,
          'source_revision': q.sourceRevision,
          'gross': money(q.summary.gross),
          'wallet_points': q.summary.walletPoints,
          'wallet_applied': money(q.summary.walletApplied),
          'cash_wallet_applied': money(q.summary.cashWalletApplied),
          'external_due': money(q.summary.externalDue),
          'payment_method': q.paymentMethod,
          'expires_at': q.expiresAt.toUtc().toIso8601String(),
        },
    };
  }
}

abstract interface class ServiceBookingPendingPurchaseStore {
  Future<ServiceBookingPendingPurchase?> read();
  Future<void> save(ServiceBookingPendingPurchase value);
  Future<void> clear();
  Future<void> closeAndPurge();
}

final class MemoryServiceBookingPendingPurchaseStore
    implements ServiceBookingPendingPurchaseStore {
  ServiceBookingPendingPurchase? _value;
  bool _closed = false;
  @override
  Future<ServiceBookingPendingPurchase?> read() async {
    if (_closed) throw StateError('Booking recovery session has ended.');
    return _value;
  }

  @override
  Future<void> save(ServiceBookingPendingPurchase value) async {
    if (_closed) throw StateError('Booking recovery session has ended.');
    _value = ServiceBookingPendingPurchase.fromJson(value.toJson());
  }

  @override
  Future<void> clear() async => _value = null;
  @override
  Future<void> closeAndPurge() async {
    _closed = true;
    _value = null;
  }
}

/// Bind to the authenticated session, never to an editable profile or preference.
/// The provided record store must use platform encryption and scoped namespaces.
final class EncryptedServiceBookingPendingPurchaseStore
    implements ServiceBookingPendingPurchaseStore {
  EncryptedServiceBookingPendingPurchaseStore(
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
      throw const FormatException('Booking recovery account scope is invalid.');
    }
  }
  final EncryptedRecordStore _records;
  final String tenantId, country, customerId;
  String get _key => 'booking-$tenantId-${country.toLowerCase()}-$customerId';
  Future<void> _tail = Future.value();
  bool _closed = false;

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace stack) {});
    return result;
  }

  @override
  Future<ServiceBookingPendingPurchase?> read() => _serial(() async {
    if (_closed) throw StateError('Booking recovery session has ended.');
    final result = await _records.get<ServiceBookingPendingPurchase>(_key, (
      value,
    ) {
      if (value is! Map<String, Object?> ||
          value['tenant_id'] != tenantId ||
          value['country'] != country ||
          value['customer_id'] != customerId) {
        throw const FormatException('Booking recovery account does not match.');
      }
      return ServiceBookingPendingPurchase.fromJson(value['purchase']);
    }, retainUnreadable: true);
    if (result.freshness == CacheFreshness.missing) return null;
    if (result.value == null) {
      throw StateError(
        'Your pending service booking needs recovery before another payment.',
      );
    }
    return result.value;
  });

  @override
  Future<void> save(ServiceBookingPendingPurchase value) => _serial(() async {
    if (_closed) throw StateError('Booking recovery session has ended.');
    final exact = ServiceBookingPendingPurchase.fromJson(value.toJson());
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
  });
  @override
  Future<void> clear() => _serial(() {
    if (_closed) throw StateError('Booking recovery session has ended.');
    return _records.delete(_key);
  });
  @override
  Future<void> closeAndPurge() {
    _closed = true;
    return _serial(() => _records.delete(_key));
  }
}
