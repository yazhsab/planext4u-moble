import 'catalog.dart';
import 'payment_command_journal.dart';
import 'transactions.dart';

enum BookingBalanceStatus {
  available('AVAILABLE'),
  notRequired('NOT_REQUIRED'),
  unavailable('UNAVAILABLE'),
  depositReview('DEPOSIT_REVIEW_REQUIRED'),
  authorized('AUTHORIZED'),
  paymentPending('PAYMENT_PENDING'),
  settled('SETTLED'),
  cancelPending('CANCEL_PENDING'),
  cancelled('CANCELLED'),
  expired('EXPIRED'),
  failed('FAILED'),
  refundPending('REFUND_PENDING'),
  lateRefundPending('LATE_REFUND_PENDING'),
  refunded('REFUNDED'),
  reviewRequired('REVIEW_REQUIRED');

  const BookingBalanceStatus(this.wireValue);
  final String wireValue;
}

/// A server-calculated remainder and the original customer authorization.
/// The displayed amount is never accepted back as a client pricing authority.
final class BookingBalance {
  const BookingBalance({
    required this.bookingId,
    required this.bookingRevision,
    required this.price,
    required this.advance,
    required this.balance,
    required this.status,
    required this.allowedMethods,
    this.intentId,
    this.expiresAt,
    this.payment,
  });
  factory BookingBalance.fromJson(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('Invalid booking balance.');
    }
    final bookingId = _string(value, 'booking_id');
    final revision = _integer(value, 'booking_revision');
    if (revision < 1) throw const FormatException('Invalid booking revision.');
    final price = CatalogMoney.fromJson(value['price']);
    final advance = CatalogMoney.fromJson(value['advance']);
    final balance = CatalogMoney.fromJson(value['balance']);
    if (price.currency != advance.currency ||
        price.currency != balance.currency ||
        price.amountMinor < 1 ||
        advance.amountMinor < 1 ||
        advance.amountMinor > price.amountMinor ||
        price.amountMinor - advance.amountMinor != balance.amountMinor ||
        price.amountMinor > 9007199254740991) {
      throw const FormatException('Booking balance amounts do not reconcile.');
    }
    final status = BookingBalanceStatus.values
        .where((s) => s.wireValue == value['state'])
        .firstOrNull;
    if (status == null) {
      throw const FormatException('Unknown booking balance state.');
    }
    final rawMethods = value['allowed_methods'];
    if (rawMethods is! List<Object?>) {
      throw const FormatException('Invalid balance payment methods.');
    }
    final methods = rawMethods
        .map(
          (v) => switch (v) {
            'RAZORPAY' => CustomerPaymentMethod.razorpay,
            'PAYSTACK' => CustomerPaymentMethod.paystack,
            _ => throw const FormatException(
              'Unsupported balance payment method.',
            ),
          },
        )
        .toList(growable: false);
    if (methods.toSet().length != methods.length) {
      throw const FormatException('Duplicate balance payment methods.');
    }
    final intent = value['intent_id'];
    if (intent != null && (intent is! String || intent.isEmpty)) {
      throw const FormatException('Invalid balance authorization.');
    }
    final rawExpiry = value['expires_at'];
    final expiry = rawExpiry == null
        ? null
        : DateTime.tryParse(rawExpiry is String ? rawExpiry : '')?.toUtc();
    if (rawExpiry != null && expiry == null) {
      throw const FormatException('Invalid balance authorization expiry.');
    }
    final payment = value['payment'] == null
        ? null
        : CustomerPayment.fromJson(value['payment']);
    if (payment != null &&
        (intent == null ||
            payment.orderReference != 'booking-balance-$intent' ||
            payment.amount.currency != balance.currency ||
            payment.amount.amountMinor != balance.amountMinor ||
            !{
              CustomerPaymentMethod.razorpay,
              CustomerPaymentMethod.paystack,
            }.contains(payment.method))) {
      throw const FormatException(
        'Balance payment does not match its authorization.',
      );
    }
    if (status == BookingBalanceStatus.settled &&
        (payment == null || !payment.successful)) {
      throw const FormatException('Settled balance has no verified payment.');
    }
    if (status == BookingBalanceStatus.refunded &&
        (payment == null || payment.status != 'REFUNDED')) {
      throw const FormatException(
        'Refunded balance has no refund confirmation.',
      );
    }
    return BookingBalance(
      bookingId: bookingId,
      bookingRevision: revision,
      price: price,
      advance: advance,
      balance: balance,
      status: status,
      allowedMethods: List.unmodifiable(methods),
      intentId: intent as String?,
      expiresAt: expiry,
      payment: payment,
    );
  }
  final String bookingId;
  final int bookingRevision;
  final CatalogMoney price, advance, balance;
  final BookingBalanceStatus status;
  final List<CustomerPaymentMethod> allowedMethods;
  final String? intentId;
  final DateTime? expiresAt;
  final CustomerPayment? payment;
  bool get canAuthorize =>
      payment?.needsReview != true &&
      allowedMethods.isNotEmpty &&
      {
        BookingBalanceStatus.available,
        BookingBalanceStatus.expired,
        BookingBalanceStatus.cancelled,
        BookingBalanceStatus.failed,
      }.contains(status);
  bool get canResume =>
      status == BookingBalanceStatus.paymentPending &&
      payment?.canContinuePayment == true;
  bool get canRetry =>
      status == BookingBalanceStatus.paymentPending &&
      payment?.canRetryPayment == true;
  static String _string(Map<String, Object?> value, String key) {
    final v = value[key];
    if (v is! String || v.isEmpty) throw FormatException('Missing $key.');
    return v;
  }

  static int _integer(Map<String, Object?> value, String key) {
    final v = value[key];
    if (v is! int || v < 0 || v > 9007199254740991) {
      throw FormatException('Invalid $key.');
    }
    return v;
  }
}

abstract interface class ServiceBookingBalanceRemote {
  Future<BookingBalance> balance(String bookingId);
  Future<BookingBalance> collectBalance({
    required String bookingId,
    required int expectedRevision,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  });
  Future<CustomerPayment> retryBalancePayment(
    String paymentId, {
    required String idempotencyKey,
  });
}

/// Immutable original final-balance consent for an exact server command replay.
final class BookingBalanceCommand {
  BookingBalanceCommand(this.attempt) {
    final t = attempt.terms;
    if (attempt.kind != 'BOOKING_BALANCE' ||
        !{'COLLECT', 'RETRY'}.contains(t['operation'])) {
      throw const FormatException('Saved balance request is invalid.');
    }
    operation = t['operation']! as String;
    bookingId = _reference(t['booking_id']);
    revision = _number(t['booking_revision']);
    if (revision < 1) {
      throw const FormatException('Saved booking revision is invalid.');
    }
    final c = t['currency'];
    if (c is! String || !{'INR', 'NGN'}.contains(c)) {
      throw const FormatException('Saved balance currency is invalid.');
    }
    currency = c;
    price = _number(t['price_minor']);
    advance = _number(t['advance_minor']);
    balance = _number(t['balance_minor']);
    if (advance < 1 || balance < 1 || price != advance + balance) {
      throw const FormatException('Saved balance consent does not reconcile.');
    }
    method = switch (t['payment_method']) {
      'RAZORPAY' => CustomerPaymentMethod.razorpay,
      'PAYSTACK' => CustomerPaymentMethod.paystack,
      _ => throw const FormatException('Saved balance method is invalid.'),
    };
    if ((currency == 'INR') != (method == CustomerPaymentMethod.razorpay)) {
      throw const FormatException('Saved balance method changed.');
    }
    final intent = t['intent_id'];
    intentId = intent == null ? null : _reference(intent);
    if (operation == 'RETRY') {
      paymentId = _reference(t['payment_id']);
      if (intentId == null || t.length != 10) {
        throw const FormatException('Saved balance retry is invalid.');
      }
    } else if (t.length != 9) {
      throw const FormatException('Saved balance consent is invalid.');
    }
  }
  static PaymentCommandAttempt collect(
    BookingBalance value,
    CustomerPaymentMethod method,
    String key,
  ) => PaymentCommandAttempt(
    kind: 'BOOKING_BALANCE',
    key: key,
    terms: _terms(value, method, 'COLLECT'),
  );
  static PaymentCommandAttempt retry(BookingBalance value, String key) =>
      PaymentCommandAttempt(
        kind: 'BOOKING_BALANCE',
        key: key,
        terms: {
          ..._terms(value, value.payment!.method, 'RETRY'),
          'payment_id': value.payment!.id,
        },
      );
  static Map<String, Object?> _terms(
    BookingBalance v,
    CustomerPaymentMethod m,
    String op,
  ) => {
    'operation': op,
    'booking_id': v.bookingId,
    'booking_revision': v.bookingRevision,
    'price_minor': v.price.amountMinor,
    'advance_minor': v.advance.amountMinor,
    'balance_minor': v.balance.amountMinor,
    'currency': v.balance.currency,
    'payment_method': m.wireValue,
    'intent_id': v.intentId,
  };
  final PaymentCommandAttempt attempt;
  late final String operation, bookingId, currency;
  late final int revision, price, advance, balance;
  late final CustomerPaymentMethod method;
  String? intentId, paymentId;
  bool matches(BookingBalance v) =>
      v.bookingId == bookingId &&
      v.bookingRevision >= revision &&
      v.price.currency == currency &&
      v.advance.currency == currency &&
      v.balance.currency == currency &&
      v.price.amountMinor == price &&
      v.advance.amountMinor == advance &&
      v.balance.amountMinor == balance &&
      v.intentId != null &&
      _validReference(v.intentId!) &&
      (operation != 'RETRY' ||
          v.intentId == intentId && v.payment?.id == paymentId) &&
      (v.payment == null || v.payment!.method == method);
  bool matchesPayment(CustomerPayment p) =>
      p.id == paymentId &&
      p.method == method &&
      p.amount.amountMinor == balance &&
      p.amount.currency == currency &&
      p.orderReference == 'booking-balance-$intentId';
  static int _number(Object? v) {
    if (v is! int || v < 0 || v > 9007199254740991) {
      throw const FormatException('Saved balance amount is invalid.');
    }
    return v;
  }

  static String _reference(Object? v) {
    if (v is! String || !_validReference(v)) {
      throw const FormatException('Saved balance reference is invalid.');
    }
    return v;
  }

  static bool _validReference(String v) =>
      RegExp(r'^[A-Za-z0-9._:-]{1,128}$').hasMatch(v);
}
