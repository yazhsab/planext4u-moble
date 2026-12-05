import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'catalog.dart';
import 'booking_balance.dart';
import 'payment_command_journal.dart';
import 'transactions.dart';
import 'service_booking_tender.dart';
import 'service_booking_pending.dart';
import 'saved_discovery_location.dart';
export 'service_booking_tender.dart';
export 'service_booking_pending.dart';

part 'service_location.dart';

enum ServicePaymentMethod {
  razorpay('RAZORPAY', 'Razorpay'),
  paystack('PAYSTACK', 'Paystack'),
  wallet('WALLET', 'Planext points');

  const ServicePaymentMethod(this.wireValue, this.label);

  final String wireValue;
  final String label;
}

final class ServiceOffering {
  const ServiceOffering({
    required this.id,
    required this.providerId,
    required this.providerName,
    required this.categoryId,
    required this.name,
    required this.summary,
    required this.durationMinutes,
    required this.price,
    required this.advance,
    required this.paymentMode,
    required this.verifiedProvider,
    required this.ratingAverage,
    required this.completedBookings,
    required this.liveEngagements,
    required this.servicePostalCodes,
    required this.cancellationPolicyRef,
    required this.reschedulePolicyRef,
    required this.active,
  });

  factory ServiceOffering.fromJson(Object? value) {
    final json = _bookingObject(value, 'service offering');
    final rating = _bookingNumber(json, 'rating_average');
    final duration = _bookingInteger(json, 'duration_minutes');
    if (rating < 0 || rating > 5 || duration < 15) {
      throw const FormatException('Service offering trust data is invalid.');
    }
    return ServiceOffering(
      id: _bookingString(json, 'id'),
      providerId: _bookingString(json, 'provider_id'),
      providerName: _bookingString(json, 'provider_name'),
      categoryId: _bookingString(json, 'category_id'),
      name: _bookingString(json, 'name'),
      summary: _bookingString(json, 'summary'),
      durationMinutes: duration,
      price: CatalogMoney.fromJson(json['price']),
      advance: CatalogMoney.fromJson(json['advance']),
      paymentMode: _bookingString(json, 'payment_mode'),
      verifiedProvider: _bookingBoolean(json, 'verified_provider'),
      ratingAverage: rating,
      completedBookings: _bookingInteger(json, 'completed_bookings'),
      liveEngagements: _bookingInteger(json, 'live_engagements'),
      servicePostalCodes: List<String>.unmodifiable(
        _bookingList(json, 'service_postal_codes').cast<String>(),
      ),
      cancellationPolicyRef: _bookingString(json, 'cancellation_policy_ref'),
      reschedulePolicyRef: _bookingString(json, 'reschedule_policy_ref'),
      active: _bookingBoolean(json, 'active'),
    );
  }

  final String id;
  final String providerId;
  final String providerName;
  final String categoryId;
  final String name;
  final String summary;
  final int durationMinutes;
  final CatalogMoney price;
  final CatalogMoney advance;
  final String paymentMode;
  final bool verifiedProvider;
  final double ratingAverage;
  final int completedBookings;
  final int liveEngagements;
  final List<String> servicePostalCodes;
  final String cancellationPolicyRef;
  final String reschedulePolicyRef;
  final bool active;
}

final class ServiceSlot {
  const ServiceSlot({
    required this.id,
    required this.offeringId,
    required this.providerId,
    required this.startsAt,
    required this.endsAt,
    required this.timeZone,
    required this.capacity,
    required this.remaining,
    required this.bufferMinutes,
    required this.price,
    required this.advance,
    required this.allowedActions,
    required this.policyVersion,
    required this.serviceDate,
    required this.providerVersion,
  });

  factory ServiceSlot.fromJson(Object? value) {
    final json = _bookingObject(value, 'service slot');
    final startsAt = _bookingInstant(json, 'starts_at');
    final endsAt = _bookingInstant(json, 'ends_at');
    final capacity = _bookingInteger(json, 'capacity');
    final remaining = _bookingInteger(json, 'remaining');
    if (!endsAt.isAfter(startsAt) ||
        capacity < 1 ||
        remaining < 0 ||
        remaining > capacity) {
      throw const FormatException('Service slot capacity is invalid.');
    }
    final actions =
        remaining == 0 &&
            json.containsKey('allowed_actions') &&
            json['allowed_actions'] == null
        ? const <String>[]
        : _bookingList(json, 'allowed_actions').cast<String>();
    return ServiceSlot(
      id: _bookingString(json, 'id'),
      offeringId: _bookingString(json, 'offering_id'),
      providerId: _bookingString(json, 'provider_id'),
      startsAt: startsAt,
      endsAt: endsAt,
      timeZone: _bookingString(json, 'time_zone'),
      capacity: capacity,
      remaining: remaining,
      bufferMinutes: _bookingInteger(json, 'buffer_minutes'),
      price: CatalogMoney.fromJson(json['price']),
      advance: CatalogMoney.fromJson(json['advance']),
      allowedActions: Set<String>.unmodifiable(actions),
      policyVersion: _bookingString(json, 'policy_version'),
      serviceDate: _bookingString(json, 'service_date'),
      providerVersion: _bookingInteger(json, 'provider_version'),
    );
  }

  final String id;
  final String offeringId;
  final String providerId;
  final DateTime startsAt;
  final DateTime endsAt;
  final String timeZone;
  final int capacity;
  final int remaining;
  final int bufferMinutes;
  final CatalogMoney price;
  final CatalogMoney advance;
  final Set<String> allowedActions;
  final String policyVersion;
  final String serviceDate;
  final int providerVersion;

  bool get canHold => remaining > 0 && allowedActions.contains('HOLD');
}

final class ServiceHoldPriceQuote {
  const ServiceHoldPriceQuote({
    required this.fingerprint,
    required this.offeringRevision,
    required this.price,
    required this.advance,
    required this.paymentMode,
  });
  factory ServiceHoldPriceQuote.fromJson(Object? value) {
    final json = _bookingObject(value, 'held service price');
    final fingerprint = _bookingString(json, 'fingerprint');
    final revision = _bookingInteger(json, 'offering_revision');
    final price = CatalogMoney.fromJson(json['price']);
    final advance = CatalogMoney.fromJson(json['advance']);
    final mode = _bookingString(json, 'payment_mode');
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(fingerprint) ||
        revision < 1 ||
        revision > 9007199254740991 ||
        price.amountMinor < 1 ||
        price.amountMinor > 9007199254740991 ||
        advance.amountMinor < 1 ||
        advance.amountMinor > price.amountMinor ||
        price.currency != advance.currency ||
        !const {'INR', 'NGN'}.contains(price.currency) ||
        !const {'FULL', 'ADVANCE'}.contains(mode)) {
      throw const FormatException('The reviewed appointment price is invalid.');
    }
    return ServiceHoldPriceQuote(
      fingerprint: fingerprint,
      offeringRevision: revision,
      price: price,
      advance: advance,
      paymentMode: mode,
    );
  }
  final String fingerprint;
  final int offeringRevision;
  final CatalogMoney price, advance;
  final String paymentMode;
  CatalogMoney get due => paymentMode == 'FULL' ? price : advance;
}

final class ServiceSlotHold {
  const ServiceSlotHold({
    required this.id,
    required this.slotId,
    required this.offeringId,
    required this.status,
    required this.expiresAt,
    required this.createdAt,
    required this.allowedActions,
    this.priceQuote,
    this.tenderReviewAvailable = false,
  });

  factory ServiceSlotHold.fromJson(Object? value) {
    final json = _bookingObject(value, 'service slot hold');
    return ServiceSlotHold(
      id: _bookingString(json, 'id'),
      slotId: _bookingString(json, 'slot_id'),
      offeringId: _bookingString(json, 'offering_id'),
      status: _bookingString(json, 'status'),
      expiresAt: _bookingInstant(json, 'expires_at'),
      createdAt: _bookingInstant(json, 'created_at'),
      allowedActions: Set<String>.unmodifiable(
        _bookingList(json, 'allowed_actions').cast<String>(),
      ),
      tenderReviewAvailable: json['tender_review_available'] == true,
      priceQuote: json['price_quote'] == null
          ? null
          : ServiceHoldPriceQuote.fromJson(json['price_quote']),
    );
  }

  final String id;
  final String slotId;
  final String offeringId;
  final String status;
  final bool tenderReviewAvailable;
  final DateTime expiresAt;
  final DateTime createdAt;
  final Set<String> allowedActions;
  final ServiceHoldPriceQuote? priceQuote;

  Duration remainingAt(DateTime now) {
    final remaining = expiresAt.difference(now.toUtc());
    return remaining.isNegative ? Duration.zero : remaining;
  }
}

final class ServiceBookingTimelineEvent {
  const ServiceBookingTimelineEvent({
    required this.status,
    required this.actor,
    required this.createdAt,
    this.reason = '',
  });

  factory ServiceBookingTimelineEvent.fromJson(Object? value) {
    final json = _bookingObject(value, 'service booking timeline event');
    return ServiceBookingTimelineEvent(
      status: _bookingString(json, 'status'),
      actor: _bookingString(json, 'actor'),
      reason: json['reason'] as String? ?? '',
      createdAt: _bookingInstant(json, 'created_at'),
    );
  }

  final String status;
  final String actor;
  final String reason;
  final DateTime createdAt;
}

final class ServiceCompletionEvidence {
  const ServiceCompletionEvidence({
    required this.photoAssetId,
    required this.capturedAt,
    required this.submittedBy,
  });

  factory ServiceCompletionEvidence.fromJson(Object? value) {
    final json = _bookingObject(value, 'service completion evidence');
    return ServiceCompletionEvidence(
      photoAssetId: _bookingString(json, 'photo_asset_id'),
      capturedAt: _bookingInstant(json, 'captured_at'),
      submittedBy: _bookingString(json, 'submitted_by'),
    );
  }

  final String photoAssetId;
  final DateTime capturedAt;
  final String submittedBy;
}

final class ServiceBookingAddress {
  const ServiceBookingAddress({
    required this.addressId,
    required this.revision,
    required this.label,
    required this.line1,
    required this.postalCode,
    required this.locality,
    required this.country,
    this.line2 = '',
    this.latitude,
    this.longitude,
  });

  factory ServiceBookingAddress.fromJson(Object? value) {
    final json = _bookingObject(value, 'service destination');
    return ServiceBookingAddress(
      addressId: _bookingString(json, 'address_id'),
      revision: _bookingInteger(json, 'revision'),
      label: _bookingString(json, 'label'),
      line1: _bookingString(json, 'line1'),
      line2: json['line2'] as String? ?? '',
      postalCode: _bookingString(json, 'postal_code'),
      locality: _bookingString(json, 'locality'),
      country: _bookingString(json, 'country'),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );
  }

  final String addressId;
  final int revision;
  final String label;
  final String line1;
  final String line2;
  final String postalCode;
  final String locality;
  final String country;
  final double? latitude;
  final double? longitude;
  List<String> get displayLines => [
    line1,
    if (line2.isNotEmpty) line2,
    '$locality $postalCode',
    country,
  ];
}

final class ServiceBooking {
  const ServiceBooking({
    required this.id,
    required this.revision,
    required this.status,
    required this.offering,
    required this.slot,
    required this.price,
    required this.amountDue,
    required this.payment,
    required this.rescheduleCount,
    required this.freeReschedulesLeft,
    required this.allowedActions,
    required this.timeline,
    required this.createdAt,
    required this.updatedAt,
    this.startOtp,
    this.completionEvidence,
    this.serviceAddress,
    this.tender,
  });

  factory ServiceBooking.fromJson(Object? value) {
    final json = _bookingObject(value, 'service booking');
    final otp = json['start_otp'];
    if (otp != null &&
        (otp is! String || !RegExp(r'^[0-9]{6}$').hasMatch(otp))) {
      throw const FormatException('Service start code is invalid.');
    }
    final booking = ServiceBooking(
      id: _bookingString(json, 'id'),
      revision: _bookingInteger(json, 'revision'),
      status: _bookingString(json, 'status'),
      offering: ServiceOffering.fromJson(json['offering']),
      slot: ServiceSlot.fromJson(json['slot']),
      price: CatalogMoney.fromJson(json['price']),
      amountDue: CatalogMoney.fromJson(json['amount_due']),
      payment: CustomerPayment.fromJson(json['payment']),
      tender: json['tender'] == null
          ? null
          : ServiceTenderSummary.fromJson(
              json['tender'],
              CatalogMoney.fromJson(json['amount_due']),
            ),
      startOtp: otp as String?,
      completionEvidence: json['completion_evidence'] == null
          ? null
          : ServiceCompletionEvidence.fromJson(json['completion_evidence']),
      serviceAddress: json['service_address'] == null
          ? null
          : ServiceBookingAddress.fromJson(json['service_address']),
      rescheduleCount: _bookingInteger(json, 'reschedule_count'),
      freeReschedulesLeft: _bookingInteger(json, 'free_reschedules_left'),
      allowedActions: Set<String>.unmodifiable(
        _bookingList(json, 'allowed_actions').cast<String>(),
      ),
      timeline: List<ServiceBookingTimelineEvent>.unmodifiable(
        _bookingList(
          json,
          'timeline',
        ).map(ServiceBookingTimelineEvent.fromJson),
      ),
      createdAt: _bookingInstant(json, 'created_at'),
      updatedAt: _bookingInstant(json, 'updated_at'),
    );
    final tender = booking.tender;
    if (tender != null &&
        (booking.payment.amount.amountMinor != tender.externalDue.amountMinor ||
            booking.payment.amount.currency != tender.externalDue.currency ||
            booking.payment.method.wireValue !=
                (tender.externalDue.amountMinor == 0
                    ? 'WALLET'
                    : tender.externalDue.currency == 'INR'
                    ? 'RAZORPAY'
                    : 'PAYSTACK'))) {
      throw const FormatException(
        'The booking payment does not match its tender.',
      );
    }
    return booking;
  }

  final String id;
  final int revision;
  final String status;
  final ServiceOffering offering;
  final ServiceSlot slot;
  final CatalogMoney price;
  final CatalogMoney amountDue;
  final CustomerPayment payment;
  final ServiceTenderSummary? tender;
  final String? startOtp;
  final ServiceCompletionEvidence? completionEvidence;
  final ServiceBookingAddress? serviceAddress;
  final int rescheduleCount;
  final int freeReschedulesLeft;
  final Set<String> allowedActions;
  final List<ServiceBookingTimelineEvent> timeline;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool allows(String action) => allowedActions.contains(action);

  bool get hasPendingHostedPayment =>
      status == 'PENDING_PAYMENT' &&
      allows('CONFIRM_PAYMENT') &&
      payment.orderReference == id &&
      payment.amount.amountMinor > 0 &&
      _sameBookingMoney(payment.amount, tender?.externalDue ?? amountDue) &&
      switch ((payment.method, payment.amount.currency)) {
        (CustomerPaymentMethod.razorpay, 'INR') ||
        (CustomerPaymentMethod.paystack, 'NGN') => true,
        _ => false,
      };
}

enum ServiceInitialPaymentMessage {
  bookingChanged,
  bookingUnverified,
  paymentUnverified,
  paymentUnavailable,
  windowIncomplete,
  confirmationPending,
}

typedef ServiceInitialPaymentView = ({
  ServiceBooking booking,
  CustomerPayment? payment,
  ServiceInitialPaymentMessage? message,
});

abstract interface class ServiceInitialPaymentRemote {
  Future<CustomerPayment> initialPayment(String paymentId);
}

abstract interface class ServiceBookingRemote {
  Future<List<CustomerAddress>> addresses();
  Future<List<ServiceOffering>> offerings({
    required String postalCode,
    String? categoryId,
  });
  Future<ServiceOffering> offering(String id, {required String postalCode});
  Future<List<ServiceSlot>> slots(
    String offeringId, {
    DateTime? from,
    DateTime? to,
  });
  Future<ServiceSlotHold> hold({
    required String slotId,
    required String postalCode,
  });
  Future<void> releaseHold(String id);
  Future<List<ServiceBooking>> bookings();
  Future<ServiceBooking> booking(String id);
  Future<ServiceBooking> create({
    required String holdId,
    required ServicePaymentMethod paymentMethod,
    required String addressId,
  });
  Future<ServiceBooking> confirmPayment(ServiceBooking booking);
  Future<ServiceBooking> reschedule({
    required ServiceBooking booking,
    required String holdId,
    required String reason,
  });
  Future<ServiceBooking> cancel({
    required ServiceBooking booking,
    required String reason,
  });
  Future<ServiceBooking> providerTransition({
    required ServiceBooking booking,
    required String status,
    String reason = '',
  });
  Future<ServiceBooking> start({
    required ServiceBooking booking,
    required String otp,
  });
  Future<ServiceBooking> complete({
    required ServiceBooking booking,
    required String photoAssetId,
  });
  Future<ServiceBooking> confirmCompletion(ServiceBooking booking);
  Future<ServiceBooking> noShow({
    required ServiceBooking booking,
    required String reason,
  });
  Future<ServiceBooking> dispute({
    required ServiceBooking booking,
    required String reason,
  });
}

abstract interface class ServiceBookingTenderRemote {
  Future<ServiceTenderQuote> tenderQuote(
    ServiceSlotHold hold, {
    required int walletPoints,
    required int cashWalletMinor,
  });
  Future<ServiceBooking> submitPending(ServiceBookingPendingPurchase pending);
}

abstract interface class ReviewedServiceBookingRemote {
  Future<ServiceBooking> createReviewed({
    required ServiceSlotHold hold,
    required ServicePaymentMethod paymentMethod,
    required String addressId,
  });
}

final class ServiceBookingApi
    implements
        ServiceLocationRemote,
        ServiceBookingBalanceRemote,
        ServiceInitialPaymentRemote,
        ReviewedServiceBookingRemote,
        ServiceBookingTenderRemote {
  const ServiceBookingApi(this._client);

  final ApiClient _client;

  @override
  Future<ServiceLocationPage> serviceLocations({String cursor = ''}) async {
    try {
      return (await _client.send(
        ApiRequest.get(
          operation: 'booking.service_locations',
          path: '/v1/services/locations',
          query: {
            if (cursor.isNotEmpty) 'cursor': [cursor],
          },
        ),
        ServiceLocationPage.fromJson,
      )).value;
    } on ApiValidationFailure catch (failure) {
      // The previous backend resolves this literal as an invalid service ID.
      if (cursor.isEmpty && failure.code == 'BOOKING_REQUEST_INVALID') {
        return const ServiceLocationPage(requiresLocation: false, items: []);
      }
      rethrow;
    }
  }

  @override
  Future<CustomerPayment> initialPayment(String paymentId) =>
      TransactionApi(_client).payment(paymentId);

  @override
  Future<BookingBalance> balance(String bookingId) async => (await _client.send(
    ApiRequest.get(
      operation: 'booking.get_balance',
      path: '/v1/service-bookings/${Uri.encodeComponent(bookingId)}/balance',
    ),
    BookingBalance.fromJson,
  )).value;

  @override
  Future<BookingBalance> collectBalance({
    required String bookingId,
    required int expectedRevision,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'booking.collect_balance',
      method: 'POST',
      path: '/v1/service-bookings/${Uri.encodeComponent(bookingId)}/balance',
      idempotencyKey: idempotencyKey,
      body: {
        'expected_revision': expectedRevision,
        'payment_method': method.wireValue,
      },
    ),
    BookingBalance.fromJson,
  )).value;

  @override
  Future<CustomerPayment> retryBalancePayment(
    String paymentId, {
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'transaction.retry_payment',
      method: 'POST',
      path: '/v1/payments/${Uri.encodeComponent(paymentId)}/retry',
      body: const <String, Object?>{},
      idempotencyKey: idempotencyKey,
    ),
    CustomerPayment.fromJson,
  )).value;

  @override
  Future<List<CustomerAddress>> addresses() => _list(
    ApiRequest.get(operation: 'checkout.addresses', path: '/v1/addresses'),
    CustomerAddress.fromJson,
  );

  @override
  Future<List<ServiceOffering>> offerings({
    required String postalCode,
    String? categoryId,
    String? viewerAddressId,
  }) => _list(
    ApiRequest.get(
      operation: 'booking.list_offerings',
      path: '/v1/services',
      query: {
        'postal_code': [postalCode.trim()],
        if (viewerAddressId != null) 'viewer_address_id': [viewerAddressId],
        if (categoryId?.trim().isNotEmpty ?? false)
          'category_id': [categoryId!.trim()],
      },
    ),
    ServiceOffering.fromJson,
  );

  @override
  Future<ServiceOffering> offering(
    String id, {
    required String postalCode,
    String? viewerAddressId,
  }) async => (await _client.send(
    ApiRequest.get(
      operation: 'booking.get_offering',
      path: '/v1/services/${Uri.encodeComponent(id)}',
      query: {
        'postal_code': [postalCode.trim()],
        if (viewerAddressId != null) 'viewer_address_id': [viewerAddressId],
      },
    ),
    ServiceOffering.fromJson,
  )).value;

  @override
  Future<List<ServiceSlot>> slots(
    String offeringId, {
    DateTime? from,
    DateTime? to,
    String? viewerAddressId,
  }) => _list(
    ApiRequest.get(
      operation: 'booking.list_slots',
      path: '/v1/services/${Uri.encodeComponent(offeringId)}/slots',
      query: {
        if (viewerAddressId != null) 'viewer_address_id': [viewerAddressId],
        if (from != null) 'from': [from.toUtc().toIso8601String()],
        if (to != null) 'to': [to.toUtc().toIso8601String()],
      },
    ),
    ServiceSlot.fromJson,
  );

  @override
  Future<ServiceSlotHold> hold({
    required String slotId,
    required String postalCode,
    String? viewerAddressId,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'booking.hold_slot',
      method: 'POST',
      path: '/v1/service-slot-holds',
      body: {
        'slot_id': slotId,
        'postal_code': postalCode.trim(),
        'viewer_address_id': ?viewerAddressId,
      },
    ),
    ServiceSlotHold.fromJson,
  )).value;

  @override
  Future<void> releaseHold(String id) async {
    await _client.send(
      ApiRequest.command(
        operation: 'booking.release_slot_hold',
        method: 'DELETE',
        path: '/v1/service-slot-holds/${Uri.encodeComponent(id)}',
        body: null,
      ),
      (_) {},
    );
  }

  @override
  Future<List<ServiceBooking>> bookings() => _list(
    ApiRequest.get(
      operation: 'booking.list_bookings',
      path: '/v1/service-bookings',
    ),
    ServiceBooking.fromJson,
  );

  @override
  Future<ServiceBooking> booking(String id) async => (await _client.send(
    ApiRequest.get(
      operation: 'booking.get_booking',
      path: '/v1/service-bookings/${Uri.encodeComponent(id)}',
    ),
    ServiceBooking.fromJson,
  )).value;

  @override
  Future<ServiceBooking> create({
    required String holdId,
    required ServicePaymentMethod paymentMethod,
    required String addressId,
    String? holdQuoteFingerprint,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'booking.create_booking',
      method: 'POST',
      path: '/v1/service-bookings',
      idempotencyKey: 'service-create-$holdId',
      body: {
        'hold_id': holdId,
        'address_id': addressId,
        'payment_method': paymentMethod.wireValue,
        'hold_quote_fingerprint': ?holdQuoteFingerprint,
      },
    ),
    ServiceBooking.fromJson,
  )).value;

  @override
  Future<ServiceTenderQuote> tenderQuote(
    ServiceSlotHold hold, {
    required int walletPoints,
    required int cashWalletMinor,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'booking.tender_quote',
      method: 'POST',
      path:
          '/v1/service-slot-holds/${Uri.encodeComponent(hold.id)}/tender-quote',
      idempotencyKey: IdempotencyKey.generate(),
      body: {
        'wallet_points': walletPoints,
        'cash_wallet_minor': cashWalletMinor,
      },
    ),
    ServiceTenderQuote.fromJson,
  )).value;

  @override
  Future<ServiceBooking> submitPending(
    ServiceBookingPendingPurchase pending,
  ) async => (await _client.send(
    ApiRequest.command(
      operation: 'booking.create_booking',
      method: 'POST',
      path: '/v1/service-bookings',
      idempotencyKey: pending.idempotencyKey,
      body: {
        'hold_id': pending.hold.id,
        'address_id': pending.addressId,
        'payment_method': pending.paymentMethod,
        'hold_quote_fingerprint': ?pending.hold.priceQuote?.fingerprint,
        if (pending.quote case final q?) ...{
          'wallet_points': q.summary.walletPoints,
          'cash_wallet_minor': q.summary.cashWalletApplied.amountMinor,
          'tender_fingerprint': q.fingerprint,
        },
      },
    ),
    ServiceBooking.fromJson,
  )).value;

  @override
  Future<ServiceBooking> createReviewed({
    required ServiceSlotHold hold,
    required ServicePaymentMethod paymentMethod,
    required String addressId,
  }) => create(
    holdId: hold.id,
    paymentMethod: paymentMethod,
    addressId: addressId,
    holdQuoteFingerprint: hold.priceQuote?.fingerprint,
  );

  Future<List<T>> _list<T>(
    ApiRequest request,
    T Function(Object?) decode,
  ) async => (await _client.send(
    request,
    (value) => List<T>.unmodifiable(
      _bookingList(_bookingObject(value, 'booking list'), 'items').map(decode),
    ),
  )).value;

  Future<ServiceBooking> _bookingCommand(
    ServiceBooking booking,
    String operation,
    String suffix,
    Object? body, {
    String? idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: operation,
      method: 'POST',
      path: '/v1/service-bookings/${Uri.encodeComponent(booking.id)}/$suffix',
      body: body,
      idempotencyKey: idempotencyKey,
      headers: {'If-Match': '"${booking.revision}"'},
    ),
    ServiceBooking.fromJson,
  )).value;

  @override
  Future<ServiceBooking> confirmPayment(ServiceBooking booking) =>
      _bookingCommand(
        booking,
        'booking.confirm_payment',
        'payment-confirmation',
        const <String, Object?>{},
        idempotencyKey:
            'service-booking-confirm-${booking.id}-${booking.revision}',
      );

  @override
  Future<ServiceBooking> reschedule({
    required ServiceBooking booking,
    required String holdId,
    required String reason,
  }) => _bookingCommand(booking, 'booking.reschedule', 'reschedule', {
    'hold_id': holdId,
    'reason': reason.trim(),
  });

  @override
  Future<ServiceBooking> cancel({
    required ServiceBooking booking,
    required String reason,
  }) => _bookingCommand(booking, 'booking.cancel', 'cancel', {
    'reason': reason.trim(),
  });

  @override
  Future<ServiceBooking> providerTransition({
    required ServiceBooking booking,
    required String status,
    String reason = '',
  }) => _bookingCommand(
    booking,
    'booking.provider_transition',
    'provider-status',
    {'status': status, 'reason': reason.trim()},
  );

  @override
  Future<ServiceBooking> start({
    required ServiceBooking booking,
    required String otp,
  }) => _bookingCommand(booking, 'booking.start', 'start', {'otp': otp});

  @override
  Future<ServiceBooking> complete({
    required ServiceBooking booking,
    required String photoAssetId,
  }) => _bookingCommand(booking, 'booking.complete', 'completion', {
    'photo_asset_id': photoAssetId.trim(),
  });

  @override
  Future<ServiceBooking> confirmCompletion(ServiceBooking booking) =>
      _bookingCommand(
        booking,
        'booking.confirm_completion',
        'confirm-completion',
        const <String, Object?>{},
      );

  @override
  Future<ServiceBooking> noShow({
    required ServiceBooking booking,
    required String reason,
  }) => _bookingCommand(booking, 'booking.no_show', 'no-show', {
    'reason': reason.trim(),
  });

  @override
  Future<ServiceBooking> dispute({
    required ServiceBooking booking,
    required String reason,
  }) => _bookingCommand(booking, 'booking.dispute', 'disputes', {
    'reason': reason.trim(),
  });
}

enum ServiceBookingStatus {
  idle,
  loading,
  ready,
  holding,
  submitting,
  success,
  conflict,
  failure,
}

final class ServiceBookingState {
  const ServiceBookingState({
    required this.status,
    this.postalCode = '',
    this.offerings = const [],
    this.offering,
    this.slots = const [],
    this.hold,
    this.booking,
    this.bookings = const [],
    this.message,
    this.addresses = const [],
    this.selectedAddressId,
  });

  final ServiceBookingStatus status;
  final String postalCode;
  final List<ServiceOffering> offerings;
  final ServiceOffering? offering;
  final List<ServiceSlot> slots;
  final ServiceSlotHold? hold;
  final ServiceBooking? booking;
  final List<ServiceBooking> bookings;
  final String? message;
  final List<CustomerAddress> addresses;
  final String? selectedAddressId;
}

final class ServiceBookingController extends ChangeNotifier {
  ServiceBookingController({
    required ServiceBookingRemote remote,
    ServiceBookingPendingPurchaseStore? pendingStore,
    PaymentCommandJournalStore? commandStore,
  }) : _remote = remote,
       _commandStore = commandStore ?? MemoryPaymentCommandJournalStore(),
       _pendingStore =
           pendingStore ?? MemoryServiceBookingPendingPurchaseStore();

  final PaymentCommandJournalStore _commandStore;
  final ServiceBookingPendingPurchaseStore _pendingStore;
  ServiceBookingPendingPurchase? _pendingPurchase;
  ServiceTenderQuote? _tenderQuote;
  Future<void>? _restorePending;
  bool _pendingReadFailed = false;
  bool _purchaseBusy = false;
  bool get purchaseBusy => _purchaseBusy;
  bool get recoveringTender => _pendingPurchase != null || _pendingReadFailed;
  bool get supportsReviewedTender =>
      _remote is ServiceBookingTenderRemote &&
      (_state.hold?.tenderReviewAvailable ?? false);
  ServiceTenderQuote? get tenderQuote =>
      _pendingPurchase?.quote ?? _tenderQuote;
  Future<void> restorePending() => _restorePending ??= () async {
    try {
      _pendingPurchase = await _pendingStore.read();
      if (!_disposed && _pendingPurchase != null) {
        _set(
          _copy(
            status: ServiceBookingStatus.failure,
            message:
                'A booking confirmation is pending. Recover this original request before booking again.',
          ),
        );
      }
    } catch (_) {
      _pendingReadFailed = true;
      if (!_disposed) {
        _set(
          _copy(
            status: ServiceBookingStatus.failure,
            message:
                'Saved booking recovery needs review. No new booking payment can be started.',
          ),
        );
      }
    }
  }();
  void clearTenderReview() {
    if (!recoveringTender) {
      _tenderQuote = null;
      notifyListeners();
    }
  }

  Future<ServiceTenderQuote?> reviewTender({
    int walletPoints = 0,
    int cashWalletMinor = 0,
  }) async {
    await restorePending();
    final hold = _state.hold;
    final remote = _remote;
    if (_disposed ||
        recoveringTender ||
        remote is! ServiceBookingTenderRemote ||
        hold == null ||
        !hold.tenderReviewAvailable ||
        walletPoints < 0 ||
        cashWalletMinor < 0) {
      return null;
    }
    _tenderQuote = null;
    _set(_copy(status: ServiceBookingStatus.submitting, clearMessage: true));
    try {
      final q = await (remote as ServiceBookingTenderRemote).tenderQuote(
        hold,
        walletPoints: walletPoints,
        cashWalletMinor: cashWalletMinor,
      );
      final price = hold.priceQuote;
      if (price == null ||
          q.summary.walletPoints != walletPoints ||
          q.summary.cashWalletApplied.amountMinor != cashWalletMinor ||
          q.summary.gross.amountMinor != price.due.amountMinor ||
          q.summary.gross.currency != price.due.currency ||
          q.expiresAt != hold.expiresAt ||
          q.expiredAt(DateTime.now())) {
        throw const FormatException('The reviewed booking amount changed.');
      }
      if (_disposed || _state.hold?.id != hold.id || recoveringTender) {
        return null;
      }
      _tenderQuote = q;
      _set(_copy(status: ServiceBookingStatus.ready, clearMessage: true));
      return q;
    } catch (_) {
      if (!_disposed) {
        _set(
          _copy(
            status: ServiceBookingStatus.failure,
            message:
                'Could not review this payment breakdown. Check your balances and the provider point limit.',
          ),
        );
      }
      return null;
    }
  }

  Future<ServiceBooking?> recoverPendingBooking() async {
    await restorePending();
    final p = _pendingPurchase;
    if (p == null || _pendingReadFailed) return null;
    return _submitOriginal(p);
  }

  Future<ServiceBooking?> _submitOriginal(
    ServiceBookingPendingPurchase pending, {
    bool prepared = false,
  }) async {
    if (_disposed || (_purchaseBusy && !prepared)) {
      return null;
    }
    final remote = _remote;
    if (remote is! ServiceBookingTenderRemote) return null;
    _purchaseBusy = true;
    _set(_copy(status: ServiceBookingStatus.submitting, clearMessage: true));
    try {
      final value = await (remote as ServiceBookingTenderRemote).submitPending(
        pending,
      );
      final price = pending.hold.priceQuote;
      final q = pending.quote;
      if (value.offering.id != pending.hold.offeringId ||
          value.slot.id != pending.hold.slotId ||
          value.payment.orderReference != value.id ||
          value.payment.method.wireValue != pending.paymentMethod ||
          (price != null &&
              (value.price.amountMinor != price.price.amountMinor ||
                  value.price.currency != price.price.currency ||
                  value.amountDue.amountMinor != price.due.amountMinor ||
                  value.amountDue.currency != price.due.currency ||
                  value.payment.amount.amountMinor !=
                      (q?.summary.externalDue.amountMinor ??
                          price.due.amountMinor) ||
                  value.payment.amount.currency != price.due.currency)) ||
          (q != null &&
              (value.tender == null ||
                  !value.tender!.sameAmounts(q.summary)))) {
        throw const FormatException(
          'The booking response does not match the original consent.',
        );
      }
      if (_disposed) return null;
      await _pendingStore.clear();
      if (_disposed) return null;
      _pendingPurchase = null;
      _tenderQuote = null;
      _set(
        _copy(
          status: ServiceBookingStatus.success,
          booking: value,
          bookings: _replaceBooking(_state.bookings, value),
          clearHold: true,
        ),
      );
      return value;
    } on ApiConflictFailure catch (failure) {
      if (_disposed) return null;
      if ({
        'BOOKING_TENDER_CHANGED',
        'BOOKING_PRICE_CHANGED',
        'BOOKING_HOLD_EXPIRED',
      }.contains(failure.code)) {
        try {
          await _pendingStore.clear();
        } catch (_) {
          _pendingReadFailed = true;
          return null;
        }
        _pendingPurchase = null;
        _tenderQuote = null;
        if (!_disposed) {
          _set(
            _copy(
              status: ServiceBookingStatus.conflict,
              clearHold: true,
              message:
                  'The reviewed appointment expired or changed. Choose a time and review the payment again.',
            ),
          );
        }
      } else {
        if (!_disposed) {
          _set(
            _copy(
              status: ServiceBookingStatus.failure,
              message:
                  'The original booking is pending. Recover it without starting another payment.',
            ),
          );
        }
      }
      return null;
    } catch (_) {
      if (!_disposed) {
        _set(
          _copy(
            status: ServiceBookingStatus.failure,
            message:
                'The original booking is pending. Recover it without starting another payment.',
          ),
        );
      }
      return null;
    } finally {
      _purchaseBusy = false;
      if (!_disposed) notifyListeners();
    }
  }

  final ServiceBookingRemote _remote;
  final _bookingReads = <String, Object>{};
  int _bookingListGeneration = 0;
  final _observedInitialPayments = <String, CustomerPayment>{};
  bool _initialPaymentBusy = false;
  bool get initialPaymentBusy => _initialPaymentBusy;
  bool get supportsInitialPayment => _remote is ServiceInitialPaymentRemote;

  ServiceBooking? bookingFor(String id) {
    final selected = _state.booking;
    final listed = _state.bookings.where((value) => value.id == id).firstOrNull;
    if (selected?.id == id &&
        (listed == null || selected!.revision >= listed.revision)) {
      return selected;
    }
    return listed;
  }

  Future<ServiceInitialPaymentView?> checkInitialPayment(
    ServiceBooking reviewed, {
    required bool Function() routeCurrent,
    Future<void> Function(CustomerPayment)? launch,
    bool confirmCaptured = false,
  }) async {
    final remote = _remote;
    bool current() => !_disposed && routeCurrent();
    if (_initialPaymentBusy ||
        _purchaseBusy ||
        remote is! ServiceInitialPaymentRemote ||
        !reviewed.hasPendingHostedPayment ||
        !current()) {
      return null;
    }
    final paymentRemote = remote as ServiceInitialPaymentRemote;
    _initialPaymentBusy = true;
    notifyListeners();
    try {
      final checked = await _readInitialPayment(
        reviewed,
        paymentRemote,
        current,
      );
      final payment = checked?.payment;
      if (!current() || checked == null || payment == null) return checked;
      final latest = bookingFor(checked.booking.id);
      if (latest == null ||
          latest.revision != checked.booking.revision ||
          !latest.hasPendingHostedPayment ||
          !_sameInitialBookingTerms(checked.booking, latest)) {
        return (
          booking: latest ?? checked.booking,
          payment: null,
          message: ServiceInitialPaymentMessage.bookingChanged,
        );
      }
      if (confirmCaptured) {
        if (payment.successful) {
          return await _confirmInitialPayment(
            checked.booking,
            paymentRemote,
            current,
          );
        }
        return checked;
      }
      if (launch == null || !payment.canContinuePayment) return checked;
      ServiceInitialPaymentMessage? launchMessage;
      try {
        await launch(payment);
      } catch (_) {
        launchMessage = ServiceInitialPaymentMessage.windowIncomplete;
      }
      if (!current()) return null;
      final after = await _readInitialPayment(
        checked.booking,
        paymentRemote,
        current,
      );
      if (after == null ||
          after.payment?.successful == true ||
          !after.booking.hasPendingHostedPayment) {
        return after;
      }
      return (
        booking: after.booking,
        payment: after.payment,
        message: launchMessage ?? after.message,
      );
    } finally {
      _initialPaymentBusy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<ServiceInitialPaymentView?> _readInitialPayment(
    ServiceBooking reviewed,
    ServiceInitialPaymentRemote remote,
    bool Function() current,
  ) async {
    final booking = await refresh(reviewed);
    if (!current()) return null;
    if (booking == null) {
      return (
        booking: reviewed,
        payment: null,
        message: ServiceInitialPaymentMessage.bookingUnverified,
      );
    }
    if (!booking.hasPendingHostedPayment) {
      return (booking: booking, payment: null, message: null);
    }
    if (booking.revision != reviewed.revision ||
        !_sameInitialBookingTerms(reviewed, booking)) {
      return (
        booking: booking,
        payment: null,
        message: ServiceInitialPaymentMessage.bookingChanged,
      );
    }
    try {
      final payment = await remote.initialPayment(booking.payment.id);
      if (!current()) return null;
      final latest = bookingFor(booking.id);
      final previous = _observedInitialPayments[booking.id];
      if (latest == null ||
          latest.revision != booking.revision ||
          !latest.hasPendingHostedPayment ||
          !_sameInitialBookingTerms(booking, latest) ||
          !_sameBookingPayment(booking.payment, payment) ||
          payment.updatedAt.isBefore(booking.payment.updatedAt) ||
          (booking.payment.terminal && payment.canContinuePayment) ||
          (previous != null &&
              previous.id == payment.id &&
              (payment.updatedAt.isBefore(previous.updatedAt) ||
                  previous.terminal && payment.canContinuePayment)) ||
          (payment.canContinuePayment &&
              payment.clientHandoff?.type !=
                  (payment.method == CustomerPaymentMethod.razorpay
                      ? 'RAZORPAY_CHECKOUT'
                      : 'PAYSTACK_CHECKOUT'))) {
        throw const FormatException(
          'The current booking payment does not match.',
        );
      }
      _observedInitialPayments[booking.id] = payment;
      return (
        booking: booking,
        payment: payment,
        message: payment.successful || payment.canContinuePayment
            ? null
            : ServiceInitialPaymentMessage.paymentUnavailable,
      );
    } catch (_) {
      if (!current()) return null;
      return (
        booking: booking,
        payment: null,
        message: ServiceInitialPaymentMessage.paymentUnverified,
      );
    }
  }

  Future<ServiceInitialPaymentView?> _confirmInitialPayment(
    ServiceBooking booking,
    ServiceInitialPaymentRemote remote,
    bool Function() current,
  ) async {
    try {
      final confirmed = await _remote.confirmPayment(booking);
      if (_disposed) return null;
      if (confirmed.id != booking.id ||
          confirmed.revision <= booking.revision ||
          confirmed.status == 'PENDING_PAYMENT' ||
          !_sameInitialBookingTerms(booking, confirmed)) {
        throw const FormatException(
          'The confirmation did not match this booking.',
        );
      }
      final value = _recordBooking(confirmed);
      return (booking: value, payment: null, message: null);
    } catch (_) {
      if (!current()) return null;
      final observed = await _readInitialPayment(booking, remote, current);
      if (observed != null &&
          !_sameInitialBookingTerms(booking, observed.booking)) {
        return (
          booking: observed.booking,
          payment: null,
          message: ServiceInitialPaymentMessage.bookingChanged,
        );
      }
      if (observed == null ||
          !observed.booking.hasPendingHostedPayment ||
          observed.payment?.successful != true) {
        return observed;
      }
      return (
        booking: observed.booking,
        payment: observed.payment,
        message: ServiceInitialPaymentMessage.confirmationPending,
      );
    }
  }

  final Map<String, BookingBalance> _balances = {};
  final Set<String> _balanceBusy = {};
  final Map<String, String> _balanceMessages = {};
  final Map<String, String> _balanceCommandKeys = {};
  final Map<String, String> _balanceRetryKeys = {};
  PaymentCommandAttempt? _pendingBalanceCommand;
  bool _balanceJournalUnavailable = false;
  bool balanceRecoveryPending(String id) {
    final p = _pendingBalanceCommand;
    return p?.kind == 'BOOKING_BALANCE' && p!.terms['booking_id'] == id;
  }

  bool get balanceRecoveryBlocked =>
      _disposed || _balanceJournalUnavailable || _pendingBalanceCommand != null;
  Future<PaymentCommandAttempt?> _readOriginalBalanceCommand() async {
    try {
      final value = await _commandStore.readCommand();
      if (_disposed) return null;
      if (value?.kind == 'BOOKING_BALANCE') BookingBalanceCommand(value!);
      _pendingBalanceCommand = value;
      _balanceJournalUnavailable = false;
      return value;
    } catch (_) {
      if (!_disposed) _balanceJournalUnavailable = true;
      rethrow;
    }
  }

  BookingBalance? balanceFor(String id) => _balances[id];
  bool balanceBusy(String id) => _balanceBusy.contains(id);
  String? balanceMessage(String id) => _balanceMessages[id];
  bool get supportsBalance => _remote is ServiceBookingBalanceRemote;
  ServiceBookingBalanceRemote? get _balanceRemote =>
      _remote is ServiceBookingBalanceRemote
      ? _remote as ServiceBookingBalanceRemote
      : null;
  Future<BookingBalance?> refreshBalance(String id) async {
    final remote = _balanceRemote;
    if (_disposed || remote == null || _balanceBusy.contains(id)) return null;
    _balanceBusy.add(id);
    _balanceMessages.remove(id);
    notifyListeners();
    try {
      await _readOriginalBalanceCommand();
      if (_disposed) return null;
      final value = await remote.balance(id);
      if (_disposed) return null;
      if (value.bookingId != id) {
        throw const FormatException('The balance belongs to another booking.');
      }
      _balances[id] = value;
      if (balanceRecoveryPending(id)) {
        _balanceMessages[id] =
            'Your original payment request is saved. Recover it before starting another.';
      } else if (balanceRecoveryBlocked) {
        _balanceMessages[id] =
            'Another payment request needs review before starting this payment.';
      }
      return value;
    } catch (_) {
      if (!_disposed) {
        _balanceMessages[id] =
            'Couldn’t check the remaining balance. Your saved request is retained.';
      }
      return null;
    } finally {
      if (!_disposed) {
        _balanceBusy.remove(id);
        notifyListeners();
      }
    }
  }

  Future<BookingBalance?> collectBalance(
    String id,
    CustomerPaymentMethod method,
  ) async {
    final remote = _balanceRemote;
    final balance = _balances[id];
    if (_disposed ||
        remote == null ||
        balance == null ||
        _balanceBusy.contains(id)) {
      return null;
    }
    _balanceBusy.add(id);
    _balanceMessages.remove(id);
    notifyListeners();
    try {
      final saved = await _readOriginalBalanceCommand();
      if (_disposed) return null;
      PaymentCommandAttempt attempt;
      if (saved != null) {
        if (saved.kind != 'BOOKING_BALANCE') {
          throw const PaymentCommandConflict();
        }
        final original = BookingBalanceCommand(saved);
        if (original.operation != 'COLLECT' ||
            original.bookingId != id ||
            original.method != method) {
          throw const PaymentCommandConflict();
        }
        attempt = saved;
      } else {
        if (!balance.canAuthorize || !balance.allowedMethods.contains(method)) {
          return null;
        }
        final command =
            '$id:${balance.intentId ?? 'initial'}:${method.wireValue}';
        final key = _balanceCommandKeys.putIfAbsent(
          command,
          () => balance.intentId == null
              ? IdempotencyKey.generate()
              : 'balance-retry-${balance.intentId}-${method.wireValue}',
        );
        attempt = BookingBalanceCommand.collect(balance, method, key);
      }
      _pendingBalanceCommand = attempt;
      await _commandStore.saveCommand(attempt);
      if (_disposed) return null;
      return await _submitOriginalBalance(attempt);
    } catch (_) {
      if (!_disposed) {
        _balanceMessages[id] =
            'Payment authorization could not be confirmed. Recover the saved original request before another attempt.';
      }
      return null;
    } finally {
      if (!_disposed) {
        _balanceBusy.remove(id);
        notifyListeners();
      }
    }
  }

  Future<BookingBalance?> recoverBalanceCommand(String id) async {
    if (_disposed || _balanceRemote == null || _balanceBusy.contains(id)) {
      return null;
    }
    _balanceBusy.add(id);
    _balanceMessages.remove(id);
    notifyListeners();
    try {
      final original = await _readOriginalBalanceCommand();
      if (_disposed) return null;
      if (original == null) return null;
      if (original.kind != 'BOOKING_BALANCE' ||
          BookingBalanceCommand(original).bookingId != id) {
        throw const PaymentCommandConflict();
      }
      return await _submitOriginalBalance(original);
    } catch (_) {
      if (!_disposed) {
        _balanceMessages[id] =
            'The original payment request is still unconfirmed. Its saved terms are retained.';
      }
      return null;
    } finally {
      if (!_disposed) {
        _balanceBusy.remove(id);
        notifyListeners();
      }
    }
  }

  Future<BookingBalance?> _submitOriginalBalance(
    PaymentCommandAttempt attempt,
  ) async {
    final remote = _balanceRemote;
    if (_disposed || remote == null) return null;
    final terms = BookingBalanceCommand(attempt);
    BookingBalance value;
    if (terms.operation == 'COLLECT') {
      value = await remote.collectBalance(
        bookingId: terms.bookingId,
        expectedRevision: terms.revision,
        method: terms.method,
        idempotencyKey: attempt.key,
      );
      if (_disposed) return null;
    } else {
      final payment = await remote.retryBalancePayment(
        terms.paymentId!,
        idempotencyKey: attempt.key,
      );
      if (_disposed) return null;
      if (!terms.matchesPayment(payment)) {
        throw const FormatException('The original balance payment changed.');
      }
      value = await remote.balance(terms.bookingId);
      if (_disposed) return null;
    }
    if (!terms.matches(value)) {
      throw const FormatException('The authorized balance changed.');
    }
    final store = _commandStore;
    if (value.payment != null && store is PaymentRecoveryStore) {
      await (store as PaymentRecoveryStore).save(value.payment!.id);
      if (_disposed) return null;
    }
    if (_disposed) return null;
    await _commandStore.clearCommand(attempt.key);
    if (_disposed) return null;
    _pendingBalanceCommand = null;
    _balanceJournalUnavailable = false;
    _balances[terms.bookingId] = value;
    return value;
  }

  Future<CustomerPayment?> retryBalancePayment(String id) async {
    final remote = _balanceRemote;
    final balance = _balances[id];
    final payment = balance?.payment;
    if (_disposed ||
        remote == null ||
        balance == null ||
        payment == null ||
        _balanceBusy.contains(id)) {
      return null;
    }
    _balanceBusy.add(id);
    _balanceMessages.remove(id);
    notifyListeners();
    try {
      final saved = await _readOriginalBalanceCommand();
      if (_disposed) return null;
      PaymentCommandAttempt attempt;
      if (saved != null) {
        if (saved.kind != 'BOOKING_BALANCE') {
          throw const PaymentCommandConflict();
        }
        final original = BookingBalanceCommand(saved);
        if (original.operation != 'RETRY' ||
            original.bookingId != id ||
            original.paymentId != payment.id) {
          throw const PaymentCommandConflict();
        }
        attempt = saved;
      } else {
        if (!balance.canRetry) return null;
        final key = _balanceRetryKeys.putIfAbsent(
          payment.id,
          IdempotencyKey.generate,
        );
        attempt = BookingBalanceCommand.retry(balance, key);
      }
      _pendingBalanceCommand = attempt;
      await _commandStore.saveCommand(attempt);
      if (_disposed) return null;
      final value = await _submitOriginalBalance(attempt);
      if (_disposed) return null;
      if (value != null) _balanceRetryKeys.remove(payment.id);
      return value?.payment;
    } catch (_) {
      if (!_disposed) {
        _balanceMessages[id] =
            'Couldn’t confirm the original payment retry. Recover its saved request before trying again.';
      }
      return null;
    } finally {
      if (!_disposed) {
        _balanceBusy.remove(id);
        notifyListeners();
      }
    }
  }

  int _selectionGeneration = 0;
  bool _disposed = false;
  bool _requiresServiceLocation = false;
  bool _locationOptionsLoaded = false;
  bool _locationOptionsBusy = false;
  bool _locationOptionsFailed = false;
  String _locationNextCursor = '';
  final _locationCursors = <String>{};
  List<ServiceDirectoryLocation> _serviceLocations = const [];
  ServiceDirectoryLocation? _directoryLocation;
  String? _appointmentAddressId;
  String? _rescheduleBookingId;
  Future<bool>? _locationOptionsRequest;
  bool get requiresServiceLocation => _requiresServiceLocation;
  bool get locationOptionsBusy => _locationOptionsBusy;
  bool get locationOptionsFailed => _locationOptionsFailed;
  bool get hasMoreServiceLocations => _locationNextCursor.isNotEmpty;
  List<ServiceDirectoryLocation> get serviceLocations => _serviceLocations;
  ServiceDirectoryLocation? get directoryLocation => _directoryLocation;
  ServiceBookingState _state = const ServiceBookingState(
    status: ServiceBookingStatus.idle,
  );

  ServiceBookingState get state => _state;
  bool get isDisposed => _disposed;

  Future<bool> loadServiceLocations({bool more = false}) {
    if (_disposed) return Future.value(false);
    final pending = _locationOptionsRequest;
    if (pending != null) return pending;
    final remote = _remote;
    if (remote is! ServiceLocationRemote) {
      _locationOptionsLoaded = true;
      return Future.value(true);
    }
    if (more && _locationNextCursor.isEmpty) return Future.value(true);
    _locationOptionsBusy = true;
    _locationOptionsFailed = false;
    notifyListeners();
    return _locationOptionsRequest = () async {
      try {
        final cursor = more ? _locationNextCursor : '';
        final page = await remote.serviceLocations(cursor: cursor);
        if (_disposed) return false;
        if (_requiresServiceLocation && !page.requiresLocation) {
          throw const FormatException(
            'Service location checks are unavailable.',
          );
        }
        final prior = more
            ? _serviceLocations
            : const <ServiceDirectoryLocation>[];
        final cursors = more ? {..._locationCursors} : <String>{};
        if (page.nextCursor.isNotEmpty &&
            (page.nextCursor == cursor || cursors.contains(page.nextCursor))) {
          throw const FormatException('Service locations did not advance.');
        }
        final items = [...prior, ...page.items];
        if (items.length > 500 ||
            items.map((v) => v.addressId).toSet().length != items.length) {
          throw const FormatException(
            'Service locations changed. Refresh them.',
          );
        }
        _requiresServiceLocation = page.requiresLocation;
        _serviceLocations = List.unmodifiable(items);
        _locationNextCursor = page.nextCursor;
        _locationCursors
          ..clear()
          ..addAll(cursors)
          ..add(cursor);
        _locationOptionsLoaded = true;
        return true;
      } catch (_) {
        if (!_disposed) _locationOptionsFailed = true;
        return false;
      } finally {
        _locationOptionsRequest = null;
        _locationOptionsBusy = false;
        if (!_disposed) notifyListeners();
      }
    }();
  }

  Future<void> selectServiceLocation(String addressId) async {
    if (_disposed ||
        recoveringTender ||
        _purchaseBusy ||
        _locationOptionsBusy ||
        _locationOptionsFailed ||
        !_requiresServiceLocation) {
      return;
    }
    final generation = ++_selectionGeneration;
    await restorePending();
    if (_disposed ||
        generation != _selectionGeneration ||
        recoveringTender ||
        _purchaseBusy ||
        _locationOptionsBusy ||
        _locationOptionsFailed ||
        !_requiresServiceLocation) {
      return;
    }
    final location = _serviceLocations
        .where((value) => value.addressId == addressId)
        .firstOrNull;
    if (location == null) return;
    _directoryLocation = location;
    await loadOfferings(postalCode: location.postalCode);
  }

  void clearServiceLocation() {
    if (_disposed || recoveringTender || _purchaseBusy) return;
    _directoryLocation = null;
    _appointmentAddressId = null;
    _rescheduleBookingId = null;
    _selectionGeneration++;
    final hold = _state.hold;
    if (hold != null) unawaited(_releaseHoldQuietly(hold.id));
    _set(
      _copy(
        offerings: const [],
        slots: const [],
        addresses: const [],
        clearHold: true,
        clearSelectedAddress: true,
      ),
    );
  }

  Future<void> loadOfferings({
    required String postalCode,
    String? categoryId,
  }) async {
    if (_disposed) return;
    final generation = ++_selectionGeneration;
    _appointmentAddressId = null;
    _rescheduleBookingId = null;
    final previousHold = _state.hold;
    if (!recoveringTender && previousHold != null) {
      unawaited(_releaseHoldQuietly(previousHold.id));
    }
    _set(
      _copy(
        status: ServiceBookingStatus.loading,
        offerings: const [],
        slots: const [],
        clearHold: !recoveringTender,
      ),
    );
    try {
      if (!_locationOptionsLoaded && !await loadServiceLocations()) {
        throw const FormatException('Service locations are unavailable.');
      }
      if (_disposed || generation != _selectionGeneration) return;
      final location = _directoryLocation;
      final normalized = location?.postalCode ?? postalCode.trim();
      _set(_copy(postalCode: normalized));
      if (_requiresServiceLocation && location == null) {
        _set(_copy(status: ServiceBookingStatus.ready, clearMessage: true));
        return;
      }
      final remote = _remote;
      final values = _requiresServiceLocation && remote is ServiceLocationRemote
          ? await remote.offerings(
              postalCode: normalized,
              categoryId: categoryId,
              viewerAddressId: location!.addressId,
            )
          : await remote.offerings(
              postalCode: normalized,
              categoryId: categoryId,
            );
      if (_disposed || generation != _selectionGeneration) return;
      _set(
        _copy(
          status: ServiceBookingStatus.ready,
          offerings: values,
          message: values.isEmpty ? 'No services are available here yet.' : '',
        ),
      );
    } catch (error) {
      if (_disposed || generation != _selectionGeneration) return;
      if (error is ApiValidationFailure &&
          error.code == 'BOOKING_SERVICE_ADDRESS_REQUIRED' &&
          _remote is ServiceLocationRemote) {
        final loaded = await loadServiceLocations();
        if (_disposed || generation != _selectionGeneration) return;
        if (loaded && _requiresServiceLocation) {
          _set(
            _copy(
              status: ServiceBookingStatus.ready,
              offerings: const [],
              clearMessage: true,
            ),
          );
          return;
        }
      }
      _set(
        _copy(
          status: ServiceBookingStatus.failure,
          message: 'Couldn’t load services for this location.',
        ),
      );
    }
  }

  Future<bool> selectOffering(
    ServiceOffering offering, {
    ServiceBooking? booking,
  }) async {
    if (_disposed) return false;
    final generation = ++_selectionGeneration;
    await restorePending();
    if (_disposed || generation != _selectionGeneration || recoveringTender) {
      return false;
    }
    if (!_locationOptionsLoaded && !await loadServiceLocations()) return false;
    if (_disposed || generation != _selectionGeneration || recoveringTender) {
      return false;
    }
    _tenderQuote = null;
    final destination = booking?.serviceAddress;
    final addressId = destination?.addressId ?? _directoryLocation?.addressId;
    final postalCode =
        destination?.postalCode ??
        _directoryLocation?.postalCode ??
        _state.postalCode;
    if (_requiresServiceLocation &&
        (addressId == null ||
            booking != null &&
                (destination == null || booking.offering.id != offering.id))) {
      _set(
        _copy(
          status: ServiceBookingStatus.failure,
          slots: const [],
          message:
              'Choose a saved service location before selecting an appointment.',
        ),
      );
      return false;
    }
    _appointmentAddressId = _requiresServiceLocation ? addressId : null;
    _rescheduleBookingId = booking?.id;
    final previousHold = _state.hold;
    if (previousHold != null) unawaited(_releaseHoldQuietly(previousHold.id));
    _set(
      _copy(
        status: ServiceBookingStatus.loading,
        postalCode: postalCode,
        offering: offering,
        slots: const [],
        addresses: const [],
        clearSelectedAddress: true,
        clearHold: true,
      ),
    );
    try {
      final remote = _remote;
      if (_requiresServiceLocation && remote is ServiceLocationRemote) {
        final current = await remote.offering(
          offering.id,
          postalCode: postalCode,
          viewerAddressId: addressId,
        );
        if (_disposed || generation != _selectionGeneration) return false;
        if (current.id != offering.id ||
            current.providerId != offering.providerId ||
            !current.active) {
          throw const FormatException(
            'This service changed. Refresh availability.',
          );
        }
        offering = current;
      }
      final slots = _requiresServiceLocation && remote is ServiceLocationRemote
          ? await remote.slots(offering.id, viewerAddressId: addressId)
          : await remote.slots(offering.id);
      if (_disposed || generation != _selectionGeneration) return false;
      final savedAddresses = await _remote.addresses();
      if (_disposed || generation != _selectionGeneration) return false;
      final addresses = savedAddresses
          .where(
            (address) =>
                address.line1.trim().isNotEmpty &&
                (!_requiresServiceLocation || address.id == addressId) &&
                address.postalCode.toUpperCase() == postalCode.toUpperCase() &&
                offering.servicePostalCodes.any(
                  (postal) =>
                      postal.toUpperCase() == address.postalCode.toUpperCase(),
                ),
          )
          .toList(growable: false);
      if (_requiresServiceLocation &&
          (addresses.length != 1 ||
              destination != null &&
                  !_sameServiceDestination(addresses.single, destination))) {
        throw const FormatException('The saved service address changed.');
      }
      final selected =
          addresses.where((value) => value.isDefault).firstOrNull ??
          addresses.firstOrNull;
      _set(
        _copy(
          status: ServiceBookingStatus.ready,
          offering: offering,
          slots: slots,
          addresses: addresses,
          selectedAddressId: selected?.id,
          clearSelectedAddress: selected == null,
          clearMessage: true,
        ),
      );
      return true;
    } catch (_) {
      if (_disposed || generation != _selectionGeneration) return false;
      _set(
        _copy(
          status: ServiceBookingStatus.failure,
          offering: offering,
          slots: const [],
          message: 'Couldn’t load live appointment availability.',
        ),
      );
      return false;
    }
  }

  Future<ServiceSlotHold?> hold(ServiceSlot slot) async {
    await restorePending();
    if (recoveringTender) return null;
    _tenderQuote = null;
    if (_disposed ||
        !slot.canHold ||
        _state.postalCode.isEmpty ||
        slot.offeringId != _state.offering?.id ||
        (_requiresServiceLocation &&
            (_appointmentAddressId == null ||
                _state.selectedAddressId != _appointmentAddressId))) {
      return null;
    }
    final generation = _selectionGeneration;
    final postalCode = _state.postalCode;
    final previous = _state.hold;
    _set(_copy(status: ServiceBookingStatus.holding, clearMessage: true));
    try {
      if (previous != null && previous.status == 'HELD') {
        await _remote.releaseHold(previous.id);
      }
      if (_disposed || generation != _selectionGeneration) return null;
      final remote = _remote;
      final value = _requiresServiceLocation && remote is ServiceLocationRemote
          ? await remote.hold(
              slotId: slot.id,
              postalCode: postalCode,
              viewerAddressId: _appointmentAddressId,
            )
          : await remote.hold(slotId: slot.id, postalCode: postalCode);
      if (_disposed || generation != _selectionGeneration) {
        await _releaseHoldQuietly(value.id);
        return null;
      }
      _set(_copy(status: ServiceBookingStatus.ready, hold: value));
      return value;
    } on ApiConflictFailure {
      if (_disposed || generation != _selectionGeneration) return null;
      _set(
        _copy(
          status: ServiceBookingStatus.conflict,
          clearHold: true,
          message: 'That appointment was just taken. Choose another time.',
        ),
      );
      return null;
    } catch (_) {
      if (_disposed || generation != _selectionGeneration) return null;
      _set(
        _copy(
          status: ServiceBookingStatus.failure,
          clearHold: true,
          message: 'The appointment could not be held.',
        ),
      );
      return null;
    }
  }

  Future<void> _releaseHoldQuietly(String id) async {
    try {
      await _remote.releaseHold(id);
    } catch (_) {
      // The server TTL still releases capacity when a cleanup request fails.
    }
  }

  Future<void> releaseHold() async {
    if (recoveringTender) return;
    _tenderQuote = null;
    final hold = _state.hold;
    if (hold == null) return;
    _set(_copy(clearHold: true));
    try {
      await _remote.releaseHold(hold.id);
    } catch (_) {
      // Holds expire on the server; local navigation must not be blocked.
    }
  }

  Future<ServiceBooking?> create(ServicePaymentMethod paymentMethod) async {
    await restorePending();
    if (_disposed ||
        _pendingReadFailed ||
        _purchaseBusy ||
        _state.status == ServiceBookingStatus.submitting) {
      return null;
    }
    if (_pendingPurchase != null) return recoverPendingBooking();
    final addressId = _state.selectedAddressId;
    if (addressId == null ||
        !_state.addresses.any((value) => value.id == addressId)) {
      _set(
        _copy(
          status: ServiceBookingStatus.failure,
          message: 'Select a complete saved address for this service location.',
        ),
      );
      return null;
    }
    final hold = _state.hold;
    if (hold == null || hold.remainingAt(DateTime.now()).inSeconds == 0) {
      _set(
        _copy(
          status: ServiceBookingStatus.conflict,
          clearHold: true,
          message: 'The appointment hold expired. Select the time again.',
        ),
      );
      return null;
    }
    if (_remote is ServiceBookingTenderRemote) {
      final q = _tenderQuote;
      if (hold.tenderReviewAvailable &&
          (q == null || q.expiredAt(DateTime.now()))) {
        _set(
          _copy(
            status: ServiceBookingStatus.failure,
            message:
                'Review the exact points, wallet money and online payment before continuing.',
          ),
        );
        return null;
      }
      final pending = ServiceBookingPendingPurchase(
        hold: hold,
        addressId: addressId,
        paymentMethod: q?.paymentMethod ?? paymentMethod.wireValue,
        idempotencyKey: 'service-create-${hold.id}',
        quote: q,
      );
      _pendingPurchase = pending;
      _purchaseBusy = true;
      _set(_copy(status: ServiceBookingStatus.submitting, clearMessage: true));
      try {
        await _pendingStore.save(pending);
      } catch (_) {
        _pendingReadFailed = true;
        _purchaseBusy = false;
        _set(
          _copy(
            status: ServiceBookingStatus.failure,
            message: 'Could not save booking recovery. No payment was started.',
          ),
        );
        return null;
      }
      if (_disposed) {
        _purchaseBusy = false;
        return null;
      }
      return _submitOriginal(pending, prepared: true);
    }
    _set(_copy(status: ServiceBookingStatus.submitting, clearMessage: true));
    try {
      final remote = _remote;
      final value = remote is ReviewedServiceBookingRemote
          ? await (remote as ReviewedServiceBookingRemote).createReviewed(
              hold: hold,
              paymentMethod: paymentMethod,
              addressId: addressId,
            )
          : await remote.create(
              holdId: hold.id,
              paymentMethod: paymentMethod,
              addressId: addressId,
            );
      final quote = hold.priceQuote;
      if (quote != null &&
          (value.offering.id != hold.offeringId ||
              value.slot.id != hold.slotId ||
              value.price.amountMinor != quote.price.amountMinor ||
              value.price.currency != quote.price.currency ||
              value.amountDue.amountMinor != quote.due.amountMinor ||
              value.amountDue.currency != quote.due.currency ||
              value.payment.method.wireValue != paymentMethod.wireValue ||
              value.payment.orderReference != value.id ||
              value.payment.amount.amountMinor != quote.due.amountMinor ||
              value.payment.amount.currency != quote.due.currency)) {
        _set(
          _copy(
            status: ServiceBookingStatus.failure,
            booking: value,
            clearHold: true,
            message:
                'The booking payment needs review. Refresh your bookings to check its status.',
          ),
        );
        return null;
      }
      _set(
        _copy(
          status: ServiceBookingStatus.success,
          booking: value,
          bookings: _replaceBooking(_state.bookings, value),
          clearHold: true,
        ),
      );
      return value;
    } on ApiConflictFailure catch (failure) {
      if (failure.code == 'BOOKING_PRICE_CHANGED') {
        await _releaseHoldQuietly(hold.id);
      }
      _set(
        _copy(
          status: ServiceBookingStatus.conflict,
          clearHold: true,
          message: failure.code == 'BOOKING_PRICE_CHANGED'
              ? 'The service price changed. Choose your appointment again to review it.'
              : 'The booking changed. Refresh availability and try again.',
        ),
      );
      return null;
    } catch (_) {
      _set(
        _copy(
          status: ServiceBookingStatus.failure,
          message:
              'Booking confirmation is pending. Retry this appointment or refresh your bookings to check its status.',
        ),
      );
      return null;
    }
  }

  void selectAddress(String addressId) {
    if (recoveringTender ||
        _state.status == ServiceBookingStatus.submitting ||
        !_state.addresses.any((value) => value.id == addressId) ||
        (_requiresServiceLocation && addressId != _appointmentAddressId)) {
      return;
    }
    _tenderQuote = null;
    _set(_copy(selectedAddressId: addressId, clearMessage: true));
  }

  Future<void> loadBookings() async {
    if (_disposed) return;
    final generation = ++_bookingListGeneration;
    _set(_copy(status: ServiceBookingStatus.loading, clearMessage: true));
    try {
      final values = await _remote.bookings();
      if (_disposed || generation != _bookingListGeneration) return;
      final current = {
        for (final booking in _state.bookings) booking.id: booking,
      };
      final selected = _state.booking;
      if (selected != null &&
          (current[selected.id]?.revision ?? 0) <= selected.revision) {
        current[selected.id] = selected;
      }
      final merged = [
        for (final value in values)
          if (current[value.id] case final previous?
              when previous.revision >= value.revision)
            previous
          else
            value,
        if (selected != null &&
            values.every((value) => value.id != selected.id))
          selected,
      ];
      _set(
        _copy(
          status: ServiceBookingStatus.ready,
          bookings: List.unmodifiable(merged),
          message: merged.isEmpty ? 'You have no service bookings yet.' : '',
        ),
      );
    } catch (_) {
      if (_disposed || generation != _bookingListGeneration) return;
      _set(
        _copy(
          status: ServiceBookingStatus.failure,
          message: 'Couldn’t refresh service bookings.',
        ),
      );
    }
  }

  Future<ServiceBooking?> refresh(ServiceBooking booking) async {
    if (_disposed) return null;
    final request = Object();
    _bookingReads[booking.id] = request;
    bool current() =>
        !_disposed && identical(_bookingReads[booking.id], request);
    try {
      final value = await _remote.booking(booking.id);
      if (!current()) return null;
      if (value.id != booking.id ||
          value.revision < booking.revision ||
          value.revision < (bookingFor(booking.id)?.revision ?? 0)) {
        throw const FormatException(
          'The booking response is stale or belongs to another booking.',
        );
      }
      return _recordBooking(value);
    } catch (_) {
      if (!current()) return null;
      _set(
        _copy(
          status: ServiceBookingStatus.failure,
          message: 'Couldn’t refresh this booking.',
        ),
      );
      return null;
    } finally {
      if (current()) _bookingReads.remove(booking.id);
    }
  }

  Future<ServiceBooking?> reschedule(
    ServiceBooking booking,
    ServiceSlot slot,
    String reason,
  ) async {
    if (!booking.allows('RESCHEDULE') ||
        reason.trim().length < 3 ||
        (_requiresServiceLocation && _rescheduleBookingId != booking.id)) {
      return null;
    }
    final held = await hold(slot);
    if (held == null) return null;
    return _mutate(
      booking,
      () =>
          _remote.reschedule(booking: booking, holdId: held.id, reason: reason),
    );
  }

  Future<ServiceBooking?> cancel(ServiceBooking booking, String reason) {
    if (!booking.allows('CANCEL') || reason.trim().length < 3) {
      return Future.value();
    }
    return _mutate(
      booking,
      () => _remote.cancel(booking: booking, reason: reason),
    );
  }

  Future<ServiceBooking?> confirmCompletion(ServiceBooking booking) {
    if (!booking.allows('CONFIRM_COMPLETION')) return Future.value();
    return _mutate(booking, () => _remote.confirmCompletion(booking));
  }

  Future<ServiceBooking?> dispute(ServiceBooking booking, String reason) {
    if (!booking.allows('DISPUTE') || reason.trim().length < 3) {
      return Future.value();
    }
    return _mutate(
      booking,
      () => _remote.dispute(booking: booking, reason: reason),
    );
  }

  Future<ServiceBooking?> providerTransition(
    ServiceBooking booking,
    String status, {
    String reason = '',
  }) => _mutate(
    booking,
    () => _remote.providerTransition(
      booking: booking,
      status: status,
      reason: reason,
    ),
  );

  Future<ServiceBooking?> start(ServiceBooking booking, String otp) {
    if (!RegExp(r'^[0-9]{6}$').hasMatch(otp)) return Future.value();
    return _mutate(booking, () => _remote.start(booking: booking, otp: otp));
  }

  Future<ServiceBooking?> complete(
    ServiceBooking booking,
    String photoAssetId,
  ) {
    if (photoAssetId.trim().isEmpty) return Future.value();
    return _mutate(
      booking,
      () => _remote.complete(booking: booking, photoAssetId: photoAssetId),
    );
  }

  Future<ServiceBooking?> _mutate(
    ServiceBooking current,
    Future<ServiceBooking> Function() action,
  ) async {
    _set(
      _copy(
        status: ServiceBookingStatus.submitting,
        booking: current,
        clearMessage: true,
      ),
    );
    try {
      return _accept(await action());
    } on ApiConflictFailure {
      _set(
        _copy(
          status: ServiceBookingStatus.conflict,
          booking: current,
          message: 'This booking changed. Refresh before trying again.',
        ),
      );
      return null;
    } catch (_) {
      _set(
        _copy(
          status: ServiceBookingStatus.failure,
          booking: current,
          message: 'The booking action could not be completed.',
        ),
      );
      return null;
    }
  }

  ServiceBooking _accept(ServiceBooking value) =>
      _recordBooking(value, clearHold: true);

  ServiceBooking _recordBooking(
    ServiceBooking value, {
    bool clearHold = false,
  }) {
    final prior = bookingFor(value.id);
    if (prior != null && prior.revision > value.revision) return prior;
    _set(
      _copy(
        status: ServiceBookingStatus.success,
        booking: value,
        bookings: _replaceBooking(_state.bookings, value),
        clearHold: clearHold,
      ),
    );
    return value;
  }

  ServiceBookingState _copy({
    ServiceBookingStatus? status,
    String? postalCode,
    List<ServiceOffering>? offerings,
    ServiceOffering? offering,
    List<ServiceSlot>? slots,
    ServiceSlotHold? hold,
    ServiceBooking? booking,
    List<ServiceBooking>? bookings,
    List<CustomerAddress>? addresses,
    String? selectedAddressId,
    bool clearSelectedAddress = false,
    String? message,
    bool clearHold = false,
    bool clearMessage = false,
  }) => ServiceBookingState(
    status: status ?? _state.status,
    postalCode: postalCode ?? _state.postalCode,
    offerings: offerings ?? _state.offerings,
    offering: offering ?? _state.offering,
    slots: slots ?? _state.slots,
    hold: clearHold ? null : hold ?? _state.hold,
    booking: booking ?? _state.booking,
    bookings: bookings ?? _state.bookings,
    addresses: addresses ?? _state.addresses,
    selectedAddressId: clearSelectedAddress
        ? null
        : selectedAddressId ?? _state.selectedAddressId,
    message: clearMessage
        ? null
        : message?.isEmpty == true
        ? null
        : message ?? _state.message,
  );

  void _set(ServiceBookingState value) {
    if (_disposed) return;
    _state = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _selectionGeneration++;
    final hold = _state.hold;
    if (hold != null) unawaited(_releaseHoldQuietly(hold.id));
    super.dispose();
  }
}

bool _sameBookingMoney(CatalogMoney a, CatalogMoney b) =>
    a.amountMinor == b.amountMinor && a.currency == b.currency;

bool _sameBookingPayment(CustomerPayment a, CustomerPayment b) =>
    a.id == b.id &&
    a.orderReference == b.orderReference &&
    a.method == b.method &&
    _sameBookingMoney(a.amount, b.amount);

bool _sameInitialBookingTerms(ServiceBooking a, ServiceBooking b) =>
    a.id == b.id &&
    a.offering.id == b.offering.id &&
    a.slot.id == b.slot.id &&
    a.offering.paymentMode == b.offering.paymentMode &&
    _sameBookingMoney(a.price, b.price) &&
    _sameBookingMoney(a.amountDue, b.amountDue) &&
    _sameBookingPayment(a.payment, b.payment) &&
    (a.tender == null
        ? b.tender == null
        : b.tender != null && a.tender!.sameAmounts(b.tender!));

List<ServiceBooking> _replaceBooking(
  List<ServiceBooking> values,
  ServiceBooking replacement,
) => List<ServiceBooking>.unmodifiable([
  replacement,
  ...values.where((value) => value.id != replacement.id),
]);

Map<String, Object?> _bookingObject(Object? value, String label) {
  if (value is! Map<String, Object?>) {
    throw FormatException('$label must be an object.');
  }
  return value;
}

String _bookingString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$key must be a non-empty string.');
  }
  return value;
}

int _bookingInteger(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int) throw FormatException('$key must be an integer.');
  return value;
}

double _bookingNumber(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! num) throw FormatException('$key must be a number.');
  return value.toDouble();
}

bool _bookingBoolean(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! bool) throw FormatException('$key must be a boolean.');
  return value;
}

List<Object?> _bookingList(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! List<Object?>) throw FormatException('$key must be a list.');
  return value;
}

DateTime _bookingInstant(Map<String, Object?> json, String key) {
  final raw = _bookingString(json, key);
  final value = DateTime.tryParse(raw);
  if (value == null ||
      !RegExp(r'(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$').hasMatch(raw)) {
    throw FormatException('$key must include an explicit timezone.');
  }
  return value.toUtc();
}
