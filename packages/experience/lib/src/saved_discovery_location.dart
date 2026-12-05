final class SavedDiscoveryLocation {
  const SavedDiscoveryLocation({
    required this.addressId,
    required this.label,
    required this.locality,
    required this.postalCode,
  });

  factory SavedDiscoveryLocation.fromJson(Object? value) {
    final json = _locationObject(value);
    final addressId = _locationString(json, 'address_id');
    final label = _locationString(json, 'label');
    final locality = _locationString(json, 'locality');
    final postalCode = _locationString(json, 'postal_code');
    if (!_savedLocationUUID.hasMatch(addressId) ||
        label.length > 120 ||
        locality.length > 120 ||
        postalCode.length < 3 ||
        postalCode.length > 12 ||
        RegExp(r'\s').hasMatch(postalCode)) {
      throw const FormatException('Saved location is invalid.');
    }
    return SavedDiscoveryLocation(
      addressId: addressId,
      label: label,
      locality: locality,
      postalCode: postalCode,
    );
  }

  final String addressId;
  final String label;
  final String locality;
  final String postalCode;
  String get displayLabel => '$label · $locality $postalCode';
}

final class SavedDiscoveryLocationPage {
  const SavedDiscoveryLocationPage({
    required this.requiresLocation,
    required this.items,
    this.nextCursor = '',
  });

  factory SavedDiscoveryLocationPage.fromJson(Object? value) {
    final json = _locationObject(value);
    final requiresLocation = json['required'];
    if (requiresLocation is! bool) {
      throw const FormatException('Saved location mode is invalid.');
    }
    final rawItems = json['items'];
    if (rawItems is! List<Object?>) {
      throw const FormatException('Saved locations are invalid.');
    }
    final items = rawItems
        .map(SavedDiscoveryLocation.fromJson)
        .toList(growable: false);
    final cursor = json['next_cursor'] as String? ?? '';
    if (items.length > 50 ||
        items.map((v) => v.addressId).toSet().length != items.length ||
        (cursor.isNotEmpty && !_savedLocationUUID.hasMatch(cursor)) ||
        (!requiresLocation && (items.isNotEmpty || cursor.isNotEmpty))) {
      throw const FormatException('Saved location page is invalid.');
    }
    return SavedDiscoveryLocationPage(
      requiresLocation: requiresLocation,
      items: List.unmodifiable(items),
      nextCursor: cursor,
    );
  }

  final bool requiresLocation;
  final List<SavedDiscoveryLocation> items;
  final String nextCursor;
}

final _savedLocationUUID = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

Map<String, Object?> _locationObject(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const FormatException('Saved location is invalid.');
  }
  return value;
}

String _locationString(Map<String, Object?> value, String key) {
  final raw = value[key];
  if (raw is! String || raw.trim().isEmpty) {
    throw const FormatException('Saved location is invalid.');
  }
  return raw;
}
