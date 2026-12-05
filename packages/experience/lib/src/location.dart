import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'localization.dart';

enum LocationPermissionState { denied, deniedForever, granted }

final class ServiceLocation {
  ServiceLocation({
    required this.latitude,
    required this.longitude,
    required this.accuracyMetres,
    required this.capturedAt,
    required this.label,
    this.postalCode,
  }) {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        !accuracyMetres.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180 ||
        accuracyMetres < 0 ||
        !capturedAt.isUtc ||
        label.trim().isEmpty ||
        (postalCode != null &&
            (postalCode!.trim().length < 3 ||
                postalCode!.trim().length > 12 ||
                RegExp(r'[\s\r\n]').hasMatch(postalCode!.trim())))) {
      throw const FormatException('Location is invalid.');
    }
  }

  final double latitude;
  final double longitude;
  final double accuracyMetres;
  final DateTime capturedAt;
  final String label;
  final String? postalCode;
}

final class ServiceabilityDecision {
  const ServiceabilityDecision({
    required this.serviceable,
    required this.reasonCode,
    this.zoneId,
    this.locality,
  });

  factory ServiceabilityDecision.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value['serviceable'] is! bool ||
        value['reason_code'] is! String) {
      throw const FormatException('Serviceability contract is invalid.');
    }
    return ServiceabilityDecision(
      serviceable: value['serviceable']! as bool,
      reasonCode: value['reason_code']! as String,
      zoneId: value['zone_id'] as String?,
      locality: value['locality'] as String?,
    );
  }

  final bool serviceable;
  final String reasonCode;
  final String? zoneId;
  final String? locality;
}

abstract interface class DeviceLocationPlatform {
  Future<bool> serviceEnabled();
  Future<LocationPermissionState> checkPermission();
  Future<LocationPermissionState> requestPermission();
  Future<ServiceLocation> currentLocation();
  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
}

/// Acquires a recent device fix after the caller has obtained purpose consent.
Future<ServiceLocation> acquireFreshDeviceLocation(
  DeviceLocationPlatform platform, {
  DateTime Function()? clock,
}) async {
  if (!await platform.serviceEnabled()) {
    throw StateError('Enable device location services and try again.');
  }
  var permission = await platform.checkPermission();
  if (permission == LocationPermissionState.denied) {
    permission = await platform.requestPermission();
  }
  if (permission == LocationPermissionState.deniedForever) {
    throw StateError('Allow location access in app settings and try again.');
  }
  if (permission != LocationPermissionState.granted) {
    throw StateError(
      'Location permission is required. Allow access and retry.',
    );
  }
  final location = await platform.currentLocation().timeout(
    const Duration(seconds: 15),
  );
  final age = (clock?.call() ?? DateTime.now()).toUtc().difference(
    location.capturedAt,
  );
  if (age > const Duration(minutes: 2) ||
      age < const Duration(seconds: -5) ||
      location.accuracyMetres <= 0 ||
      location.accuracyMetres > 100) {
    throw StateError(
      'A recent, accurate location is required. Try again outdoors.',
    );
  }
  return location;
}

final class GeolocatorDeviceLocation implements DeviceLocationPlatform {
  const GeolocatorDeviceLocation();

  @override
  Future<bool> serviceEnabled() => geo.Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationPermissionState> checkPermission() async =>
      _mapPermission(await geo.Geolocator.checkPermission());

  @override
  Future<LocationPermissionState> requestPermission() async =>
      _mapPermission(await geo.Geolocator.requestPermission());

  @override
  Future<ServiceLocation> currentLocation() async {
    final position = await geo.Geolocator.getCurrentPosition(
      locationSettings: const geo.LocationSettings(
        accuracy: geo.LocationAccuracy.high,
        timeLimit: Duration(seconds: 12),
      ),
    );
    return ServiceLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMetres: position.accuracy,
      capturedAt: position.timestamp.toUtc(),
      label: 'Current location',
    );
  }

  @override
  Future<bool> openAppSettings() => geo.Geolocator.openAppSettings();
  @override
  Future<bool> openLocationSettings() => geo.Geolocator.openLocationSettings();
}

LocationPermissionState _mapPermission(geo.LocationPermission permission) =>
    switch (permission) {
      geo.LocationPermission.always ||
      geo.LocationPermission.whileInUse => LocationPermissionState.granted,
      geo.LocationPermission.deniedForever =>
        LocationPermissionState.deniedForever,
      _ => LocationPermissionState.denied,
    };

abstract interface class ServiceabilityRemote {
  Future<ServiceabilityDecision> check(ServiceLocation location);
}

final class GeocodeCandidate {
  const GeocodeCandidate({
    required this.id,
    required this.label,
    required this.locality,
    required this.postalCode,
    required this.latitude,
    required this.longitude,
    this.source,
  });

  factory GeocodeCandidate.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value['id'] is! String ||
        value['label'] is! String ||
        value['locality'] is! String ||
        value['postal_code'] is! String ||
        value['latitude'] is! num ||
        value['longitude'] is! num ||
        (value['source'] != null && value['source'] != 'GOOGLE_MAPS')) {
      throw const FormatException('Geocoding candidate is invalid.');
    }
    return GeocodeCandidate(
      id: value['id']! as String,
      label: value['label']! as String,
      locality: value['locality']! as String,
      postalCode: value['postal_code']! as String,
      latitude: (value['latitude']! as num).toDouble(),
      longitude: (value['longitude']! as num).toDouble(),
      source: value['source'] as String?,
    );
  }

  final String id;
  final String label;
  final String locality;
  final String postalCode;
  final double latitude;
  final double longitude;

  /// Provider attribution for remote search results; absent for local zones.
  final String? source;

  ServiceLocation toServiceLocation(DateTime now) => ServiceLocation(
    latitude: latitude,
    longitude: longitude,
    accuracyMetres: 1000,
    capturedAt: now.toUtc(),
    label: label,
    postalCode: postalCode,
  );
}

abstract interface class GeocodingRemote {
  Future<List<GeocodeCandidate>> search(String query);
}

final class GeocodingApi implements GeocodingRemote {
  const GeocodingApi(this._client);
  final ApiClient _client;

  @override
  Future<List<GeocodeCandidate>> search(String query) async {
    final response = await _client.send(
      ApiRequest.get(
        operation: 'catalog.search_geocoding',
        path: '/v1/geocoding/search',
        query: {
          'q': [query.trim()],
        },
      ),
      (json) {
        if (json is! Map<String, Object?> || json['items'] is! List<Object?>) {
          throw const FormatException('Geocoding response is invalid.');
        }
        return List<GeocodeCandidate>.unmodifiable(
          (json['items']! as List<Object?>).map(GeocodeCandidate.fromJson),
        );
      },
    );
    return response.value;
  }
}

final class ServiceabilityApi implements ServiceabilityRemote {
  const ServiceabilityApi(this._client);
  final ApiClient _client;

  @override
  Future<ServiceabilityDecision> check(ServiceLocation location) async {
    final response = await _client.send(
      ApiRequest(
        operation: 'catalog.check_serviceability',
        method: 'POST',
        path: '/v1/serviceability/check',
        body: {
          'latitude': location.latitude,
          'longitude': location.longitude,
          'accuracy_metres': location.accuracyMetres,
          'captured_at': location.capturedAt.toIso8601String(),
          'purpose': 'LOCATION_SERVICEABILITY',
        },
      ),
      ServiceabilityDecision.fromJson,
    );
    return response.value;
  }
}

enum LocationStatus {
  education,
  consentRequired,
  requestingPermission,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  locating,
  checkingServiceability,
  selected,
  unserviceable,
  offline,
  failure,
}

final class LocationState {
  const LocationState({required this.status, this.location, this.decision});
  final LocationStatus status;
  final ServiceLocation? location;
  final ServiceabilityDecision? decision;
  bool get canContinue => status == LocationStatus.selected;
}

typedef LocationConsentCheck = bool Function();

final class LocationController extends ChangeNotifier {
  LocationController({
    required DeviceLocationPlatform platform,
    required ServiceabilityRemote remote,
    required LocationConsentCheck hasConsent,
  }) : _platform = platform,
       _remote = remote,
       _hasConsent = hasConsent;

  final DeviceLocationPlatform _platform;
  final ServiceabilityRemote _remote;
  final LocationConsentCheck _hasConsent;
  LocationState _state = const LocationState(status: LocationStatus.education);
  bool _disposed = false;
  int _operationEpoch = 0;

  LocationState get state => _state;

  /// Restore only before any user action in this controller lifetime. A skip,
  /// retry or explicit selection cancels a delayed cache read as well as GPS.
  Future<void> restoreSavedLocation(
    Future<ServiceLocation?> Function() read,
  ) async {
    if (_disposed || _operationEpoch != 0) return;
    final epoch = ++_operationEpoch;
    if (!_currentWithConsent(epoch)) return;
    final selected = await read();
    if (!_currentWithConsent(epoch) || selected == null) return;
    await _resolve(selected, epoch);
  }

  Future<void> useCurrentLocation() async {
    final epoch = ++_operationEpoch;
    if (!_currentWithConsent(epoch)) return;
    try {
      final enabled = await _platform.serviceEnabled();
      if (!_currentWithConsent(epoch)) return;
      if (!enabled) {
        _set(const LocationState(status: LocationStatus.serviceDisabled));
        return;
      }
      var permission = await _platform.checkPermission();
      if (!_currentWithConsent(epoch)) return;
      if (permission == LocationPermissionState.denied) {
        _set(const LocationState(status: LocationStatus.requestingPermission));
        if (!_currentWithConsent(epoch)) return;
        permission = await _platform.requestPermission();
        if (!_currentWithConsent(epoch)) return;
      }
      if (permission == LocationPermissionState.deniedForever) {
        _set(
          const LocationState(status: LocationStatus.permissionDeniedForever),
        );
        return;
      }
      if (permission != LocationPermissionState.granted) {
        _set(const LocationState(status: LocationStatus.permissionDenied));
        return;
      }
      _set(const LocationState(status: LocationStatus.locating));
      if (!_currentWithConsent(epoch)) return;
      final location = await _platform.currentLocation();
      if (!_currentWithConsent(epoch)) return;
      await _resolve(location, epoch);
    } catch (_) {
      if (_currentWithConsent(epoch)) {
        _set(const LocationState(status: LocationStatus.failure));
      }
    }
  }

  Future<void> selectManual(ServiceLocation location) async {
    final epoch = ++_operationEpoch;
    if (!_currentWithConsent(epoch)) return;
    await _resolve(location, epoch);
  }

  Future<void> _resolve(ServiceLocation location, int epoch) async {
    if (!_currentWithConsent(epoch)) return;
    _set(
      LocationState(
        status: LocationStatus.checkingServiceability,
        location: location,
      ),
    );
    if (!_currentWithConsent(epoch)) return;
    try {
      final decision = await _remote.check(location);
      if (!_currentWithConsent(epoch)) return;
      _set(
        LocationState(
          status: decision.serviceable
              ? LocationStatus.selected
              : LocationStatus.unserviceable,
          location: location,
          decision: decision,
        ),
      );
    } on ApiTransportFailure {
      if (_currentWithConsent(epoch)) {
        _set(LocationState(status: LocationStatus.offline, location: location));
      }
    } catch (_) {
      if (_currentWithConsent(epoch)) {
        _set(LocationState(status: LocationStatus.failure, location: location));
      }
    }
  }

  Future<void> openAppSettings() async {
    if (!_disposed) await _platform.openAppSettings();
  }

  Future<void> openLocationSettings() async {
    if (!_disposed) await _platform.openLocationSettings();
  }

  void retry() {
    _operationEpoch++;
    _set(const LocationState(status: LocationStatus.education));
  }

  bool _currentWithConsent(int epoch) {
    if (_disposed || epoch != _operationEpoch) return false;
    if (!_hasConsent()) {
      _set(const LocationState(status: LocationStatus.consentRequired));
      return false;
    }
    return true;
  }

  void _set(LocationState value) {
    if (_disposed) return;
    _state = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _operationEpoch++;
    super.dispose();
  }
}

final class LocationGateView extends StatelessWidget {
  const LocationGateView({
    required this.state,
    required this.onUseCurrent,
    required this.onChooseManual,
    required this.onRetry,
    required this.onOpenSettings,
    required this.child,
    super.key,
  });
  final LocationState state;
  final VoidCallback onUseCurrent, onChooseManual, onRetry, onOpenSettings;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (state.canContinue) return child;
    final strings = Planext4uLocalizations.of(context);
    final copy = strings.locationOnboarding;
    final busy = {
      LocationStatus.requestingPermission,
      LocationStatus.locating,
      LocationStatus.checkingServiceability,
    }.contains(state.status);
    final panel = switch (state.status) {
      LocationStatus.requestingPermission ||
      LocationStatus.locating ||
      LocationStatus.checkingServiceability => Planext4uStatePanel(
        state: Planext4uViewState.loading,
        title: copy(LocationOnboardingText.checkingArea),
        message: copy(LocationOnboardingText.checkingAreaMessage),
      ),
      LocationStatus.permissionDeniedForever => Planext4uStatePanel(
        state: Planext4uViewState.permissionDenied,
        title: copy(LocationOnboardingText.permissionOff),
        message: copy(LocationOnboardingText.permissionOffDescription),
        actionLabel: copy(LocationOnboardingText.openSettings),
        onAction: onOpenSettings,
      ),
      LocationStatus.serviceDisabled => Planext4uStatePanel(
        state: Planext4uViewState.permissionDenied,
        title: copy(LocationOnboardingText.servicesOff),
        message: copy(LocationOnboardingText.servicesOffDescription),
        actionLabel: copy(LocationOnboardingText.openLocationSettings),
        onAction: onOpenSettings,
      ),
      LocationStatus.permissionDenied => Planext4uStatePanel(
        state: Planext4uViewState.permissionDenied,
        title: copy(LocationOnboardingText.permissionDenied),
        message: copy(LocationOnboardingText.permissionDeniedDescription),
        actionLabel: strings.allowLocation,
        onAction: onUseCurrent,
      ),
      LocationStatus.offline => Planext4uStatePanel(
        state: Planext4uViewState.offline,
        title: copy(LocationOnboardingText.offline),
        message: copy(LocationOnboardingText.offlineMessage),
        actionLabel: strings.retry,
        onAction: onRetry,
      ),
      LocationStatus.unserviceable => Planext4uStatePanel(
        state: Planext4uViewState.empty,
        title: copy(LocationOnboardingText.unavailableArea),
        message: copy(LocationOnboardingText.unavailableAreaDescription),
        actionLabel: strings.chooseManually,
        onAction: onChooseManual,
      ),
      LocationStatus.failure => Planext4uStatePanel(
        state: Planext4uViewState.error,
        title: copy(LocationOnboardingText.locationFailure),
        message: copy(LocationOnboardingText.locationFailureDescription),
        actionLabel: strings.retry,
        onAction: onRetry,
      ),
      _ => null,
    };
    return Planext4uReadingPane(
      maxWidth: 520,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 20),
        children: [
          if (panel != null)
            panel
          else ...[
            const Center(
              child: Planext4uIconTile(Icons.place_outlined, size: 56),
            ),
            const SizedBox(height: Planext4uSpacing.x4),
            Semantics(
              header: true,
              child: Text(
                strings.locationTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: Planext4uSpacing.x5),
            FilledButton.icon(
              icon: const Icon(Icons.my_location_outlined),
              onPressed: onUseCurrent,
              label: Text(strings.allowLocation),
            ),
          ],
          if (!busy && state.status != LocationStatus.unserviceable) ...[
            const SizedBox(height: Planext4uSpacing.x3),
            OutlinedButton.icon(
              icon: const Icon(Icons.edit_location_alt_outlined),
              onPressed: onChooseManual,
              label: Text(strings.chooseManually),
            ),
          ],
        ],
      ),
    );
  }
}
