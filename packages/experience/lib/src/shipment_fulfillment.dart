/// Authoritative state for one delivery only. A missing task is an API not-found
/// outcome; the app never constructs a location from an order destination.
final class ShipmentTracking {
  const ShipmentTracking({
    required this.orderId,
    required this.shipmentId,
    required this.status,
    required this.updatedAt,
    this.deliveryId = '',
    this.riderId = '',
    this.location,
  });

  factory ShipmentTracking.fromJson(Object? value) {
    final json = _fulfillmentObject(value, 'shipment tracking');
    return ShipmentTracking(
      orderId: _fulfillmentString(json, 'order_id'),
      shipmentId: _fulfillmentString(json, 'shipment_id'),
      status: _fulfillmentString(json, 'status'),
      deliveryId: json['delivery_id'] as String? ?? '',
      riderId: json['rider_id'] as String? ?? '',
      updatedAt: _fulfillmentInstant(json, 'updated_at'),
      location: json['location'] == null
          ? null
          : ShipmentRiderLocation.fromJson(json['location']),
    );
  }

  final String orderId;
  final String shipmentId;
  final String status;
  final String deliveryId;
  final String riderId;
  final DateTime updatedAt;
  final ShipmentRiderLocation? location;
}

final class ShipmentRiderLocation {
  const ShipmentRiderLocation({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.capturedAt,
  });

  factory ShipmentRiderLocation.fromJson(Object? value) {
    final json = _fulfillmentObject(value, 'shipment rider location');
    final point = _fulfillmentObject(json['point'], 'shipment rider point');
    final latitude = (point['latitude'] as num?)?.toDouble();
    final longitude = (point['longitude'] as num?)?.toDouble();
    final accuracy = (json['accuracy_m'] as num?)?.toDouble();
    if (latitude == null ||
        longitude == null ||
        accuracy == null ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        !accuracy.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180 ||
        accuracy < 0) {
      throw const FormatException('The shipment rider position is invalid.');
    }
    return ShipmentRiderLocation(
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracy,
      capturedAt: _fulfillmentInstant(json, 'captured_at'),
    );
  }

  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final DateTime capturedAt;

  bool freshAt(DateTime now) {
    final age = now.toUtc().difference(capturedAt);
    return !age.isNegative && age <= const Duration(minutes: 2);
  }
}

final class ChatMessageRecord {
  const ChatMessageRecord({
    required this.id,
    required this.senderId,
    required this.body,
    required this.redacted,
    required this.createdAt,
  });
  factory ChatMessageRecord.fromJson(Object? value) {
    final json = _fulfillmentObject(value, 'chat message');
    return ChatMessageRecord(
      id: _fulfillmentString(json, 'id'),
      senderId: _fulfillmentString(json, 'sender_id'),
      body: _fulfillmentString(json, 'body'),
      redacted: _fulfillmentBoolean(json, 'redacted'),
      createdAt: _fulfillmentInstant(json, 'created_at'),
    );
  }
  final String id;
  final String senderId;
  final String body;
  final bool redacted;
  final DateTime createdAt;
}

final class OrderConversation {
  const OrderConversation({
    required this.id,
    required this.orderId,
    required this.expiresAt,
    required this.blocked,
    required this.messages,
    this.shipmentId = '',
  });
  factory OrderConversation.fromJson(Object? value) {
    final json = _fulfillmentObject(value, 'order chat');
    return OrderConversation(
      id: _fulfillmentString(json, 'id'),
      orderId: _fulfillmentString(json, 'order_id'),
      shipmentId: json['shipment_id'] as String? ?? '',
      expiresAt: _fulfillmentInstant(json, 'expires_at'),
      blocked: _fulfillmentBoolean(json, 'blocked'),
      messages: _fulfillmentList(
        json,
        'messages',
      ).map(ChatMessageRecord.fromJson).toList(),
    );
  }
  final String id;
  final String orderId;
  final String shipmentId;
  final DateTime expiresAt;
  final bool blocked;
  final List<ChatMessageRecord> messages;
  bool availableAt(DateTime now) => !blocked && expiresAt.isAfter(now.toUtc());
}

Map<String, Object?> _fulfillmentObject(Object? value, String label) {
  if (value is! Map<String, Object?>) {
    throw FormatException('$label contract is invalid.');
  }
  return value;
}

String _fulfillmentString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$key is invalid.');
  }
  return value;
}

bool _fulfillmentBoolean(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! bool) throw FormatException('$key is invalid.');
  return value;
}

List<Object?> _fulfillmentList(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! List<Object?>) throw FormatException('$key is invalid.');
  return value;
}

DateTime _fulfillmentInstant(Map<String, Object?> json, String key) {
  final value = DateTime.tryParse(_fulfillmentString(json, key));
  if (value == null || !value.isUtc) throw FormatException('$key must be UTC.');
  return value;
}
