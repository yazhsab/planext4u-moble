import 'package:planext4u_api_client/planext4u_api_client.dart';

const confirmedCodOrderRecoveryStatus = 'COD_ORDER_CONFIRMED';

const confirmedPaymentTerminalStatuses = {
  'CAPTURED',
  'RECONCILED',
  'FAILED_FINAL',
  'REFUNDED',
  'CANCELLED',
};

final class CustomerPaymentRecoveryEntry {
  const CustomerPaymentRecoveryEntry({
    required this.paymentId,
    required this.status,
    required this.createdAt,
  });
  factory CustomerPaymentRecoveryEntry.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value.length != 3 ||
        value['payment_id'] is! String ||
        !_uuid.hasMatch(value['payment_id']! as String) ||
        value['status'] is! String ||
        !RegExp(
          r'^[A-Z][A-Z0-9_]{0,63}$',
        ).hasMatch(value['status']! as String)) {
      throw const FormatException('Payment recovery entry is invalid.');
    }
    return CustomerPaymentRecoveryEntry(
      paymentId: value['payment_id']! as String,
      status: value['status']! as String,
      createdAt: _time(value['created_at']),
    );
  }
  final String paymentId, status;
  final DateTime createdAt;

  /// Checkout succeeded and payment can still be due at delivery.
  bool get codOrderConfirmed => status == confirmedCodOrderRecoveryStatus;
  bool get unresolved =>
      !codOrderConfirmed && !confirmedPaymentTerminalStatuses.contains(status);
}

final class CustomerPaymentRecoveryPage {
  const CustomerPaymentRecoveryPage({
    required this.items,
    required this.asOf,
    required this.terminalSince,
    this.nextCursor = '',
  });
  factory CustomerPaymentRecoveryPage.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value.keys.any(
          (k) => !const {
            'items',
            'next_cursor',
            'as_of',
            'terminal_since',
          }.contains(k),
        ) ||
        value['items'] is! List<Object?>) {
      throw const FormatException('Payment recovery page is invalid.');
    }
    final entries = (value['items']! as List<Object?>)
        .map(CustomerPaymentRecoveryEntry.fromJson)
        .toList();
    final cursor = value['next_cursor'] ?? '';
    final asOf = _time(value['as_of']), since = _time(value['terminal_since']);
    if (entries.length > 50 ||
        entries.map((v) => v.paymentId).toSet().length != entries.length ||
        cursor is! String ||
        cursor.length > 4096 ||
        cursor.contains(RegExp(r'[\x00-\x20]')) ||
        since.isAfter(asOf)) {
      throw const FormatException('Payment recovery continuation is invalid.');
    }
    return CustomerPaymentRecoveryPage(
      items: List.unmodifiable(entries),
      asOf: asOf,
      terminalSince: since,
      nextCursor: cursor,
    );
  }
  final List<CustomerPaymentRecoveryEntry> items;
  final DateTime asOf, terminalSince;
  final String nextCursor;
}

abstract interface class PaymentRecoveryDiscoveryRemote {
  Future<CustomerPaymentRecoveryPage> paymentRecovery({String cursor = ''});
}

final class PaymentRecoveryDiscoveryApi
    implements PaymentRecoveryDiscoveryRemote {
  const PaymentRecoveryDiscoveryApi(this._client);
  final ApiClient _client;
  @override
  Future<CustomerPaymentRecoveryPage> paymentRecovery({
    String cursor = '',
  }) async {
    final response = await _client.send(
      ApiRequest.get(
        operation: 'transaction.list_payment_recovery',
        path: '/v1/payments/recovery',
        headers: const {'Cache-Control': 'no-store'},
        query: {
          'limit': ['50'],
          if (cursor.isNotEmpty) 'cursor': [cursor],
        },
      ),
      CustomerPaymentRecoveryPage.fromJson,
    );
    if (response.statusCode != 200) {
      throw const FormatException('Payment recovery is not ready.');
    }
    return response.value;
  }
}

DateTime _time(Object? value) {
  final date = value is String ? DateTime.tryParse(value) : null;
  if (date == null || !date.isUtc) {
    throw const FormatException('Payment recovery time is invalid.');
  }
  return date;
}

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);
