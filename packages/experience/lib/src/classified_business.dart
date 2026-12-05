import 'phase5.dart';

final class ClassifiedViewerLocation {
  const ClassifiedViewerLocation({
    required this.addressId,
    required this.label,
    required this.locality,
    required this.cityId,
    required this.cityName,
  });
  factory ClassifiedViewerLocation.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value.keys.any(
          (k) => !const {
            'address_id',
            'label',
            'locality',
            'city_id',
            'city_name',
          }.contains(k),
        )) {
      throw const FormatException('Saved classifieds location is unavailable.');
    }
    String field(String key) {
      final raw = value[key];
      if (raw is! String || raw.length > 200) {
        throw const FormatException('Saved classifieds location is invalid.');
      }
      return raw;
    }

    final id = field('address_id'), city = field('city_id');
    if (!_uuid.hasMatch(id) || !_uuid.hasMatch(city)) {
      throw const FormatException('Saved location authority is invalid.');
    }
    return ClassifiedViewerLocation(
      addressId: id,
      label: field('label'),
      locality: field('locality'),
      cityId: city,
      cityName: field('city_name'),
    );
  }
  final String addressId, label, locality, cityId, cityName;
  String get displayLabel => [
    if (label.isNotEmpty) label,
    if (locality.isNotEmpty) locality,
    if (cityName.isNotEmpty) cityName,
  ].join(' · ');
}

final class ClassifiedViewerLocationPage {
  const ClassifiedViewerLocationPage({
    required this.items,
    this.nextCursor = '',
  });
  factory ClassifiedViewerLocationPage.fromJson(Object? value) {
    final json = _page(value);
    final items = (json['items']! as List<Object?>)
        .map(ClassifiedViewerLocation.fromJson)
        .toList();
    if (items.length > 50 ||
        items.map((v) => v.addressId).toSet().length != items.length) {
      throw const FormatException('Saved location page is invalid.');
    }
    return ClassifiedViewerLocationPage(
      items: List.unmodifiable(items),
      nextCursor: _cursor(json),
    );
  }
  final List<ClassifiedViewerLocation> items;
  final String nextCursor;
}

final class ClassifiedListingPage {
  const ClassifiedListingPage({required this.items, this.nextCursor = ''});
  factory ClassifiedListingPage.fromJson(Object? value) {
    final json = _page(value);
    final items = (json['items']! as List<Object?>)
        .map(ClassifiedListing.fromJson)
        .toList();
    if (items.length > 50 ||
        items.map((v) => v.id).toSet().length != items.length) {
      throw const FormatException('Classified page is invalid.');
    }
    return ClassifiedListingPage(
      items: List.unmodifiable(items),
      nextCursor: _cursor(json),
    );
  }
  final List<ClassifiedListing> items;
  final String nextCursor;
}

abstract interface class ClassifiedBusinessRemote {
  Future<ClassifiedViewerLocationPage> classifiedViewerLocations({
    String cursor = '',
  });
  Future<ClassifiedListingPage> classifiedPage(
    ClassifiedDiscoveryFilter filter, {
    String cursor = '',
  });
  Future<ClassifiedListing> classifiedAt(
    String id, {
    required String viewerAddressId,
  });
  Future<ClassifiedContactDisclosure> classifiedContactAt(
    String id,
    String channel, {
    required String viewerAddressId,
    required String key,
  });
  Future<MarketplaceResolvedImage> classifiedImageAt(
    MarketplaceImage image, {
    required String viewerAddressId,
  });
  Future<ClassifiedListing> classifiedReportAt(
    String id,
    String reason, {
    required String viewerAddressId,
    required String key,
  });
}

void validateClassifiedViewerAddress(String id) {
  if (id.isNotEmpty && !_uuid.hasMatch(id)) {
    throw const FormatException('Choose an eligible saved location.');
  }
}

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);
Map<String, Object?> _page(Object? value) {
  if (value is! Map<String, Object?> || value['items'] is! List<Object?>) {
    throw const FormatException('Classified page is unavailable.');
  }
  return value;
}

String _cursor(Map<String, Object?> json) {
  final value = json['next_cursor'];
  if (value == null) return '';
  if (value is! String ||
      value.length > 2048 ||
      value.contains(RegExp(r'[\x00-\x20]'))) {
    throw const FormatException('Classified continuation is invalid.');
  }
  return value;
}
