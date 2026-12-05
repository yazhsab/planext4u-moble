import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _approximate = {
  'center_latitude': 13.075,
  'center_longitude': 80.275,
  'precision_meters': 8000,
};
HomeListing _home() => HomeListing.fromJson({
  'id': 'home-001',
  'revision': 1,
  'title': 'Synthetic garden home',
  'property_type': 'HOUSE',
  'purpose': 'SALE',
  'locality': 'Synthetic locality',
  'area_sq_ft': 1500,
  'bedrooms': 3,
  'price': {'amount_minor': 25000000, 'currency': 'INR'},
  'amenities': <String>[],
  'kyc_verified': true,
  'plan': 'STANDARD',
  'valuation': {'availability': 'UNAVAILABLE', 'source': 'MARKET_PROVIDER'},
  'estimate': null,
  'approximate_location': _approximate,
  'allowed_actions': ['INQUIRE'],
});
ClassifiedListing _ad() => ClassifiedListing.fromJson({
  'id': 'ad-001',
  'revision': 1,
  'category': 'FURNITURE',
  'title': 'Synthetic garden table',
  'description': 'A cared for garden table',
  'price': {'amount_minor': 10000, 'currency': 'INR'},
  'locality': 'Synthetic locality',
  'plan': 'STANDARD',
  'contact_masked': '******3210',
  'whatsapp_enabled': true,
  'expires_at': '2027-01-01T00:00:00Z',
  'allowed_actions': ['CONTACT'],
});
void main() {
  test(
    'coarse centers stay within the declared uncertainty and cannot transmit an exact search fix',
    () {
      for (final lat in [
        -90.0,
        -89.95,
        -45.1234,
        0.0,
        13.1234567,
        89.95,
        90.0,
      ]) {
        for (final lon in [-180.0, -77.654321, 0.0, 80.1234567, 180.0]) {
          final coarse = HomeApproximateLocation.coarse(lat, lon);
          expect(coarse.distanceKMTo(lat, lon), lessThanOrEqualTo(8));
          final repeated = HomeApproximateLocation.coarse(
            coarse.centerLatitude,
            coarse.centerLongitude,
          );
          expect(repeated.centerLatitude, closeTo(coarse.centerLatitude, 1e-8));
          expect(
            repeated.centerLongitude,
            closeTo(coarse.centerLongitude, 1e-8),
          );
        }
      }
    },
  );
  test(
    'contact handoff accepts only phone digits and derives fixed external destinations',
    () {
      final disclosure = ClassifiedContactDisclosure.fromJson({
        'listing_id': 'ad-001',
        'contact': '+91 (98765) 43210',
      });
      expect(disclosure.telephoneUri.toString(), 'tel:+919876543210');
      expect(disclosure.whatsAppUri.toString(), 'https://wa.me/919876543210');
      expect(disclosure.whatsAppUri!.query, isEmpty);
      expect(
        const ClassifiedContactDisclosure(
          listingId: 'ad-001',
          contact: '9876543210',
        ).whatsAppUri,
        isNull,
      );
      for (final unsafe in [
        'javascript:12345678',
        '+919876543210?text=hello',
        '+919876543210;ext=1',
        '+919876543210\n',
        '*12345678#',
        'https://wa.me/12345678',
      ]) {
        if (unsafe.endsWith('\n')) {
          // Surrounding whitespace is harmlessly removed; it cannot enter a URI.
          expect(
            ClassifiedContactDisclosure.fromJson({
              'listing_id': 'ad-001',
              'contact': unsafe,
            }).telephoneUri.toString(),
            'tel:+919876543210',
          );
        } else {
          expect(
            () => ClassifiedContactDisclosure.fromJson({
              'listing_id': 'ad-001',
              'contact': unsafe,
            }),
            throwsFormatException,
          );
        }
      }
    },
  );
  test(
    'geo API sends actual chosen center, consumes approximate metadata, and validates disclosure identity',
    () async {
      final transport = _Transport([
        {
          'items': <Object>[],
          'search_area': {
            ..._approximate,
            'center_latitude': 12.325,
            'center_longitude': 77.125,
            'radius_km': 25,
          },
        },
        {'listing_id': 'wrong-ad', 'contact': '+919876543210'},
      ]);
      final api = Phase5Api(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: const _Auth(),
          retryBudget: const ApiRetryBudget(maxAttempts: 1),
        ),
      );
      final result = await api.discoverHomes(
        centerLatitude: 12.3456,
        centerLongitude: 77.1234,
        radiusKM: 25,
        query: 'garden',
        purpose: 'SALE',
      );
      expect(result.area.centerLatitude, 12.325);
      expect(
        transport.requests.first.url.queryParameters['center_latitude'],
        HomeApproximateLocation.coarse(
          12.3456,
          77.1234,
        ).centerLatitude.toString(),
      );
      expect(
        transport.requests.first.url.queryParameters['center_latitude'],
        isNot('12.3456'),
      );
      expect(transport.requests.first.url.queryParameters['radius_km'], '25.0');
      await expectLater(
        api.revealContact('ad-001', 'WHATSAPP'),
        throwsFormatException,
      );
      await expectLater(
        api.discoverHomes(centerLatitude: 12, centerLongitude: 77, radiusKM: 1),
        throwsFormatException,
      );
      expect(transport.requests, hasLength(2));
    },
  );
  test(
    'approximate map URI never falls back to private property coordinates',
    () {
      final home = _home();
      expect(home.latitude, 0);
      expect(home.approximateLocation!.mapUri.host, 'www.openstreetmap.org');
      expect(home.approximateLocation!.mapUri.queryParameters, {
        'mlat': '13.07500',
        'mlon': '80.27500',
      });
      expect(
        () => HomeApproximateLocation.fromJson({
          ..._approximate,
          'precision_meters': 1,
        }),
        throwsFormatException,
      );
      expect(
        () => HomeApproximateLocation.fromJson({
          ..._approximate,
          'center_latitude': 91,
        }),
        throwsFormatException,
      );
    },
  );
  testWidgets(
    'nearby search uses manual center without requesting location and retains accessible results',
    (tester) async {
      final remote = _Remote(), location = _Location(), launcher = _Launcher();
      final controller = Phase5Controller(remote: remote);
      await controller.load();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(
            controller: controller,
            initialTab: 1,
            locationPlatform: location,
            marketplaceLinkLauncher: launcher,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(location.permissionRequests, 0);
      await tester.tap(find.byKey(const ValueKey('home-nearby-search')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('home-search-latitude')),
        '12.3456',
      );
      await tester.enterText(
        find.byKey(const ValueKey('home-search-longitude')),
        '77.1234',
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      final search = find.byKey(const ValueKey('home-search-area'));
      await tester.ensureVisible(search);
      await tester.pumpAndSettle();
      await tester.tap(search);
      await tester.pumpAndSettle();
      expect(remote.searches, 1);
      expect(remote.latitude, 12.3456);
      expect(remote.longitude, 77.1234);
      expect(location.permissionRequests, 0);
      expect(launcher.opened, isEmpty);
      await tester.ensureVisible(
        find.byKey(const ValueKey('home-nearby-search')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-nearby-search')));
      await tester.pumpAndSettle();
      final map = find.byKey(const ValueKey('home-area-map-home-001'));
      await tester.scrollUntilVisible(
        map,
        250,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('phase5-homes-tab')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(map);
      await tester.pumpAndSettle();
      expect(launcher.opened.single.queryParameters['mlat'], '13.07500');
      expect(find.text('Synthetic garden home'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
  testWidgets('permission denial does not submit a default location', (
    tester,
  ) async {
    final remote = _Remote(), location = _Location();
    final controller = Phase5Controller(remote: remote);
    await controller.load();
    await tester.pumpWidget(
      MaterialApp(
        home: CustomerCommunityHubScreen(
          controller: controller,
          initialTab: 1,
          locationPlatform: location,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-nearby-search')));
    await tester.pumpAndSettle();
    final use = find.byKey(const ValueKey('home-use-search-location'));
    await tester.ensureVisible(use);
    await tester.tap(use);
    await tester.pumpAndSettle();
    expect(location.permissionRequests, 1);
    expect(remote.searches, 0);
    expect(
      find.textContaining('Location permission is required'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
  testWidgets(
    'current-location search acquires a real granted fix only after the explicit action',
    (tester) async {
      final remote = _Remote(), location = _Location(granted: true);
      final controller = Phase5Controller(remote: remote);
      await controller.load();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(
            controller: controller,
            initialTab: 1,
            locationPlatform: location,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(location.fixes, 0);
      await tester.tap(find.byKey(const ValueKey('home-nearby-search')));
      await tester.pumpAndSettle();
      final use = find.byKey(const ValueKey('home-use-search-location'));
      await tester.ensureVisible(use);
      await tester.tap(use);
      await tester.pumpAndSettle();
      expect(location.fixes, 1);
      expect(remote.latitude, 13.1415926);
      expect(remote.longitude, 80.2718281);
      expect(remote.searches, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
  testWidgets(
    'classified consent reveals contact then requires a separate explicit external action',
    (tester) async {
      final remote = _Remote(), launcher = _Launcher();
      final controller = Phase5Controller(remote: remote);
      await controller.load();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(
            controller: controller,
            initialTab: 2,
            marketplaceLinkLauncher: launcher,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('classified-contact-ad-001')));
      await tester.pumpAndSettle();
      expect(remote.disclosures, 0);
      expect(launcher.opened, isEmpty);
      await tester.tap(find.byKey(const ValueKey('consent-contact')));
      await tester.pumpAndSettle();
      expect(remote.disclosures, 1);
      expect(launcher.opened, isEmpty);
      await tester.tap(find.byKey(const ValueKey('classified-open-dialer')));
      await tester.pumpAndSettle();
      expect(launcher.opened.single.toString(), 'tel:+919876543210');
      await tester.tap(find.byKey(const ValueKey('classified-open-whatsapp')));
      await tester.pumpAndSettle();
      expect(launcher.opened.last.toString(), 'https://wa.me/919876543210');
      expect(launcher.opened.last.query, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}

final class _Remote implements Phase5Remote, MarketplaceGeoRemote {
  int searches = 0, disclosures = 0;
  double? latitude, longitude;
  @override
  Future<HomeDiscoveryResult> discoverHomes({
    required double centerLatitude,
    required double centerLongitude,
    required double radiusKM,
    String query = '',
    String purpose = '',
  }) async {
    searches++;
    latitude = centerLatitude;
    longitude = centerLongitude;
    return HomeDiscoveryResult(
      items: [_home()],
      area: HomeApproximateLocation.fromJson(_approximate),
      radiusKM: radiusKM,
    );
  }

  @override
  Future<List<HomeListing>> homes({
    String query = '',
    String locality = '',
    String propertyType = '',
    String purpose = '',
  }) async => [_home()];
  @override
  Future<List<ClassifiedListing>> classifieds({
    String query = '',
    String category = '',
    String locality = '',
  }) async => [_ad()];
  @override
  Future<List<SocialEphemeral>> ephemeral() async => [];
  @override
  Future<List<SocialConversation>> conversations() async => [];
  @override
  Future<List<EmergencyAssistance>> emergencies() async => [];
  @override
  Future<void> setPresence(String state) async {}
  @override
  Future<ClassifiedContactDisclosure> revealContact(
    String id,
    String channel,
  ) async {
    disclosures++;
    return ClassifiedContactDisclosure(listingId: id, contact: '+919876543210');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Launcher implements MarketplaceLinkLauncher {
  final opened = <Uri>[];
  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return true;
  }
}

final class _Location implements DeviceLocationPlatform {
  _Location({this.granted = false});
  final bool granted;
  int fixes = 0;
  int permissionRequests = 0;
  @override
  Future<bool> serviceEnabled() async => true;
  @override
  Future<LocationPermissionState> checkPermission() async =>
      LocationPermissionState.denied;
  @override
  Future<LocationPermissionState> requestPermission() async {
    permissionRequests++;
    return granted
        ? LocationPermissionState.granted
        : LocationPermissionState.denied;
  }

  @override
  Future<ServiceLocation> currentLocation() async {
    fixes++;
    return ServiceLocation(
      latitude: 13.1415926,
      longitude: 80.2718281,
      accuracyMetres: 12,
      capturedAt: DateTime.now().toUtc(),
      label: 'Synthetic device fix',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'synthetic-token';
  @override
  Future<bool> refresh() async => false;
}

final class _Transport implements ApiTransport {
  _Transport(this.responses);
  final List<Object> responses;
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    return TransportResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(responses.removeAt(0)))),
    );
  }
}
