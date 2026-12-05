import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_rider/main.dart';

void main() {
  late _LocationPlatform platform;
  late GeolocatorRiderLocationTracker tracker;
  late List<RiderTrackedPosition> samples;
  late List<RiderLocationException> failures;

  setUp(() {
    final previous = GeolocatorPlatform.instance;
    platform = _LocationPlatform();
    GeolocatorPlatform.instance = platform;
    tracker = GeolocatorRiderLocationTracker();
    samples = [];
    failures = [];
    addTearDown(() async {
      await tracker.stop();
      GeolocatorPlatform.instance = previous;
      await platform.positions.close();
      await platform.serviceStatus.close();
    });
  });

  Future<void> start() => tracker.startWithFailureReporting(
    (position) async => samples.add(position),
    failures.add,
  );

  test(
    'publishes fixes and revokes both streams when services turn off',
    () async {
      await start();
      final position = _position();
      platform.positions.add(position);
      await _flushEvents();
      expect(samples.single.latitude, position.latitude);
      expect(samples.single.longitude, position.longitude);
      expect(samples.single.accuracyMeters, position.accuracy);
      expect(samples.single.capturedAt, position.timestamp);

      platform.serviceStatus.add(ServiceStatus.disabled);
      platform.positions.add(_position());
      platform.positions.addError(StateError('provider detail'));
      await _flushEvents();

      expect(failures.map((failure) => failure.issue), [
        RiderLocationIssue.serviceDisabled,
      ]);
      expect(samples, hasLength(1));
      expect(platform.positions.hasListener, isFalse);
      expect(platform.serviceStatus.hasListener, isFalse);
    },
  );

  for (final (nativeError, issue) in [
    (
      const LocationServiceDisabledException(),
      RiderLocationIssue.serviceDisabled,
    ),
    (
      const PermissionDeniedException('provider detail'),
      RiderLocationIssue.permissionDenied,
    ),
    (StateError('provider detail'), RiderLocationIssue.unavailable),
  ]) {
    test('reports position stream issue ${issue.name} once', () async {
      await start();
      platform.positions.addError(nativeError);
      await _flushEvents();
      expect(failures.single.issue, issue);
      expect(failures.single.message, isNot(contains('provider detail')));
      expect(platform.serviceStatus.hasListener, isFalse);
    });
  }

  test('reports the end of the native stream as unavailable', () async {
    await start();
    await platform.positions.close();
    await _flushEvents();
    expect(failures.single.issue, RiderLocationIssue.unavailable);
    expect(platform.serviceStatus.hasListener, isFalse);
  });

  test(
    'rejects disabled, denied, and unknown permissions during start',
    () async {
      platform.enabled = Future.value(false);
      await expectLater(
        start(),
        throwsA(_issue(RiderLocationIssue.serviceDisabled)),
      );
      expect(platform.permissionChecks, 0);

      platform.enabled = Future.value(true);
      platform.permission = LocationPermission.deniedForever;
      await expectLater(
        start(),
        throwsA(_issue(RiderLocationIssue.permissionPermanentlyDenied)),
      );
      expect(platform.permissionRequests, 0);

      platform.permission = LocationPermission.denied;
      platform.permissionReply = Future.value(LocationPermission.denied);
      await expectLater(
        start(),
        throwsA(_issue(RiderLocationIssue.permissionDenied)),
      );
      expect(platform.permissionRequests, 1);

      platform.permission = LocationPermission.unableToDetermine;
      await expectLater(
        start(),
        throwsA(_issue(RiderLocationIssue.unavailable)),
      );
      expect(platform.positionStarts, 0);
      expect(failures, isEmpty);
    },
  );

  test('stop during service check prevents the next platform call', () async {
    final enabled = Completer<bool>();
    platform.enabled = enabled.future;
    final pending = start();
    await platform.serviceChecked.future;
    await tracker.stop();
    enabled.complete(true);
    await pending;

    expect(platform.permissionChecks, 0);
    expect(platform.positionStarts, 0);
    expect(failures, isEmpty);
  });

  test('a late permission result cannot reopen a stopped generation', () async {
    final reply = Completer<LocationPermission>();
    platform.permission = LocationPermission.denied;
    platform.permissionReply = reply.future;
    final stopped = start();
    await platform.permissionRequested.future;
    await tracker.stop();

    platform.permission = LocationPermission.whileInUse;
    final newSamples = <RiderTrackedPosition>[];
    await tracker.startWithFailureReporting(
      (position) async => newSamples.add(position),
      failures.add,
    );
    reply.complete(LocationPermission.always);
    await stopped;
    platform.positions.add(_position());
    await _flushEvents();

    expect(platform.positionStarts, 1);
    expect(platform.permissionRequests, 1);
    expect(samples, isEmpty);
    expect(newSamples, hasLength(1));
    expect(failures, isEmpty);
  });

  test('releases the service subscription when position setup fails', () async {
    platform.positionSetupError = StateError('provider detail');
    await expectLater(start(), throwsA(_issue(RiderLocationIssue.unavailable)));
    expect(platform.serviceStatus.hasListener, isFalse);
    expect(failures, isEmpty);

    platform.positionSetupError = null;
    await start();
    expect(platform.positions.hasListener, isTrue);
    expect(platform.serviceStatus.hasListener, isTrue);
  });
}

Matcher _issue(RiderLocationIssue issue) => isA<RiderLocationException>()
    .having((failure) => failure.issue, 'issue', issue);

Future<void> _flushEvents() => Future<void>.delayed(Duration.zero);

Position _position() => Position(
  longitude: 77.59,
  latitude: 12.97,
  timestamp: DateTime.utc(2026, 11, 6),
  accuracy: 14,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

final class _LocationPlatform extends GeolocatorPlatform {
  final positions = StreamController<Position>.broadcast();
  final serviceStatus = StreamController<ServiceStatus>.broadcast();
  final serviceChecked = Completer<void>();
  final permissionRequested = Completer<void>();
  Future<bool> enabled = Future.value(true);
  LocationPermission permission = LocationPermission.whileInUse;
  Future<LocationPermission> permissionReply = Future.value(
    LocationPermission.whileInUse,
  );
  Object? positionSetupError;
  int permissionChecks = 0;
  int permissionRequests = 0;
  int positionStarts = 0;

  @override
  Future<bool> isLocationServiceEnabled() {
    if (!serviceChecked.isCompleted) serviceChecked.complete();
    return enabled;
  }

  @override
  Future<LocationPermission> checkPermission() async {
    permissionChecks++;
    return permission;
  }

  @override
  Future<LocationPermission> requestPermission() {
    permissionRequests++;
    if (!permissionRequested.isCompleted) permissionRequested.complete();
    return permissionReply;
  }

  @override
  Stream<ServiceStatus> getServiceStatusStream() => serviceStatus.stream;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    positionStarts++;
    final error = positionSetupError;
    if (error != null) throw error;
    return positions.stream;
  }
}
