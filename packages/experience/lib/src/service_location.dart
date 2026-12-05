part of 'service_booking.dart';

typedef ServiceDirectoryLocation = SavedDiscoveryLocation;
typedef ServiceLocationPage = SavedDiscoveryLocationPage;

abstract interface class ServiceLocationRemote implements ServiceBookingRemote {
  Future<ServiceLocationPage> serviceLocations({String cursor = ''});

  @override
  Future<List<ServiceOffering>> offerings({
    required String postalCode,
    String? categoryId,
    String? viewerAddressId,
  });

  @override
  Future<ServiceOffering> offering(
    String id, {
    required String postalCode,
    String? viewerAddressId,
  });

  @override
  Future<List<ServiceSlot>> slots(
    String offeringId, {
    DateTime? from,
    DateTime? to,
    String? viewerAddressId,
  });

  @override
  Future<ServiceSlotHold> hold({
    required String slotId,
    required String postalCode,
    String? viewerAddressId,
  });
}

bool _sameServiceDestination(
  CustomerAddress current,
  ServiceBookingAddress prior,
) =>
    current.id == prior.addressId &&
    current.revision == prior.revision &&
    current.label == prior.label &&
    current.line1 == prior.line1 &&
    current.line2 == prior.line2 &&
    current.postalCode == prior.postalCode &&
    current.locality == prior.locality &&
    current.latitude == prior.latitude &&
    current.longitude == prior.longitude;
