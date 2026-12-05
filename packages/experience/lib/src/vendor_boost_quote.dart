import 'vendor_money_input.dart';

final _boostUUID = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);
final _boostPlacement = RegExp(r'^[A-Z][A-Z0-9_]{0,63}$');
final _utcDate = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z$',
);

bool validVendorBoostID(Object? value) =>
    value is String &&
    _boostUUID.stringMatch(value) == value &&
    value != '00000000-0000-0000-0000-000000000000';

bool validVendorBoostRevision(Object? value) =>
    value is int && value > 0 && value <= VendorMoneyInput.maximumMinor;

bool validVendorBoostPlacement(Object? value) =>
    value is String && _boostPlacement.stringMatch(value) == value;

final class VendorBoostPlacements {
  VendorBoostPlacements._(
    this.promotionId,
    this.promotionRevision,
    List<String> placements,
    this.nextCursor,
  ) : placements = List.unmodifiable(placements);

  factory VendorBoostPlacements.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        !validVendorBoostID(value['promotion_id']) ||
        !validVendorBoostRevision(value['promotion_revision']) ||
        value['placements'] is! List<Object?>) {
      throw const FormatException('Boost placements are invalid.');
    }
    final raw = value['placements']! as List<Object?>;
    if (raw.length > 20) {
      throw const FormatException('Boost placements exceeded the page limit.');
    }
    final placements = <String>[];
    for (final code in raw) {
      if (!validVendorBoostPlacement(code) ||
          (placements.isNotEmpty &&
              (code! as String).compareTo(placements.last) <= 0)) {
        throw const FormatException('Boost placement order is invalid.');
      }
      placements.add(code! as String);
    }
    final cursor = value['next_cursor'];
    if (cursor != null && (placements.isEmpty || cursor != placements.last)) {
      throw const FormatException('Boost placement cursor is invalid.');
    }
    return VendorBoostPlacements._(
      value['promotion_id']! as String,
      value['promotion_revision']! as int,
      placements,
      cursor as String?,
    );
  }

  final String promotionId;
  final int promotionRevision;
  final List<String> placements;
  final String? nextCursor;

  bool matches(String id, int revision, {String? after}) =>
      promotionId == id &&
      promotionRevision == revision &&
      (after == null ||
          placements.isEmpty ||
          placements.first.compareTo(after) > 0);
}

final class VendorBoostQuote {
  VendorBoostQuote._(
    this.promotionId,
    this.promotionRevision,
    this.placementCode,
    this.terms,
  );

  factory VendorBoostQuote.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        !validVendorBoostID(value['promotion_id']) ||
        !validVendorBoostRevision(value['promotion_revision']) ||
        !validVendorBoostPlacement(value['placement_code']) ||
        value['available'] is! bool ||
        (value['available'] == false && value.containsKey('terms'))) {
      throw const FormatException('Boost quote is invalid.');
    }
    return VendorBoostQuote._(
      value['promotion_id']! as String,
      value['promotion_revision']! as int,
      value['placement_code']! as String,
      value['available'] == true
          ? VendorBoostTerms._fromJson(value['terms'])
          : null,
    );
  }

  final String promotionId, placementCode;
  final int promotionRevision;
  final VendorBoostTerms? terms;
}

final class VendorBoostTerms {
  VendorBoostTerms._(
    this.amountMinor,
    this.currency,
    this.startsAt,
    this.endsAt,
    this.validUntil,
  );

  factory VendorBoostTerms._fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        !validVendorBoostID(value['rate_id']) ||
        !validVendorBoostRevision(value['rate_revision']) ||
        value['price'] is! Map<String, Object?>) {
      throw const FormatException('Boost quote terms are invalid.');
    }
    final price = value['price']! as Map<String, Object?>;
    if (!validVendorBoostRevision(price['amount_minor']) ||
        !const {'INR', 'NGN'}.contains(price['currency'])) {
      throw const FormatException('Boost quote price is invalid.');
    }
    final startsAt = _parseUTC(value['starts_at']);
    final endsAt = _parseUTC(value['ends_at']);
    final validUntil = _parseUTC(value['valid_until']);
    if (!endsAt.isAfter(startsAt) || validUntil.isAfter(startsAt)) {
      throw const FormatException('Boost quote dates are invalid.');
    }
    return VendorBoostTerms._(
      price['amount_minor']! as int,
      price['currency']! as String,
      startsAt,
      endsAt,
      validUntil,
    );
  }

  final int amountMinor;
  final String currency;
  final DateTime startsAt, endsAt, validUntil;
}

DateTime _parseUTC(Object? value) {
  if (value is! String || _utcDate.stringMatch(value) != value) {
    throw const FormatException('Boost quote timestamp is invalid.');
  }
  final parsed = DateTime.parse(value);
  if (parsed.toIso8601String().substring(0, 19) != value.substring(0, 19)) {
    throw const FormatException('Boost quote timestamp is invalid.');
  }
  return parsed;
}
