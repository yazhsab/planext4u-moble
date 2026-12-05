import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  final current = ServiceLocation(
    latitude: 13.08,
    longitude: 80.27,
    accuracyMetres: 12,
    capturedAt: DateTime.utc(2026, 8, 27, 10),
    label: 'Current location',
  );

  test(
    'remembered location restores only through current consent and serviceability',
    () async {
      final platform = FakeLocationPlatform(current);
      final remote = FakeServiceabilityRemote();
      final controller = LocationController(
        platform: platform,
        remote: remote,
        hasConsent: () => true,
      );
      var reads = 0;
      await controller.restoreSavedLocation(() async {
        reads++;
        return current;
      });
      expect(reads, 1);
      expect(remote.calls, 1);
      expect(
        platform.serviceChecks +
            platform.permissionRequests +
            platform.positionCalls,
        0,
      );
      expect(controller.state.canContinue, isTrue);
      controller.dispose();
    },
  );
  test('unconsented startup never reads remembered coordinates', () async {
    final remote = FakeServiceabilityRemote();
    final controller = LocationController(
      platform: FakeLocationPlatform(current),
      remote: remote,
      hasConsent: () => false,
    );
    var reads = 0;
    await controller.restoreSavedLocation(() async {
      reads++;
      return current;
    });
    expect(reads, 0);
    expect(remote.calls, 0);
    expect(controller.state.location, isNull);
    controller.dispose();
  });
  test('skip before a startup restore prevents even the cache read', () async {
    final remote = FakeServiceabilityRemote();
    final controller = LocationController(
      platform: FakeLocationPlatform(current),
      remote: remote,
      hasConsent: () => true,
    );
    var reads = 0;
    controller.retry();
    await controller.restoreSavedLocation(() async {
      reads++;
      return current;
    });
    expect(reads, 0);
    expect(remote.calls, 0);
    expect(controller.state.location, isNull);
    controller.dispose();
  });
  test(
    'skip during a delayed startup read prevents stale serviceability and coordinates',
    () async {
      final pending = Completer<ServiceLocation?>();
      final remote = FakeServiceabilityRemote();
      final controller = LocationController(
        platform: FakeLocationPlatform(current),
        remote: remote,
        hasConsent: () => true,
      );
      final work = controller.restoreSavedLocation(() => pending.future);
      controller.retry();
      pending.complete(current);
      await work;
      expect(remote.calls, 0);
      expect(controller.state.location, isNull);
      expect(controller.state.canContinue, isFalse);
      controller.dispose();
    },
  );
  test('new manual selection supersedes a late remembered fix', () async {
    final pending = Completer<ServiceLocation?>();
    final remote = FakeServiceabilityRemote();
    final controller = LocationController(
      platform: FakeLocationPlatform(current),
      remote: remote,
      hasConsent: () => true,
    );
    final work = controller.restoreSavedLocation(() => pending.future);
    final manual = ServiceLocation(
      latitude: 12,
      longitude: 79,
      accuracyMetres: 0,
      capturedAt: current.capturedAt,
      label: 'New choice',
    );
    await controller.selectManual(manual);
    pending.complete(current);
    await work;
    expect(remote.calls, 1);
    expect(controller.state.location, same(manual));
    controller.dispose();
  });
  for (final revoke in [false, true]) {
    test(
      '${revoke ? 'revocation' : 'disposal'} during startup restore rejects retained coordinates',
      () async {
        final pending = Completer<ServiceLocation?>();
        final remote = FakeServiceabilityRemote();
        var consent = true;
        final controller = LocationController(
          platform: FakeLocationPlatform(current),
          remote: remote,
          hasConsent: () => consent,
        );
        final work = controller.restoreSavedLocation(() => pending.future);
        if (revoke) {
          consent = false;
        } else {
          controller.dispose();
        }
        pending.complete(current);
        await work;
        expect(remote.calls, 0);
        expect(controller.state.location, isNull);
        if (revoke) controller.dispose();
      },
    );
  }
  test('overlapping startup restores read and authorize only once', () async {
    final pending = Completer<ServiceLocation?>();
    final remote = FakeServiceabilityRemote();
    final controller = LocationController(
      platform: FakeLocationPlatform(current),
      remote: remote,
      hasConsent: () => true,
    );
    var reads = 0;
    final first = controller.restoreSavedLocation(() {
      reads++;
      return pending.future;
    });
    await controller.restoreSavedLocation(() async {
      reads++;
      return current;
    });
    pending.complete(current);
    await first;
    expect(reads, 1);
    expect(remote.calls, 1);
    controller.dispose();
  });

  for (final stage in ['service', 'check', 'permission', 'position']) {
    test('logout during $stage stops the remaining location work', () async {
      final platform = FakeLocationPlatform(current);
      final pendingService = Completer<bool>();
      final pendingPermission = Completer<LocationPermissionState>();
      final pendingPosition = Completer<ServiceLocation>();
      switch (stage) {
        case 'service':
          platform.servicePending = pendingService;
        case 'check':
          platform.checkPending = pendingPermission;
        case 'permission':
          platform.checkedPermission = LocationPermissionState.denied;
          platform.permissionPending = pendingPermission;
        case 'position':
          platform.positionPending = pendingPosition;
      }
      final remote = FakeServiceabilityRemote();
      final controller = LocationController(
        platform: platform,
        remote: remote,
        hasConsent: () => true,
      );
      var notifications = 0;
      controller.addListener(() => notifications++);
      final work = controller.useCurrentLocation();
      await Future<void>.delayed(Duration.zero);
      final beforeLogout = notifications;
      final priorChecks = platform.permissionChecks;
      final priorRequests = platform.permissionRequests;
      final priorPositions = platform.positionCalls;
      controller.dispose();
      switch (stage) {
        case 'service':
          pendingService.complete(true);
        case 'check':
        case 'permission':
          pendingPermission.complete(LocationPermissionState.granted);
        case 'position':
          pendingPosition.complete(current);
      }
      await work;
      await controller.useCurrentLocation();
      await controller.selectManual(current);
      expect(notifications, beforeLogout);
      expect(platform.permissionChecks, priorChecks);
      expect(platform.permissionRequests, priorRequests);
      expect(platform.positionCalls, priorPositions);
      expect(remote.calls, 0);
      expect(controller.state.canContinue, isFalse);
    });
  }

  test('logout during serviceability ignores the pending response', () async {
    final remote = FakeServiceabilityRemote()
      ..pending = Completer<ServiceabilityDecision>();
    final controller = LocationController(
      platform: FakeLocationPlatform(current),
      remote: remote,
      hasConsent: () => true,
    );
    var notifications = 0;
    controller.addListener(() => notifications++);
    final work = controller.selectManual(current);
    await Future<void>.delayed(Duration.zero);
    final beforeLogout = notifications;
    controller.dispose();
    remote.pending!.complete(
      const ServiceabilityDecision(serviceable: true, reasonCode: 'TEST'),
    );
    await work;
    expect(notifications, beforeLogout);
    expect(controller.state.canContinue, isFalse);
  });

  test(
    'consent revoked during GPS prevents serviceability admission',
    () async {
      final platform = FakeLocationPlatform(current)
        ..positionPending = Completer<ServiceLocation>();
      final remote = FakeServiceabilityRemote();
      var consent = true;
      final controller = LocationController(
        platform: platform,
        remote: remote,
        hasConsent: () => consent,
      );
      final work = controller.useCurrentLocation();
      await Future<void>.delayed(Duration.zero);
      consent = false;
      platform.positionPending!.complete(current);
      await work;
      expect(remote.calls, 0);
      expect(controller.state.status, LocationStatus.consentRequired);
      expect(controller.state.location, isNull);
    },
  );

  test('a newer manual selection supersedes an older GPS response', () async {
    final platform = FakeLocationPlatform(current)
      ..positionPending = Completer<ServiceLocation>();
    final remote = FakeServiceabilityRemote();
    final controller = LocationController(
      platform: platform,
      remote: remote,
      hasConsent: () => true,
    );
    final gps = controller.useCurrentLocation();
    await Future<void>.delayed(Duration.zero);
    final manual = ServiceLocation(
      latitude: 12,
      longitude: 79,
      accuracyMetres: 0,
      capturedAt: current.capturedAt,
      label: 'Manual test location',
    );
    await controller.selectManual(manual);
    platform.positionPending!.complete(current);
    await gps;
    expect(remote.calls, 1);
    expect(controller.state.canContinue, isTrue);
    expect(controller.state.location, same(manual));
  });

  test('consent is required before platform location access', () async {
    final platform = FakeLocationPlatform(current);
    final controller = LocationController(
      platform: platform,
      remote: FakeServiceabilityRemote(),
      hasConsent: () => false,
    );

    await controller.useCurrentLocation();

    expect(controller.state.status, LocationStatus.consentRequired);
    expect(platform.serviceChecks, 0);
  });

  test('permission deny, retry and permanent deny are explicit', () async {
    final platform = FakeLocationPlatform(current)
      ..checkedPermission = LocationPermissionState.denied
      ..requestedPermission = LocationPermissionState.denied;
    final controller = LocationController(
      platform: platform,
      remote: FakeServiceabilityRemote(),
      hasConsent: () => true,
    );

    await controller.useCurrentLocation();
    expect(controller.state.status, LocationStatus.permissionDenied);

    controller.retry();
    platform.requestedPermission = LocationPermissionState.deniedForever;
    await controller.useCurrentLocation();
    expect(controller.state.status, LocationStatus.permissionDeniedForever);
    await controller.openAppSettings();
    expect(platform.appSettingsCalls, 1);
  });

  test(
    'disabled GPS routes to settings without requesting permission',
    () async {
      final platform = FakeLocationPlatform(current)..enabled = false;
      final controller = LocationController(
        platform: platform,
        remote: FakeServiceabilityRemote(),
        hasConsent: () => true,
      );

      await controller.useCurrentLocation();
      await controller.openLocationSettings();

      expect(controller.state.status, LocationStatus.serviceDisabled);
      expect(platform.permissionChecks, 0);
      expect(platform.locationSettingsCalls, 1);
    },
  );

  test('GPS and manual locations both require server serviceability', () async {
    final remote = FakeServiceabilityRemote();
    final controller = LocationController(
      platform: FakeLocationPlatform(current),
      remote: remote,
      hasConsent: () => true,
    );

    await controller.useCurrentLocation();
    expect(controller.state.status, LocationStatus.selected);
    expect(controller.state.decision?.zoneId, 'zone-chennai');

    remote.serviceable = false;
    await controller.selectManual(
      ServiceLocation(
        latitude: 11,
        longitude: 78,
        accuracyMetres: 0,
        capturedAt: DateTime.utc(2026, 8, 27, 11),
        label: 'Manual area',
      ),
    );
    expect(controller.state.status, LocationStatus.unserviceable);
    expect(remote.calls, 2);
  });

  test('manual geocoding candidate preserves server coordinates and label', () {
    final candidate = GeocodeCandidate.fromJson({
      'id': 'zone-chennai-0',
      'label': 'Chennai · 600001',
      'locality': 'Chennai',
      'postal_code': '600001',
      'latitude': 13.05,
      'longitude': 80.20,
    });
    final location = candidate.toServiceLocation(DateTime.utc(2026, 8, 28));
    expect(candidate.postalCode, '600001');
    expect(candidate.source, isNull);
    expect(location.label, 'Chennai · 600001');
    expect(location.latitude, 13.05);
  });

  test(
    'geocoding preserves Google attribution and rejects invalid metadata',
    () {
      final json = <String, Object?>{
        'id': 'synthetic-place',
        'label': 'Chennai · 600001',
        'locality': 'Chennai',
        'postal_code': '600001',
        'latitude': 13.05,
        'longitude': 80.20,
        'source': 'GOOGLE_MAPS',
      };
      expect(GeocodeCandidate.fromJson(json).source, 'GOOGLE_MAPS');
      json['source'] = 123;
      expect(() => GeocodeCandidate.fromJson(json), throwsFormatException);
    },
  );

  test(
    'offline serviceability never treats an unchecked area as selected',
    () async {
      final remote = FakeServiceabilityRemote()..offline = true;
      final controller = LocationController(
        platform: FakeLocationPlatform(current),
        remote: remote,
        hasConsent: () => true,
      );

      await controller.selectManual(current);

      expect(controller.state.status, LocationStatus.offline);
      expect(controller.state.canContinue, isFalse);
    },
  );

  testWidgets('permanent denial offers settings and manual fallback shell', (
    tester,
  ) async {
    var settings = 0;
    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: Planext4uLocalizations.supportedLocales,
        localizationsDelegates: const [
          Planext4uLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: LocationGateView(
            state: const LocationState(
              status: LocationStatus.permissionDeniedForever,
            ),
            onUseCurrent: () {},
            onChooseManual: () {},
            onRetry: () {},
            onOpenSettings: () => settings++,
            child: const Text('home-content'),
          ),
        ),
      ),
    );

    expect(find.text('home-content'), findsNothing);
    await tester.tap(find.text('Open settings'));
    expect(settings, 1);
  });
}

final class FakeLocationPlatform implements DeviceLocationPlatform {
  FakeLocationPlatform(this.location);
  final ServiceLocation location;
  bool enabled = true;
  LocationPermissionState checkedPermission = LocationPermissionState.granted;
  LocationPermissionState requestedPermission = LocationPermissionState.granted;
  int serviceChecks = 0;
  int permissionChecks = 0;
  int permissionRequests = 0;
  int positionCalls = 0;
  int appSettingsCalls = 0;
  int locationSettingsCalls = 0;
  Completer<bool>? servicePending;
  Completer<LocationPermissionState>? checkPending;
  Completer<LocationPermissionState>? permissionPending;
  Completer<ServiceLocation>? positionPending;

  @override
  Future<LocationPermissionState> checkPermission() async {
    permissionChecks++;
    return checkPending?.future ?? checkedPermission;
  }

  @override
  Future<ServiceLocation> currentLocation() async {
    positionCalls++;
    return positionPending?.future ?? location;
  }

  @override
  Future<bool> openAppSettings() async {
    appSettingsCalls++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettingsCalls++;
    return true;
  }

  @override
  Future<LocationPermissionState> requestPermission() async {
    permissionRequests++;
    return permissionPending?.future ?? requestedPermission;
  }

  @override
  Future<bool> serviceEnabled() async {
    serviceChecks++;
    return servicePending?.future ?? enabled;
  }
}

final class FakeServiceabilityRemote implements ServiceabilityRemote {
  bool serviceable = true;
  bool offline = false;
  int calls = 0;
  Completer<ServiceabilityDecision>? pending;

  @override
  Future<ServiceabilityDecision> check(ServiceLocation location) async {
    calls++;
    if (pending != null) return pending!.future;
    if (offline) {
      throw const ApiTransportFailure(correlationId: 'corr-location-test');
    }
    return ServiceabilityDecision(
      serviceable: serviceable,
      reasonCode: serviceable ? 'SERVICEABLE' : 'OUTSIDE_SERVICE_AREA',
      zoneId: serviceable ? 'zone-chennai' : null,
      locality: serviceable ? 'Chennai' : null,
    );
  }
}
