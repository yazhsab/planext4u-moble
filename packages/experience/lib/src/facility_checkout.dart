import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'transactions.dart';

enum CustomerFulfillmentMode { standard, facility }

final class CustomerFulfillmentInfo {
  const CustomerFulfillmentInfo({
    this.mode = CustomerFulfillmentMode.standard,
    this.facilityLabel,
  });
  factory CustomerFulfillmentInfo.fromJson(Map<String, Object?> json) {
    final mode = json['fulfillment_mode'];
    final summary = json['fulfillment_summary'];
    if (mode == null || mode == '' || mode == 'STANDARD') {
      if (summary != null &&
          (summary is! Map<String, Object?> || summary['mode'] != 'STANDARD')) {
        throw const FormatException(
          'Delivery summary does not match its mode.',
        );
      }
      return const CustomerFulfillmentInfo();
    }
    if (mode != 'Q_COMMERCE' ||
        summary is! Map<String, Object?> ||
        summary['mode'] != mode) {
      throw const FormatException('Warehouse delivery is not confirmed.');
    }
    final label = summary['facility_label'];
    if (label is! String || label.trim().isEmpty || label.length > 160) {
      throw const FormatException('Warehouse pickup details are unavailable.');
    }
    return CustomerFulfillmentInfo(
      mode: CustomerFulfillmentMode.facility,
      facilityLabel: label,
    );
  }
  final CustomerFulfillmentMode mode;
  final String? facilityLabel;
}

abstract interface class FacilityTenderRemote {
  Future<CheckoutQuote> quoteFromFacility({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    required int cashWalletMinor,
    String? idempotencyKey,
  });
}

final class FacilityCheckoutApi implements FacilityTenderRemote {
  const FacilityCheckoutApi(this._client);
  final ApiClient _client;
  @override
  Future<CheckoutQuote> quoteFromFacility({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    required int cashWalletMinor,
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
        'fulfillment_mode': 'Q_COMMERCE',
        if (promotionCode.isNotEmpty) 'promotion_code': promotionCode,
        'wallet_points': walletPoints,
        if (cashWalletMinor > 0) 'cash_wallet_minor': cashWalletMinor,
      },
      idempotencyKey: idempotencyKey,
    ),
    CheckoutQuote.fromJson,
  )).value;
}
