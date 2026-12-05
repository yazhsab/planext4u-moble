import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const addressA = '11111111-1111-4111-8111-111111111111';
const addressB = '22222222-2222-4222-8222-222222222222';
const city = '33333333-3333-4333-8333-333333333333';
const commandKey = 'classified-command-stable-001';
Map<String, Object?> locationJson([String id = addressA]) => {
  'address_id': id,
  'label': 'Home',
  'locality': 'Adyar',
  'city_id': city,
  'city_name': 'Chennai',
};
ClassifiedViewerLocation location([String id = addressA]) =>
    ClassifiedViewerLocation.fromJson(locationJson(id));
Map<String, Object?> adJson({String id = 'ad-001', bool business = true}) => {
  'id': id,
  'revision': 1,
  'category': 'FURNITURE',
  'title': 'A useful local table',
  'description': 'A cared-for table.',
  'price': {'amount_minor': 10000, 'currency': 'INR'},
  'locality': 'Chennai',
  'plan': 'STANDARD',
  'contact_masked': '******3210',
  'whatsapp_enabled': false,
  'expires_at': '2027-12-01T00:00:00Z',
  'allowed_actions': ['CONTACT', 'REPORT'],
  'publisher_kind': business ? 'VENDOR' : 'USER',
  'vendor_tier': business ? 'LOCAL_BASIC' : '',
};
ClassifiedListing ad({String id = 'ad-001', bool business = true}) =>
    ClassifiedListing.fromJson(adJson(id: id, business: business));
ClassifiedDiscoveryFilter filter([String id = addressA]) =>
    const ClassifiedDiscoveryFilter().withViewerLocation(
      id,
      'Home · Adyar · Chennai',
    );
void main() {
  testWidgets(
    'controller replacement clears a pending private listing image before another scope can display it',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      ClassifiedListing illustrated() => ClassifiedListing.fromJson({
        ...adJson(business: false),
        'media_asset_ids': ['asset-001'],
      });
      final remoteA = _BusinessRemote()
        ..page = ClassifiedListingPage(items: [illustrated()])
        ..delayedImage = Completer<MarketplaceResolvedImage>();
      final remoteB = _BusinessRemote()
        ..page = ClassifiedListingPage(items: [illustrated()])
        ..delayedImage = Completer<MarketplaceResolvedImage>();
      final first = Phase5Controller(remote: remoteA),
          next = Phase5Controller(remote: remoteB);
      addTearDown(first.dispose);
      addTearDown(next.dispose);
      await first.load();
      await next.load();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(controller: first, initialTab: 2),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.scrollUntilVisible(
        find.byType(CircularProgressIndicator).last,
        180,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('phase5-classifieds-tab')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(remoteA.imageAddresses, ['']);
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(controller: next, initialTab: 2),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      remoteA.delayedImage!.complete(
        MarketplaceResolvedImage(
          assetId: 'asset-001',
          url: Uri.parse('https://old.invalid/private-image'),
          expiresAt: DateTime.now().toUtc().add(const Duration(seconds: 30)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is NetworkImage &&
              (w.image as NetworkImage).url.contains('old.invalid'),
        ),
        findsNothing,
      );
      expect(remoteB.imageAddresses, ['']);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      remoteB.delayedImage!.complete(
        MarketplaceResolvedImage(
          assetId: 'asset-001',
          url: Uri.parse('https://next.invalid/private-image'),
          expiresAt: DateTime.now().toUtc().add(const Duration(seconds: 30)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    },
  );
  testWidgets(
    'pending seller disclosure cannot open after the tab switches controllers',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final remoteA = _BusinessRemote()
        ..page = ClassifiedListingPage(items: [ad(business: false)]);
      final remoteB = _BusinessRemote()
        ..page = ClassifiedListingPage(items: [ad(business: false)]);
      final first = Phase5Controller(remote: remoteA),
          next = Phase5Controller(remote: remoteB);
      addTearDown(first.dispose);
      addTearDown(next.dispose);
      await first.load();
      await next.load();
      remoteA.delayedContact = Completer<ClassifiedContactDisclosure>();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(controller: first, initialTab: 2),
        ),
      );
      await tester.pumpAndSettle();
      final contact = find.byKey(const ValueKey('classified-contact-ad-001'));
      await tester.scrollUntilVisible(
        contact,
        180,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('phase5-classifieds-tab')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(contact);
      await tester.pumpAndSettle();
      await tester.tap(contact);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('consent-contact')));
      await tester.pumpAndSettle();
      expect(remoteA.contactAddresses, ['']);
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(controller: next, initialTab: 2),
        ),
      );
      await tester.pumpAndSettle();
      remoteA.delayedContact!.complete(
        const ClassifiedContactDisclosure(
          listingId: 'ad-001',
          contact: '+919876543210',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Seller contact'), findsNothing);
      expect(find.text('+919876543210'), findsNothing);
      expect(remoteB.contactAddresses, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'the actual classified tab selects a location before showing business contact',
    (tester) async {
      final remote = _BusinessRemote()..businessOnSelection = true;
      final controller = Phase5Controller(remote: remote);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(
            controller: controller,
            initialTab: 2,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.classifiedFilter.viewerAddressId, isEmpty);
      expect(find.textContaining('Business ·'), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('choose-classified-viewer-location')),
        180,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(
        find.byKey(const ValueKey('choose-classified-viewer-location')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(controller.classifiedFilter.viewerAddressId, addressA);
      final button = find.byKey(const ValueKey('classified-contact-ad-001'));
      await tester.scrollUntilVisible(
        button,
        180,
        scrollable: find.byType(Scrollable).last,
      );
      expect(remote.contactAddresses, isEmpty);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(remote.contactAddresses, isEmpty);
      await tester.tap(find.byKey(const ValueKey('consent-contact')));
      await tester.pumpAndSettle();
      expect(remote.contactAddresses, [addressA]);
      expect(find.text('+919876543210'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'concurrent continuation is single flight and a changed location discards its late page',
    () async {
      final remote = _BusinessRemote()
        ..page = const ClassifiedListingPage(items: [], nextCursor: 'next');
      final controller = Phase5Controller(remote: remote);
      addTearDown(controller.dispose);
      await controller.discoverClassifieds(filter());
      final pending = Completer<ClassifiedListingPage>();
      remote.delayedPage = pending;
      final first = controller.loadMoreClassifieds();
      await controller.loadMoreClassifieds();
      expect(remote.cursors, ['', 'next']);
      remote.delayedPage = null;
      remote.page = ClassifiedListingPage(items: [ad(id: 'new')]);
      await controller.discoverClassifieds(filter(addressB));
      pending.complete(
        ClassifiedListingPage(
          items: [ad(id: 'old')],
          nextCursor: 'old-next',
        ),
      );
      await first;
      expect(controller.state.classifieds.single.id, 'new');
      expect(controller.loadingMoreClassifieds, isFalse);
      expect(controller.hasMoreClassifieds, isFalse);
    },
  );
  test(
    'disposed classified controller cannot deliver late contact or start another action',
    () async {
      final remote = _BusinessRemote();
      final controller = Phase5Controller(remote: remote);
      await controller.discoverClassifieds(filter());
      remote.delayedContact = Completer<ClassifiedContactDisclosure>();
      final pending = controller.revealContact('ad-001', 'PHONE');
      controller.dispose();
      remote.delayedContact!.complete(
        const ClassifiedContactDisclosure(
          listingId: 'ad-001',
          contact: '+919876543210',
        ),
      );
      expect(await pending, isNull);
      await controller.reportClassified('ad-001');
      await controller.discoverClassifieds(filter(addressB));
      expect(remote.reportAddresses, isEmpty);
      expect(remote.cursors, ['']);
    },
  );
  test('viewer location DTO excludes private address and authority fields', () {
    expect(location().displayLabel, 'Home · Adyar · Chennai');
    for (final field in [
      'latitude',
      'longitude',
      'address_line1',
      'authority_fingerprint',
      'proof',
    ]) {
      expect(
        () => ClassifiedViewerLocation.fromJson({
          ...locationJson(),
          field: 'private',
        }),
        throwsFormatException,
      );
    }
    expect(
      () => ClassifiedViewerLocation.fromJson({
        ...locationJson(),
        'address_id': 'raw-untrusted-id',
      }),
      throwsFormatException,
    );
    expect(
      () => ClassifiedViewerLocationPage.fromJson({
        'items': [locationJson(), locationJson()],
      }),
      throwsFormatException,
    );
  });
  test(
    'query and category changes retain the explicitly selected location',
    () {
      final changed = filter().withQuery('table').withCategory('FURNITURE');
      expect(changed.viewerAddressId, addressA);
      expect(changed.toQuery()['viewer_address_id'], [addressA]);
      expect(
        changed.withViewerLocation('', '').toQuery(),
        isNot(contains('viewer_address_id')),
      );
    },
  );
  test(
    'all business HTTP reads and explicit actions use the same opaque address',
    () async {
      final expiry = DateTime.now()
          .toUtc()
          .add(const Duration(seconds: 45))
          .toIso8601String();
      final transport = _Transport([
        {
          'items': [locationJson()],
        },
        {
          'items': [adJson()],
          'next_cursor': 'opaque-next',
        },
        adJson(),
        {'listing_id': 'ad-001', 'contact': '+919876543210'},
        {
          'asset_id': 'asset-001',
          'url': 'https://private.invalid/image',
          'expires_at': expiry,
          'content_type': 'image/jpeg',
        },
        adJson(),
      ]);
      final api = Phase5Api(
        ApiClient(
          baseUrl: Uri.parse('https://api.invalid'),
          transport: transport,
          authSession: _Auth(),
        ),
      );
      await api.classifiedViewerLocations();
      final page = await api.classifiedPage(
        filter(),
        cursor: 'opaque-original',
      );
      expect(page.nextCursor, 'opaque-next');
      await api.classifiedAt('ad-001', viewerAddressId: addressA);
      await api.classifiedContactAt(
        'ad-001',
        'PHONE',
        viewerAddressId: addressA,
        key: commandKey,
      );
      await api.classifiedImageAt(
        const MarketplaceImage(
          assetId: 'asset-001',
          resolvePath:
              '/v1/classifieds/listings/ad-001/media/asset-001:resolve',
          altText: 'Table',
        ),
        viewerAddressId: addressA,
      );
      await api.classifiedReportAt(
        'ad-001',
        'SCAM',
        viewerAddressId: addressA,
        key: commandKey,
      );
      expect(
        transport.requests.first.url.path,
        '/v1/classifieds/viewer-locations',
      );
      for (final request in transport.requests.skip(1)) {
        expect(request.url.queryParameters['viewer_address_id'], addressA);
        expect(request.url.queryParameters.keys, isNot(contains('latitude')));
        expect(request.url.queryParameters.keys, isNot(contains('country')));
      }
      expect(
        transport.requests[1].url.queryParameters['cursor'],
        'opaque-original',
      );
      expect(jsonDecode(utf8.decode(transport.requests[3].body!)), {
        'channel': 'PHONE',
        'consent': true,
      });
      expect(transport.requests[3].headers['Idempotency-Key'], commandKey);
      expect(jsonDecode(utf8.decode(transport.requests[4].body!)), isEmpty);
    },
  );
  test(
    'business response without selected location fails instead of widening discovery',
    () async {
      final transport = _Transport([
        {
          'items': [adJson()],
        },
      ]);
      final api = Phase5Api(
        ApiClient(
          baseUrl: Uri.parse('https://api.invalid'),
          transport: transport,
          authSession: _Auth(),
        ),
      );
      await expectLater(
        api.classifiedPage(const ClassifiedDiscoveryFilter()),
        throwsFormatException,
      );
      expect(transport.requests, hasLength(1));
      await expectLater(
        api.classifiedPage(filter('unverified')),
        throwsFormatException,
      );
      expect(transport.requests, hasLength(1));
    },
  );
  test(
    'empty bounded scan keeps its opaque continuation and follows it exactly once',
    () async {
      final remote = _BusinessRemote()
        ..page = const ClassifiedListingPage(
          items: [],
          nextCursor: 'opaque-next',
        );
      final controller = Phase5Controller(remote: remote);
      addTearDown(controller.dispose);
      await controller.discoverClassifieds(filter());
      expect(controller.state.classifieds, isEmpty);
      expect(controller.hasMoreClassifieds, isTrue);
      remote.page = ClassifiedListingPage(items: [ad()]);
      await controller.loadMoreClassifieds();
      expect(remote.cursors, ['', 'opaque-next']);
      expect(controller.state.classifieds.single.id, 'ad-001');
      expect(controller.hasMoreClassifieds, isFalse);
    },
  );
  test(
    'pagination rejects repeated cursor or duplicate rows without old business fallback',
    () async {
      final remote = _BusinessRemote()
        ..page = ClassifiedListingPage(items: [ad()], nextCursor: 'same');
      final controller = Phase5Controller(remote: remote);
      addTearDown(controller.dispose);
      await controller.discoverClassifieds(filter());
      await controller.loadMoreClassifieds();
      expect(controller.state.classifieds, isEmpty);
      expect(controller.hasMoreClassifieds, isFalse);
      expect(controller.state.classifiedsError, isNotNull);
    },
  );
  test(
    'late page from another selected location cannot overwrite the current search',
    () async {
      final remote = _BusinessRemote();
      final pending = Completer<ClassifiedListingPage>();
      remote.delayedPage = pending;
      final controller = Phase5Controller(remote: remote);
      addTearDown(controller.dispose);
      final first = controller.discoverClassifieds(filter());
      remote.delayedPage = null;
      remote.page = ClassifiedListingPage(items: [ad(id: 'new')]);
      await controller.discoverClassifieds(filter(addressB));
      pending.complete(
        ClassifiedListingPage(
          items: [ad(id: 'old')],
          nextCursor: 'old-cursor',
        ),
      );
      await first;
      expect(controller.state.classifieds.single.id, 'new');
      expect(controller.classifiedFilter.viewerAddressId, addressB);
      expect(controller.hasMoreClassifieds, isFalse);
    },
  );
  test(
    'location change discards contact and media received after the old authority',
    () async {
      final remote = _BusinessRemote()
        ..page = ClassifiedListingPage(items: [ad()]);
      final controller = Phase5Controller(remote: remote);
      addTearDown(controller.dispose);
      await controller.discoverClassifieds(filter());
      remote.delayedContact = Completer<ClassifiedContactDisclosure>();
      remote.delayedImage = Completer<MarketplaceResolvedImage>();
      final contact = controller.revealContact(
        'ad-001',
        'PHONE',
        expectedViewerAddressId: addressA,
      );
      final image = controller.resolveListingImage(
        const MarketplaceImage(
          assetId: 'asset',
          resolvePath: '/v1/classifieds/listings/ad-001/media/asset:resolve',
          altText: 'Table',
        ),
      );
      final deniedImage = expectLater(image, throwsStateError);
      await controller.discoverClassifieds(filter(addressB));
      remote.delayedContact!.complete(
        const ClassifiedContactDisclosure(
          listingId: 'ad-001',
          contact: '+919876543210',
        ),
      );
      remote.delayedImage!.complete(
        MarketplaceResolvedImage(
          assetId: 'asset',
          url: Uri.parse('https://private.invalid/image'),
          expiresAt: DateTime.now().toUtc().add(const Duration(seconds: 30)),
        ),
      );
      expect(await contact, isNull);
      await deniedImage;
      expect(
        controller.state.message,
        isNot('Contact revealed with your consent.'),
      );
      expect(remote.contactAddresses, [addressA]);
      expect(remote.imageAddresses, [addressA]);
    },
  );
  test(
    'a consent dialog opened under another location cannot start contact or report',
    () async {
      final remote = _BusinessRemote();
      final controller = Phase5Controller(remote: remote);
      addTearDown(controller.dispose);
      await controller.discoverClassifieds(filter(addressB));
      expect(
        await controller.revealContact(
          'ad-001',
          'PHONE',
          expectedViewerAddressId: addressA,
        ),
        isNull,
      );
      await controller.reportClassified(
        'ad-001',
        expectedViewerAddressId: addressA,
      );
      expect(remote.contactAddresses, isEmpty);
      expect(remote.reportAddresses, isEmpty);
    },
  );
  test(
    'uncertain contact retry retains the original scoped command key',
    () async {
      final remote = _BusinessRemote()..failContact = true;
      final controller = Phase5Controller(remote: remote);
      addTearDown(controller.dispose);
      await controller.discoverClassifieds(filter());
      await controller.revealContact('ad-001', 'PHONE');
      remote.failContact = false;
      await controller.revealContact('ad-001', 'PHONE');
      expect(remote.contactKeys, hasLength(2));
      expect(remote.contactKeys.toSet(), hasLength(1));
    },
  );
  testWidgets(
    'saved location chooser exposes current labels at200percent without private data',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final remote = _BusinessRemote();
      ClassifiedViewerLocation? chosen;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ClassifiedViewerLocationControl(
              remote: remote,
              addressId: '',
              label: '',
              onSelected: (v) async => chosen = v,
            ),
          ),
        ),
      );
      expect(remote.locationReads, 0);
      await tester.tap(
        find.byKey(const ValueKey('choose-classified-viewer-location')),
      );
      await tester.pumpAndSettle();
      expect(remote.locationReads, 1);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('classified-viewer-$addressA')),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Home'), findsOneWidget);
      expect(find.text(addressA), findsNothing);
      await tester.ensureVisible(find.text('Home'));
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(chosen?.addressId, addressA);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'failed or empty address source never invents a selectable location',
    (tester) async {
      final remote = _BusinessRemote()..failLocations = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ClassifiedViewerLocationScreen(remote: remote)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('classified-viewer-location-error')),
        findsOneWidget,
      );
      expect(find.byType(ListTile), findsNothing);
      remote.failLocations = false;
      remote.locations = const ClassifiedViewerLocationPage(items: []);
      await tester.tap(find.text('Refresh saved locations'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No eligible saved locations.'),
        findsOneWidget,
      );
      expect(find.byType(ListTile), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'account remote replacement discards a delayed old saved-location response',
    (tester) async {
      final old = _BusinessRemote()
        ..delayedLocations = Completer<ClassifiedViewerLocationPage>();
      final next = _BusinessRemote()
        ..locations = ClassifiedViewerLocationPage(
          items: [
            ClassifiedViewerLocation(
              addressId: addressB,
              label: 'New account',
              locality: 'Adyar',
              cityId: city,
              cityName: 'Chennai',
            ),
          ],
        );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ClassifiedViewerLocationScreen(remote: old)),
        ),
      );
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ClassifiedViewerLocationScreen(remote: next)),
        ),
      );
      await tester.pumpAndSettle();
      old.delayedLocations!.complete(
        ClassifiedViewerLocationPage(items: [location()]),
      );
      await tester.pumpAndSettle();
      expect(find.text('New account'), findsOneWidget);
      expect(find.text('Home'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

final class _Auth implements ApiAuthSession {
  @override
  Future<String?> accessToken() async => 'test-access';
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

final class _BusinessRemote implements Phase5Remote, ClassifiedBusinessRemote {
  ClassifiedListingPage page = const ClassifiedListingPage(items: []);
  ClassifiedViewerLocationPage locations = ClassifiedViewerLocationPage(
    items: [location()],
  );
  Completer<ClassifiedListingPage>? delayedPage;
  Completer<ClassifiedViewerLocationPage>? delayedLocations;
  Completer<ClassifiedContactDisclosure>? delayedContact;
  Completer<MarketplaceResolvedImage>? delayedImage;
  bool failContact = false, failLocations = false, businessOnSelection = false;
  int locationReads = 0;
  final cursors = <String>[],
      contactAddresses = <String>[],
      contactKeys = <String>[],
      imageAddresses = <String>[],
      reportAddresses = <String>[];
  @override
  Future<ClassifiedViewerLocationPage> classifiedViewerLocations({
    String cursor = '',
  }) async {
    locationReads++;
    if (failLocations) throw StateError('authority unavailable');
    return delayedLocations == null
        ? locations
        : await delayedLocations!.future;
  }

  @override
  Future<ClassifiedListingPage> classifiedPage(
    ClassifiedDiscoveryFilter filter, {
    String cursor = '',
  }) async {
    cursors.add(cursor);
    if (businessOnSelection) {
      return ClassifiedListingPage(
        items: [ad(business: filter.viewerAddressId.isNotEmpty)],
      );
    }
    return delayedPage == null ? page : await delayedPage!.future;
  }

  @override
  Future<ClassifiedContactDisclosure> classifiedContactAt(
    String id,
    String channel, {
    required String viewerAddressId,
    required String key,
  }) async {
    contactAddresses.add(viewerAddressId);
    contactKeys.add(key);
    if (failContact) throw StateError('lost acknowledgment');
    return delayedContact == null
        ? ClassifiedContactDisclosure(listingId: id, contact: '+919876543210')
        : await delayedContact!.future;
  }

  @override
  Future<MarketplaceResolvedImage> classifiedImageAt(
    MarketplaceImage image, {
    required String viewerAddressId,
  }) async {
    imageAddresses.add(viewerAddressId);
    return delayedImage!.future;
  }

  @override
  Future<ClassifiedListing> classifiedReportAt(
    String id,
    String reason, {
    required String viewerAddressId,
    required String key,
  }) async {
    reportAddresses.add(viewerAddressId);
    return ad(id: id);
  }

  @override
  Future<ClassifiedListing> classifiedAt(
    String id, {
    required String viewerAddressId,
  }) async => ad(id: id);
  @override
  Future<List<SocialEphemeral>> ephemeral() async => [];
  @override
  Future<List<SocialConversation>> conversations() async => [];
  @override
  Future<List<HomeListing>> homes({
    String query = '',
    String purpose = '',
    String propertyType = '',
    String locality = '',
  }) async => [];
  @override
  Future<List<EmergencyAssistance>> emergencies() async => [];
  @override
  Future<void> setPresence(String state) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected call: ${invocation.memberName}');
}
