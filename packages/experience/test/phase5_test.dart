import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart'
    show ApiCancellationToken;
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  testWidgets(
    'classified discovery exposes its placement inside the classifieds tab',
    (tester) async {
      final controller = Phase5Controller(remote: _Phase5FakeRemote());
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(
            controller: controller,
            initialTab: 2,
            advertisementBuilder: (_, placement) =>
                Text('Optional ${placement.wireValue}'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Optional CLASSIFIEDS_BANNER'), findsOneWidget);
      expect(find.text('Safety-scanned bicycle'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  group('Phase 5 community and local verticals', () {
    test('decodes every pinned Phase 5 fixture', () {
      final contracts =
          '${_workspaceRoot().path}/packages/api_client/contracts';
      final home = HomeListing.fromJson(
        jsonDecode(
          File('$contracts/home_listing.fixture.json').readAsStringSync(),
        ),
      );
      final classified = ClassifiedListing.fromJson(
        jsonDecode(
          File('$contracts/classified_listing.fixture.json').readAsStringSync(),
        ),
      );
      final emergency = EmergencyAssistance.fromJson(
        jsonDecode(
          File('$contracts/emergency_request.fixture.json').readAsStringSync(),
        ),
      );

      expect(home.estimate.version, isNotEmpty);
      expect(home.allowedActions, isNotEmpty);
      expect(classified.contactRevealed, isEmpty);
      expect(classified.contactMasked, contains('*'));
      expect(emergency.locationConsent, isTrue);
      expect(emergency.allowedActions, contains('REVOKE_LOCATION'));
    });

    test('keeps server-owned state across Phase 5 commands', () async {
      final remote = _Phase5FakeRemote();
      final controller = Phase5Controller(remote: remote);

      await controller.load();
      expect(controller.state.homes.single.estimate.version, 'homes-avm-test');
      expect(remote.presence, 'ONLINE');

      await controller.createHome(const {'title': 'My verified home'});
      expect(controller.state.homes.first.allowedActions, contains('PUBLISH'));
      await controller.publishHome(controller.state.homes.first);
      expect(remote.publishedHome, isTrue);

      await controller.createClassified(const {'title': 'Safe listing'});
      expect(
        controller.state.classifieds.first.allowedActions,
        contains('REPOST'),
      );
      await controller.repostClassified(controller.state.classifieds.first.id);
      expect(remote.repostedClassified, isTrue);

      await controller.createStory(
        assetId: 'media-asset-001',
        kind: 'STORY',
        caption: 'Neighbourhood update',
      );
      expect(controller.state.message, contains('safety pipeline'));

      final call = await controller.createCall('conversation-001', 'AUDIO');
      expect(call?.status, 'RINGING');
      final ended = await controller.signalCall(call!.id, 'END');
      expect(ended?.status, 'ENDED');

      final export = await controller.exportAccountData();
      expect(export?.sessionCount, 2);
      final deletion = await controller.requestAccountDeletion('Moving away');
      expect(deletion?.status, 'SCHEDULED');
    });

    testWidgets('renders all four responsive community journeys', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = Phase5Controller(remote: _Phase5FakeRemote());

      await tester.pumpWidget(
        MaterialApp(home: CustomerCommunityHubScreen(controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Stories, reels & highlights'), findsOneWidget);
      expect(find.byKey(const ValueKey('new-message-request')), findsOneWidget);

      await tester.tap(find.text('Homes'));
      await tester.pumpAndSettle();
      expect(find.text('Find your next home'), findsOneWidget);
      expect(find.text('Verified family apartment'), findsOneWidget);

      await tester.tap(find.text('Classifieds'));
      await tester.pumpAndSettle();
      expect(find.text('Local classifieds'), findsOneWidget);
      expect(find.text('Safety-scanned bicycle'), findsOneWidget);

      await tester.drag(find.byType(TabBar), const Offset(-220, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Emergency'));
      await tester.pumpAndSettle();
      expect(find.text('Emergency assistance'), findsOneWidget);
      await tester.drag(
        find.byKey(const ValueKey('phase5-emergency-tab')),
        const Offset(0, -250),
      );
      await tester.pumpAndSettle();
      expect(find.text('My active requests'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('emergency submits device coordinates only after consent', (
      tester,
    ) async {
      final remote = _Phase5FakeRemote();
      final platform = _DeviceLocation();
      final controller = Phase5Controller(remote: remote);
      await controller.load();
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerCommunityHubScreen(
            controller: controller,
            initialTab: 3,
            locationPlatform: platform,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(platform.reads, 0);
      await tester.enterText(
        find.byKey(const ValueKey('emergency-description')),
        'Need urgent assistance',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('emergency-location-consent')),
      );
      await tester.tap(
        find.byKey(const ValueKey('emergency-location-consent')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('request-emergency')),
      );
      await tester.tap(find.byKey(const ValueKey('request-emergency')));
      await tester.pumpAndSettle();
      expect(platform.reads, 1);
      expect(remote.emergencyCoordinates, [12.9716, 77.5946, 8.0]);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });

    testWidgets(
      'Tamil emergency controls stay available during a Homes outage at 200% text',
      (tester) async {
        tester.view.physicalSize = const Size(320, 680);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final remote = _Phase5FakeRemote()..homesUnavailable = true;
        final controller = Phase5Controller(remote: remote);
        addTearDown(controller.dispose);
        await controller.load();
        expect(controller.state.status, Phase5Status.failure);
        expect(controller.state.emergencyStatus, Phase5Status.ready);
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ta'),
            localizationsDelegates:
                Planext4uLocalizations.localizationsDelegates,
            supportedLocales: Planext4uLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(2)),
              child: child!,
            ),
            home: CustomerCommunityHubScreen(
              controller: controller,
              initialTab: 3,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('112 ஐ அழைக்கவும்'), findsOneWidget);
        final description = find.byKey(const ValueKey('emergency-description'));
        await tester.scrollUntilVisible(
          description,
          140,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('phase5-emergency-tab')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(description.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'late GPS cannot leave a revoked consent or a changed account',
      (tester) async {
        final first = _Phase5FakeRemote(), second = _Phase5FakeRemote();
        final owner = Phase5Controller(remote: first);
        final nextOwner = Phase5Controller(remote: second);
        addTearDown(owner.dispose);
        addTearDown(nextOwner.dispose);
        await owner.load();
        await nextOwner.load();
        final platform = _DeviceLocation();
        Widget screen(Phase5Controller controller) => MaterialApp(
          home: CustomerCommunityHubScreen(
            controller: controller,
            initialTab: 3,
            locationPlatform: platform,
          ),
        );
        final consent = find.byKey(
          const ValueKey('emergency-location-consent'),
        );
        final send = find.byKey(const ValueKey('request-emergency'));
        final body = find.byKey(const ValueKey('emergency-description'));
        Future<Completer<ServiceLocation>> begin({
          bool consentAlreadyOn = false,
        }) async {
          final position = Completer<ServiceLocation>();
          platform.pending = position;
          await tester.enterText(body, 'Urgent test assistance');
          if (!consentAlreadyOn) {
            await tester.ensureVisible(consent);
            await tester.pumpAndSettle();
            await tester.tap(consent);
          }
          await tester.pumpAndSettle();
          await tester.ensureVisible(send);
          await tester.pumpAndSettle();
          await tester.tap(send);
          await tester.pump();
          return position;
        }

        await tester.pumpWidget(screen(owner));
        await tester.pumpAndSettle();
        final revoked = await begin();
        await tester.ensureVisible(consent);
        await tester.pumpAndSettle();
        await tester.tap(consent);
        await tester.pumpAndSettle();
        await tester.tap(consent);
        await tester.pumpAndSettle();
        revoked.complete(_DeviceLocation.fix());
        await tester.pumpAndSettle();
        expect(first.emergencyCreates, 0);

        final switched = await begin(consentAlreadyOn: true);
        await tester.pumpWidget(screen(nextOwner));
        await tester.pumpAndSettle();
        switched.complete(_DeviceLocation.fix());
        await tester.pumpAndSettle();
        expect(first.emergencyCreates, 0);
        expect(second.emergencyCreates, 0);
        expect(tester.widget<CheckboxListTile>(consent).value, isFalse);
        expect(tester.widget<TextField>(body).controller!.text, isEmpty);
      },
    );

    test(
      'an unconfirmed emergency request requires a successful status refresh',
      () async {
        final remote = _Phase5FakeRemote()..submitEmergencyUnavailable = true;
        final controller = Phase5Controller(remote: remote);
        addTearDown(controller.dispose);
        Future<bool> send() => controller.createEmergency(
          category: 'MEDICAL',
          description: 'Need urgent assistance nearby',
          latitude: 12.9716,
          longitude: 77.5946,
          accuracyM: 8,
          capturedAt: _now,
        );
        expect(
          isEmergencyDescriptionValid(List.filled(670, 'அ').join()),
          isFalse,
        );
        expect(await send(), isFalse);
        expect(remote.emergencyCreates, 1);
        expect(
          controller.state.emergencyNotice,
          EmergencyRequestNotice.requestUnconfirmed,
        );
        remote.emergenciesUnavailable = true;
        await controller.loadEmergencies();
        expect(await send(), isFalse);
        expect(remote.emergencyCreates, 1);
        remote.emergenciesUnavailable = false;
        remote.submitEmergencyUnavailable = false;
        await controller.loadEmergencies();
        expect(await send(), isTrue);
        expect(remote.emergencyCreates, 2);
        expect(remote.emergencyCapture, _now);
        expect(controller.state.emergencyNotice, EmergencyRequestNotice.sent);
        expect(controller.state.emergencies, hasLength(1));
      },
    );

    testWidgets('home form submits entered property facts without defaults', (
      tester,
    ) async {
      final remote = _Phase5FakeRemote();
      final controller = Phase5Controller(remote: remote);
      await tester.pumpWidget(
        MaterialApp(home: HomeListingForm(controller: controller)),
      );
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(
        find.byKey(const ValueKey('home-title')),
        'Bengaluru family home',
      );
      await tester.enterText(fields.at(1), 'Indiranagar');
      await tester.enterText(fields.at(2), '45000');
      await tester.enterText(find.byKey(const ValueKey('home-area')), '1450');
      await tester.enterText(find.byKey(const ValueKey('home-bedrooms')), '3');
      await tester.enterText(
        find.byKey(const ValueKey('home-latitude')),
        '12.9716',
      );
      await tester.enterText(
        find.byKey(const ValueKey('home-longitude')),
        '77.5946',
      );
      await tester.enterText(
        find.byKey(const ValueKey('home-amenities')),
        'lift, garden',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('submit-home')));
      await tester.tap(find.byKey(const ValueKey('submit-home')));
      await tester.pumpAndSettle();
      expect(remote.homeInput, containsPair('latitude', 12.9716));
      expect(remote.homeInput, containsPair('longitude', 77.5946));
      expect(remote.homeInput, containsPair('area_sq_ft', 1450));
      expect(remote.homeInput, containsPair('bedrooms', 3));
      expect(remote.homeInput?['amenities'], ['lift', 'garden']);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });

    test('parses Phase 5 community deep links', () {
      expect(
        (CustomerDeepLink.parse(Uri.parse('/app/community'))
                as CustomerCommunityLink)
            .tab,
        0,
      );
      expect(
        (CustomerDeepLink.parse(Uri.parse('/app/homes'))
                as CustomerCommunityLink)
            .tab,
        1,
      );
      expect(
        (CustomerDeepLink.parse(Uri.parse('/app/classifieds'))
                as CustomerCommunityLink)
            .tab,
        2,
      );
      expect(
        (CustomerDeepLink.parse(Uri.parse('/app/emergency'))
                as CustomerCommunityLink)
            .tab,
        3,
      );
    });
  });
}

Directory _workspaceRoot() {
  var directory = Directory.current.absolute;
  while (directory.parent.path != directory.path) {
    if (File('${directory.path}/pubspec.yaml').existsSync() &&
        Directory('${directory.path}/apps/customer').existsSync()) {
      return directory;
    }
    directory = directory.parent;
  }
  throw StateError('Planext4u workspace root was not found.');
}

final class _Phase5FakeRemote implements Phase5Remote {
  String? presence;
  List<double>? emergencyCoordinates;
  Map<String, Object?>? homeInput;
  bool publishedHome = false;
  bool repostedClassified = false;

  bool homesUnavailable = false,
      emergenciesUnavailable = false,
      submitEmergencyUnavailable = false;
  int emergencyCreates = 0;
  DateTime? emergencyCapture;
  @override
  Future<List<SocialEphemeral>> ephemeral() async => const [];
  @override
  Future<SocialMediaJob> createMedia(String assetId, String kind) async =>
      const SocialMediaJob(
        id: 'media-job-001',
        kind: 'STORY',
        state: 'QUARANTINED',
        scanStatus: 'PENDING',
      );
  @override
  Future<SocialEphemeral> createEphemeral(
    String kind,
    String mediaJobId,
    String caption,
  ) async => SocialEphemeral(
    id: 'pending-story',
    kind: kind,
    caption: caption,
    status: 'PENDING_REVIEW',
    highlighted: false,
    expiresAt: _now.add(const Duration(days: 1)),
    allowedActions: const {},
  );
  @override
  Future<SocialEphemeral> setHighlight(String id, bool active) async => _story;
  @override
  Future<void> createCollection(String name) async {}
  @override
  Future<List<SocialConversation>> conversations() async => const [
    SocialConversation(
      id: 'conversation-001',
      participantIds: ['customer-001', 'customer-002'],
      status: 'ACCEPTED',
      requestedBy: 'customer-001',
      allowedActions: {'MESSAGE', 'AUDIO_CALL', 'VIDEO_CALL'},
    ),
  ];
  @override
  Future<SocialConversation> openConversation(String profileId) async =>
      (await conversations()).single;
  @override
  Future<SocialConversation> acceptConversation(String id) async =>
      (await conversations()).single;
  @override
  Future<List<SocialMessage>> messages(String conversationId) async => const [];
  @override
  Future<SocialMessage> sendMessage(
    String conversationId,
    String body, {
    String? voiceMediaId,
  }) async => SocialMessage(
    id: 'message-001',
    conversationId: conversationId,
    senderId: 'customer-001',
    body: body,
    voiceMediaId: voiceMediaId ?? '',
    status: 'DELIVERED',
    createdAt: _now,
  );
  @override
  Future<void> setPresence(String state) async => presence = state;
  @override
  Future<SocialCall> createCall(String conversationId, String kind) async =>
      SocialCall(
        id: 'social-call-001',
        conversationId: conversationId,
        kind: kind,
        status: 'RINGING',
        signalCount: 0,
        expiresAt: _now.add(const Duration(minutes: 2)),
      );
  @override
  Future<SocialCall> signalCall(
    String callId,
    String type,
    String payload,
  ) async => SocialCall(
    id: callId,
    conversationId: 'conversation-001',
    kind: 'AUDIO',
    status: type == 'END' ? 'ENDED' : 'CONNECTED',
    signalCount: 1,
    expiresAt: _now.add(const Duration(minutes: 2)),
  );
  @override
  Future<List<HomeListing>> homes({
    String query = '',
    String locality = '',
    String propertyType = '',
    String purpose = '',
  }) async {
    if (homesUnavailable) throw StateError('Synthetic Homes outage');
    return [_home];
  }

  @override
  Future<HomeListing> createHome(Map<String, Object?> input) async {
    homeInput = input;
    return _ownerHome;
  }

  @override
  Future<HomeListing> publishHome(HomeListing listing) async {
    publishedHome = true;
    return _home;
  }

  @override
  Future<void> inquireHome(String id, String message) async {}
  @override
  Future<void> scheduleVisit(String id, DateTime scheduledAt) async {}
  @override
  Future<HomeListing> upgradeHome(String id, String plan) async => _ownerHome;
  @override
  Future<List<ClassifiedListing>> classifieds({
    String query = '',
    String category = '',
    String locality = '',
  }) async => [_classified];
  @override
  Future<ClassifiedListing> createClassified(
    Map<String, Object?> input,
  ) async => _ownerClassified;
  @override
  Future<ClassifiedContactDisclosure> revealContact(
    String id,
    String channel,
  ) async =>
      ClassifiedContactDisclosure(listingId: id, contact: "919876543210");
  @override
  Future<ClassifiedListing> reportClassified(String id, String reason) async =>
      _classified;
  @override
  Future<ClassifiedListing> repostClassified(String id) async {
    repostedClassified = true;
    return _classified;
  }

  @override
  Future<ClassifiedListing> upgradeClassified(String id, String plan) async =>
      _ownerClassified;
  @override
  Future<List<EmergencyAssistance>> emergencies() async {
    if (emergenciesUnavailable) {
      throw StateError('Synthetic emergency read outage');
    }
    return [_emergency];
  }

  @override
  Future<EmergencyAssistance> createEmergency({
    required String category,
    required String description,
    required String priority,
    required double latitude,
    required double longitude,
    required double accuracyM,
    required DateTime capturedAt,
  }) async {
    emergencyCreates++;
    emergencyCapture = capturedAt;
    if (submitEmergencyUnavailable) throw StateError('Synthetic lost reply');
    emergencyCoordinates = [latitude, longitude, accuracyM];
    return _emergency;
  }

  @override
  Future<EmergencyAssistance> updateEmergencyLocation(
    String id, {
    required bool consent,
    double? latitude,
    double? longitude,
    double? accuracyM,
  }) async => _emergency;
  @override
  Future<List<EmergencyMessage>> emergencyMessages(
    String id, {
    ApiCancellationToken? cancellationToken,
  }) async => const [];
  @override
  Future<EmergencyMessage> sendEmergencyMessage(
    String id,
    String body, {
    required String idempotencyKey,
    ApiCancellationToken? cancellationToken,
  }) async => EmergencyMessage(
    id: 'emergency-message-001',
    requestId: id,
    senderId: 'customer-001',
    body: body,
    status: 'DELIVERED',
    createdAt: _now,
  );
  @override
  Future<AccountDataExport> exportAccountData() async => AccountDataExport(
    generatedAt: _now,
    identityId: 'customer-001',
    sessionCount: 2,
    consentCount: 3,
  );
  @override
  Future<AccountDeletionRequest> requestAccountDeletion(String reason) async =>
      AccountDeletionRequest(
        id: 'deletion-001',
        status: 'SCHEDULED',
        requestedAt: _now,
        effectiveAt: _now.add(const Duration(days: 30)),
      );
}

final _now = DateTime.utc(2026, 8, 29, 12);
final _story = SocialEphemeral(
  id: 'story-001',
  kind: 'STORY',
  caption: 'Community update',
  status: 'PUBLISHED',
  highlighted: false,
  expiresAt: _now.add(const Duration(hours: 24)),
  allowedActions: const {'HIGHLIGHT'},
);
final _estimate = HomeEstimate(
  version: 'homes-avm-test',
  amount: const Phase5Money(amountMinor: 850000000, currency: 'INR'),
  pricePerArea: const Phase5Money(amountMinor: 850000, currency: 'INR'),
);
final _home = HomeListing(
  id: 'home-001',
  revision: 1,
  ownerId: 'owner-002',
  title: 'Verified family apartment',
  propertyType: 'APARTMENT',
  purpose: 'SALE',
  locality: 'Chennai',
  latitude: 13.03,
  longitude: 80.27,
  areaSqFt: 1000,
  bedrooms: 2,
  price: const Phase5Money(amountMinor: 850000000, currency: 'INR'),
  amenities: const ['parking'],
  status: 'ACTIVE',
  kycVerified: true,
  plan: 'STANDARD',
  estimate: _estimate,
  allowedActions: const {'INQUIRE', 'SCHEDULE_VISIT', 'VIEW_ESTIMATE'},
);
final _ownerHome = HomeListing(
  id: 'home-owner-001',
  revision: 1,
  ownerId: 'customer-001',
  title: 'My verified home',
  propertyType: 'APARTMENT',
  purpose: 'SALE',
  locality: 'Chennai',
  latitude: 13.03,
  longitude: 80.27,
  areaSqFt: 1000,
  bedrooms: 2,
  price: const Phase5Money(amountMinor: 850000000, currency: 'INR'),
  amenities: const ['parking'],
  status: 'DRAFT',
  kycVerified: true,
  plan: 'STANDARD',
  estimate: _estimate,
  allowedActions: const {'EDIT', 'UPGRADE', 'PUBLISH'},
);
final _classified = ClassifiedListing(
  id: 'classified-001',
  revision: 1,
  ownerId: 'owner-002',
  category: 'VEHICLES',
  title: 'Safety-scanned bicycle',
  description: 'Well maintained city bicycle',
  price: const Phase5Money(amountMinor: 1500000, currency: 'INR'),
  locality: 'Chennai',
  status: 'PUBLISHED',
  plan: 'STANDARD',
  contactMasked: '******6789',
  contactRevealed: '',
  whatsAppEnabled: true,
  expiresAt: _now.add(const Duration(days: 30)),
  reportCount: 0,
  allowedActions: const {'CONTACT', 'REPORT'},
);
final _ownerClassified = ClassifiedListing(
  id: 'classified-owner-001',
  revision: 1,
  ownerId: 'customer-001',
  category: 'OTHER',
  title: 'Safe listing',
  description: 'A safely moderated local listing',
  price: const Phase5Money(amountMinor: 10000, currency: 'INR'),
  locality: 'Chennai',
  status: 'EXPIRED',
  plan: 'STANDARD',
  contactMasked: '******6789',
  contactRevealed: '',
  whatsAppEnabled: false,
  expiresAt: _now.subtract(const Duration(days: 1)),
  reportCount: 0,
  allowedActions: const {'EDIT', 'UPGRADE', 'REPOST'},
);
final _emergency = EmergencyAssistance(
  id: 'emergency-001',
  revision: 1,
  category: 'MEDICAL',
  description: 'Need urgent assistance nearby',
  priority: 'CRITICAL',
  status: 'OPEN',
  assignedResponder: '',
  locationConsent: true,
  location: EmergencyLocation(
    latitude: 13.03,
    longitude: 80.27,
    accuracyM: 15,
    capturedAt: _now,
  ),
  escalationLevel: 0,
  slaDeadline: _now.add(const Duration(minutes: 5)),
  allowedActions: const {'UPDATE_LOCATION', 'REVOKE_LOCATION'},
);

final class _DeviceLocation implements DeviceLocationPlatform {
  int reads = 0;
  Completer<ServiceLocation>? pending;
  @override
  Future<bool> serviceEnabled() async => true;
  @override
  Future<LocationPermissionState> checkPermission() async =>
      LocationPermissionState.granted;
  @override
  Future<LocationPermissionState> requestPermission() async =>
      LocationPermissionState.granted;
  @override
  Future<ServiceLocation> currentLocation() async {
    reads++;
    return pending?.future ?? fix();
  }

  static ServiceLocation fix() => ServiceLocation(
    latitude: 12.9716,
    longitude: 77.5946,
    accuracyMetres: 8,
    capturedAt: DateTime.now().toUtc(),
    label: 'Device',
  );

  @override
  Future<bool> openAppSettings() async => true;
  @override
  Future<bool> openLocationSettings() async => true;
}
