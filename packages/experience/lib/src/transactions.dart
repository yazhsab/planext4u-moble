import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'catalog.dart';
import 'commerce.dart';
import 'facility_checkout.dart';
import 'delivery_codes.dart';
import 'shipment_fulfillment.dart';
import 'wallet_cash.dart';
import 'payment_recovery_discovery.dart';
import 'payment_command_journal.dart';

final class CustomerAddress {
  const CustomerAddress({
    required this.id,
    required this.label,
    required this.postalCode,
    required this.locality,
    this.line1 = '',
    this.line2 = '',
    this.latitude,
    this.longitude,
    this.serviceable = true,
    this.isDefault = false,
    this.revision = 1,
  });
  factory CustomerAddress.fromJson(Object? value) {
    final json = _txObject(value, 'address');
    return CustomerAddress(
      id: _txString(json, 'id'),
      label: _txString(json, 'label'),
      postalCode: _txString(json, 'postal_code'),
      locality: _txString(json, 'locality'),
      line1: json['line1'] as String? ?? '',
      line2: json['line2'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      serviceable: json['serviceable'] as bool? ?? true,
      isDefault: json['default'] as bool? ?? false,
      revision: json['revision'] as int? ?? 1,
    );
  }
  final String id;
  final String label;
  final String postalCode;
  final String locality;
  final String line1;
  final String line2;
  final double? latitude;
  final double? longitude;
  final bool serviceable;
  final bool isDefault;
  final int revision;
}

final class CustomerAddressDraft {
  const CustomerAddressDraft({
    required this.label,
    required this.line1,
    required this.postalCode,
    required this.locality,
    this.line2 = '',
    this.latitude,
    this.longitude,
    this.isDefault = false,
  });
  final String label;
  final String line1;
  final String line2;
  final String postalCode;
  final String locality;
  final double? latitude;
  final double? longitude;
  final bool isDefault;
  Map<String, Object?> toJson() => {
    'label': label.trim(),
    'line1': line1.trim(),
    if (line2.trim().isNotEmpty) 'line2': line2.trim(),
    'postal_code': postalCode.trim(),
    'locality': locality.trim(),
    if (latitude != null) 'latitude': latitude,
    if (longitude != null) 'longitude': longitude,
    'default': isDefault,
  };
}

final class CustomerDeliverySlot {
  const CustomerDeliverySlot({
    required this.id,
    required this.country,
    required this.windowStart,
    required this.windowEnd,
    required this.fee,
    required this.capacity,
  });
  factory CustomerDeliverySlot.fromJson(Object? value) {
    final json = _txObject(value, 'delivery slot');
    final start = _txInstant(json, 'window_start');
    final end = _txInstant(json, 'window_end');
    final capacity = _txInteger(json, 'capacity');
    if (!end.isAfter(start) || capacity < 0) {
      throw const FormatException('Delivery slot is invalid.');
    }
    return CustomerDeliverySlot(
      id: _txString(json, 'id'),
      country: _txString(json, 'country'),
      windowStart: start,
      windowEnd: end,
      fee: CatalogMoney.fromJson(json['fee']),
      capacity: capacity,
    );
  }
  final String id;
  final String country;
  final DateTime windowStart;
  final DateTime windowEnd;
  final CatalogMoney fee;
  final int capacity;
}

enum CustomerPaymentMethod { razorpay, paystack, cod, wallet }

extension CustomerPaymentMethodWire on CustomerPaymentMethod {
  String get wireValue => switch (this) {
    CustomerPaymentMethod.razorpay => 'RAZORPAY',
    CustomerPaymentMethod.paystack => 'PAYSTACK',
    CustomerPaymentMethod.cod => 'COD',
    CustomerPaymentMethod.wallet => 'WALLET',
  };
  String get label => switch (this) {
    CustomerPaymentMethod.razorpay => 'Razorpay',
    CustomerPaymentMethod.paystack => 'Paystack',
    CustomerPaymentMethod.cod => 'Cash on delivery',
    CustomerPaymentMethod.wallet => 'Planext points',
  };
}

CustomerPaymentMethod _paymentMethod(Object? value) => switch (value) {
  'RAZORPAY' => CustomerPaymentMethod.razorpay,
  'PAYSTACK' => CustomerPaymentMethod.paystack,
  'COD' => CustomerPaymentMethod.cod,
  'WALLET' => CustomerPaymentMethod.wallet,
  _ => throw const FormatException('Payment method is invalid.'),
};

final class CheckoutQuote {
  const CheckoutQuote({
    required this.id,
    required this.cartRevision,
    required this.items,
    required this.address,
    required this.delivery,
    required this.subtotal,
    required this.discount,
    required this.tax,
    required this.fees,
    required this.walletApplied,
    required this.walletPointsRedeemed,
    required this.total,
    required this.promotionCode,
    required this.pricingPolicyVersion,
    required this.paymentMethods,
    required this.warnings,
    required this.allowedActions,
    required this.expiresAt,
    this.cashWalletApplied,
    this.fulfillment = const CustomerFulfillmentInfo(),
  });
  factory CheckoutQuote.fromJson(Object? value) {
    final json = _txObject(value, 'checkout quote');
    final methods = _txList(
      json,
      'payment_methods',
    ).map(_paymentMethod).toList(growable: false);
    final actions = _txList(json, 'allowed_actions').cast<String>().toSet();
    if (!actions.contains('PLACE_ORDER') || methods.isEmpty) {
      throw const FormatException('Quote has no allowed placement action.');
    }
    final cash = json['cash_wallet_applied'] == null
        ? null
        : CatalogMoney.fromJson(json['cash_wallet_applied']);
    if (cash != null) {
      final total = CatalogMoney.fromJson(json['total']);
      final subtotal = CatalogMoney.fromJson(json['subtotal']);
      final discount = CatalogMoney.fromJson(json['discount']);
      final tax = CatalogMoney.fromJson(json['tax']);
      final fees = CatalogMoney.fromJson(json['fees']);
      final points = CatalogMoney.fromJson(json['wallet_applied']);
      if (cash.amountMinor < 1 ||
          cash.amountMinor > 9007199254740991 ||
          [
            cash,
            subtotal,
            discount,
            tax,
            fees,
            points,
          ].any((m) => m.currency != total.currency) ||
          subtotal.amountMinor -
                  discount.amountMinor +
                  tax.amountMinor +
                  fees.amountMinor !=
              total.amountMinor + points.amountMinor + cash.amountMinor) {
        throw const FormatException(
          'Money, points and payment totals do not reconcile.',
        );
      }
    }
    return CheckoutQuote(
      fulfillment: CustomerFulfillmentInfo.fromJson(json),
      cashWalletApplied: cash,
      id: _txString(json, 'id'),
      cartRevision: _txInteger(json, 'cart_revision'),
      items: List<CartLine>.unmodifiable(
        _txList(json, 'items').map(CartLine.fromJson),
      ),
      address: CustomerAddress.fromJson(json['address']),
      delivery: CustomerDeliverySlot.fromJson(json['delivery']),
      subtotal: CatalogMoney.fromJson(json['subtotal']),
      discount: CatalogMoney.fromJson(json['discount']),
      tax: CatalogMoney.fromJson(json['tax']),
      fees: CatalogMoney.fromJson(json['fees']),
      walletApplied: CatalogMoney.fromJson(json['wallet_applied']),
      walletPointsRedeemed: _txInteger(json, 'wallet_points_redeemed'),
      total: CatalogMoney.fromJson(json['total']),
      promotionCode: json['promotion_code'] as String? ?? '',
      pricingPolicyVersion: _txString(json, 'pricing_policy_version'),
      paymentMethods: List.unmodifiable(methods),
      warnings: List<String>.unmodifiable(
        _txList(json, 'warnings').cast<String>(),
      ),
      allowedActions: Set.unmodifiable(actions),
      expiresAt: _txInstant(json, 'expires_at'),
    );
  }
  final CatalogMoney? cashWalletApplied;
  final CustomerFulfillmentInfo fulfillment;
  final String id;
  final int cartRevision;
  final List<CartLine> items;
  final CustomerAddress address;
  final CustomerDeliverySlot delivery;
  final CatalogMoney subtotal;
  final CatalogMoney discount;
  final CatalogMoney tax;
  final CatalogMoney fees;
  final CatalogMoney walletApplied;
  final int walletPointsRedeemed;
  final CatalogMoney total;
  final String promotionCode;
  final String pricingPolicyVersion;
  final List<CustomerPaymentMethod> paymentMethods;
  final List<String> warnings;
  final Set<String> allowedActions;
  final DateTime expiresAt;
}

final class CustomerPayment {
  const CustomerPayment({
    required this.id,
    required this.orderReference,
    required this.method,
    required this.status,
    required this.amount,
    required this.allowedActions,
    required this.updatedAt,
    this.providerReference,
    this.providerTransactionReference,
    this.providerRefundReference,
    this.clientHandoff,
    this.codCollectedAmount,
    this.codCancelledAmount,
  });
  factory CustomerPayment.fromJson(Object? value) {
    final json = _txObject(value, 'payment');
    return CustomerPayment(
      id: _txString(json, 'id'),
      orderReference: _txString(json, 'order_reference'),
      method: _paymentMethod(json['method']),
      status: _txString(json, 'status'),
      amount: CatalogMoney.fromJson(json['amount']),
      codCollectedAmount: json['cod_collected_amount'] == null
          ? null
          : CatalogMoney.fromJson(json['cod_collected_amount']),
      codCancelledAmount: json['cod_cancelled_amount'] == null
          ? null
          : CatalogMoney.fromJson(json['cod_cancelled_amount']),
      providerReference: json['provider_reference'] as String?,
      providerTransactionReference:
          json['provider_transaction_reference'] as String?,
      providerRefundReference: json['provider_refund_reference'] as String?,
      clientHandoff: json['client_handoff'] == null
          ? null
          : PaymentClientHandoff.fromJson(json['client_handoff']),
      allowedActions: Set.unmodifiable(
        _txList(json, 'allowed_actions').cast<String>(),
      ),
      updatedAt: _txInstant(json, 'updated_at'),
    );
  }
  final String id;
  final String orderReference;
  final CustomerPaymentMethod method;
  final String status;
  final CatalogMoney amount;
  final CatalogMoney? codCollectedAmount;
  final CatalogMoney? codCancelledAmount;
  final String? providerReference;
  final String? providerTransactionReference;
  final String? providerRefundReference;
  final PaymentClientHandoff? clientHandoff;
  final Set<String> allowedActions;
  final DateTime updatedAt;
  // Unknown and refund-reconciliation states must retain their recovery hint.
  // A bad client signature alone is not authoritative proof of no bank charge.
  bool get pending => !terminal;
  bool get canContinuePayment =>
      {
        CustomerPaymentMethod.razorpay,
        CustomerPaymentMethod.paystack,
      }.contains(method) &&
      const {
        'PROVIDER_ORDER_CREATED',
        'AUTHORISATION_PENDING',
      }.contains(status) &&
      clientHandoff?.isValid == true;
  bool get canRetryPayment =>
      status == 'FAILED_RETRYABLE' && allowedActions.contains('RETRY');
  bool get needsReview =>
      pending &&
      !const {
        'PROVIDER_ORDER_CREATED',
        'AUTHORISATION_PENDING',
        'AUTHORISED',
        'FAILED_RETRYABLE',
      }.contains(status);
  bool get successful => const {'CAPTURED', 'RECONCILED'}.contains(status);
  bool get terminal => confirmedPaymentTerminalStatuses.contains(status);
}

final class PaymentClientHandoff {
  const PaymentClientHandoff({
    required this.type,
    required this.publicKey,
    this.providerOrderId,
    this.accessCode,
    this.authorizationUrl,
  });

  factory PaymentClientHandoff.fromJson(Object? value) {
    final json = _txObject(value, 'payment client handoff');
    final type = _txString(json, 'type');
    final publicKey = _txString(json, 'public_key');
    final handoff = PaymentClientHandoff(
      type: type,
      publicKey: publicKey,
      providerOrderId: json['provider_order_id'] as String?,
      accessCode: json['access_code'] as String?,
      authorizationUrl: json['authorization_url'] == null
          ? null
          : Uri.tryParse(json['authorization_url']! as String),
    );
    if (!handoff.isValid) {
      throw const FormatException('Payment client handoff is invalid.');
    }
    return handoff;
  }

  final String type;
  final String publicKey;
  final String? providerOrderId;
  final String? accessCode;
  final Uri? authorizationUrl;

  bool get isValid {
    if (type == 'RAZORPAY_CHECKOUT') {
      return publicKey.startsWith('rzp_') &&
          providerOrderId != null &&
          providerOrderId!.isNotEmpty &&
          accessCode == null &&
          authorizationUrl == null;
    }
    if (type == 'PAYSTACK_CHECKOUT') {
      return publicKey.startsWith('pk_') &&
          accessCode != null &&
          accessCode!.isNotEmpty &&
          authorizationUrl != null &&
          authorizationUrl!.scheme == 'https' &&
          authorizationUrl!.host == 'checkout.paystack.com' &&
          providerOrderId == null;
    }
    return false;
  }
}

final class OrderTimelineEvent {
  const OrderTimelineEvent({
    required this.status,
    required this.actor,
    required this.createdAt,
    this.reason = '',
  });
  factory OrderTimelineEvent.fromJson(Object? value) {
    final json = _txObject(value, 'timeline event');
    return OrderTimelineEvent(
      status: _txString(json, 'status'),
      actor: _txString(json, 'actor'),
      createdAt: _txInstant(json, 'created_at'),
      reason: json['reason'] as String? ?? '',
    );
  }
  final String status;
  final String actor;
  final DateTime createdAt;
  final String reason;
}

final class CustomerOrder {
  const CustomerOrder({
    required this.id,
    required this.revision,
    required this.status,
    required this.total,
    required this.paymentMethod,
    required this.lines,
    required this.deliveryWindowStart,
    required this.deliveryWindowEnd,
    required this.allowedActions,
    required this.timeline,
    required this.createdAt,
    this.returnState,
    this.rating,
    this.proof,
    this.shipments = const [],
    this.paymentId,
    this.cashWalletApplied,
    this.rewardPointsApplied,
    this.cashDebitId,
    this.fulfillment = const CustomerFulfillmentInfo(),
  });
  factory CustomerOrder.fromJson(Object? value) {
    final json = _txObject(value, 'order');
    final snapshot = _txObject(json['snapshot'], 'checkout snapshot');
    final returnValue = json['return'];
    final ratingValue = json['rating'];
    final shipments = (json['shipments'] as List<Object?>? ?? const [])
        .map(CustomerOrderShipment.fromJson)
        .toList(growable: false);
    if (shipments.map((value) => value.id).toSet().length != shipments.length ||
        shipments.map((value) => value.vendorId).toSet().length !=
            shipments.length) {
      throw const FormatException(
        'Order shipments contain duplicate references.',
      );
    }
    return CustomerOrder(
      fulfillment: CustomerFulfillmentInfo.fromJson(snapshot),
      id: _txString(json, 'id'),
      revision: _txInteger(json, 'revision'),
      status: _txString(json, 'status'),
      total: CatalogMoney.fromJson(snapshot['total']),
      paymentMethod: _paymentMethod(snapshot['payment_method']),
      paymentId: snapshot['payment_id'] as String?,
      cashWalletApplied: snapshot['cash_tender'] == null
          ? null
          : CatalogMoney.fromJson(
              _txObject(snapshot['cash_tender'], 'money tender')['amount'],
            ),
      cashDebitId: snapshot['cash_tender'] == null
          ? null
          : _txString(
              _txObject(snapshot['cash_tender'], 'money tender'),
              'debit_id',
            ),
      rewardPointsApplied: snapshot['wallet_applied'] == null
          ? null
          : CatalogMoney.fromJson(snapshot['wallet_applied']),
      lines: List<CustomerOrderLine>.unmodifiable(
        _txList(snapshot, 'lines').map(CustomerOrderLine.fromJson),
      ),
      deliveryWindowStart: _txInstant(
        _txObject(snapshot['delivery'], 'order delivery'),
        'window_start',
      ),
      deliveryWindowEnd: _txInstant(
        _txObject(snapshot['delivery'], 'order delivery'),
        'window_end',
      ),
      allowedActions: Set.unmodifiable(
        _txList(json, 'allowed_actions').cast<String>(),
      ),
      timeline: List<OrderTimelineEvent>.unmodifiable(
        _txList(json, 'timeline').map(OrderTimelineEvent.fromJson),
      ),
      createdAt: _txInstant(json, 'created_at'),
      returnState: returnValue is Map<String, Object?>
          ? returnValue['status'] as String?
          : null,
      rating: ratingValue is Map<String, Object?>
          ? ratingValue['score'] as int?
          : null,
      shipments: List.unmodifiable(shipments),
      proof: json['proof'] == null
          ? null
          : CustomerDeliveryProof.fromJson(json['proof']),
    );
  }
  final String id;
  final int revision;
  final String status;
  final CatalogMoney total;
  final CustomerPaymentMethod paymentMethod;
  final List<CustomerOrderLine> lines;
  final DateTime deliveryWindowStart;
  final DateTime deliveryWindowEnd;
  final Set<String> allowedActions;
  final List<OrderTimelineEvent> timeline;
  final DateTime createdAt;
  final String? returnState;
  final int? rating;
  final CustomerDeliveryProof? proof;
  final List<CustomerOrderShipment> shipments;
  final String? paymentId;
  final CatalogMoney? cashWalletApplied;
  final CatalogMoney? rewardPointsApplied;
  final String? cashDebitId;
  final CustomerFulfillmentInfo fulfillment;
  CatalogMoney get reviewTotal => cashWalletApplied == null
      ? total
      : CatalogMoney(
          amountMinor:
              total.amountMinor +
              cashWalletApplied!.amountMinor +
              (rewardPointsApplied?.amountMinor ?? 0),
          currency: total.currency,
        );
  String get paymentLabel => cashWalletApplied == null
      ? paymentMethod.label
      : paymentMethod == CustomerPaymentMethod.wallet
      ? (rewardPointsApplied?.amountMinor ?? 0) > 0
            ? 'Money & points'
            : 'Money balance'
      : '${paymentMethod.label} + money';
}

final class CustomerOrderLine {
  const CustomerOrderLine({
    required this.variantId,
    required this.itemName,
    required this.variantName,
    required this.quantity,
    required this.lineTotal,
    this.vendorId = '',
  });

  factory CustomerOrderLine.fromJson(Object? value) {
    final json = _txObject(value, 'order line');
    final quantity = _txInteger(json, 'quantity');
    if (quantity < 1) {
      throw const FormatException('Order line quantity is invalid.');
    }
    return CustomerOrderLine(
      vendorId: json['vendor_id'] as String? ?? '',
      variantId: _txString(json, 'variant_id'),
      itemName: _txString(json, 'item_name'),
      variantName: _txString(json, 'variant_name'),
      quantity: quantity,
      lineTotal: CatalogMoney.fromJson(json['line_total']),
    );
  }

  final String variantId;
  final String vendorId;
  final String itemName;
  final String variantName;
  final int quantity;
  final CatalogMoney lineTotal;
}

final class CustomerOrderShipment {
  const CustomerOrderShipment({
    required this.id,
    required this.vendorId,
    required this.revision,
    required this.status,
    required this.lines,
    required this.total,
    required this.allowedActions,
    required this.timeline,
    required this.createdAt,
    required this.updatedAt,
    this.amountDue,
    this.walletApplied,
    this.proof,
    this.refundState = '',
  });

  factory CustomerOrderShipment.fromJson(Object? value) {
    final json = _txObject(value, 'order shipment');
    final vendorId = _txString(json, 'vendor_id');
    final revision = _txInteger(json, 'revision');
    final lines = _txList(
      json,
      'lines',
    ).map(CustomerOrderLine.fromJson).toList();
    if (revision < 1 ||
        lines.isEmpty ||
        lines.any((line) => line.vendorId != vendorId)) {
      throw const FormatException(
        'The shipment revision or merchant lines are invalid.',
      );
    }
    return CustomerOrderShipment(
      id: _txString(json, 'id'),
      vendorId: vendorId,
      revision: revision,
      status: _txString(json, 'status'),
      refundState: json['refund_state'] as String? ?? '',
      lines: List.unmodifiable(lines),
      total: CatalogMoney.fromJson(json['total']),
      amountDue: json['amount_due'] == null
          ? null
          : CatalogMoney.fromJson(json['amount_due']),
      walletApplied: json['wallet_applied'] == null
          ? null
          : CatalogMoney.fromJson(json['wallet_applied']),
      allowedActions: Set.unmodifiable(
        _txList(json, 'allowed_actions').cast<String>(),
      ),
      timeline: List.unmodifiable(
        _txList(json, 'timeline').map(OrderTimelineEvent.fromJson),
      ),
      proof: json['proof'] == null
          ? null
          : CustomerDeliveryProof.fromJson(json['proof']),
      createdAt: _txInstant(json, 'created_at'),
      updatedAt: _txInstant(json, 'updated_at'),
    );
  }

  final String id;
  final String vendorId;
  final int revision;
  final String status;
  final String refundState;
  final List<CustomerOrderLine> lines;
  final CatalogMoney total;
  final CatalogMoney? amountDue;
  final CatalogMoney? walletApplied;
  final Set<String> allowedActions;
  final List<OrderTimelineEvent> timeline;
  final CustomerDeliveryProof? proof;
  final DateTime createdAt;
  final DateTime updatedAt;
}

final class CustomerDeliveryProof {
  const CustomerDeliveryProof({
    required this.policyVersion,
    required this.otpVerified,
    this.photoAssetId,
    this.recipientName,
    this.signedAt,
  });

  factory CustomerDeliveryProof.fromJson(Object? value) {
    final json = _txObject(value, 'delivery proof');
    return CustomerDeliveryProof(
      policyVersion: _txString(json, 'policy_version'),
      otpVerified: json['otp_verified'] as bool? ?? false,
      photoAssetId: json['photo_asset_id'] as String?,
      recipientName: json['recipient_name'] as String?,
      signedAt: json['signed_at'] == null
          ? null
          : _txInstant(json, 'signed_at'),
    );
  }

  final String policyVersion;
  final bool otpVerified;
  final String? photoAssetId;
  final String? recipientName;
  final DateTime? signedAt;
}

final class WalletEntry {
  const WalletEntry({
    required this.id,
    required this.type,
    required this.category,
    required this.sourceReference,
    required this.deltaPoints,
    required this.balanceAfter,
    required this.createdAt,
    this.originalExpiryAt,
  });
  factory WalletEntry.fromJson(Object? value) {
    final json = _txObject(value, 'wallet entry');
    return WalletEntry(
      id: _txString(json, 'id'),
      type: _txString(json, 'type'),
      category: _txString(json, 'category'),
      sourceReference: _txString(json, 'source_reference'),
      deltaPoints: _txInteger(json, 'delta_points'),
      balanceAfter: _txInteger(json, 'balance_after'),
      createdAt: _txInstant(json, 'created_at'),
      originalExpiryAt: json['original_expiry_at'] == null
          ? null
          : DateTime.parse(json['original_expiry_at']! as String).toUtc(),
    );
  }
  final String id;
  final String type;
  final String category;
  final String sourceReference;
  final int deltaPoints;
  final int balanceAfter;
  final DateTime createdAt;
  final DateTime? originalExpiryAt;
}

final class WalletAccount {
  const WalletAccount({required this.balance, required this.entries});
  factory WalletAccount.fromJson(Object? value) {
    final json = _txObject(value, 'wallet account');
    final account = WalletAccount(
      balance: _txInteger(json, 'balance'),
      entries: List<WalletEntry>.unmodifiable(
        _txList(json, 'entries').map(WalletEntry.fromJson),
      ),
    );
    if (!account.reconciles) {
      throw const FormatException('Wallet ledger does not reconcile.');
    }
    return account;
  }
  final int balance;
  final List<WalletEntry> entries;
  bool get reconciles {
    var expected = 0;
    for (final entry in entries) {
      expected += entry.deltaPoints;
      if (expected != entry.balanceAfter || expected < 0) return false;
    }
    return expected == balance;
  }
}

final class ReferralProfile {
  const ReferralProfile({
    required this.code,
    required this.shareUrl,
    required this.senderPoints,
    required this.recipientPoints,
    required this.rewarded,
    this.pendingCode = '',
  });
  factory ReferralProfile.fromJson(Object? value) {
    final json = _txObject(value, 'referral profile');
    return ReferralProfile(
      code: _txString(json, 'code'),
      shareUrl: json['share_url'] as String? ?? '',
      senderPoints: _txInteger(json, 'sender_points'),
      recipientPoints: _txInteger(json, 'recipient_points'),
      pendingCode: json['pending_code'] as String? ?? '',
      rewarded: json['rewarded'] as bool? ?? false,
    );
  }
  final String code;
  final String shareUrl;
  final int senderPoints;
  final int recipientPoints;
  final String pendingCode;
  final bool rewarded;
}

final class WalletRefillOffer {
  const WalletRefillOffer({
    required this.id,
    required this.country,
    required this.points,
    required this.bonusPoints,
    required this.price,
    required this.paymentMethods,
  });
  factory WalletRefillOffer.fromJson(Object? value) {
    final json = _txObject(value, 'wallet refill offer');
    return WalletRefillOffer(
      id: _txString(json, 'id'),
      country: _txString(json, 'country'),
      points: _txInteger(json, 'points'),
      bonusPoints: _txInteger(json, 'bonus_points'),
      price: CatalogMoney.fromJson(json['price']),
      paymentMethods: List<CustomerPaymentMethod>.unmodifiable(
        _txList(json, 'payment_methods').map(_paymentMethod),
      ),
    );
  }
  final String id;
  final String country;
  final int points;
  final int bonusPoints;
  final CatalogMoney price;
  final List<CustomerPaymentMethod> paymentMethods;
  int get totalPoints => points + bonusPoints;
}

final class RewardCampaign {
  const RewardCampaign({
    required this.id,
    required this.title,
    required this.description,
    required this.points,
    required this.endsAt,
  });
  factory RewardCampaign.fromJson(Object? value) {
    final json = _txObject(value, 'reward campaign');
    return RewardCampaign(
      id: _txString(json, 'id'),
      title: _txString(json, 'title'),
      description: _txString(json, 'description'),
      points: _txInteger(json, 'points'),
      endsAt: _txInstant(json, 'ends_at'),
    );
  }
  final String id;
  final String title;
  final String description;
  final int points;
  final DateTime endsAt;
}

final class WalletExperience {
  const WalletExperience({
    required this.account,
    required this.referral,
    required this.refills,
    required this.campaigns,
  });
  factory WalletExperience.fromJson(Object? value) {
    final json = _txObject(value, 'wallet experience');
    return WalletExperience(
      account: WalletAccount.fromJson(json['account']),
      referral: ReferralProfile.fromJson(json['referral']),
      refills: List<WalletRefillOffer>.unmodifiable(
        _txList(json, 'refills').map(WalletRefillOffer.fromJson),
      ),
      campaigns: List<RewardCampaign>.unmodifiable(
        _txList(json, 'campaigns').map(RewardCampaign.fromJson),
      ),
    );
  }
  final WalletAccount account;
  final ReferralProfile referral;
  final List<WalletRefillOffer> refills;
  final List<RewardCampaign> campaigns;
}

final class WalletRefillResult {
  const WalletRefillResult({required this.offer, required this.payment});
  factory WalletRefillResult.fromJson(Object? value) {
    final json = _txObject(value, 'wallet refill result');
    return WalletRefillResult(
      offer: WalletRefillOffer.fromJson(json['offer']),
      payment: CustomerPayment.fromJson(json['payment']),
    );
  }
  final WalletRefillOffer offer;
  final CustomerPayment payment;
}

final class PlaceOrderResult {
  const PlaceOrderResult({
    required this.quote,
    required this.payment,
    required this.order,
    this.cashWalletDebit,
  });
  factory PlaceOrderResult.fromJson(Object? value) {
    final json = _txObject(value, 'place order result');
    return PlaceOrderResult(
      cashWalletDebit: json['cash_wallet_debit'] == null
          ? null
          : CashWalletEntry.fromJson(json['cash_wallet_debit']),
      quote: CheckoutQuote.fromJson(json['quote']),
      payment: CustomerPayment.fromJson(json['payment']),
      order: CustomerOrder.fromJson(json['order']),
    );
  }
  final CashWalletEntry? cashWalletDebit;
  final CheckoutQuote quote;
  final CustomerPayment payment;
  final CustomerOrder order;
}

abstract interface class TransactionRemote {
  Future<List<CustomerAddress>> addresses();
  Future<CustomerAddress> createAddress(
    CustomerAddressDraft value, {
    String? idempotencyKey,
  });
  Future<CustomerAddress> updateAddress(
    CustomerAddress current,
    CustomerAddressDraft value, {
    String? idempotencyKey,
  });
  Future<void> deleteAddress(CustomerAddress value, {String? idempotencyKey});
  Future<List<CustomerDeliverySlot>> deliverySlots();
  Future<CheckoutQuote> quote({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    String? idempotencyKey,
  });
  Future<PlaceOrderResult> place({
    required String quoteId,
    required CustomerPaymentMethod method,
    String? idempotencyKey,
  });
  Future<CustomerPayment> payment(String id);
  Future<CustomerPayment> retryPayment(String id, {String? idempotencyKey});
  Future<List<CustomerOrder>> orders();
  Future<CustomerOrder> order(String id);
  Future<CustomerOrder> cancel({
    required CustomerOrder order,
    required String reason,
  });
  Future<CustomerOrder> confirmDelivery(CustomerOrder order);
  Future<CustomerOrder> requestReturn({
    required CustomerOrder order,
    required List<Map<String, Object?>> lines,
    required String reason,
  });
  Future<CustomerOrder> rate({
    required CustomerOrder order,
    required int score,
    required String comment,
  });
  Future<WalletAccount> wallet();
  Future<WalletExperience> walletExperience();
  Future<ReferralProfile> applyReferral(String code);
  Future<WalletRefillResult> createWalletRefill({
    required String offerId,
    required CustomerPaymentMethod method,
  });
}

abstract interface class TransactionShipmentRemote {
  Future<ShipmentTracking> shipmentTracking(String orderId, String shipmentId);
  Future<OrderConversation> shipmentConversation(
    String orderId,
    String shipmentId,
  );
  Future<ChatMessageRecord> sendShipmentMessage(
    String conversationId,
    String body, {
    required String idempotencyKey,
  });
  Future<CustomerOrder> confirmShipment(
    String orderId,
    CustomerOrderShipment shipment, {
    required String idempotencyKey,
  });
}

final class TransactionApi
    implements
        TransactionRemote,
        TransactionShipmentRemote,
        CashWalletRemote,
        CashTenderRemote,
        FacilityTenderRemote,
        DeliveryCodesRemote,
        PaymentRecoveryDiscoveryRemote,
        WalletRefillCommandRemote {
  const TransactionApi(this._client);
  final ApiClient _client;
  @override
  Future<CustomerPaymentRecoveryPage> paymentRecovery({String cursor = ''}) =>
      PaymentRecoveryDiscoveryApi(_client).paymentRecovery(cursor: cursor);

  CashWalletApi get _cashApi => CashWalletApi(_client);
  @override
  Future<List<CustomerDeliveryCode>> deliveryCodes(String orderId) =>
      DeliveryCodesApi(_client).deliveryCodes(orderId);
  @override
  Future<void> reissueDeliveryCode(
    String orderId,
    String taskId,
    int expectedRevision, {
    required String idempotencyKey,
  }) => DeliveryCodesApi(_client).reissueDeliveryCode(
    orderId,
    taskId,
    expectedRevision,
    idempotencyKey: idempotencyKey,
  );
  @override
  Future<CheckoutQuote> quoteFromFacility({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    required int cashWalletMinor,
    String? idempotencyKey,
  }) => FacilityCheckoutApi(_client).quoteFromFacility(
    cartRevision: cartRevision,
    addressId: addressId,
    deliverySlotId: deliverySlotId,
    promotionCode: promotionCode,
    walletPoints: walletPoints,
    cashWalletMinor: cashWalletMinor,
    idempotencyKey: idempotencyKey,
  );
  @override
  Future<CashWalletAccount> cashAccount() => _cashApi.cashAccount();
  @override
  Future<List<CashWalletTopup>> cashTopups() => _cashApi.cashTopups();
  @override
  Future<CashWalletTopup> cashTopup(String id) => _cashApi.cashTopup(id);
  @override
  Future<CashWalletTopup> createCashTopup({
    required int amountMinor,
    required String currency,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  }) => _cashApi.createCashTopup(
    amountMinor: amountMinor,
    currency: currency,
    method: method,
    idempotencyKey: idempotencyKey,
  );
  @override
  Future<CustomerPayment> retryCashPayment(
    String id, {
    required String idempotencyKey,
  }) => _cashApi.retryCashPayment(id, idempotencyKey: idempotencyKey);
  @override
  Future<CheckoutQuote> quoteWithCash({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    required int cashWalletMinor,
    String? idempotencyKey,
  }) => _cashApi.quoteWithCash(
    cartRevision: cartRevision,
    addressId: addressId,
    deliverySlotId: deliverySlotId,
    promotionCode: promotionCode,
    walletPoints: walletPoints,
    cashWalletMinor: cashWalletMinor,
    idempotencyKey: idempotencyKey,
  );
  @override
  Future<List<CustomerAddress>> addresses() => _list(
    '/v1/addresses',
    'transaction.list_addresses',
    CustomerAddress.fromJson,
  );
  @override
  Future<CustomerAddress> createAddress(
    CustomerAddressDraft value, {
    String? idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'transaction.create_address',
      method: 'POST',
      path: '/v1/addresses',
      body: value.toJson(),
      idempotencyKey: idempotencyKey,
    ),
    CustomerAddress.fromJson,
  )).value;
  @override
  Future<CustomerAddress> updateAddress(
    CustomerAddress current,
    CustomerAddressDraft value, {
    String? idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'transaction.update_address',
      method: 'PATCH',
      path: '/v1/addresses/${Uri.encodeComponent(current.id)}',
      body: value.toJson(),
      headers: {'If-Match': '"${current.revision}"'},
      idempotencyKey: idempotencyKey,
    ),
    CustomerAddress.fromJson,
  )).value;
  @override
  Future<void> deleteAddress(
    CustomerAddress value, {
    String? idempotencyKey,
  }) async {
    await _client.send(
      ApiRequest.command(
        operation: 'transaction.delete_address',
        method: 'DELETE',
        path: '/v1/addresses/${Uri.encodeComponent(value.id)}',
        body: null,
        headers: {'If-Match': '"${value.revision}"'},
        idempotencyKey: idempotencyKey,
      ),
      (_) {},
    );
  }

  @override
  Future<List<CustomerDeliverySlot>> deliverySlots() => _list(
    '/v1/delivery-slots',
    'transaction.list_delivery_slots',
    CustomerDeliverySlot.fromJson,
  );
  Future<List<T>> _list<T>(
    String path,
    String operation,
    T Function(Object?) decode,
  ) async => (await _client.send(
    ApiRequest.get(operation: operation, path: path),
    (value) => List<T>.unmodifiable(
      _txList(_txObject(value, 'list'), 'items').map(decode),
    ),
  )).value;
  @override
  Future<CheckoutQuote> quote({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    String? idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'transaction.create_quote',
      method: 'POST',
      path: '/v1/checkout/quotes',
      body: {
        'cart_revision': cartRevision,
        'address_id': addressId,
        'delivery_slot_id': deliverySlotId,
        if (promotionCode.isNotEmpty) 'promotion_code': promotionCode,
        'wallet_points': walletPoints,
      },
      idempotencyKey: idempotencyKey,
    ),
    CheckoutQuote.fromJson,
  )).value;
  @override
  Future<PlaceOrderResult> place({
    required String quoteId,
    required CustomerPaymentMethod method,
    String? idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'transaction.place_order',
      method: 'POST',
      path: '/v1/checkout/orders',
      body: {'quote_id': quoteId, 'payment_method': method.wireValue},
      idempotencyKey: idempotencyKey,
    ),
    PlaceOrderResult.fromJson,
  )).value;
  @override
  Future<CustomerPayment> payment(String id) async => (await _client.send(
    ApiRequest.get(
      operation: 'transaction.get_payment',
      path: '/v1/payments/${Uri.encodeComponent(id)}',
    ),
    CustomerPayment.fromJson,
  )).value;
  @override
  Future<CustomerPayment> retryPayment(
    String id, {
    String? idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'transaction.retry_payment',
      method: 'POST',
      path: '/v1/payments/${Uri.encodeComponent(id)}/retry',
      body: const <String, Object?>{},
      idempotencyKey: idempotencyKey,
    ),
    CustomerPayment.fromJson,
  )).value;
  @override
  Future<List<CustomerOrder>> orders() =>
      _list('/v1/orders', 'transaction.list_orders', CustomerOrder.fromJson);
  @override
  Future<CustomerOrder> order(String id) async => (await _client.send(
    ApiRequest.get(
      operation: 'transaction.get_order',
      path: '/v1/orders/${Uri.encodeComponent(id)}',
    ),
    CustomerOrder.fromJson,
  )).value;
  @override
  Future<ShipmentTracking> shipmentTracking(
    String orderId,
    String shipmentId,
  ) async {
    final value = (await _client.send(
      ApiRequest.get(
        operation: 'shipment.get_tracking',
        path:
            '/v1/orders/${Uri.encodeComponent(orderId)}/shipments/${Uri.encodeComponent(shipmentId)}/tracking',
      ),
      ShipmentTracking.fromJson,
    )).value;
    if (value.orderId != orderId || value.shipmentId != shipmentId) {
      throw const FormatException('Tracking does not match this shipment.');
    }
    return value;
  }

  @override
  Future<OrderConversation> shipmentConversation(
    String orderId,
    String shipmentId,
  ) async {
    final value = (await _client.send(
      ApiRequest.get(
        operation: 'shipment.get_conversation',
        path:
            '/v1/orders/${Uri.encodeComponent(orderId)}/shipments/${Uri.encodeComponent(shipmentId)}/conversation',
      ),
      OrderConversation.fromJson,
    )).value;
    if (value.orderId != orderId || value.shipmentId != shipmentId) {
      throw const FormatException('Chat does not match this shipment.');
    }
    return value;
  }

  @override
  Future<ChatMessageRecord> sendShipmentMessage(
    String conversationId,
    String body, {
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'shipment.send_message',
      method: 'POST',
      path: '/v1/order-chats/${Uri.encodeComponent(conversationId)}/messages',
      body: {'body': body},
      idempotencyKey: idempotencyKey,
    ),
    ChatMessageRecord.fromJson,
  )).value;

  @override
  Future<CustomerOrder> confirmShipment(
    String orderId,
    CustomerOrderShipment shipment, {
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'shipment.confirm_delivery',
      method: 'POST',
      path:
          '/v1/orders/${Uri.encodeComponent(orderId)}/shipments/${Uri.encodeComponent(shipment.id)}/confirm',
      headers: {'If-Match': '"${shipment.revision}"'},
      body: const <String, Object?>{},
      idempotencyKey: idempotencyKey,
    ),
    CustomerOrder.fromJson,
  )).value;

  Future<CustomerOrder> _orderCommand(
    CustomerOrder value,
    String suffix,
    Object? body,
  ) async => (await _client.send(
    ApiRequest.command(
      operation: 'transaction.$suffix',
      method: 'POST',
      path: '/v1/orders/${Uri.encodeComponent(value.id)}/$suffix',
      body: body,
      headers: {'If-Match': '"${value.revision}"'},
    ),
    CustomerOrder.fromJson,
  )).value;
  @override
  Future<CustomerOrder> cancel({
    required CustomerOrder order,
    required String reason,
  }) => _orderCommand(order, 'cancel', {'reason': reason});
  @override
  Future<CustomerOrder> confirmDelivery(CustomerOrder order) =>
      _orderCommand(order, 'confirm-delivery', <String, Object?>{});
  @override
  Future<CustomerOrder> requestReturn({
    required CustomerOrder order,
    required List<Map<String, Object?>> lines,
    required String reason,
  }) => _orderCommand(order, 'returns', {'lines': lines, 'reason': reason});
  @override
  Future<CustomerOrder> rate({
    required CustomerOrder order,
    required int score,
    required String comment,
  }) => _orderCommand(order, 'rating', {'score': score, 'comment': comment});
  @override
  Future<WalletAccount> wallet() async => (await _client.send(
    ApiRequest.get(operation: 'transaction.get_wallet', path: '/v1/wallet'),
    WalletAccount.fromJson,
  )).value;
  @override
  Future<WalletExperience> walletExperience() async => (await _client.send(
    ApiRequest.get(
      operation: 'transaction.get_wallet_experience',
      path: '/v1/wallet/experience',
    ),
    WalletExperience.fromJson,
  )).value;
  @override
  Future<ReferralProfile> applyReferral(String code) async =>
      (await _client.send(
        ApiRequest.command(
          operation: 'transaction.apply_referral',
          method: 'POST',
          path: '/v1/wallet/referrals',
          body: {'code': code.trim().toUpperCase()},
        ),
        ReferralProfile.fromJson,
      )).value;
  @override
  Future<WalletRefillResult> createWalletRefill({
    required String offerId,
    required CustomerPaymentMethod method,
  }) => createWalletRefillCommand(
    offerId: offerId,
    method: method,
    idempotencyKey: IdempotencyKey.generate(),
  );

  @override
  Future<WalletRefillResult> createWalletRefillCommand({
    required String offerId,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'transaction.create_wallet_refill',
      method: 'POST',
      path: '/v1/wallet/refills',
      body: {'offer_id': offerId, 'payment_method': method.wireValue},
      idempotencyKey: idempotencyKey,
    ),
    WalletRefillResult.fromJson,
  )).value;
}

/// Production refill commands accept a stable key before the payment ID exists.
abstract interface class WalletRefillCommandRemote {
  Future<WalletRefillResult> createWalletRefillCommand({
    required String offerId,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  });
}

abstract interface class PaymentRecoveryStore {
  Future<String?> read();
  Future<void> save(String paymentId);
  Future<void> clear();
}

/// Production stores clear only a specific, independently read payment result.
/// Closing a lifetime retains unknown payments for that same account's login.
abstract interface class PaymentRecoveryReferenceStore
    implements PaymentRecoveryStore {
  Future<void> clearPayment(String paymentId);
  void close();
}

abstract interface class PaymentRecoveryDiscoveryStore
    implements PaymentRecoveryReferenceStore {
  Future<void> acknowledgeOwnedDiscovery({
    Set<String> confirmedCodIds = const {},
  });
  Future<void> invalidateOwnedDiscovery();
}

final class PaymentRecoveryQuarantined implements Exception {
  const PaymentRecoveryQuarantined();
}

final class PaymentRecoveryUnavailable implements Exception {
  const PaymentRecoveryUnavailable();
}

final class MemoryPaymentRecoveryStore implements PaymentRecoveryStore {
  String? _value;
  @override
  Future<void> clear() async => _value = null;
  @override
  Future<String?> read() async => _value;
  @override
  Future<void> save(String paymentId) async => _value = paymentId;
}

enum TransactionStatus {
  idle,
  loading,
  ready,
  quoting,
  placing,
  paymentPending,
  success,
  conflict,
  failure,
}

final class TransactionState {
  const TransactionState({
    required this.status,
    this.addresses = const [],
    this.slots = const [],
    this.quote,
    this.payment,
    this.order,
    this.orders = const [],
    this.wallet,
    this.message,
  });
  final TransactionStatus status;
  final List<CustomerAddress> addresses;
  final List<CustomerDeliverySlot> slots;
  final CheckoutQuote? quote;
  final CustomerPayment? payment;
  final CustomerOrder? order;
  final List<CustomerOrder> orders;
  final WalletAccount? wallet;
  final String? message;

  bool get paymentConfirmationPending =>
      status == TransactionStatus.paymentPending ||
      (payment != null &&
          payment!.pending &&
          !_acceptedCashOrder(payment!, order));
}

final class TransactionController extends ChangeNotifier {
  TransactionController({
    required TransactionRemote remote,
    PaymentRecoveryStore? recoveryStore,
  }) : _remote = remote,
       _recovery = recoveryStore ?? MemoryPaymentRecoveryStore();
  final TransactionRemote _remote;
  final PaymentRecoveryStore _recovery;
  late final PaymentCommandJournalStore _commands =
      _recovery is PaymentCommandJournalStore
      ? _recovery as PaymentCommandJournalStore
      : MemoryPaymentCommandJournalStore();
  PaymentCommandAttempt? _pendingCommand;
  bool _commandBusy = false, _retrying = false;
  late final CashWalletController? cashWallet = _remote is CashWalletRemote
      ? CashWalletController(
          remote: _remote as CashWalletRemote,
          commandStore: _commands,
        )
      : null;
  bool _disposed = false, _recovering = false, _placementUncertain = false;
  bool _recoveryChecked = false;
  String _recoveryCursor = '';
  DateTime? _recoveryAsOf, _recoverySince;
  final _recoveryCursors = <String>{}, _recoverySeenIds = <String>{};
  final _recoveryPassUnresolved = <String>{}, _recoveryHeld = <String>{};
  final _recoveryPassStatuses = <String, String>{};
  final _recoveryPassConfirmedCod = <String>{};
  final _recoveryStatuses = <String, String>{};
  bool get _supportsRecoveryDiscovery =>
      _remote is PaymentRecoveryDiscoveryRemote &&
      _recovery is PaymentRecoveryDiscoveryStore;
  bool get paymentRecoveryBlocked =>
      _state.paymentConfirmationPending ||
      _placementUncertain ||
      _pendingCommand != null ||
      _commandBusy ||
      (_supportsRecoveryDiscovery && (_recovering || !_recoveryChecked));
  int _quoteGeneration = 0;
  String? _placeKey;
  String? _placeTerms;
  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    ++_quoteGeneration;
    final recovery = _recovery;
    if (recovery is PaymentRecoveryReferenceStore) recovery.close();
    cashWallet?.dispose();
    super.dispose();
  }

  WalletExperience? _walletExperience;
  WalletExperience? get walletExperience => _walletExperience;
  TransactionState _state = const TransactionState(
    status: TransactionStatus.idle,
  );
  TransactionState get state => _state;
  bool get isDisposed => _disposed;
  bool get supportsFacilityCheckout => _remote is FacilityTenderRemote;
  CustomerDeliveryCodesController? deliveryCodesFor(CustomerOrder order) {
    if (_disposed) return null;
    final remote = _remote;
    if (order.fulfillment.mode != CustomerFulfillmentMode.facility ||
        remote is! DeliveryCodesRemote) {
      return null;
    }
    return CustomerDeliveryCodesController(
      remote: remote as DeliveryCodesRemote,
      orderId: order.id,
    );
  }

  Future<void> loadCheckout() async {
    if (_disposed) return;
    if (_supportsRecoveryDiscovery) await recoverPayment();
    if (_disposed) return;
    if (paymentRecoveryBlocked) {
      // Saved addresses also open read-only booking history and balance
      // recovery. Loading them never acknowledges a payment or a command.
      try {
        final addresses = await _remote.addresses();
        if (_disposed) return;
        _setUnrelated(
          TransactionState(
            status: _state.status,
            addresses: addresses,
            slots: _state.slots,
            quote: _state.quote,
            payment: _state.payment,
            order: _state.order,
            orders: _state.orders,
            wallet: _state.wallet,
            message: _state.message,
          ),
        );
      } catch (_) {
        // An address outage cannot discard the original recovery context.
      }
      return;
    }
    final cashLoad = cashWallet?.load();
    _set(
      TransactionState(status: TransactionStatus.loading, quote: _state.quote),
    );
    try {
      final values = await Future.wait<Object>([
        _remote.addresses(),
        _remote.deliverySlots(),
        _remote.walletExperience(),
      ]);
      await cashLoad;
      if (_disposed) return;
      _walletExperience = values[2] as WalletExperience;
      _set(
        TransactionState(
          status: TransactionStatus.ready,
          addresses: values[0] as List<CustomerAddress>,
          slots: values[1] as List<CustomerDeliverySlot>,
          wallet: _walletExperience!.account,
        ),
      );
    } catch (_) {
      _set(
        const TransactionState(
          status: TransactionStatus.failure,
          message: 'Couldn’t load checkout. Try again.',
        ),
      );
    }
  }

  Future<bool> saveAddress({
    CustomerAddress? current,
    required CustomerAddressDraft draft,
  }) async {
    if (_disposed) return false;
    try {
      final value = current == null
          ? await _remote.createAddress(draft)
          : await _remote.updateAddress(current, draft);
      if (_disposed) return false;
      final addresses =
          [..._state.addresses.where((item) => item.id != value.id), value]
            ..sort((left, right) {
              if (left.isDefault != right.isDefault) {
                return left.isDefault ? -1 : 1;
              }
              return left.label.compareTo(right.label);
            });
      _setUnrelated(
        TransactionState(
          status: TransactionStatus.ready,
          addresses: addresses,
          slots: _state.slots,
          wallet: _state.wallet,
          quote: _state.quote,
        ),
      );
      return true;
    } catch (_) {
      _setUnrelated(
        TransactionState(
          status: TransactionStatus.failure,
          addresses: _state.addresses,
          slots: _state.slots,
          wallet: _state.wallet,
          message:
              'The address could not be saved. Check serviceability and try again.',
        ),
      );
      return false;
    }
  }

  Future<bool> deleteAddress(CustomerAddress value) async {
    if (_disposed) return false;
    try {
      await _remote.deleteAddress(value);
      if (_disposed) return false;
      _setUnrelated(
        TransactionState(
          status: TransactionStatus.ready,
          addresses: _state.addresses
              .where((item) => item.id != value.id)
              .toList(growable: false),
          slots: _state.slots,
          wallet: _state.wallet,
        ),
      );
      return true;
    } catch (_) {
      _setUnrelated(
        TransactionState(
          status: TransactionStatus.failure,
          addresses: _state.addresses,
          slots: _state.slots,
          wallet: _state.wallet,
          message: 'The address changed. Refresh and try again.',
        ),
      );
      return false;
    }
  }

  Future<bool> createQuote({
    required int cartRevision,
    required String addressId,
    required String slotId,
    String promotionCode = '',
    int walletPoints = 0,
    int cashWalletMinor = 0,
    CustomerFulfillmentMode fulfillmentMode = CustomerFulfillmentMode.standard,
  }) async {
    if (_disposed || _commandBusy) return false;
    final generation = ++_quoteGeneration;
    try {
      _pendingCommand = await _commands.readCommand();
    } catch (_) {
      _set(
        const TransactionState(
          status: TransactionStatus.paymentPending,
          message:
              'Payment recovery is unavailable. Check status before another purchase.',
        ),
      );
      return false;
    }
    if (_disposed) return false;
    if (_pendingCommand != null) {
      _set(
        TransactionState(
          status: TransactionStatus.paymentPending,
          quote: _state.quote,
          payment: _state.payment,
          order: _state.order,
          wallet: _state.wallet,
          message:
              'Recover the original payment request before changing checkout.',
        ),
      );
      return false;
    }
    if (_supportsRecoveryDiscovery && !_recoveryChecked) {
      await recoverPayment();
    }
    if (_disposed || generation != _quoteGeneration || paymentRecoveryBlocked) {
      return false;
    }
    _set(
      TransactionState(
        status: TransactionStatus.quoting,
        addresses: _state.addresses,
        slots: _state.slots,
        wallet: _state.wallet,
        quote: _state.quote,
      ),
    );
    try {
      final cashRemote = _remote;
      if (fulfillmentMode == CustomerFulfillmentMode.facility &&
          cashRemote is! FacilityTenderRemote) {
        throw StateError('Warehouse checkout is unavailable.');
      }
      if (fulfillmentMode == CustomerFulfillmentMode.standard &&
          cashWalletMinor > 0 &&
          cashRemote is! CashTenderRemote) {
        throw StateError('Money checkout is unavailable.');
      }
      final value = fulfillmentMode == CustomerFulfillmentMode.facility
          ? await (cashRemote as FacilityTenderRemote).quoteFromFacility(
              cartRevision: cartRevision,
              addressId: addressId,
              deliverySlotId: slotId,
              promotionCode: promotionCode.trim().toUpperCase(),
              walletPoints: walletPoints,
              cashWalletMinor: cashWalletMinor,
            )
          : cashWalletMinor > 0
          ? await (cashRemote as CashTenderRemote).quoteWithCash(
              cartRevision: cartRevision,
              addressId: addressId,
              deliverySlotId: slotId,
              promotionCode: promotionCode.trim().toUpperCase(),
              walletPoints: walletPoints,
              cashWalletMinor: cashWalletMinor,
            )
          : await _remote.quote(
              cartRevision: cartRevision,
              addressId: addressId,
              deliverySlotId: slotId,
              promotionCode: promotionCode.trim().toUpperCase(),
              walletPoints: walletPoints,
            );
      if (generation != _quoteGeneration) return false;
      if (value.fulfillment.mode != fulfillmentMode) {
        throw const FormatException('The accepted delivery option changed.');
      }
      if (value.cartRevision != cartRevision ||
          value.address.id != addressId ||
          value.delivery.id != slotId) {
        throw const FormatException('The quoted checkout selection changed.');
      }
      if (cashWalletMinor > 0 &&
          value.cashWalletApplied?.amountMinor != cashWalletMinor) {
        throw const FormatException('The quoted money authorization changed.');
      }
      _set(
        TransactionState(
          status: TransactionStatus.ready,
          addresses: _state.addresses,
          slots: _state.slots,
          wallet: _state.wallet,
          quote: value,
          message: value.warnings.contains('CART_REPRICED')
              ? 'Prices changed. Review the latest total.'
              : value.warnings.contains(
                  'WALLET_REDEMPTION_CAPPED_BY_REFUNDABLE_UNITS',
                )
              ? 'Your points were adjusted to eligible item amounts. Review the updated total.'
              : null,
        ),
      );
      return true;
    } on ApiConflictFailure {
      if (generation != _quoteGeneration) return false;
      _set(
        TransactionState(
          status: TransactionStatus.conflict,
          addresses: _state.addresses,
          slots: _state.slots,
          wallet: _state.wallet,
          message: 'Checkout changed. Refresh the cart and review again.',
        ),
      );
      return false;
    } catch (_) {
      if (generation != _quoteGeneration) return false;
      _set(
        TransactionState(
          status: TransactionStatus.failure,
          addresses: _state.addresses,
          slots: _state.slots,
          wallet: _state.wallet,
          message: fulfillmentMode == CustomerFulfillmentMode.facility
              ? 'Warehouse delivery is unavailable for this order. Choose standard delivery or try again.'
              : 'Couldn’t calculate checkout.',
        ),
      );
      return false;
    }
  }

  Future<PlaceOrderResult?> place(CustomerPaymentMethod method) async {
    if (_disposed ||
        _commandBusy ||
        _recovering ||
        _state.status == TransactionStatus.quoting) {
      return null;
    }
    final quote = _state.quote;
    if (_state.paymentConfirmationPending && _pendingCommand == null ||
        (_supportsRecoveryDiscovery && !_recoveryChecked)) {
      return null;
    }
    if (_placementUncertain &&
        _placeTerms != '${quote?.id}:${method.wireValue}') {
      return null;
    }
    if (quote == null || !quote.paymentMethods.contains(method)) return null;
    _commandBusy = true;
    _set(
      TransactionState(
        status: TransactionStatus.placing,
        addresses: _state.addresses,
        slots: _state.slots,
        quote: quote,
        wallet: _state.wallet,
      ),
    );
    PlaceOrderResult? accepted;
    try {
      final old = await _commands.readCommand();
      if (_disposed) return null;
      final original =
          old ??
          PaymentCommandAttempt(
            kind: 'CATALOG_ORDER',
            key:
                _placeTerms == '${quote.id}:${method.wireValue}' &&
                    _placeKey != null
                ? _placeKey!
                : IdempotencyKey.generate(),
            terms: _catalogTerms(quote, method),
          );
      if (original.kind != 'CATALOG_ORDER' ||
          !original.sameAs(
            PaymentCommandAttempt(
              kind: 'CATALOG_ORDER',
              key: original.key,
              terms: _catalogTerms(quote, method),
            ),
          )) {
        throw const PaymentCommandConflict();
      }
      _pendingCommand = original;
      await _commands.saveCommand(original);
      if (_disposed) return null;
      _placeKey = original.key;
      final terms = '${quote.id}:${method.wireValue}';
      _placeTerms = terms;
      _placementUncertain = true;
      var value = await _remote.place(
        quoteId: quote.id,
        method: method,
        idempotencyKey: _placeKey,
      );
      if (_disposed) return null;
      accepted = value;
      final result = await _acceptPlaced(quote, method, value);
      if (_disposed) return null;
      await _commands.clearCommand(_pendingCommand!.key);
      if (_disposed) return null;
      _pendingCommand = null;
      _placementUncertain = false;
      return result;
    } catch (error) {
      if (await _releaseCancelledCommand(error)) return null;
      _set(
        TransactionState(
          status: TransactionStatus.failure,
          quote: quote,
          wallet: _state.wallet,
          payment: accepted?.payment,
          order: accepted?.order,
          message:
              'Couldn’t confirm the order. Retry the same checkout to recover its status.',
        ),
      );
      return null;
    } finally {
      _commandBusy = false;
    }
  }

  Future<PlaceOrderResult?> _acceptPlaced(
    CheckoutQuote quote,
    CustomerPaymentMethod method,
    PlaceOrderResult value,
  ) async {
    if (value.quote.id != quote.id ||
        value.quote.cartRevision != quote.cartRevision ||
        value.quote.total.amountMinor != quote.total.amountMinor ||
        value.quote.total.currency != quote.total.currency ||
        value.payment.method != method ||
        value.order.paymentMethod != method ||
        !_moneyMatches(value.payment.amount, quote.total) ||
        !_moneyMatches(value.order.total, quote.total) ||
        value.order.paymentId != value.payment.id) {
      throw const FormatException('The purchased checkout changed.');
    }
    if (value.quote.fulfillment.mode != quote.fulfillment.mode ||
        value.order.fulfillment.mode != quote.fulfillment.mode ||
        value.quote.fulfillment.facilityLabel !=
            quote.fulfillment.facilityLabel ||
        value.order.fulfillment.facilityLabel !=
            quote.fulfillment.facilityLabel) {
      throw const FormatException('The purchased delivery option changed.');
    }
    if (quote.cashWalletApplied != null) {
      if (!_cashPlacementMatches(quote, value, method)) {
        throw const FormatException('Purchased cash tender changed.');
      }
      await _recovery.save(value.payment.id);
      if (_disposed) return null;
      final actualPayment = await _remote.payment(value.payment.id);
      if (_disposed) return null;
      final actualOrder = await _remote.order(value.order.id);
      if (_disposed) return null;
      value = PlaceOrderResult(
        quote: value.quote,
        payment: actualPayment,
        order: actualOrder,
        cashWalletDebit: value.cashWalletDebit,
      );
      if (!_cashPlacementMatches(quote, value, method)) {
        throw const FormatException('Cash payment scope changed.');
      }
    }
    final waitingSource =
        quote.cashWalletApplied != null &&
        value.payment.successful &&
        value.order.status == 'PENDING_PAYMENT';
    final acceptedCOD = _acceptedCashOrder(value.payment, value.order);
    final rejectedCashSource =
        quote.cashWalletApplied != null &&
        value.payment.successful &&
        !waitingSource &&
        !_sourceAccepted(value.order);
    if ((value.payment.pending || waitingSource) && !acceptedCOD) {
      await _recovery.save(value.payment.id);
    } else {
      await _clearRecovery(value.payment.id);
    }
    if (_disposed) return null;
    _set(
      TransactionState(
        status: waitingSource
            ? TransactionStatus.paymentPending
            : acceptedCOD
            ? TransactionStatus.success
            : rejectedCashSource
            ? TransactionStatus.failure
            : _statusForPayment(value.payment),
        quote: quote,
        payment: value.payment,
        order: value.order,
        wallet: _state.wallet,
        message: waitingSource
            ? 'Payment confirmed. Waiting for your order confirmation.'
            : rejectedCashSource
            ? 'The order was not accepted. Check its refund status in your wallet and payments.'
            : _messageForPayment(value.payment),
      ),
    );
    return value;
  }

  Future<void> recoverPayment() async {
    if (_disposed || _recovering || _commandBusy || _retrying) return;
    _recovering = true;
    try {
      _pendingCommand = await _commands.readCommand();
      if (_disposed) return;
      if (_pendingCommand != null) {
        await _recoverCommand(_pendingCommand!);
        return;
      }
      var discoveryReady = true;
      if (_supportsRecoveryDiscovery) {
        try {
          discoveryReady = await _discoverRecovery();
        } catch (_) {
          discoveryReady = false;
        }
      }
      if (_disposed) return;
      final id = await _recovery.read();
      if (_disposed) return;
      if (id == null) {
        if (!discoveryReady) throw const PaymentRecoveryUnavailable();
        final confirmedCod =
            _recoveryStatuses[_state.payment?.id] ==
            confirmedCodOrderRecoveryStatus;
        if (_state.paymentConfirmationPending &&
            (_state.payment == null || confirmedCod)) {
          _set(
            TransactionState(
              status: TransactionStatus.ready,
              addresses: _state.addresses,
              slots: _state.slots,
              wallet: _state.wallet,
              quote: _state.quote,
              orders: _state.orders,
            ),
          );
        }
        return;
      }
      final value = await _remote.payment(id);
      if (_disposed) return;
      if (value.id != id) {
        throw const FormatException('Payment recovery reference changed.');
      }
      var recoveredOrder = _state.order;
      if (value.method == CustomerPaymentMethod.cod &&
          const {
            'AUTHORISED',
            'AUTHORISATION_PENDING',
          }.contains(value.status) &&
          !_acceptedCashOrder(value, recoveredOrder)) {
        final orders = await _remote.orders();
        if (_disposed) return;
        final matching = orders.where((order) => order.paymentId == value.id);
        if (matching.isNotEmpty) recoveredOrder = matching.first;
      }
      if (recoveredOrder?.cashWalletApplied != null) {
        recoveredOrder = await _remote.order(recoveredOrder!.id);
        if (_disposed) return;
      }
      if (recoveredOrder == null && value.successful) {
        final orders = await _remote.orders();
        if (_disposed) return;
        recoveredOrder = orders
            .where((o) => o.paymentId == value.id)
            .firstOrNull;
      }
      final waitingSource =
          recoveredOrder?.cashWalletApplied != null &&
          value.successful &&
          recoveredOrder!.status == 'PENDING_PAYMENT';
      final acceptedCOD = _acceptedCashOrder(value, recoveredOrder);
      final rejectedCashSource =
          recoveredOrder?.cashWalletApplied != null &&
          value.successful &&
          !waitingSource &&
          !_sourceAccepted(recoveredOrder!);
      final held = !discoveryReady || _recoveryHeld.contains(id);
      if ((!value.pending && !waitingSource || acceptedCOD) && !held) {
        await _clearRecovery(id);
      }
      if (_disposed) return;
      if (held) {
        _set(
          TransactionState(
            status: TransactionStatus.paymentPending,
            payment: value,
            order: recoveredOrder,
            quote: _state.quote,
            wallet: _state.wallet,
            message:
                'Payment recovery needs review. Check status before another attempt.',
          ),
        );
        return;
      }
      if (_recovery is PaymentRecoveryDiscoveryStore &&
          (value.terminal || acceptedCOD) &&
          !waitingSource) {
        final next = await _recovery.read();
        if (_disposed) return;
        if (next != null) {
          _set(
            TransactionState(
              status: TransactionStatus.paymentPending,
              payment: value,
              order: recoveredOrder,
              quote: _state.quote,
              wallet: _state.wallet,
              message:
                  'More payment statuses need review. Check status before another attempt.',
            ),
          );
          return;
        }
      }
      _set(
        TransactionState(
          status: waitingSource
              ? TransactionStatus.paymentPending
              : acceptedCOD
              ? TransactionStatus.success
              : rejectedCashSource
              ? TransactionStatus.failure
              : _statusForPayment(value),
          payment: value,
          quote: _state.quote,
          order: recoveredOrder,
          wallet: _state.wallet,
          message: waitingSource
              ? 'Payment confirmed. Waiting for your order confirmation.'
              : rejectedCashSource
              ? 'The order was not accepted. Check its refund status in your wallet and payments.'
              : _messageForPayment(value),
        ),
      );
    } on PaymentRecoveryQuarantined {
      _set(
        const TransactionState(
          status: TransactionStatus.paymentPending,
          message:
              'Payment recovery on this device needs review. Check your payment history or contact support.',
        ),
      );
    } catch (error) {
      if (await _releaseCancelledCommand(error)) return;
      _set(
        TransactionState(
          status: TransactionStatus.paymentPending,
          message: 'Payment status is temporarily unavailable.',
        ),
      );
    } finally {
      _recovering = false;
      if (!_disposed && _supportsRecoveryDiscovery) notifyListeners();
    }
  }

  Future<bool> _discoverRecovery() async {
    final remote = _remote as PaymentRecoveryDiscoveryRemote;
    final store = _recovery as PaymentRecoveryDiscoveryStore;
    _recoveryChecked = false;
    await store.invalidateOwnedDiscovery();
    if (_disposed) return false;
    try {
      for (var pageNumber = 0; pageNumber < 4; pageNumber++) {
        final page = await remote.paymentRecovery(cursor: _recoveryCursor);
        if (_disposed) return false;
        if (_recoveryAsOf != null &&
            (page.asOf != _recoveryAsOf ||
                page.terminalSince != _recoverySince)) {
          throw const FormatException('Payment recovery snapshot changed.');
        }
        _recoveryAsOf ??= page.asOf;
        _recoverySince ??= page.terminalSince;
        for (final item in page.items) {
          if (!_recoverySeenIds.add(item.paymentId)) {
            throw const FormatException(
              'Payment recovery references repeated.',
            );
          }
          _recoveryPassStatuses[item.paymentId] = item.status;
          if (item.codOrderConfirmed) {
            _recoveryPassConfirmedCod.add(item.paymentId);
          } else if (item.unresolved) {
            await _recovery.save(item.paymentId);
            if (_disposed) return false;
            _recoveryHeld.add(item.paymentId);
            _recoveryPassUnresolved.add(item.paymentId);
          }
        }
        if (page.nextCursor.isEmpty) {
          await store.acknowledgeOwnedDiscovery(
            confirmedCodIds: _recoveryPassConfirmedCod,
          );
          if (_disposed) return false;
          _recoveryHeld
            ..clear()
            ..addAll(_recoveryPassUnresolved);
          _recoveryStatuses
            ..clear()
            ..addAll(_recoveryPassStatuses);
          _resetRecoveryScan();
          _recoveryChecked = true;
          return true;
        }
        if (!_recoveryCursors.add(page.nextCursor)) {
          throw const FormatException(
            'Payment recovery continuation repeated.',
          );
        }
        _recoveryCursor = page.nextCursor;
      }
      return false;
    } catch (_) {
      _resetRecoveryScan();
      rethrow;
    }
  }

  void _resetRecoveryScan() {
    _recoveryCursor = '';
    _recoveryAsOf = null;
    _recoverySince = null;
    _recoveryCursors.clear();
    _recoverySeenIds.clear();
    _recoveryPassUnresolved.clear();
    _recoveryPassStatuses.clear();
    _recoveryPassConfirmedCod.clear();
  }

  Future<CustomerPayment?> retryPayment() async {
    if (_disposed || _retrying || _recovering || _commandBusy) return null;
    final current = _state.payment;
    if (current == null ||
        !current.canRetryPayment ||
        (_supportsRecoveryDiscovery &&
            (!_recoveryChecked ||
                _recoveryStatuses[current.id] != 'FAILED_RETRYABLE'))) {
      return null;
    }
    _retrying = true;
    try {
      final value = await _remote.retryPayment(current.id);
      if (_disposed) return null;
      if (value.id != current.id ||
          value.method != current.method ||
          value.orderReference != current.orderReference ||
          !_moneyMatches(value.amount, current.amount)) {
        throw const FormatException('Payment retry authorization changed.');
      }
      if (value.pending) {
        await _recovery.save(value.id);
      } else if (!_supportsRecoveryDiscovery) {
        await _clearRecovery(value.id);
      }
      if (_disposed) return null;
      _set(
        TransactionState(
          status: _supportsRecoveryDiscovery
              ? TransactionStatus.paymentPending
              : _statusForPayment(value),
          payment: value,
          order: _state.order,
          quote: _state.quote,
          wallet: _state.wallet,
          message: _supportsRecoveryDiscovery && value.terminal
              ? 'Payment status updated. Check recovery before another attempt.'
              : _messageForPayment(value),
        ),
      );
      return value;
    } catch (_) {
      _set(
        TransactionState(
          status: TransactionStatus.failure,
          payment: current,
          order: _state.order,
          quote: _state.quote,
          wallet: _state.wallet,
          message: 'Payment retry is temporarily unavailable.',
        ),
      );
      return null;
    } finally {
      _retrying = false;
    }
  }

  Future<void> loadActivity() async {
    if (_disposed) return;
    if (_supportsRecoveryDiscovery) await recoverPayment();
    if (_disposed) return;
    final cashLoad = cashWallet?.load();
    _setUnrelated(
      TransactionState(
        status: _state.paymentConfirmationPending
            ? TransactionStatus.paymentPending
            : TransactionStatus.loading,
        payment: _state.payment,
        order: _state.order,
        quote: _state.quote,
        message: _state.message,
        orders: _state.orders,
        wallet: _state.wallet,
      ),
    );
    try {
      final values = await Future.wait<Object>([
        _remote.orders(),
        _remote.walletExperience(),
      ]);
      await cashLoad;
      if (_disposed) return;
      _walletExperience = values[1] as WalletExperience;
      _setUnrelated(
        TransactionState(
          status: _state.paymentConfirmationPending
              ? TransactionStatus.paymentPending
              : TransactionStatus.ready,
          payment: _state.payment,
          order: _state.order,
          quote: _state.quote,
          message: _state.message,
          orders: values[0] as List<CustomerOrder>,
          wallet: _walletExperience!.account,
        ),
      );
    } catch (_) {
      _setUnrelated(
        TransactionState(
          status: TransactionStatus.failure,
          orders: _state.orders,
          wallet: _state.wallet,
          message: 'Couldn’t refresh activity.',
        ),
      );
    }
  }

  bool get shipmentFulfillmentAvailable => _remote is TransactionShipmentRemote;
  Future<CustomerOrder> refreshOrder(String id) =>
      _activeCall(() => _remote.order(id));

  final _pendingOrderActions = <String>{};
  bool orderActionPending(String id) => _pendingOrderActions.contains(id);

  TransactionShipmentRemote get _shipmentRemote {
    final remote = _remote;
    if (remote is! TransactionShipmentRemote) {
      throw StateError('Shipment fulfillment is unavailable.');
    }
    return remote as TransactionShipmentRemote;
  }

  Future<ShipmentTracking> shipmentTracking(
    String orderId,
    String shipmentId,
  ) => _activeCall(() => _shipmentRemote.shipmentTracking(orderId, shipmentId));
  Future<OrderConversation> shipmentConversation(
    String orderId,
    String shipmentId,
  ) => _activeCall(
    () => _shipmentRemote.shipmentConversation(orderId, shipmentId),
  );
  Future<ChatMessageRecord> sendShipmentMessage(
    String conversationId,
    String body, {
    required String idempotencyKey,
  }) => _activeCall(
    () => _shipmentRemote.sendShipmentMessage(
      conversationId,
      body,
      idempotencyKey: idempotencyKey,
    ),
  );
  Future<CustomerOrder> confirmShipment(
    String orderId,
    CustomerOrderShipment shipment, {
    required String idempotencyKey,
  }) => _activeCall(
    () => _shipmentRemote.confirmShipment(
      orderId,
      shipment,
      idempotencyKey: idempotencyKey,
    ),
  );

  Future<CustomerOrder?> cancel(CustomerOrder order, String reason) =>
      _mutateOrder(order, () => _remote.cancel(order: order, reason: reason));
  Future<CustomerOrder?> confirmDelivery(CustomerOrder order) =>
      _mutateOrder(order, () => _remote.confirmDelivery(order));
  Future<CustomerOrder?> requestReturn(
    CustomerOrder order,
    List<Map<String, Object?>> lines,
    String reason,
  ) => _mutateOrder(
    order,
    () => _remote.requestReturn(order: order, lines: lines, reason: reason),
  );
  Future<CustomerOrder?> rate(CustomerOrder order, int score, String comment) =>
      _mutateOrder(
        order,
        () => _remote.rate(order: order, score: score, comment: comment),
      );

  Future<bool> applyReferral(String code) async {
    if (_disposed) return false;
    try {
      final referral = await _remote.applyReferral(code);
      if (_disposed) return false;
      final experience = _walletExperience;
      if (experience != null) {
        _walletExperience = WalletExperience(
          account: experience.account,
          referral: referral,
          refills: experience.refills,
          campaigns: experience.campaigns,
        );
      }
      notifyListeners();
      return true;
    } catch (_) {
      _setUnrelated(
        TransactionState(
          status: TransactionStatus.failure,
          orders: _state.orders,
          wallet: _state.wallet,
          message: 'The referral code is invalid or already used.',
        ),
      );
      return false;
    }
  }

  Future<CustomerPayment?> createWalletRefill(
    WalletRefillOffer offer,
    CustomerPaymentMethod method,
  ) async {
    if (_disposed ||
        _commandBusy ||
        _recovering ||
        !offer.paymentMethods.contains(method)) {
      return null;
    }
    _commandBusy = true;
    try {
      final old = await _commands.readCommand();
      if (_disposed) return null;
      if (old == null &&
          (_state.paymentConfirmationPending ||
              _placementUncertain ||
              (_supportsRecoveryDiscovery && !_recoveryChecked))) {
        return null;
      }
      final attempt =
          old ??
          PaymentCommandAttempt(
            kind: 'POINTS_REFILL',
            key: IdempotencyKey.generate(),
            terms: _refillTerms(offer, method),
          );
      if (attempt.kind != 'POINTS_REFILL' ||
          !attempt.sameAs(
            PaymentCommandAttempt(
              kind: 'POINTS_REFILL',
              key: attempt.key,
              terms: _refillTerms(offer, method),
            ),
          )) {
        throw const PaymentCommandConflict();
      }
      _pendingCommand = attempt;
      await _commands.saveCommand(attempt);
      if (_disposed) return null;
      return await _submitRefill(attempt);
    } catch (error) {
      if (await _releaseCancelledCommand(error)) return null;
      _set(
        TransactionState(
          status: TransactionStatus.paymentPending,
          payment: _state.payment,
          order: _state.order,
          quote: _state.quote,
          orders: _state.orders,
          wallet: _state.wallet,
          message:
              'Couldn’t confirm the points refill. Check status to recover the original request.',
        ),
      );
      return null;
    } finally {
      _commandBusy = false;
    }
  }

  static Map<String, Object?> _catalogTerms(
    CheckoutQuote quote,
    CustomerPaymentMethod method,
  ) => {
    'quote_id': quote.id,
    'method': method.wireValue,
    'total_minor': quote.total.amountMinor,
    'currency': quote.total.currency,
    'cart_revision': quote.cartRevision,
    'points': quote.walletPointsRedeemed,
    'points_value_minor': quote.walletApplied.amountMinor,
    'cash_minor': quote.cashWalletApplied?.amountMinor ?? 0,
    'address_id': quote.address.id,
    'slot_id': quote.delivery.id,
    'fulfillment_mode': quote.fulfillment.mode.name,
    'facility_label': quote.fulfillment.facilityLabel,
  };
  static Map<String, Object?> _refillTerms(
    WalletRefillOffer offer,
    CustomerPaymentMethod method,
  ) => {
    'offer_id': offer.id,
    'method': method.wireValue,
    'price_minor': offer.price.amountMinor,
    'currency': offer.price.currency,
    'points': offer.points,
    'bonus_points': offer.bonusPoints,
    'country': offer.country,
  };

  Future<CustomerPayment?> _submitRefill(PaymentCommandAttempt attempt) async {
    final method = CustomerPaymentMethod.values
        .where((m) => m.wireValue == attempt.terms['method'])
        .single;
    final remote = _remote;
    if (_supportsRecoveryDiscovery && remote is! WalletRefillCommandRemote) {
      throw const PaymentRecoveryUnavailable();
    }
    final result = remote is WalletRefillCommandRemote
        ? await (remote as WalletRefillCommandRemote).createWalletRefillCommand(
            offerId: attempt.terms['offer_id']! as String,
            method: method,
            idempotencyKey: attempt.key,
          )
        : await remote.createWalletRefill(
            offerId: attempt.terms['offer_id']! as String,
            method: method,
          );
    if (_disposed) return null;
    if (!attempt.sameAs(
          PaymentCommandAttempt(
            kind: attempt.kind,
            key: attempt.key,
            terms: _refillTerms(result.offer, method),
          ),
        ) ||
        result.payment.method != method ||
        result.payment.amount.amountMinor != result.offer.price.amountMinor ||
        result.payment.amount.currency != result.offer.price.currency) {
      throw const FormatException('The purchased refill changed.');
    }
    if (result.payment.pending) {
      await _recovery.save(result.payment.id);
    } else {
      await _clearRecovery(result.payment.id);
    }
    if (_disposed) return null;
    await _commands.clearCommand(attempt.key);
    if (_disposed) return null;
    _pendingCommand = null;
    _set(
      TransactionState(
        status: _statusForPayment(result.payment),
        payment: result.payment,
        orders: _state.orders,
        wallet: _state.wallet,
        message: _messageForPayment(result.payment),
      ),
    );
    return result.payment;
  }

  Future<bool> _releaseCancelledCommand(Object error) async {
    final attempt = _pendingCommand;
    if (error is! ApiConflictFailure ||
        error.code != 'CHECKOUT_PLACEMENT_CANCELLED' ||
        attempt == null) {
      return false;
    }
    // This specific backend receipt is emitted only after durable cancellation
    // or a fully refunded refill. Generic conflict/timeout/absence is not proof.
    try {
      await _commands.clearCommand(attempt.key);
    } catch (_) {
      return false;
    }
    if (_disposed) return true;
    _pendingCommand = null;
    _placementUncertain = false;
    _recoveryChecked = false;
    _set(
      TransactionState(
        status: TransactionStatus.failure,
        payment: _state.payment,
        order: _state.order,
        wallet: _state.wallet,
        message:
            'The original authorization ended. Refresh checkout before starting again.',
      ),
    );
    return true;
  }

  Future<void> _recoverCommand(PaymentCommandAttempt attempt) async {
    if (attempt.kind == 'POINTS_REFILL') {
      await _submitRefill(attempt);
      return;
    }
    if (attempt.kind == 'CATALOG_ORDER') {
      final method = CustomerPaymentMethod.values
          .where((m) => m.wireValue == attempt.terms['method'])
          .single;
      final value = await _remote.place(
        quoteId: attempt.terms['quote_id']! as String,
        method: method,
        idempotencyKey: attempt.key,
      );
      if (_disposed) return;
      if (!attempt.sameAs(
        PaymentCommandAttempt(
          kind: attempt.kind,
          key: attempt.key,
          terms: _catalogTerms(value.quote, method),
        ),
      )) {
        throw const FormatException('Original checkout changed.');
      }
      await _acceptPlaced(value.quote, method, value);
      if (_disposed) return;
      await _commands.clearCommand(attempt.key);
      if (_disposed) return;
      _pendingCommand = null;
      _placementUncertain = false;
      return;
    }
    _set(
      const TransactionState(
        status: TransactionStatus.paymentPending,
        message:
            'An earlier payment request needs review. Open its original wallet or booking to recover its status.',
      ),
    );
  }

  CustomerOrder? _knownOrder(String id) {
    final selected = _state.order;
    final listed = _state.orders.where((order) => order.id == id).firstOrNull;
    if (selected?.id == id &&
        (listed == null || selected!.revision >= listed.revision)) {
      return selected;
    }
    return listed;
  }

  Future<CustomerOrder?> _mutateOrder(
    CustomerOrder reviewed,
    Future<CustomerOrder> Function() action,
  ) async {
    if (_disposed ||
        (_knownOrder(reviewed.id)?.revision ?? 0) > reviewed.revision ||
        !_pendingOrderActions.add(reviewed.id)) {
      return null;
    }
    try {
      notifyListeners();
      if (_disposed) return null;
      final value = await action();
      if (_disposed) return null;
      if (value.id != reviewed.id || value.revision <= reviewed.revision) {
        throw const FormatException('Order action acknowledgement changed.');
      }
      final current = _knownOrder(value.id);
      if (current != null && current.revision > value.revision) return current;
      final values = [
        ..._state.orders.where((item) => item.id != value.id),
        value,
      ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _setUnrelated(
        TransactionState(
          status: TransactionStatus.ready,
          orders: values,
          order: value,
          wallet: _state.wallet,
        ),
      );
      return value;
    } catch (_) {
      _setUnrelated(
        TransactionState(
          status: TransactionStatus.failure,
          orders: _state.orders,
          wallet: _state.wallet,
          message: 'The order changed. Refresh and try again.',
        ),
      );
      return null;
    } finally {
      _pendingOrderActions.remove(reviewed.id);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _clearRecovery(String id) async {
    if (_disposed) return;
    final recovery = _recovery;
    if (recovery is PaymentRecoveryReferenceStore) {
      await recovery.clearPayment(id);
    } else {
      await recovery.clear();
    }
  }

  Future<T> _activeCall<T>(Future<T> Function() operation) async {
    void check() {
      if (_disposed) {
        throw const ApiAuthenticationFailure(
          code: 'SESSION_CHANGED',
          message: 'Your session changed. Sign in again to continue.',
          correlationId: 'transaction-session',
        );
      }
    }

    check();
    final result = await operation();
    check();
    return result;
  }

  // Unrelated account/order refreshes must not acknowledge a payment or
  // replace the original quote needed for an ambiguous placement replay.
  void _setUnrelated(TransactionState value) {
    if (!_state.paymentConfirmationPending &&
        !_placementUncertain &&
        _pendingCommand == null) {
      _set(value);
      return;
    }
    _set(
      TransactionState(
        status: _state.status,
        addresses: value.addresses,
        slots: value.slots,
        quote: _state.quote,
        payment: _state.payment,
        order: _state.order,
        orders: value.orders,
        wallet: value.wallet,
        message: _state.message,
      ),
    );
  }

  void _set(TransactionState value) {
    if (_disposed) return;
    _state = value;
    notifyListeners();
  }

  TransactionStatus _statusForPayment(CustomerPayment payment) {
    if (payment.pending) return TransactionStatus.paymentPending;
    if (payment.successful) return TransactionStatus.success;
    return TransactionStatus.failure;
  }

  String? _messageForPayment(CustomerPayment payment) {
    if (payment.status == 'SIGNATURE_INVALID') {
      return 'Payment verification needs review. Check its status before trying again.';
    }
    if (payment.status == 'REFUND_FAILED') {
      return 'Your refund needs review. Check payment history or contact support.';
    }
    if (payment.status == 'REFUNDED') return 'This payment was refunded.';
    if (payment.needsReview) {
      return 'Payment status needs review. Check its status before another attempt.';
    }
    if (payment.pending || payment.successful) return null;
    return payment.allowedActions.contains('RETRY')
        ? 'Payment was not completed. You can try again safely.'
        : 'Payment was not completed. No successful charge was confirmed.';
  }
}

bool _sourceAccepted(CustomerOrder order) => const {
  'PLACED',
  'ACCEPTED',
  'PACKING',
  'READY_FOR_HANDOVER',
  'ASSIGNED',
  'PICKED_UP',
  'OUT_FOR_DELIVERY',
  'DELIVERED_PENDING_CONFIRMATION',
  'COMPLETED',
}.contains(order.status);
bool _moneyMatches(CatalogMoney? a, CatalogMoney? b) =>
    a != null &&
    b != null &&
    a.amountMinor == b.amountMinor &&
    a.currency == b.currency;
bool _cashPlacementMatches(
  CheckoutQuote quote,
  PlaceOrderResult value,
  CustomerPaymentMethod method,
) {
  final cash = quote.cashWalletApplied;
  final debit = value.cashWalletDebit;
  return cash != null &&
      debit != null &&
      debit.type == 'DEBIT' &&
      debit.deltaMinor == -cash.amountMinor &&
      debit.currency == cash.currency &&
      value.order.cashDebitId == debit.id &&
      value.order.paymentId == value.payment.id &&
      value.payment.method == method &&
      value.order.paymentMethod == method &&
      value.quote.id == quote.id &&
      _moneyMatches(value.quote.cashWalletApplied, cash) &&
      _moneyMatches(value.order.cashWalletApplied, cash) &&
      _moneyMatches(value.order.rewardPointsApplied, quote.walletApplied) &&
      _moneyMatches(value.payment.amount, quote.total) &&
      _moneyMatches(value.order.total, quote.total);
}

bool _acceptedCashOrder(CustomerPayment payment, CustomerOrder? order) =>
    payment.method == CustomerPaymentMethod.cod &&
    const {'AUTHORISED', 'AUTHORISATION_PENDING'}.contains(payment.status) &&
    order?.paymentMethod == CustomerPaymentMethod.cod &&
    order?.paymentId == payment.id &&
    const {
      'PLACED',
      'ACCEPTED',
      'PACKING',
      'READY_FOR_HANDOVER',
      'ASSIGNED',
      'PICKED_UP',
      'OUT_FOR_DELIVERY',
      'DELIVERED_PENDING_CONFIRMATION',
      'COMPLETED',
    }.contains(order?.status);

Map<String, Object?> _txObject(Object? value, String label) {
  if (value is! Map<String, Object?>) {
    throw FormatException('$label must be an object.');
  }
  return value;
}

List<Object?> _txList(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! List<Object?>) throw FormatException('$key must be a list.');
  return value;
}

String _txString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$key must be a non-empty string.');
  }
  return value;
}

int _txInteger(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int) throw FormatException('$key must be an integer.');
  return value;
}

DateTime _txInstant(Map<String, Object?> json, String key) {
  final value = DateTime.tryParse(_txString(json, key));
  if (value == null || !value.isUtc) throw FormatException('$key must be UTC.');
  return value;
}
