import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

import 'account_exports_test.dart' show SummaryRemote;

void main() {
  for (final role in [AppRole.vendor, AppRole.rider]) {
    testWidgets('${role.name} profile exposes privacy before onboarding', (
      tester,
    ) async {
      final vendor = VendorOperationsController(_VendorRemote());
      final rider = RiderOperationsController(_RiderRemote()..firstTime = true);
      final privacy = AccountPrivacyController(SummaryRemote());
      addTearDown(vendor.dispose);
      addTearDown(rider.dispose);
      addTearDown(privacy.dispose);
      const profile = RoleDestination(
        id: 'profile',
        label: 'Profile',
        icon: Icons.person_outline,
        capability: RoleCapability.profile,
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ta'),
          supportedLocales: Planext4uLocalizations.supportedLocales,
          localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
          home: Scaffold(
            body: role == AppRole.vendor
                ? VendorOperationsView(
                    controller: vendor,
                    destination: profile,
                    accountPrivacyController: privacy,
                  )
                : RiderOperationsView(
                    controller: rider,
                    destination: profile,
                    accountPrivacyController: privacy,
                  ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final entry = find.byKey(ValueKey('${role.name}-account-privacy'));
      expect(entry, findsOneWidget);
      expect(
        find.descendant(of: entry, matching: find.text('கணக்குத் தனியுரிமை')),
        findsOneWidget,
      );
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byType(AccountPrivacyScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('rider navigation uses only server-supplied valid coordinates', () {
    final task = RiderTask.fromJson({
      'id': 'delivery-navigation-001',
      'revision': 1,
      'order_id': 'order-navigation-001',
      'order_type': 'PRODUCT',
      'status': 'ASSIGNED',
      'pickup': {
        'label': 'Verified pickup',
        'point': {'latitude': 13.0827, 'longitude': 80.2707},
      },
      'dropoff': {
        'label': 'Protected drop-off',
        'point': {'latitude': 13.0674, 'longitude': 80.2376},
      },
      'distance_meters': 4800,
      'earning': {'amount_minor': 8000, 'currency': 'INR'},
      'allowed_actions': ['NAVIGATE_PICKUP'],
    });
    expect(task.navigationDestination?.latitude, 13.0827);
    expect(task.navigationDestination?.longitude, 80.2707);
    expect(
      () => RiderTask.fromJson({
        'id': 'delivery-navigation-002',
        'revision': 1,
        'order_id': 'order-navigation-002',
        'order_type': 'PRODUCT',
        'status': 'ASSIGNED',
        'pickup': {
          'label': 'Invalid pickup',
          'point': {'latitude': 130, 'longitude': 80.2707},
        },
        'dropoff': {'label': 'Protected drop-off'},
        'distance_meters': 4800,
        'earning': {'amount_minor': 8000, 'currency': 'INR'},
        'allowed_actions': ['NAVIGATE_PICKUP'],
      }),
      throwsFormatException,
    );
  });

  test(
    'food flow accepts only server totals and exposes refund state',
    () async {
      final remote = _FoodRemote();
      final controller = FoodController(remote: remote, postalCode: '600001');
      await controller.loadRestaurants();
      await controller.openRestaurant(remote.restaurant);
      final cart = await controller.quote(remote.restaurant, const [
        FoodCartLineRequest(
          menuItemId: 'menu-meals',
          quantity: 2,
          optionIds: ['large'],
        ),
      ]);
      expect(cart?.total.amountMinor, 43450);
      expect(cart?.pricingVersion, 'food-pricing-v1');
      final order = await controller.place();
      expect(order?.paymentStatus, 'CAPTURED');
      remote.refund = true;
      await controller.refreshActiveOrder();
      expect(controller.state.activeOrder?.isRefunded, isTrue);
    },
  );

  test(
    'food requires location and refuses a cart after location changes',
    () async {
      final remote = _FoodRemote();
      String? postalCode;
      final controller = FoodController(
        remote: remote,
        postalCodeProvider: () => postalCode,
      );
      await controller.loadRestaurants();
      expect(controller.state.status, FoodExperienceStatus.failure);
      expect(controller.state.message, contains('Select a serviceable'));
      postalCode = '560001';
      await controller.loadRestaurants();
      expect(remote.lastPostalCode, '560001');
      await controller.quote(remote.restaurant, const [
        FoodCartLineRequest(menuItemId: 'menu-meals', quantity: 1),
      ]);
      expect(remote.lastQuotePostalCode, '560001');
      postalCode = '600001';
      expect(await controller.place(), isNull);
      expect(remote.placedOrders, 0);
      await controller.loadRestaurants();
      expect(controller.state.cart, isNull);
      expect(remote.lastPostalCode, '600001');
      controller.dispose();
    },
  );

  test(
    'vendor onboarding resumes and uses revisioned supply operations',
    () async {
      final remote = _VendorRemote();
      final controller = VendorOperationsController(remote);
      await controller.loadAll();
      expect(controller.state.application, isNull);
      await controller.register(
        businessName: 'Local Services',
        businessType: 'Services',
        contactName: 'Owner',
      );
      await controller.submitDocuments(const [
        {
          'kind': 'BUSINESS_REGISTRATION',
          'asset_id': 'asset-business-registration-001',
        },
        {'kind': 'OWNER_IDENTITY', 'asset_id': 'asset-owner-identity-001'},
      ]);
      await controller.configureZones(const [
        {
          'id': 'zone-chennai-core',
          'postal_codes': ['600001'],
          'latitude': 13.0827,
          'longitude': 80.2707,
          'radius_km': 25,
          'policy_version': 'zone-policy-v1',
        },
      ]);
      await controller.configureBank(const {
        'reference': 'bank-reference-tokenized-001',
        'holder_name': 'Synthetic Vendor',
        'last4': '1234',
        'ifsc': 'HDFC0001234',
      });
      expect(controller.state.application?.revision, 4);
      expect(controller.state.application?.documents, isNotEmpty);
      expect(controller.state.application?.zoneCount, 1);
      expect(controller.state.application?.bankStatus, 'PENDING_VERIFICATION');
      expect(remote.revisions, [1, 2, 3]);
    },
  );

  test('vendor catalog and schedule drafts expose sync and conflict', () async {
    final remote = _VendorRemote();
    final controller = VendorOperationsController(remote);
    controller.saveCatalogDraft(
      kind: 'service',
      name: 'Deep cleaning',
      amountMinor: 20000,
    );
    expect(controller.state.catalogDraftStatus, VendorDraftSyncStatus.draft);
    await controller.publishCatalogDraft();
    expect(controller.state.catalog, hasLength(1));
    expect(controller.state.catalogDraftStatus, VendorDraftSyncStatus.synced);

    controller.saveScheduleDraft(controller.state.catalog.single);
    remote.scheduleConflict = true;
    await controller.publishScheduleDraft();
    expect(
      controller.state.scheduleDraftStatus,
      VendorDraftSyncStatus.conflict,
    );
    expect(controller.state.scheduleDraft, isNotNull);
  });

  test('vendor contracts decode operational business details safely', () {
    final application = VendorApplication.fromJson({
      'id': 'vendor-application-contract-001',
      'vendor_id': 'vendor-contract-001',
      'revision': 7,
      'status': 'FIELD_VISIT_SCHEDULED',
      'business_name': 'Contract Services',
      'business_type': 'HOME_SERVICES',
      'contact_name': 'Contract Owner',
      'documents': [
        {
          'kind': 'BUSINESS_REGISTRATION',
          'asset_id': 'asset-private-contract-001',
          'ocr_status': 'PASSED',
          'extracted_fields': {'registration_number': 'sensitive'},
        },
      ],
      'service_zones': [
        {
          'id': 'zone-contract-001',
          'postal_codes': ['600001'],
          'latitude': 13.0827,
          'longitude': 80.2707,
          'radius_km': 12,
          'policy_version': 'zone-policy-v1',
        },
      ],
      'bank_account': {
        'reference': 'bank-private-contract-001',
        'holder_name': 'Contract Services',
        'last4': '4321',
        'ifsc': 'HDFC0001234',
        'status': 'PENDING_VERIFICATION',
      },
      'field_visit': {
        'id': 'visit-contract-001',
        'scheduled_at': '2026-09-04T04:30:00Z',
        'latitude': 13.0827,
        'longitude': 80.2707,
        'allowed_radius_m': 200,
      },
      'verified': false,
      'timeline': [
        {
          'status': 'FIELD_VISIT_SCHEDULED',
          'actor': 'vendor-contract-001',
          'created_at': '2026-09-03T04:30:00Z',
        },
      ],
      'created_at': '2026-09-01T04:30:00Z',
      'updated_at': '2026-09-03T04:30:00Z',
      'allowed_actions': ['SCHEDULE_FIELD_VISIT'],
    });

    expect(application.businessType, 'HOME_SERVICES');
    expect(application.contactName, 'Contract Owner');
    expect(application.documentSummaries.single.ocrStatus, 'PASSED');
    expect(application.documents.single, isNot(contains('asset_id')));
    expect(application.documents.single, isNot(contains('extracted_fields')));
    expect(application.serviceZones.single.postalCodes, ['600001']);
    expect(application.bank?.last4, '4321');
    expect(
      application.fieldVisit?.scheduledAt,
      DateTime.utc(2026, 9, 4, 4, 30),
    );
    expect(application.timeline.single.status, 'FIELD_VISIT_SCHEDULED');
  });

  test(
    'vendor catalog edits, stock and schedules retain server revisions',
    () async {
      final remote = _VendorRemote();
      final controller = VendorOperationsController(remote);
      controller.saveCatalogDraft(
        kind: 'service',
        name: 'Deep cleaning',
        description: 'Verified two-person cleaning',
        sku: 'CLEAN-DEEP-001',
        amountMinor: 20000,
      );
      await controller.publishCatalogDraft();

      await controller.updateCatalog(
        item: controller.state.catalog.single,
        kind: 'SERVICE',
        name: 'Premium deep cleaning',
        description: 'Verified three-person cleaning',
        sku: 'CLEAN-DEEP-002',
        amountMinor: 30000,
      );
      await controller.setInventory(controller.state.catalog.single, 17);
      controller.saveScheduleDraft(
        controller.state.catalog.single,
        schedules: const [
          {
            'weekday': 2,
            'starts_minute': 600,
            'ends_minute': 1080,
            'time_zone': 'Asia/Kolkata',
            'capacity': 6,
            'buffer_minutes': 20,
          },
        ],
      );
      await controller.publishScheduleDraft();

      expect(remote.updatedCatalogPayload?['sku'], 'CLEAN-DEEP-002');
      expect(remote.inventoryValues, [17]);
      expect(remote.scheduleValues.single.single['weekday'], 2);
      expect(controller.state.catalog.single.revision, 4);
      expect(controller.state.catalog.single.stock, 17);
      expect(
        controller.state.catalog.single.schedules.single,
        containsPair('capacity', 6),
      );
    },
  );

  test(
    'vendor inventory and availability reject unsafe local values',
    () async {
      final remote = _VendorRemote();
      final controller = VendorOperationsController(remote);
      controller.saveCatalogDraft(
        kind: 'service',
        name: 'Deep cleaning',
        amountMinor: 20000,
      );
      await controller.publishCatalogDraft();
      final item = controller.state.catalog.single;

      expect(() => controller.setInventory(item, -1), throwsFormatException);
      expect(
        () => controller.saveScheduleDraft(
          item,
          schedules: const [
            {
              'weekday': 1,
              'starts_minute': 600,
              'ends_minute': 900,
              'time_zone': 'Asia/Kolkata',
              'capacity': 1,
              'buffer_minutes': 0,
            },
            {
              'weekday': 1,
              'starts_minute': 800,
              'ends_minute': 1000,
              'time_zone': 'Asia/Kolkata',
              'capacity': 1,
              'buffer_minutes': 0,
            },
          ],
        ),
        throwsFormatException,
      );
    },
  );

  testWidgets('vendor catalog accepts an exact stock quantity', (tester) async {
    final remote = _VendorRemote()
      ..value = const VendorApplication(
        id: 'vendor-stock-ui',
        revision: 5,
        status: 'APPROVED',
        businessName: 'Stock UI Services',
        documents: [],
        zoneCount: 1,
        bankStatus: 'VERIFIED',
        verified: true,
        allowedActions: {},
      )
      ..catalogItem = const VendorCatalogItem(
        id: 'catalog-stock-ui',
        revision: 2,
        kind: 'PRODUCT',
        name: 'Cleaning kit',
        description: 'Professional cleaning kit',
        sku: 'KIT-001',
        price: CatalogMoney(amountMinor: 12000, currency: 'INR'),
        stock: 3,
        approvalStatus: 'APPROVED',
        active: true,
        schedules: [],
        allowedActions: {'EDIT', 'SET_INVENTORY', 'SET_SCHEDULE'},
      );
    final controller = VendorOperationsController(remote);
    await controller.loadAll();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VendorOperationsView(
            controller: controller,
            destination: const RoleDestination(
              id: 'catalog',
              label: 'Catalog',
              icon: Icons.inventory_2_outlined,
              capability: RoleCapability.vendorCatalog,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final setStockButton = find.byKey(
      const ValueKey('vendor-set-stock-catalog-stock-ui'),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    await tester.tap(setStockButton);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('vendor-stock-input')),
      '17',
    );
    await tester.tap(find.byKey(const ValueKey('vendor-save-stock')));
    await tester.pumpAndSettle();

    expect(remote.inventoryValues, [17]);
    expect(find.textContaining('Stock 17'), findsOneWidget);
  });

  test('vendor onboarding rejects incomplete or raw provider payloads', () {
    final controller = VendorOperationsController(_VendorRemote());
    expect(
      () => controller.submitDocuments(const [
        {
          'kind': 'BUSINESS_REGISTRATION',
          'asset_id': 'asset-business-registration-only',
        },
      ]),
      throwsFormatException,
    );
    expect(
      () => controller.configureBank(const {
        'account_number': '1234567890123456',
        'holder_name': 'Raw Bank Account',
        'last4': '3456',
        'ifsc': 'HDFC0001234',
      }),
      throwsFormatException,
    );
  });

  test('rider registration accepts only verified-provider references', () {
    final payload = const RiderRegistrationDraft(
      fullName: 'Synthetic Rider',
      vehicleType: 'MOTORBIKE',
      vehicleNumber: 'TN01AB1234',
      documents: [
        RiderDocumentDraft(
          kind: 'IDENTITY',
          assetId: 'asset-rider-identity-001',
        ),
        RiderDocumentDraft(
          kind: 'DRIVER_LICENSE',
          assetId: 'asset-rider-license-001',
        ),
        RiderDocumentDraft(
          kind: 'VEHICLE_REGISTRATION',
          assetId: 'asset-rider-vehicle-001',
        ),
        RiderDocumentDraft(
          kind: 'INSURANCE',
          assetId: 'asset-rider-insurance-001',
        ),
      ],
      bankReference: 'bank-reference-rider-token-001',
      zones: ['600001'],
      dutyLocationConsent: true,
    ).toJson();
    expect(payload['phone_masked'], isNull);
    expect(payload['bank_reference'], 'bank-reference-rider-token-001');
    expect(payload['documents'], hasLength(4));

    expect(
      () => const RiderRegistrationDraft(
        fullName: 'Synthetic Rider',
        vehicleType: 'BICYCLE',
        vehicleNumber: 'BIKE-001',
        documents: [
          RiderDocumentDraft(
            kind: 'IDENTITY',
            assetId: 'asset-rider-identity-001',
          ),
        ],
        bankReference: 'bank-reference-rider-token-001',
        zones: ['600001'],
        dutyLocationConsent: false,
      ).toJson(),
      throwsFormatException,
    );

    expect(
      () => const RiderRegistrationDraft(
        fullName: 'Synthetic Rider',
        vehicleType: 'MOTORBIKE',
        vehicleNumber: 'TN01AB1234',
        documents: [
          RiderDocumentDraft(
            kind: 'IDENTITY',
            assetId: 'asset-rider-identity-001',
          ),
        ],
        bankReference: 'bank-reference-rider-token-001',
        zones: ['600001'],
        dutyLocationConsent: true,
      ).toJson(),
      throwsFormatException,
    );
  });

  test('rider duty owns a bounded location tracking lifecycle', () async {
    final remote = _RiderRemote();
    final tracker = _RiderTracker();
    final controller = RiderOperationsController(
      remote,
      locationTracker: tracker,
    );
    await controller.load();
    await controller.startDuty();
    expect(tracker.started, isTrue);
    await tracker.emit(
      RiderTrackedPosition(
        latitude: 13.0827,
        longitude: 80.2707,
        accuracyMeters: 12,
        capturedAt: DateTime.utc(2026, 8, 28, 12),
      ),
    );
    expect(remote.locations, hasLength(1));
    expect(remote.locationDutyIds.single, controller.state.duty?.id);
    expect(
      remote.locations.single.sequence,
      DateTime.utc(2026, 8, 28, 12).microsecondsSinceEpoch,
    );
    await controller.endDuty();
    expect(tracker.started, isFalse);
    controller.dispose();
  });

  test('rider GPS sequences survive a controller restart', () async {
    final remote = _RiderRemote();
    final firstTracker = _RiderTracker();
    final first = RiderOperationsController(
      remote,
      locationTracker: firstTracker,
    );
    await first.load();
    await first.startDuty();
    final captured = DateTime.utc(2026, 8, 28, 12);
    await firstTracker.emit(
      RiderTrackedPosition(
        latitude: 13.0827,
        longitude: 80.2707,
        accuracyMeters: 12,
        capturedAt: captured,
      ),
    );
    final firstSequence = remote.locations.single.sequence;
    first.dispose();

    final nextTracker = _RiderTracker();
    final restarted = RiderOperationsController(
      remote,
      locationTracker: nextTracker,
    );
    await restarted.load();
    await restarted.startDuty();
    final nextCapture = captured.add(const Duration(seconds: 1));
    for (var index = 0; index < 2; index++) {
      await nextTracker.emit(
        RiderTrackedPosition(
          latitude: 13.0828,
          longitude: 80.2708,
          accuracyMeters: 12,
          capturedAt: nextCapture,
        ),
      );
    }
    expect(remote.locations[1].sequence, greaterThan(firstSequence));
    expect(remote.locations[2].sequence, remote.locations[1].sequence + 1);
    expect(remote.locations[1].capturedAt, nextCapture);
    expect(remote.locations[2].capturedAt, nextCapture);
    expect(restarted.state.pendingCommands, 0);
    restarted.dispose();
  });

  test('rider location denial remains actionable and opens settings', () async {
    final tracker = _RiderTracker(
      startError: const RiderLocationException(
        RiderLocationIssue.permissionPermanentlyDenied,
        'Location permission is blocked.',
      ),
    );
    final controller = RiderOperationsController(
      _RiderRemote(),
      locationTracker: tracker,
    );
    await controller.load();
    await controller.startDuty();
    expect(
      controller.state.locationStatus,
      RiderLocationStatus.permissionPermanentlyDenied,
    );
    await controller.openLocationSettings();
    expect(tracker.appSettingsOpened, isTrue);
  });

  for (final revoked in ['duty', 'suspended', 'profile', 'denied']) {
    test('rider refresh revokes location authority after $revoked', () async {
      final remote = _RiderRemote();
      final tracker = _RiderTracker();
      final controller = RiderOperationsController(
        remote,
        locationTracker: tracker,
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.startDuty();
      await tracker.emit(_riderPosition());
      final latePosition = tracker.onPosition!;
      switch (revoked) {
        case 'duty':
          remote.onDuty = () async => throw _missingRiderRecord;
        case 'suspended':
          remote.profileStatus = 'SUSPENDED';
        case 'profile':
          remote.firstTime = true;
        case 'denied':
          remote.onDuty = () async => throw _riderAccessDenied;
      }

      await controller.load();
      expect(controller.state.duty, isNull);
      expect(tracker.started, isFalse);
      expect(controller.state.locationStatus, RiderLocationStatus.ready);
      if (revoked == 'profile' || revoked == 'denied') {
        expect(controller.state.profile, isNull);
      }
      if (revoked == 'suspended') {
        expect(controller.state.profile?.status, 'SUSPENDED');
      }
      await latePosition(_riderPosition());
      expect(remote.locations, hasLength(1));
    });
  }

  test('late rider duty reads cannot undo a newer start or end', () async {
    final remote = _RiderRemote();
    final tracker = _RiderTracker();
    final controller = RiderOperationsController(
      remote,
      locationTracker: tracker,
    );
    addTearDown(controller.dispose);
    await controller.load();

    final oldMissingRead = Completer<RiderDuty>();
    final startReadEntered = Completer<void>();
    remote.onDuty = () {
      startReadEntered.complete();
      return oldMissingRead.future;
    };
    final beforeStart = controller.load();
    await startReadEntered.future;
    await controller.startDuty();
    final active = controller.state.duty!;
    oldMissingRead.completeError(_missingRiderRecord);
    await beforeStart;
    expect(controller.state.duty, active);
    expect(tracker.started, isTrue);

    final oldActiveRead = Completer<RiderDuty>();
    final endReadEntered = Completer<void>();
    remote.onDuty = () {
      endReadEntered.complete();
      return oldActiveRead.future;
    };
    final beforeEnd = controller.load();
    await endReadEntered.future;
    final latePosition = tracker.onPosition!;
    final endResponse = Completer<void>();
    remote.endGate = endResponse.future;
    final ending = controller.endDuty();
    await latePosition(_riderPosition());
    expect(remote.locations, isEmpty);
    await controller.load();
    endResponse.complete();
    await ending;
    oldActiveRead.complete(active);
    await beforeEnd;
    expect(controller.state.duty?.status, 'OFFLINE');
    expect(tracker.started, isFalse);
  });

  test(
    'rider offline duty read pauses until fresh authority returns',
    () async {
      final remote = _RiderRemote();
      final tracker = _RiderTracker();
      final controller = RiderOperationsController(
        remote,
        locationTracker: tracker,
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.startDuty();
      final active = controller.state.duty!;
      final latePosition = tracker.onPosition!;
      remote.onDuty = () async => throw _riderNetworkDown;

      await controller.load();
      expect(controller.state.duty, active);
      expect(controller.state.status, OperationsStatus.offline);
      expect(controller.state.message, contains('Location sharing is paused'));
      expect(tracker.started, isFalse);
      await latePosition(_riderPosition());
      expect(remote.locations, isEmpty);

      remote.onDuty = () async => active;
      await controller.load();
      expect(controller.state.locationStatus, RiderLocationStatus.tracking);
      await latePosition(_riderPosition());
      await tracker.emit(_riderPosition());
      expect(remote.locations, hasLength(1));
    },
  );

  test(
    'failed rider duty end keeps revision but revokes local sharing',
    () async {
      final remote = _RiderRemote();
      final tracker = _RiderTracker();
      final controller = RiderOperationsController(
        remote,
        locationTracker: tracker,
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.startDuty();
      final revision = controller.state.duty!.revision;
      final latePosition = tracker.onPosition!;
      remote.endFailure = _riderNetworkDown;

      await controller.endDuty();
      expect(controller.state.duty?.revision, revision);
      expect(controller.state.status, OperationsStatus.offline);
      expect(tracker.started, isFalse);
      await latePosition(_riderPosition());
      expect(remote.locations, isEmpty);

      remote.onDuty = () async => remote.activeDuty!;
      await controller.load();
      expect(controller.state.duty?.revision, revision);
      expect(tracker.started, isFalse);

      remote.endFailure = null;
      await controller.endDuty();
      expect(controller.state.duty?.status, 'OFFLINE');
      expect(remote.endRevisions, [revision, revision, revision]);
    },
  );

  test(
    'rider end conflict refreshes revision and definitive missing clears duty',
    () async {
      final remote = _RiderRemote();
      final tracker = _RiderTracker();
      final controller = RiderOperationsController(
        remote,
        locationTracker: tracker,
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.startDuty();
      final active = controller.state.duty!;
      remote.endFailure = const ApiConflictFailure(
        code: 'FULFILLMENT_CONFLICT',
        message: 'Duty changed elsewhere.',
        correlationId: 'rider-duty-conflict',
        retryable: false,
        statusCode: 409,
      );
      await controller.endDuty();
      expect(controller.state.duty, active);
      expect(controller.state.status, OperationsStatus.failure);

      remote.onDuty = () async => RiderDuty(
        id: active.id,
        revision: active.revision + 1,
        status: active.status,
        zoneId: active.zoneId,
        activeTasks: active.activeTasks,
        lastSeenAt: active.lastSeenAt,
      );
      await controller.load();
      expect(tracker.started, isFalse);
      remote.endFailure = _missingRiderRecord;
      remote.onDuty = () async => throw _missingRiderRecord;
      await controller.endDuty();
      expect(controller.state.duty, isNull);
      expect(controller.state.status, OperationsStatus.ready);
      expect(remote.endRevisions, [active.revision, active.revision + 1]);
    },
  );

  test(
    'restart retries a stored end without reopening the GPS stream',
    () async {
      final remote = _RiderRemote()..endFailure = _riderNetworkDown;
      final store = MemoryRiderEndDutyIntentStore();
      final firstTracker = _RiderTracker();
      final first = RiderOperationsController(
        remote,
        endDutyIntents: store,
        locationTracker: firstTracker,
      );
      await first.load();
      await first.startDuty();
      final duty = first.state.duty!;
      final oldCallback = firstTracker.onPosition!;
      await first.endDuty();
      final pending = (await store.read())!;
      expect(pending.dutyId, duty.id);
      expect(pending.revision, duty.revision);
      first.dispose();

      remote.onDuty = () async => duty;
      remote.endFailure = null;
      final nextTracker = _RiderTracker();
      final restarted = RiderOperationsController(
        remote,
        endDutyIntents: store,
        locationTracker: nextTracker,
      );
      addTearDown(restarted.dispose);
      await restarted.load();
      await oldCallback(_riderPosition());

      expect(remote.endIntents.map((intent) => intent.idempotencyKey), [
        pending.idempotencyKey,
        pending.idempotencyKey,
      ]);
      expect(await store.read(), isNull);
      expect(restarted.state.duty?.status, 'OFFLINE');
      expect(nextTracker.startCount, 0);
      expect(remote.locations, isEmpty);
    },
  );

  test('end immediately stops GPS and waits for durable storage', () async {
    final remote = _RiderRemote();
    final store = _BlockedEndIntentStore();
    final tracker = _RiderTracker();
    final controller = RiderOperationsController(
      remote,
      endDutyIntents: store,
      locationTracker: tracker,
    );
    await controller.load();
    await controller.startDuty();
    final oldCallback = tracker.onPosition!;
    final ending = controller.endDuty();
    await store.saveStarted.future;
    expect(tracker.started, isFalse);
    await oldCallback(_riderPosition());
    expect(remote.locations, isEmpty);
    expect(remote.endIntents, isEmpty);

    // A sign-out occurring before the write finishes must not send an old
    // session's command. The exact intent remains for the next owner login.
    controller.suspendLocationForSignOut();
    store.saveReleased.complete();
    await ending;
    expect(remote.endIntents, isEmpty);
    expect(await store.read(), isNotNull);
    controller.dispose();
  });

  test(
    'an older route 404 leaves pending end intact while duty is active',
    () async {
      final remote = _RiderRemote()..endFailure = _missingRiderRecord;
      final store = MemoryRiderEndDutyIntentStore();
      final tracker = _RiderTracker();
      final controller = RiderOperationsController(
        remote,
        endDutyIntents: store,
        locationTracker: tracker,
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.startDuty();
      final duty = controller.state.duty!;
      remote.onDuty = () async => duty;
      await controller.endDuty();
      expect((await store.read())?.dutyId, duty.id);
      expect(controller.state.duty, duty);
      expect(tracker.started, isFalse);

      // An established duty read now proves that the previously active duty
      // ended even if its command response was lost.
      remote.onDuty = () async => throw _missingRiderRecord;
      await controller.load();
      expect(await store.read(), isNull);
      expect(controller.state.duty, isNull);
      expect(remote.endIntents, hasLength(1));
    },
  );

  test('a new duty does not receive an older pending end command', () async {
    final remote = _RiderRemote();
    final store = MemoryRiderEndDutyIntentStore();
    await store.save(RiderEndDutyIntent(dutyId: 'previous-duty', revision: 1));
    final active = await remote.startDuty('600001');
    remote.onDuty = () async => active;
    final tracker = _RiderTracker();
    final controller = RiderOperationsController(
      remote,
      endDutyIntents: store,
      locationTracker: tracker,
    );
    addTearDown(controller.dispose);
    await controller.load();
    expect(await store.read(), isNull);
    expect(remote.endIntents, isEmpty);
    await tracker.emit(_riderPosition());
    expect(remote.locationDutyIds, [active.id]);
  });

  test('a bound GPS route rejection pauses and retires its callback', () async {
    final remote = _RiderRemote();
    final tracker = _RiderTracker();
    final controller = RiderOperationsController(
      remote,
      locationTracker: tracker,
    );
    addTearDown(controller.dispose);
    await controller.load();
    await controller.startDuty();
    final callback = tracker.onPosition!;
    remote.locationFailure = _missingRiderRecord;
    await expectLater(callback(_riderPosition()), throwsA(_missingRiderRecord));
    expect(controller.state.locationStatus, RiderLocationStatus.ready);
    expect(tracker.started, isFalse);
    await callback(_riderPosition());
    expect(remote.locations, hasLength(1));
  });

  test(
    'authoritative rider revocation cancels an unresolved tracker start',
    () async {
      final remote = _RiderRemote();
      final tracker = _RiderTracker();
      final controller = RiderOperationsController(
        remote,
        locationTracker: tracker,
      );
      addTearDown(controller.dispose);
      await controller.load();
      final active = await remote.startDuty('600001');
      remote.onDuty = () async => active;
      final pendingPermission = Completer<void>();
      final permissionEntered = Completer<void>();
      tracker.startGate = pendingPermission.future;
      tracker.startEntered = permissionEntered;
      final restoring = controller.load();
      await permissionEntered.future;
      final earlierStops = tracker.stopCount;

      remote.onDuty = () async => throw _missingRiderRecord;
      await controller.load();
      expect(tracker.stopCount, greaterThan(earlierStops));
      expect(controller.state.duty, isNull);
      pendingPermission.complete();
      await restoring;
      expect(tracker.started, isFalse);
      expect(remote.locations, isEmpty);
    },
  );

  test(
    'rider stream failure pauses sharing and ignores retired callbacks',
    () async {
      final remote = _RiderRemote();
      final tracker = _RiderTracker();
      final controller = RiderOperationsController(
        remote,
        locationTracker: tracker,
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.startDuty();
      final active = controller.state.duty!;
      final oldPosition = tracker.onPosition!;
      final oldFailure = tracker.onFailure!;
      const denied = RiderLocationException(
        RiderLocationIssue.permissionDenied,
        'Location access changed.',
      );

      oldFailure(denied);
      await oldPosition(_riderPosition());
      expect(remote.locations, isEmpty);
      expect(
        controller.state.locationStatus,
        RiderLocationStatus.permissionDenied,
      );
      await controller.openLocationSettings();
      expect(tracker.appSettingsOpened, isTrue);

      remote.onDuty = () async => active;
      await controller.load();
      oldFailure(denied);
      await oldPosition(_riderPosition());
      await tracker.emit(_riderPosition());
      expect(controller.state.locationStatus, RiderLocationStatus.tracking);
      expect(remote.locations, hasLength(1));
    },
  );

  test(
    'server location denial revokes the rider stream and cached duty',
    () async {
      final remote = _RiderRemote();
      final tracker = _RiderTracker();
      final controller = RiderOperationsController(
        remote,
        locationTracker: tracker,
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.startDuty();
      final latePosition = tracker.onPosition!;
      remote.locationFailure = _riderAccessDenied;

      await expectLater(
        tracker.emit(_riderPosition()),
        throwsA(_riderAccessDenied),
      );
      expect(controller.state.duty, isNull);
      expect(controller.state.status, OperationsStatus.failure);
      expect(tracker.started, isFalse);
      await latePosition(_riderPosition());
      expect(remote.locations, hasLength(1));
    },
  );

  test(
    'rider sign-out immediately cancels the scoped location request',
    () async {
      final remote = _RiderRemote();
      final tracker = _RiderTracker();
      final controller = RiderOperationsController(
        remote,
        locationTracker: tracker,
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.startDuty();
      final active = controller.state.duty!;
      final latePosition = tracker.onPosition!;
      final sent = Completer<ApiCancellationToken>();
      remote.onCancellableLocation = (token) async {
        sent.complete(token);
        await token.whenCancelled;
        throw const ApiCancellationFailure(correlationId: 'rider-signout');
      };
      final publishing = tracker.emit(_riderPosition());
      final cancellation = await sent.future;

      controller.suspendLocationForSignOut();
      expect(cancellation.isCancelled, isTrue);
      expect(controller.state.duty, isNull);
      expect(tracker.started, isFalse);
      await publishing;
      remote.onDuty = () async => active;
      await controller.load();
      await controller.startDuty();
      await latePosition(_riderPosition());
      expect(controller.state.duty, isNull);
      expect(remote.locations, hasLength(1));
    },
  );

  test('rider POD validates every server-required evidence type', () {
    final remote = _RiderRemote();
    final controller = RiderOperationsController(remote);
    final task = RiderTask(
      id: remote.taskValue.id,
      revision: remote.taskValue.revision,
      orderId: remote.taskValue.orderId,
      orderType: remote.taskValue.orderType,
      status: 'PICKED_UP',
      pickupLabel: remote.taskValue.pickupLabel,
      dropoffLabel: remote.taskValue.dropoffLabel,
      distanceMeters: remote.taskValue.distanceMeters,
      earning: remote.taskValue.earning,
      offerExpiresAt: null,
      allowedActions: const {'COMPLETE'},
      podAssetId: '',
      requiredEvidence: const {'OTP', 'PHOTO', 'SIGNATURE'},
    );

    expect(
      () => controller.complete(task, otp: '123456'),
      throwsFormatException,
    );
    expect(
      () => controller.complete(
        task,
        otp: '123456',
        blurredPhotoAssetId: 'asset-photo',
      ),
      throwsFormatException,
    );
    expect(
      () => controller.complete(
        task,
        otp: 'abc',
        blurredPhotoAssetId: 'asset-photo',
        signatureAssetId: 'asset-signature',
      ),
      throwsFormatException,
    );
  });

  test('settlement fixture reconciles gross less commission and tax', () {
    final entry = _settlement();
    expect(
      entry.gross.amountMinor -
          entry.commission.amountMinor -
          entry.tax.amountMinor,
      entry.net.amountMinor,
    );
    expect(entry.calculationVersion, 'rider-commission-v1');
  });

  testWidgets('vendor and rider priority views fit at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final vendorRemote = _VendorRemote()
      ..value = const VendorApplication(
        id: 'vendor-a11y',
        revision: 4,
        status: 'APPROVED',
        businessName: 'Accessible Local Services',
        documents: [],
        zoneCount: 1,
        bankStatus: 'VERIFIED',
        verified: true,
        allowedActions: {},
      );
    final vendor = VendorOperationsController(vendorRemote);
    await vendor.loadAll();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VendorOperationsView(
            controller: vendor,
            destination: const RoleDestination(
              id: 'catalog',
              label: 'Catalog',
              icon: Icons.inventory_2_outlined,
              capability: RoleCapability.vendorCatalog,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Catalog editor'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final rider = RiderOperationsController(
      _RiderRemote(),
      locationTracker: _RiderTracker(),
    );
    await rider.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RiderOperationsView(
            controller: rider,
            destination: const RoleDestination(
              id: 'duty',
              label: 'Duty',
              icon: Icons.toggle_on_outlined,
              capability: RoleCapability.riderDuty,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Location sharing is off'), findsOneWidget);
    expect(
      find.text('Location is shared only while you’re on duty.'),
      findsOneWidget,
    );
    expect(find.text('Location ready'), findsNothing);
    expect(tester.takeException(), isNull);
    vendor.dispose();
    rider.dispose();
  });

  testWidgets(
    'vendor onboarding UI completes private documents visit zones and bank',
    (tester) async {
      final remote = _VendorRemote();
      final controller = VendorOperationsController(remote);
      final provider = _VendorOnboardingProvider();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VendorOperationsView(
              controller: controller,
              onboardingProvider: provider,
              destination: const RoleDestination(
                id: 'profile',
                label: 'Profile',
                icon: Icons.person_outline,
                capability: RoleCapability.profile,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('vendor-business-name')),
        'Local Services',
      );
      await tester.enterText(
        find.byKey(const ValueKey('vendor-contact-name')),
        'Local Vendor',
      );
      await tester.enterText(
        find.byKey(const ValueKey('vendor-business-type')),
        'Local services',
      );
      await tester.tap(find.byKey(const ValueKey('vendor-register')));
      await tester.pumpAndSettle();
      final verify = find.widgetWithText(TextButton, 'Verify');
      await tester.ensureVisible(verify);
      await tester.tap(verify);
      await tester.pumpAndSettle();

      final schedule = find.widgetWithText(TextButton, 'Schedule');
      await tester.ensureVisible(schedule);
      await tester.tap(schedule);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('vendor-visit-latitude')),
        '13.0827',
      );
      await tester.enterText(
        find.byKey(const ValueKey('vendor-visit-longitude')),
        '80.2707',
      );
      await tester.tap(find.byKey(const ValueKey('vendor-schedule-visit')));
      await tester.pumpAndSettle();

      final addZone = find.widgetWithText(TextButton, 'Add zone');
      await tester.ensureVisible(addZone);
      await tester.tap(addZone);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('vendor-zone-id')),
        'chennai-core',
      );
      await tester.enterText(
        find.byKey(const ValueKey('vendor-zone-postal-codes')),
        '600001, 600002',
      );
      await tester.enterText(
        find.byKey(const ValueKey('vendor-zone-latitude')),
        '13.0827',
      );
      await tester.enterText(
        find.byKey(const ValueKey('vendor-zone-longitude')),
        '80.2707',
      );
      await tester.tap(find.byKey(const ValueKey('vendor-save-zone')));
      await tester.pumpAndSettle();

      final addBank = find.widgetWithText(TextButton, 'Add bank');
      await tester.ensureVisible(addBank);
      await tester.tap(addBank);
      await tester.pumpAndSettle();

      expect(provider.documentCalls, 1);
      expect(provider.bankCalls, 1);
      expect(remote.lastVisit?.latitude, 13.0827);
      expect(controller.state.application?.documents, isNotEmpty);
      expect(controller.state.application?.zoneCount, 1);
      expect(controller.state.application?.bankStatus, 'PENDING_VERIFICATION');
    },
  );

  testWidgets('approved vendor shows approval without an onboarding prompt', (
    tester,
  ) async {
    final remote = _VendorRemote()
      ..value = const VendorApplication(
        id: 'vendor-approved-with-sparse-records',
        revision: 8,
        status: 'APPROVED',
        businessName: 'Approved Shop',
        documents: [],
        zoneCount: 0,
        bankStatus: 'VERIFIED',
        verified: true,
        allowedActions: {},
      );
    final controller = VendorOperationsController(remote);
    await controller.loadAll();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VendorOperationsView(
            controller: controller,
            destination: const RoleDestination(
              id: 'profile',
              label: 'Profile',
              icon: Icons.person_outline,
              capability: RoleCapability.profile,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your business is approved'), findsOneWidget);
    expect(find.text('Bank verification'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('OCR review'), findsNothing);
    expect(find.text('3. Service zones'), findsNothing);
  });

  testWidgets('vendor onboarding supports document resubmission', (
    tester,
  ) async {
    final remote = _VendorRemote()
      ..value = const VendorApplication(
        id: 'vendor-resubmit-001',
        revision: 4,
        status: 'REJECTED',
        businessName: 'Resubmit Services',
        documents: [
          {'kind': 'OWNER_IDENTITY', 'ocr_status': 'REJECTED'},
        ],
        zoneCount: 0,
        bankStatus: 'NOT_CONFIGURED',
        verified: false,
        allowedActions: {'SUBMIT_DOCUMENTS'},
      );
    final controller = VendorOperationsController(remote);
    final provider = _VendorOnboardingProvider();
    await controller.loadAll();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VendorOperationsView(
            controller: controller,
            onboardingProvider: provider,
            destination: const RoleDestination(
              id: 'profile',
              label: 'Profile',
              icon: Icons.person_outline,
              capability: RoleCapability.profile,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final resubmit = find.widgetWithText(TextButton, 'Resubmit');
    await tester.ensureVisible(resubmit);
    await tester.tap(resubmit);
    await tester.pumpAndSettle();
    expect(provider.documentCalls, 1);
    expect(controller.state.application?.status, 'DOCUMENTS_SUBMITTED');
  });

  testWidgets('onboarding provider absence is explicit and fail closed', (
    tester,
  ) async {
    final vendorRemote = _VendorRemote()
      ..value = const VendorApplication(
        id: 'vendor-provider-missing',
        revision: 1,
        status: 'REGISTERED',
        businessName: 'Provider Pending',
        documents: [],
        zoneCount: 0,
        bankStatus: 'NOT_CONFIGURED',
        verified: false,
        allowedActions: {'SUBMIT_DOCUMENTS'},
      );
    final vendor = VendorOperationsController(vendorRemote);
    await vendor.loadAll();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VendorOperationsView(
            controller: vendor,
            destination: const RoleDestination(
              id: 'profile',
              label: 'Profile',
              icon: Icons.person_outline,
              capability: RoleCapability.profile,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('vendor-document-provider-unavailable')),
      findsOneWidget,
    );

    final riderRemote = _RiderRemote()..firstTime = true;
    final rider = RiderOperationsController(riderRemote);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RiderOperationsView(
            controller: rider,
            destination: const RoleDestination(
              id: 'duty',
              label: 'Duty',
              icon: Icons.toggle_on_outlined,
              capability: RoleCapability.riderDuty,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('rider-register-provider-unavailable')),
      findsOneWidget,
    );
    final submit = tester.widget<FilledButton>(
      find.byKey(const ValueKey('rider-submit-registration')),
    );
    expect(submit.onPressed, isNull);
  });

  testWidgets('rider onboarding submits provider references and duty consent', (
    tester,
  ) async {
    final remote = _RiderRemote()..firstTime = true;
    final controller = RiderOperationsController(remote);
    final provider = _RiderOnboardingProvider();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RiderOperationsView(
            controller: controller,
            onboardingProvider: provider,
            destination: const RoleDestination(
              id: 'duty',
              label: 'Duty',
              icon: Icons.toggle_on_outlined,
              capability: RoleCapability.riderDuty,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('rider-registration-name')),
      'Verified Rider',
    );
    await tester.enterText(
      find.byKey(const ValueKey('rider-registration-vehicle-number')),
      'TN01AB1234',
    );
    await tester.enterText(
      find.byKey(const ValueKey('rider-registration-zones')),
      '600001,600002',
    );
    final locationConsent = find.byKey(
      const ValueKey('rider-duty-location-consent'),
    );
    await tester.ensureVisible(locationConsent);
    await tester.pumpAndSettle();
    await tester.tap(locationConsent);
    final submit = find.byKey(const ValueKey('rider-submit-registration'));
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(provider.calls, 1);
    expect(remote.registrationPayload?['full_name'], 'Verified Rider');
    expect(remote.registrationPayload?['bank_reference'], startsWith('bank-'));
    expect(remote.registrationPayload, isNot(contains('account_number')));
    expect(find.text('Verification in progress'), findsOneWidget);
  });

  testWidgets('rider assignments separate active work from history', (
    tester,
  ) async {
    final remote = _RiderRemote()
      ..taskValues = [
        RiderTask(
          id: 'delivery-history-001',
          revision: 5,
          orderId: 'order-history-001',
          orderType: 'FOOD',
          status: 'DELIVERED',
          pickupLabel: 'Local kitchen',
          dropoffLabel: 'Completed customer stop',
          distanceMeters: 3200,
          earning: const CatalogMoney(amountMinor: 6500, currency: 'INR'),
          offerExpiresAt: null,
          allowedActions: const {},
          podAssetId: 'asset-blurred-history-001',
        ),
      ];
    final controller = RiderOperationsController(remote);
    await controller.load();
    await controller.refreshTasks();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RiderOperationsView(
            controller: controller,
            destination: const RoleDestination(
              id: 'assignments',
              label: 'Tasks',
              icon: Icons.route_outlined,
              capability: RoleCapability.riderAssignments,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Delivery completed'), findsOneWidget);
    expect(find.textContaining('Completed customer stop'), findsOneWidget);
    expect(find.text('Safe chat'), findsNothing);
    controller.dispose();
  });

  testWidgets('rider route renders a privacy-safe in-app overview', (
    tester,
  ) async {
    final remote = _RiderRemote();
    final task = RiderTask(
      id: remote.taskValue.id,
      revision: remote.taskValue.revision,
      orderId: remote.taskValue.orderId,
      orderType: remote.taskValue.orderType,
      status: 'ACCEPTED',
      pickupLabel: remote.taskValue.pickupLabel,
      dropoffLabel: remote.taskValue.dropoffLabel,
      distanceMeters: remote.taskValue.distanceMeters,
      earning: remote.taskValue.earning,
      offerExpiresAt: null,
      allowedActions: const {'NAVIGATE_PICKUP'},
      podAssetId: '',
    );
    await tester.pumpWidget(MaterialApp(home: RiderNavigationView(task: task)));
    await tester.pumpAndSettle();

    expect(find.text('Route overview'), findsOneWidget);
    expect(find.text('Pickup'), findsOneWidget);
    expect(find.text('Drop-off'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Privacy-safe route map placeholder'), findsNothing);
  });

  testWidgets('rider emergency surface requires an active duty session', (
    tester,
  ) async {
    final controller = RiderOperationsController(_RiderRemote());
    await controller.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RiderOperationsView(
            controller: controller,
            destination: const RoleDestination(
              id: 'emergency',
              label: 'Emergency',
              icon: Icons.emergency_outlined,
              capability: RoleCapability.riderEmergency,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Use local emergency services first'), findsOneWidget);
    expect(find.text('Start duty to use rider SOS'), findsOneWidget);
    expect(find.byKey(const ValueKey('create-rider-emergency')), findsNothing);
    controller.dispose();
  });

  test('role push rotates tokens and rejects cross-role deep links', () async {
    final messaging = _RoleMessaging();
    final remote = _RolePushRemote();
    final opened = <Uri>[];
    final registration = RolePushRegistration(
      messaging: messaging,
      remote: remote,
      role: AppRole.rider,
      platform: 'ANDROID',
      allowedHost: 'staging.planext4u.net',
      allowedScheme: 'planext4u-rider-staging',
      onDeepLink: opened.add,
    );
    await registration.start();
    messaging.tokens.add('rider-token-002');
    messaging.opened.add({
      'deep_link': 'https://attacker.example/rider/tasks/task-1',
    });
    messaging.opened.add({
      'deep_link': 'https://evilplanext4u.net/rider/tasks/task-1',
    });
    messaging.opened.add({
      'deep_link': 'planext4u-rider-staging-evil://open/rider/tasks/task-1',
    });
    messaging.opened.add({
      'deep_link': 'https://staging.planext4u.net/rider/tasks/task-1',
    });
    messaging.opened.add({
      'deep_link': 'planext4u-rider-staging://open/rider/tasks/task-2',
    });
    await Future<void>.delayed(Duration.zero);
    expect(remote.tokens, ['rider-token-001', 'rider-token-002']);
    expect(opened, hasLength(2));
    expect(opened.first.path, '/rider/tasks/task-1');
    expect(opened.last.path, '/rider/tasks/task-2');
    expect(registration.status, RolePushRegistrationStatus.registered);
    expect(
      isSafeRoleDeepLink(
        Uri.parse('https://planext4u.net/vendor/orders/order-1'),
        AppRole.rider,
      ),
      isFalse,
    );
    expect(
      isSafeRoleDeepLink(
        Uri.parse('planext4u-rider-staging://open/rider/tasks/task-1'),
        AppRole.rider,
        allowedHost: 'staging.planext4u.net',
        allowedScheme: 'planext4u-rider-staging',
      ),
      isTrue,
    );
    await registration.dispose(unregister: true);
    expect(remote.unregistered, isTrue);
    await messaging.dispose();
  });
}

final class _FoodRemote implements FoodRemote {
  String? lastPostalCode;
  String? lastQuotePostalCode;
  int placedOrders = 0;
  bool refund = false;
  final restaurant = const FoodRestaurant(
    id: 'restaurant-saravana',
    name: 'Saravana Kitchen',
    cuisine: ['South Indian'],
    rating: 4.7,
    verified: true,
    open: true,
    preparationMinutes: 20,
    deliveryFee: CatalogMoney(amountMinor: 2500, currency: 'INR'),
    minimumOrder: CatalogMoney(amountMinor: 10000, currency: 'INR'),
  );
  late final item = const FoodMenuItem(
    id: 'menu-meals',
    restaurantId: 'restaurant-saravana',
    name: 'South Indian meals',
    description: 'Fresh local lunch',
    category: 'Meals',
    vegetarian: true,
    basePrice: CatalogMoney(amountMinor: 19500, currency: 'INR'),
    available: true,
    optionGroups: [
      FoodOptionGroup(
        id: 'size',
        name: 'Size',
        minimum: 1,
        maximum: 1,
        options: [
          FoodOption(
            id: 'large',
            name: 'Large',
            priceDelta: CatalogMoney(amountMinor: 3000, currency: 'INR'),
            available: true,
          ),
        ],
      ),
    ],
  );

  FoodOrder get orderValue => FoodOrder(
    id: 'food-order-001',
    revision: refund ? 2 : 1,
    restaurantId: restaurant.id,
    status: refund ? 'REJECTED' : 'PENDING_RESTAURANT',
    total: const CatalogMoney(amountMinor: 43450, currency: 'INR'),
    paymentStatus: refund ? 'REFUNDED' : 'CAPTURED',
    refundState: refund ? 'REFUNDED' : '',
    pricingVersion: 'food-pricing-v1',
    acceptBy: DateTime.now().toUtc().add(const Duration(minutes: 3)),
    allowedActions: const {},
    timeline: const [],
  );

  @override
  Future<List<FoodRestaurant>> restaurants(String postalCode) async {
    lastPostalCode = postalCode;
    return [restaurant];
  }

  @override
  Future<List<FoodMenuItem>> menu(String restaurantId) async => [item];
  @override
  Future<FoodCart> priceCart({
    required String restaurantId,
    required String postalCode,
    required List<FoodCartLineRequest> lines,
  }) async {
    lastQuotePostalCode = postalCode;
    return FoodCart(
      id: 'food-cart-001',
      revision: 1,
      restaurant: restaurant,
      lines: const [
        {'menu_item_id': 'menu-meals', 'quantity': 2},
      ],
      subtotal: const CatalogMoney(amountMinor: 39000, currency: 'INR'),
      deliveryFee: const CatalogMoney(amountMinor: 2500, currency: 'INR'),
      tax: const CatalogMoney(amountMinor: 1950, currency: 'INR'),
      total: const CatalogMoney(amountMinor: 43450, currency: 'INR'),
      pricingVersion: 'food-pricing-v1',
      expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 5)),
    );
  }

  @override
  Future<FoodOrder> placeOrder(String cartId, String paymentMethod) async {
    placedOrders++;
    return orderValue;
  }

  @override
  Future<FoodOrder> order(String id) async => orderValue;
  @override
  Future<List<FoodOrder>> orders() async => [orderValue];
}

final class _VendorOnboardingProvider implements VendorOnboardingProvider {
  int documentCalls = 0;
  int bankCalls = 0;

  @override
  Future<List<VendorOnboardingDocument>> collectDocuments() async {
    documentCalls += 1;
    return const [
      VendorOnboardingDocument(
        kind: 'BUSINESS_REGISTRATION',
        assetId: 'asset-vendor-business-provider-001',
      ),
      VendorOnboardingDocument(
        kind: 'OWNER_IDENTITY',
        assetId: 'asset-vendor-owner-provider-001',
      ),
    ];
  }

  @override
  Future<VendorOnboardingBankAccount> tokenizeBankAccount() async {
    bankCalls += 1;
    return const VendorOnboardingBankAccount(
      reference: 'bank-vendor-provider-token-001',
      holderName: 'Verified Vendor',
      last4: '1234',
      ifsc: 'HDFC0001234',
    );
  }
}

final class _RiderOnboardingProvider implements RiderOnboardingProvider {
  int calls = 0;

  @override
  Future<RiderOnboardingEvidence> collectEvidence({
    required String vehicleType,
  }) async {
    calls += 1;
    return const RiderOnboardingEvidence(
      documents: [
        RiderDocumentDraft(
          kind: 'IDENTITY',
          assetId: 'asset-rider-identity-provider-001',
        ),
        RiderDocumentDraft(
          kind: 'DRIVER_LICENSE',
          assetId: 'asset-rider-license-provider-001',
        ),
        RiderDocumentDraft(
          kind: 'VEHICLE_REGISTRATION',
          assetId: 'asset-rider-vehicle-provider-001',
        ),
        RiderDocumentDraft(
          kind: 'INSURANCE',
          assetId: 'asset-rider-insurance-provider-001',
        ),
      ],
      bankReference: 'bank-rider-provider-token-001',
    );
  }
}

final class _VendorRemote implements VendorOperationsRemote {
  VendorApplication? value;
  VendorFieldVisitDraft? lastVisit;
  final List<int> revisions = [];
  bool scheduleConflict = false;
  VendorCatalogItem? catalogItem;
  Map<String, Object?>? updatedCatalogPayload;
  final List<int> inventoryValues = [];
  final List<List<Map<String, Object?>>> scheduleValues = [];

  VendorApplication _next({
    required String status,
    List<Object?> documents = const [],
    int zones = 0,
    String bank = 'NOT_CONFIGURED',
  }) => VendorApplication(
    id: 'vendor-application-001',
    revision: (value?.revision ?? 0) + 1,
    status: status,
    businessName: 'Local Services',
    documents: documents,
    zoneCount: zones,
    bankStatus: bank,
    verified: status == 'APPROVED',
    allowedActions: switch (status) {
      'REGISTERED' => const {'SUBMIT_DOCUMENTS'},
      'DOCUMENTS_SUBMITTED' => const {'SCHEDULE_FIELD_VISIT'},
      'FIELD_VISIT_PASSED' ||
      'BANK_REVIEW' => const {'SET_ZONES', 'SUBMIT_BANK'},
      _ => const <String>{},
    },
  );

  @override
  Future<VendorApplication> application() async =>
      value ?? (throw StateError('not registered'));
  @override
  Future<VendorApplication> register({
    required String businessName,
    required String businessType,
    required String contactName,
  }) async => value = _next(status: 'REGISTERED');
  @override
  Future<VendorApplication> submitDocuments(
    int revision,
    List<Map<String, Object?>> documents,
  ) async {
    revisions.add(revision);
    return value = _next(status: 'DOCUMENTS_SUBMITTED', documents: documents);
  }

  @override
  Future<VendorApplication> scheduleVisit(
    int revision,
    VendorFieldVisitDraft visit,
  ) async {
    revisions.add(revision);
    lastVisit = visit;
    return value = _next(
      status: 'FIELD_VISIT_PASSED',
      documents: value!.documents,
      zones: value!.zoneCount,
      bank: value!.bankStatus,
    );
  }

  @override
  Future<VendorApplication> setZones(
    int revision,
    List<Map<String, Object?>> zones,
  ) async {
    revisions.add(revision);
    return value = _next(
      status: value!.status,
      documents: value!.documents,
      zones: zones.length,
    );
  }

  @override
  Future<VendorApplication> setBank(
    int revision,
    Map<String, Object?> bank,
  ) async {
    revisions.add(revision);
    return value = _next(
      status: 'BANK_REVIEW',
      documents: value!.documents,
      zones: value!.zoneCount,
      bank: 'PENDING_VERIFICATION',
    );
  }

  @override
  Future<VendorCatalogItem> createCatalog(Map<String, Object?> value) async =>
      catalogItem = VendorCatalogItem(
        id: 'catalog-draft-001',
        revision: 1,
        kind: value['kind']! as String,
        name: value['name']! as String,
        sku: 'S-001',
        price: CatalogMoney.fromJson(value['price']),
        stock: 0,
        approvalStatus: 'PENDING',
        active: false,
        schedules: const [],
        allowedActions: const {'EDIT', 'SET_INVENTORY', 'SET_SCHEDULE'},
      );

  @override
  Future<VendorCatalogItem> updateCatalog(
    VendorCatalogItem item,
    Map<String, Object?> value,
  ) async {
    updatedCatalogPayload = value;
    return catalogItem = _copyCatalog(
      item,
      revision: item.revision + 1,
      kind: value['kind']! as String,
      name: value['name']! as String,
      description: value['description']! as String,
      sku: value['sku']! as String,
      price: CatalogMoney.fromJson(value['price']),
    );
  }

  @override
  Future<VendorCatalogItem> setInventory(
    VendorCatalogItem item,
    int stock,
  ) async {
    inventoryValues.add(stock);
    return catalogItem = _copyCatalog(
      item,
      revision: item.revision + 1,
      stock: stock,
    );
  }

  @override
  Future<VendorCatalogItem> setSchedule(
    VendorCatalogItem item,
    List<Map<String, Object?>> schedules,
  ) async {
    if (scheduleConflict) {
      throw const ApiConflictFailure(
        code: 'REVISION_CONFLICT',
        message: 'Changed elsewhere.',
        correlationId: 'vendor-draft-conflict',
        retryable: false,
        statusCode: 409,
      );
    }
    scheduleValues.add(schedules);
    return catalogItem = _copyCatalog(
      item,
      revision: item.revision + 1,
      schedules: schedules,
    );
  }

  VendorCatalogItem _copyCatalog(
    VendorCatalogItem item, {
    required int revision,
    String? kind,
    String? name,
    String? description,
    String? sku,
    CatalogMoney? price,
    int? stock,
    List<Object?>? schedules,
  }) => VendorCatalogItem(
    id: item.id,
    revision: revision,
    kind: kind ?? item.kind,
    name: name ?? item.name,
    description: description ?? item.description,
    sku: sku ?? item.sku,
    price: price ?? item.price,
    stock: stock ?? item.stock,
    approvalStatus: item.approvalStatus,
    active: item.active,
    schedules: schedules ?? item.schedules,
    allowedActions: item.allowedActions,
    updatedAt: item.updatedAt,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      switch (invocation.memberName) {
        #dashboard => Future<Map<String, Object?>>.value(const {}),
        #catalog => Future<List<VendorCatalogItem>>.value([?catalogItem]),
        #work => Future<List<VendorWorkItem>>.value(const []),
        _ => super.noSuchMethod(invocation),
      };
}

const _missingRiderRecord = ApiUnknownFailure(
  code: 'FULFILLMENT_NOT_FOUND',
  message: 'No active duty.',
  correlationId: 'rider-duty-missing',
  retryable: false,
  statusCode: 404,
);
const _riderAccessDenied = ApiAuthorizationFailure(
  code: 'FULFILLMENT_FORBIDDEN',
  message: 'Rider access denied.',
  correlationId: 'rider-duty-denied',
  statusCode: 403,
);
const _riderNetworkDown = ApiTransportFailure(correlationId: 'rider-offline');

final class _BlockedEndIntentStore implements RiderEndDutyIntentStore {
  final _delegate = MemoryRiderEndDutyIntentStore();
  final saveStarted = Completer<void>();
  final saveReleased = Completer<void>();

  @override
  Future<RiderEndDutyIntent?> read() => _delegate.read();

  @override
  Future<void> save(RiderEndDutyIntent intent) async {
    saveStarted.complete();
    await saveReleased.future;
    await _delegate.save(intent);
  }

  @override
  Future<bool> remove(RiderEndDutyIntent intent) => _delegate.remove(intent);
}

RiderTrackedPosition _riderPosition() => RiderTrackedPosition(
  latitude: 13.0827,
  longitude: 80.2707,
  accuracyMeters: 12,
  capturedAt: DateTime.now().toUtc(),
);

final class _RiderRemote
    implements RiderOperationsRemote, RiderCancellableLocationRemote {
  bool firstTime = false;
  Map<String, Object?>? registrationPayload;
  final List<int> endRevisions = [];
  final List<RiderEndDutyIntent> endIntents = [];
  final List<RiderLocationCommand> locations = [];
  final List<String> locationDutyIds = [];
  RiderDuty? activeDuty;
  String? profileStatus;
  Future<RiderDuty> Function()? onDuty;
  Future<void>? endGate;
  ApiFailure? endFailure;
  ApiFailure? locationFailure;
  Future<void> Function(ApiCancellationToken)? onCancellableLocation;
  final profileValue = const RiderProfile(
    id: 'rider-profile-001',
    revision: 2,
    status: 'APPROVED',
    fullName: 'Synthetic Rider',
    vehicleNumber: 'TN01AB1234',
    bankStatus: 'VERIFIED',
    zones: ['600001'],
    maxConcurrent: 2,
    allowedActions: {'START_DUTY', 'VIEW_EARNINGS'},
  );
  late final taskValue = RiderTask(
    id: 'delivery-001',
    revision: 3,
    orderId: 'food-order-001',
    orderType: 'FOOD',
    status: 'OFFERED',
    pickupLabel: 'Kitchen',
    dropoffLabel: 'Customer',
    distanceMeters: 4800,
    earning: const CatalogMoney(amountMinor: 8000, currency: 'INR'),
    offerExpiresAt: DateTime.now().toUtc().add(const Duration(minutes: 1)),
    allowedActions: const {'ACCEPT'},
    podAssetId: '',
  );
  List<RiderTask> taskValues = const [];

  @override
  Future<RiderProfile> profile() async {
    if (firstTime && registrationPayload == null) {
      throw StateError('not registered');
    }
    final value = profileValue;
    return profileStatus == null
        ? value
        : RiderProfile(
            id: value.id,
            revision: value.revision + 1,
            status: profileStatus!,
            fullName: value.fullName,
            vehicleNumber: value.vehicleNumber,
            bankStatus: value.bankStatus,
            zones: value.zones,
            maxConcurrent: value.maxConcurrent,
            allowedActions: const {},
          );
  }

  @override
  Future<RiderProfile> register(Map<String, Object?> value) async {
    registrationPayload = value;
    return RiderProfile(
      id: 'rider-registration-001',
      revision: 1,
      status: 'KYC_REVIEW',
      fullName: value['full_name']! as String,
      vehicleNumber: value['vehicle_number']! as String,
      bankStatus: 'PENDING_VERIFICATION',
      zones: (value['zones']! as List<Object?>).cast<String>(),
      maxConcurrent: 1,
      allowedActions: const {},
    );
  }

  @override
  Future<RiderDuty> duty() async =>
      onDuty?.call() ?? (throw StateError('off duty'));
  @override
  Future<RiderDuty> startDuty(String zoneId) async => activeDuty = RiderDuty(
    id: 'duty-001',
    revision: 1,
    status: 'ONLINE',
    zoneId: zoneId,
    activeTasks: 0,
    lastSeenAt: DateTime.now().toUtc(),
  );
  @override
  Future<RiderDuty> endDuty(RiderEndDutyIntent intent) async {
    final revision = intent.revision;
    endIntents.add(intent);
    endRevisions.add(revision);
    await endGate;
    if (endFailure case final error?) throw error;
    return activeDuty = RiderDuty(
      id: intent.dutyId,
      revision: revision + 1,
      status: 'OFFLINE',
      zoneId: '600001',
      activeTasks: 0,
      lastSeenAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<List<RiderTask>> offers() async => [taskValue];
  @override
  Future<List<RiderTask>> tasks() async => taskValues;
  @override
  Future<void> updateLocation(
    String dutyId,
    RiderLocationCommand command,
  ) async {
    locationDutyIds.add(dutyId);
    locations.add(command);
    if (locationFailure case final error?) throw error;
  }

  @override
  Future<void> updateLocationWithCancellation(
    String dutyId,
    RiderLocationCommand command,
    ApiCancellationToken cancellation,
  ) async {
    await updateLocation(dutyId, command);
    await onCancellableLocation?.call(cancellation);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _RiderTracker implements RiderLocationFailureTracker {
  _RiderTracker({this.startError});

  final RiderLocationException? startError;
  Future<void> Function(RiderTrackedPosition)? _onPosition;
  Future<void> Function(RiderTrackedPosition)? get onPosition => _onPosition;
  void Function(RiderLocationException)? onFailure;
  bool get started => _onPosition != null;
  bool appSettingsOpened = false;
  bool serviceSettingsOpened = false;
  Future<void>? startGate;
  Completer<void>? startEntered;
  int startCount = 0;
  int stopCount = 0;
  int _generation = 0;

  @override
  Future<void> openAppSettings() async {
    appSettingsOpened = true;
  }

  @override
  Future<void> openServiceSettings() async {
    serviceSettingsOpened = true;
  }

  @override
  Future<void> start(
    Future<void> Function(RiderTrackedPosition position) onPosition,
  ) async {
    startCount++;
    if (startError != null) throw startError!;
    final generation = ++_generation;
    startEntered?.complete();
    await startGate;
    if (generation != _generation) return;
    _onPosition = onPosition;
  }

  @override
  Future<void> startWithFailureReporting(
    Future<void> Function(RiderTrackedPosition position) onPosition,
    void Function(RiderLocationException error) onFailure,
  ) async {
    await start(onPosition);
    if (identical(_onPosition, onPosition)) this.onFailure = onFailure;
  }

  Future<void> emit(RiderTrackedPosition position) async {
    await _onPosition!(position);
  }

  @override
  Future<void> stop() async {
    _generation++;
    stopCount++;
    _onPosition = null;
    onFailure = null;
  }
}

final class _RoleMessaging implements RolePushMessaging {
  final tokens = StreamController<String>.broadcast();
  final opened = StreamController<Map<String, String>>.broadcast();

  @override
  Future<bool> authorize() async => true;
  @override
  Future<String?> token() async => 'rider-token-001';
  @override
  Stream<String> get tokenRefreshes => tokens.stream;
  @override
  Future<Map<String, String>?> initialInteraction() async => null;
  @override
  Stream<Map<String, String>> get interactions => opened.stream;

  Future<void> dispose() async {
    await tokens.close();
    await opened.close();
  }
}

final class _RolePushRemote implements RolePushDeviceRemote {
  final tokens = <String>[];
  bool unregistered = false;

  @override
  Future<void> register({
    required String token,
    required String platform,
    required String locale,
  }) async {
    tokens.add(token);
  }

  @override
  Future<void> unregister() async {
    unregistered = true;
  }
}

SettlementEntry _settlement() => SettlementEntry(
  id: 'ledger-001',
  kind: 'DELIVERY_EARNING',
  referenceId: 'delivery-001',
  gross: const CatalogMoney(amountMinor: 8000, currency: 'INR'),
  commission: const CatalogMoney(amountMinor: 800, currency: 'INR'),
  tax: const CatalogMoney(amountMinor: 144, currency: 'INR'),
  net: const CatalogMoney(amountMinor: 7056, currency: 'INR'),
  calculationVersion: 'rider-commission-v1',
  availableAt: DateTime.utc(2026, 8, 30),
);
