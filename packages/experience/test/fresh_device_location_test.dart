import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  final now = DateTime.utc(2026, 11, 3, 12);
  ServiceLocation fix({DateTime? capturedAt, double accuracy = 8}) =>
      ServiceLocation(
        latitude: 12.9716,
        longitude: 77.5946,
        accuracyMetres: accuracy,
        capturedAt: capturedAt ?? now,
        label: 'Device fix',
      );

  test('returns actual coordinates after permission is granted', () async {
    final platform = _Platform(fix());
    final result = await acquireFreshDeviceLocation(platform, clock: () => now);
    expect(result.latitude, 12.9716);
    expect(result.longitude, 77.5946);
    expect(platform.reads, 1);
  });

  test('disabled services and denied permissions never read GPS', () async {
    final platform = _Platform(fix())..enabled = false;
    await expectLater(acquireFreshDeviceLocation(platform), throwsStateError);
    expect(platform.reads, 0);
    platform.enabled = true;
    platform.permission = LocationPermissionState.deniedForever;
    await expectLater(acquireFreshDeviceLocation(platform), throwsStateError);
    platform.permission = LocationPermissionState.denied;
    await expectLater(acquireFreshDeviceLocation(platform), throwsStateError);
    expect(platform.reads, 0);
  });

  test('rejects stale, future and inaccurate fixes', () async {
    for (final location in [
      fix(capturedAt: now.subtract(const Duration(minutes: 3))),
      fix(capturedAt: now.add(const Duration(minutes: 1))),
      fix(accuracy: 101),
      fix(accuracy: 0),
    ]) {
      await expectLater(
        acquireFreshDeviceLocation(_Platform(location), clock: () => now),
        throwsStateError,
      );
    }
  });

  test('non-finite coordinates cannot become a service location', () {
    expect(
      () => ServiceLocation(
        latitude: double.nan,
        longitude: 77,
        accuracyMetres: 8,
        capturedAt: now,
        label: 'Invalid',
      ),
      throwsFormatException,
    );
  });
}

final class _Platform implements DeviceLocationPlatform {
  _Platform(this.location);
  final ServiceLocation location;
  bool enabled = true;
  int reads = 0;
  LocationPermissionState permission = LocationPermissionState.granted;
  @override
  Future<bool> serviceEnabled() async => enabled;
  @override
  Future<LocationPermissionState> checkPermission() async => permission;
  @override
  Future<LocationPermissionState> requestPermission() async => permission;
  @override
  Future<ServiceLocation> currentLocation() async {
    reads++;
    return location;
  }

  @override
  Future<bool> openAppSettings() async => true;
  @override
  Future<bool> openLocationSettings() async => true;
}
