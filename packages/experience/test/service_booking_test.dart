import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

void main() {
  _bookingFundingLabelTests();
  testWidgets('appointment selection shows IST after an Indian date boundary', (
    tester,
  ) async {
    final remote = _BookingRemote();
    final slot = remote._slotJson(remote.slotsValue.first);
    remote.slotsValue
      ..clear()
      ..add(
        ServiceSlot.fromJson({
          ...slot,
          'starts_at': '2026-12-31T18:45:00Z',
          'ends_at': '2026-12-31T19:45:00Z',
          'time_zone': 'Asia/Kolkata',
          'service_date': '2027-01-01',
        }),
      );
    final controller = ServiceBookingController(remote: remote);
    addTearDown(controller.dispose);
    late MaterialLocalizations labels;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(alwaysUse24HourFormat: true),
          child: Builder(
            builder: (context) {
              labels = MaterialLocalizations.of(context);
              return ServiceOfferingScreen(
                controller: controller,
                offering: remote.offeringValue,
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final time = find.text(
      '${labels.formatShortDate(DateTime(2027, 1, 1))} • 00:15–01:15 IST',
    );
    await tester.scrollUntilVisible(
      time,
      180,
      scrollable: find.byType(Scrollable).last,
    );
    expect(time, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final requested in [
    _LocatedBookingRemote.office,
    '33333333-3333-4333-8333-333333333333',
  ]) {
    testWidgets('service entry rechecks the Home address $requested', (
      tester,
    ) async {
      final remote = _LocatedBookingRemote();
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceBookingScreen(
            controller: controller,
            postalCode: '600001',
            initialViewerAddressId: requested,
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (requested == _LocatedBookingRemote.office) {
        expect(controller.directoryLocation?.addressId, requested);
        expect(remote.locationCommands.single, ('offerings', requested));
      } else {
        expect(controller.directoryLocation, isNull);
        expect(controller.state.offerings, isEmpty);
        expect(remote.locationCommands, isEmpty);
      }
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'service directory placement leaves booking details free of ads',
    (tester) async {
      final controller = ServiceBookingController(remote: _BookingRemote());
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceBookingScreen(
            controller: controller,
            postalCode: '600001',
            advertisementBuilder: (_, placement) =>
                Text('Optional ${placement.wireValue}'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Optional SERVICE_DIRECTORY_BANNER'), findsOneWidget);
      await tester.tap(find.text('Home deep cleaning'));
      await tester.pumpAndSettle();
      expect(find.text('Optional SERVICE_DIRECTORY_BANNER'), findsNothing);
      expect(find.text('Service address'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  reviewedTenderTests();
  _initialHostedBookingPaymentTests();
  test(
    'service locations keep required mode when a later response disables it',
    () async {
      final remote = _LocatedBookingRemote();
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      expect(await controller.loadServiceLocations(), isTrue);
      remote.requireLocation = false;
      expect(await controller.loadServiceLocations(), isFalse);
      expect(controller.requiresServiceLocation, isTrue);
      expect(controller.locationOptionsFailed, isTrue);
    },
  );
  test(
    'service location stays bound from discovery through the slot hold',
    () async {
      final remote = _LocatedBookingRemote();
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      await controller.loadOfferings(postalCode: '600001');
      expect(controller.requiresServiceLocation, isTrue);
      expect(controller.state.offerings, isEmpty);
      await controller.selectServiceLocation(_LocatedBookingRemote.home);
      expect(await controller.selectOffering(remote.offeringValue), isTrue);
      expect(controller.state.addresses.map((v) => v.id), [
        _LocatedBookingRemote.home,
      ]);
      controller.selectAddress(_LocatedBookingRemote.office);
      expect(controller.state.selectedAddressId, _LocatedBookingRemote.home);
      final hold = await controller.hold(controller.state.slots.first);
      expect(hold, isNotNull);
      expect(remote.locationCommands, [
        ('offerings', _LocatedBookingRemote.home),
        ('offering', _LocatedBookingRemote.home),
        ('slots', _LocatedBookingRemote.home),
        ('hold', _LocatedBookingRemote.home),
      ]);
      await controller.selectServiceLocation(_LocatedBookingRemote.office);
      expect(remote.releasedHolds, contains(hold!.id));
      expect(controller.state.hold, isNull);
      expect(controller.state.slots, isEmpty);
    },
  );
  test(
    'a late service list cannot replace the newly selected location',
    () async {
      final remote = _LocatedBookingRemote();
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      await controller.loadOfferings(postalCode: '600001');
      final delayed = Completer<List<ServiceOffering>>();
      remote.delayedOfferings = delayed;
      final first = controller.selectServiceLocation(
        _LocatedBookingRemote.home,
      );
      await Future<void>.delayed(Duration.zero);
      await controller.selectServiceLocation(_LocatedBookingRemote.office);
      delayed.complete([]);
      await first;
      expect(
        controller.directoryLocation?.addressId,
        _LocatedBookingRemote.office,
      );
      expect(controller.state.offerings, hasLength(1));
    },
  );
  test('rescheduling keeps the original service destination', () async {
    final remote = _LocatedBookingRemote();
    final controller = ServiceBookingController(remote: remote);
    addTearDown(controller.dispose);
    await controller.loadOfferings(postalCode: '600001');
    await controller.selectServiceLocation(_LocatedBookingRemote.office);
    expect(
      await controller.selectOffering(
        remote.offeringValue,
        booking: remote._booking,
      ),
      isFalse,
    );
    final booking = ServiceBooking.fromJson({
      ...remote._baseBooking(),
      'service_address': {
        'address_id': _LocatedBookingRemote.home,
        'revision': 1,
        'label': 'Home',
        'line1': '42 Service Lane',
        'line2': '',
        'postal_code': '600001',
        'locality': 'Chennai',
        'country': 'IN',
      },
    });
    expect(
      await controller.selectOffering(booking.offering, booking: booking),
      isTrue,
    );
    await controller.hold(controller.state.slots.last);
    expect(remote.locationCommands.last, ('hold', _LocatedBookingRemote.home));
    expect(
      controller.directoryLocation?.addressId,
      _LocatedBookingRemote.office,
    );
    remote.savedAddresses = [
      remote.savedAddresses.last,
      const CustomerAddress(
        id: _LocatedBookingRemote.home,
        label: 'Home',
        line1: 'Changed destination',
        postalCode: '600001',
        locality: 'Chennai',
        revision: 2,
      ),
    ];
    expect(
      await controller.selectOffering(booking.offering, booking: booking),
      isFalse,
    );
    expect(controller.state.slots, isEmpty);
  });
  testWidgets('Tamil service location selection works at 200 percent text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 896);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = ServiceBookingController(
      remote: _LocatedBookingRemote(),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ta'),
        theme: Planext4uTheme.light,
        supportedLocales: Planext4uLocalizations.supportedLocales,
        localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
        home: ServiceBookingScreen(
          controller: controller,
          postalCode: '600001',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-service-location')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        const ValueKey('service-location-${_LocatedBookingRemote.home}'),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.directoryLocation?.addressId, _LocatedBookingRemote.home);
    await tester.scrollUntilVisible(
      find.text('Home deep cleaning'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Home deep cleaning'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test('service discovery and hold send the exact selected address', () async {
    const address = 'bf57bc14-e0a7-4d31-aa2c-f7e4c8774689';
    final fixture = _fixture()! as Map<String, Object?>;
    final offering = fixture['offering']! as Map<String, Object?>;
    final offeringId = offering['id']! as String;
    final transport = _BookingTransport(
      response: (request) => switch (request.url.path) {
        '/v1/services' => {
          'items': [offering],
        },
        final path when path == '/v1/services/$offeringId' => offering,
        final path when path == '/v1/services/$offeringId/slots' => {
          'items': [fixture['slot']],
        },
        _ => {
          'id': 'held-location',
          'slot_id': 'selected-slot',
          'offering_id': offeringId,
          'status': 'HELD',
          'expires_at': '2026-11-07T10:05:00Z',
          'created_at': '2026-11-07T10:00:00Z',
          'allowed_actions': ['CREATE_BOOKING', 'RELEASE'],
        },
      },
    );
    final api = ServiceBookingApi(
      ApiClient(
        baseUrl: Uri.parse('https://api.example.test'),
        transport: transport,
        authSession: const _BookingAuth(),
      ),
    );
    await api.offerings(postalCode: '600001', viewerAddressId: address);
    await api.offering(
      offeringId,
      postalCode: '600001',
      viewerAddressId: address,
    );
    await api.slots(offeringId, viewerAddressId: address);
    await api.hold(
      slotId: 'selected-slot',
      postalCode: '600001',
      viewerAddressId: address,
    );
    for (final request in transport.requests.take(3)) {
      expect(request.url.queryParameters['viewer_address_id'], address);
      expect(request.url.queryParameters.containsKey('latitude'), isFalse);
    }
    expect(jsonDecode(utf8.decode(transport.requests.last.body!)), {
      'slot_id': 'selected-slot',
      'postal_code': '600001',
      'viewer_address_id': address,
    });
  });
  test(
    'held service prices require exact currency, mode and scoped fingerprint shape',
    () {
      final json = _reviewedPriceJson();
      final quote = ServiceHoldPriceQuote.fromJson(json);
      expect(quote.due.amountMinor, 65000);
      for (final changed in <Map<String, Object?>>[
        {...json, 'fingerprint': 'unsafe'},
        {...json, 'offering_revision': 0},
        {
          ...json,
          'price': {'amount_minor': 9007199254740992, 'currency': 'INR'},
        },
        {
          ...json,
          'advance': {'amount_minor': 10000, 'currency': 'NGN'},
        },
        {...json, 'payment_mode': 'AUTO'},
      ]) {
        expect(
          () => ServiceHoldPriceQuote.fromJson(changed),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'reviewed booking API echoes original fingerprint with stable consent command',
    () async {
      final transport = _BookingTransport();
      final api = ServiceBookingApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: const _BookingAuth(),
        ),
      );
      final hold = _reviewedHold();
      for (var i = 0; i < 2; i++) {
        await api.createReviewed(
          hold: hold,
          paymentMethod: ServicePaymentMethod.wallet,
          addressId: 'owned-address-001',
        );
      }
      final bodies = transport.requests
          .map((r) => jsonDecode(utf8.decode(r.body!)) as Map<String, dynamic>)
          .toList();
      expect(
        bodies.first['hold_quote_fingerprint'],
        hold.priceQuote!.fingerprint,
      );
      expect(bodies.last, bodies.first);
      expect(
        transport.requests.map((r) => r.headers['Idempotency-Key']).toSet(),
        hasLength(1),
      );
      expect(bodies.first.containsKey('amount_minor'), isFalse);
    },
  );
  test(
    'changed reviewed price releases the stale hold and never resubmits automatically',
    () async {
      final remote = _BookingRemote()
        ..reviewedPrice = _reviewedPriceJson()
        ..failPriceChanged = true;
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      await controller.loadOfferings(postalCode: '600001');
      await controller.selectOffering(remote.offeringValue);
      final hold = await controller.hold(controller.state.slots.first);
      expect(await controller.create(ServicePaymentMethod.wallet), isNull);
      expect(remote.createdFingerprints, [hold!.priceQuote!.fingerprint]);
      expect(remote.releasedHolds, contains(hold.id));
      expect(controller.state.hold, isNull);
      expect(controller.state.message, contains('price changed'));
      expect(await controller.create(ServicePaymentMethod.wallet), isNull);
      expect(remote.createdFingerprints, hasLength(1));
    },
  );
  test(
    'reviewed source confirms only the exact held price and payment scope',
    () async {
      for (final matches in [true, false]) {
        final remote = _BookingRemote();
        final original = remote._baseBooking();
        final offering = original['offering']! as Map<String, Object?>;
        remote.reviewedPrice = matches
            ? {
                ..._reviewedPriceJson(),
                'price': original['price'],
                'advance': offering['advance'],
                'payment_mode': offering['payment_mode'],
              }
            : _reviewedPriceJson();
        final controller = ServiceBookingController(remote: remote);
        await controller.loadOfferings(postalCode: '600001');
        await controller.selectOffering(remote.offeringValue);
        final hold = await controller.hold(controller.state.slots.first);
        final booking = await controller.create(ServicePaymentMethod.wallet);
        expect(booking != null, matches);
        expect(remote.createdFingerprints, [hold!.priceQuote!.fingerprint]);
        expect(
          controller.state.status,
          matches ? ServiceBookingStatus.success : ServiceBookingStatus.failure,
        );
        if (!matches) {
          expect(controller.state.message, contains('needs review'));
        }
        controller.dispose();
      }
    },
  );
  testWidgets(
    'full held price is reviewed at200percenttext rather than charging the listed advance',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final remote = _BookingRemote()..reviewedPrice = _reviewedPriceJson();
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      await controller.loadOfferings(postalCode: '600001');
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceOfferingScreen(
            controller: controller,
            offering: remote.offeringValue,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await controller.hold(controller.state.slots.first);
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('create-service-booking'));
      await tester.scrollUntilVisible(
        button,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Book with ₹650.00 due now'), findsOneWidget);
      expect(find.text('Paystack'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test(
    'appointment instants accept explicit RFC3339 offsets and reject local time',
    () {
      final original =
          (jsonDecode(jsonEncode(_fixture())) as Map<String, dynamic>)['slot']
              as Map<String, dynamic>;
      final slot = ServiceSlot.fromJson({
        ...original,
        'starts_at': '2026-11-05T11:00:00+05:30',
        'ends_at': '2026-11-05T12:00:00+05:30',
      });
      expect(slot.startsAt, DateTime.utc(2026, 11, 5, 5, 30));
      expect(slot.endsAt, DateTime.utc(2026, 11, 5, 6, 30));
      for (final invalid in [
        '2026-11-05T11:00:00',
        '2026-11-05T11:00:00+25:00',
      ]) {
        expect(
          () => ServiceSlot.fromJson({...original, 'starts_at': invalid}),
          throwsFormatException,
        );
      }
    },
  );

  test('late offering addresses cannot replace a newer selection', () async {
    final remote = _BookingRemote();
    final firstAddresses = Completer<List<CustomerAddress>>();
    final secondOffering = ServiceOffering.fromJson({
      ...(_fixture()! as Map<String, Object?>)['offering']!
          as Map<String, Object?>,
      'id': 'offering-b',
    });
    remote.addressResponses.addAll([
      firstAddresses.future,
      Future.value(const [
        CustomerAddress(
          id: 'address-b',
          label: 'Home B',
          line1: '42 B Street',
          postalCode: '600001',
          locality: 'Chennai',
        ),
      ]),
    ]);
    final controller = ServiceBookingController(remote: remote);
    await controller.loadOfferings(postalCode: '600001');
    final first = controller.selectOffering(remote.offeringValue);
    await Future<void>.delayed(Duration.zero);
    expect(await controller.selectOffering(secondOffering), isTrue);
    firstAddresses.complete(const [
      CustomerAddress(
        id: 'address-a',
        label: 'Home A',
        line1: '42 A Street',
        postalCode: '600001',
        locality: 'Chennai',
      ),
    ]);
    expect(await first, isFalse);
    expect(controller.state.offering?.id, 'offering-b');
    expect(controller.state.selectedAddressId, 'address-b');
    controller.dispose();
  });

  test(
    'selection completion after dispose does not notify or mutate state',
    () async {
      final remote = _BookingRemote();
      final addresses = Completer<List<CustomerAddress>>();
      remote.addressResponses.add(addresses.future);
      final controller = ServiceBookingController(remote: remote);
      await controller.loadOfferings(postalCode: '600001');
      final selected = controller.selectOffering(remote.offeringValue);
      await Future<void>.delayed(Duration.zero);
      final before = controller.state;
      controller.dispose();
      addresses.complete(remote.savedAddresses);
      expect(await selected, isFalse);
      expect(identical(controller.state, before), isTrue);
    },
  );
  test(
    'booking API binds a real address and retries the same held appointment key',
    () async {
      final transport = _BookingTransport();
      final remote = ServiceBookingApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: const _BookingAuth(),
        ),
      );
      for (var attempt = 0; attempt < 2; attempt++) {
        await remote.create(
          holdId: 'held-appointment-001',
          addressId: 'owned-address-001',
          paymentMethod: ServicePaymentMethod.wallet,
        );
      }
      expect(
        transport.requests
            .map((value) => value.headers['Idempotency-Key'])
            .toSet(),
        hasLength(1),
      );
      expect(
        transport.requests.first.headers['Idempotency-Key'],
        'service-create-held-appointment-001',
      );
      expect(jsonDecode(utf8.decode(transport.requests.first.body!)), {
        'hold_id': 'held-appointment-001',
        'address_id': 'owned-address-001',
        'payment_method': 'WALLET',
      });
    },
  );

  test(
    'booking cannot submit without a matching complete saved address',
    () async {
      final remote = _BookingRemote()
        ..savedAddresses = const [
          CustomerAddress(
            id: 'wrong-location-001',
            label: 'Elsewhere',
            line1: '42 Other Road',
            locality: 'Chennai',
            postalCode: '600002',
          ),
          CustomerAddress(
            id: 'incomplete-address-001',
            label: 'Incomplete',
            locality: 'Chennai',
            postalCode: '600001',
          ),
        ];
      final controller = ServiceBookingController(remote: remote);
      await controller.loadOfferings(postalCode: '600001');
      await controller.selectOffering(remote.offeringValue);
      await controller.hold(remote.slotsValue.first);
      expect(controller.state.addresses, isEmpty);
      expect(await controller.create(ServicePaymentMethod.wallet), isNull);
      expect(remote.createdAddressIds, isEmpty);
    },
  );
  test('pinned Phase 4 service booking fixture decodes server truth', () {
    final booking = ServiceBooking.fromJson(_fixture());
    expect(booking.status, 'REQUESTED');
    expect(booking.offering.verifiedProvider, isTrue);
    expect(booking.slot.remaining, 1);
    expect(booking.amountDue.display(), '₹50.00');
    expect(booking.payment.status, 'CAPTURED');
    expect(booking.allowedActions, containsAll(['RESCHEDULE', 'CANCEL']));
  });

  test(
    'controller completes lock, reschedule, OTP and evidence lifecycle',
    () async {
      final remote = _BookingRemote();
      final controller = ServiceBookingController(remote: remote);
      await controller.loadOfferings(postalCode: '600001');
      expect(controller.state.offerings.single.verifiedProvider, isTrue);
      await controller.selectOffering(remote.offeringValue);
      expect(controller.state.slots, hasLength(2));
      final hold = await controller.hold(remote.slotsValue.first);
      expect(hold?.status, 'HELD');
      var booking = await controller.create(ServicePaymentMethod.wallet);
      expect(booking?.status, 'REQUESTED');
      booking = await controller.reschedule(
        booking!,
        remote.slotsValue.last,
        'Customer schedule changed',
      );
      expect(booking?.rescheduleCount, 1);
      expect(booking?.slot.id, 'slot-synthetic-002');
      booking = await controller.providerTransition(booking!, 'ACCEPTED');
      booking = await controller.providerTransition(
        booking!,
        'PROVIDER_EN_ROUTE',
      );
      booking = await controller.providerTransition(booking!, 'ARRIVED');
      booking = await controller.providerTransition(
        booking!,
        'START_OTP_REQUIRED',
      );
      expect(booking?.startOtp, '482613');
      expect(await controller.start(booking!, '123'), isNull);
      booking = await controller.start(booking, booking.startOtp!);
      expect(booking?.status, 'IN_PROGRESS');
      booking = await controller.providerTransition(
        booking!,
        'COMPLETION_EVIDENCE_REQUIRED',
      );
      booking = await controller.complete(booking!, 'asset-completion-001');
      expect(booking?.completionEvidence?.photoAssetId, 'asset-completion-001');
      booking = await controller.confirmCompletion(booking!);
      expect(booking?.status, 'COMPLETED');
      expect(remote.transitions, [
        'REQUESTED',
        'ACCEPTED',
        'PROVIDER_EN_ROUTE',
        'ARRIVED',
        'START_OTP_REQUIRED',
        'IN_PROGRESS',
        'COMPLETION_EVIDENCE_REQUIRED',
        'COMPLETED_PENDING_CONFIRMATION',
        'COMPLETED',
      ]);
    },
  );

  testWidgets('empty appointment availability has one status and a refresh', (
    tester,
  ) async {
    final remote = _BookingRemote()..slotsValue.clear();
    final controller = ServiceBookingController(remote: remote);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: ServiceBookingScreen(
          controller: controller,
          postalCode: '600001',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home deep cleaning'));
    await tester.pumpAndSettle();
    expect(find.text('No appointments available'), findsOneWidget);
    expect(find.text('No appointments are available.'), findsNothing);
    expect(find.text('Check again later.'), findsOneWidget);
    final refresh = find.widgetWithText(OutlinedButton, 'Refresh');
    await tester.drag(find.byType(ListView).last, const Offset(0, -420));
    await tester.pumpAndSettle();
    expect(refresh.hitTestable(), findsOneWidget);
    expect(remote.slotRequests, 1);
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(remote.slotRequests, 2);
    expect(find.text('No appointments available'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('booking UI fits a narrow viewport at 130% text', (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = ServiceBookingController(remote: _BookingRemote());
    await tester.pumpWidget(
      MaterialApp(
        home: ServiceBookingScreen(
          controller: controller,
          postalCode: '600001',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Home deep cleaning'), findsOneWidget);
    expect(find.text('Verified provider'), findsOneWidget);
    await tester.tap(find.text('Home deep cleaning'));
    await tester.pumpAndSettle();
    expect(find.text('Service address'), findsOneWidget);
    expect(find.text('Service home'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Choose an appointment'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Choose an appointment'), findsOneWidget);
    expect(controller.state.slots, hasLength(2));
    await tester.drag(find.byType(ListView).last, const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(find.textContaining('appointments left'), findsWidgets);
    final firstSlot = find.byKey(
      ValueKey('service-slot-${controller.state.slots.first.id}'),
    );
    await tester.ensureVisible(firstSlot);
    await tester.pumpAndSettle();
    await tester.tap(firstSlot);
    await tester.pumpAndSettle();
    expect(controller.state.hold, isNotNull);
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.textContaining('Time held for'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('create-service-booking')),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Planext points'), findsOneWidget);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
    expect(tester, meetsGuideline(labeledTapTargetGuideline));
    expect(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });
}

void _initialHostedBookingPaymentTests() {
  const continueKey = ValueKey('continue-service-booking-payment');
  const confirmKey = ValueKey('confirm-captured-service-booking-payment');

  for (final locale in Planext4uLocalizations.supportedLocales) {
    testWidgets(
      '${locale.languageCode} booking recovery stays readable and actionable at 320px and 200% text',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        final semantics = tester.ensureSemantics();
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final booking = _initialHostedBooking(reviewedAdvance: true);
        final remote = _InitialPaymentBookingRemote(booking);
        final controller = ServiceBookingController(remote: remote);
        final launcher = _InitialPaymentLauncher();
        addTearDown(controller.dispose);
        final text = Planext4uLocalizations(locale).serviceBookingPayment;
        if (locale.languageCode != 'en') {
          const fallback = Planext4uLocalizations(Locale('en'));
          for (final key in ServiceBookingPaymentText.values) {
            expect(text(key), isNot(fallback.serviceBookingPayment(key)));
          }
        }

        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            theme: Planext4uTheme.light,
            supportedLocales: Planext4uLocalizations.supportedLocales,
            localizationsDelegates:
                Planext4uLocalizations.localizationsDelegates,
            home: ServiceBookingDetailScreen(
              controller: controller,
              initialBooking: booking,
              paymentLauncher: launcher,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final scroll = find.byType(Scrollable);
        final card = find.byKey(
          const ValueKey('service-booking-initial-payment'),
        );
        final pending = find.byKey(continueKey);
        final captured = find.byKey(confirmKey);
        final pendingGuidance = text(ServiceBookingPaymentText.pendingGuidance);
        final capturedGuidance = text(
          ServiceBookingPaymentText.capturedGuidance,
        );
        final pendingLabel = text(ServiceBookingPaymentText.continuePayment);
        final capturedLabel = text(ServiceBookingPaymentText.confirmPayment);
        final amount = text(
          ServiceBookingPaymentText.amount,
          amount: booking.payment.amount.display(),
        );
        expect(
          find.text(text(ServiceBookingPaymentText.pending)),
          findsWidgets,
        );

        Future<void> show(Finder control) async {
          await tester.scrollUntilVisible(control, 180, scrollable: scroll);
          await tester.ensureVisible(control);
          await tester.pumpAndSettle();
        }

        void expectReadable(String value) {
          final label = find.descendant(of: card, matching: find.text(value));
          expect(label, findsOneWidget);
          expect(
            tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
            isFalse,
          );
          expect(tester.getRect(label).left, greaterThanOrEqualTo(0));
          expect(tester.getRect(label).right, lessThanOrEqualTo(320));
        }

        void expectAction(Finder action, String label) {
          expectReadable(label);
          expect(action.hitTestable(), findsOneWidget);
          final bounds = tester.getRect(action);
          expect(bounds.left, greaterThanOrEqualTo(0));
          expect(bounds.right, lessThanOrEqualTo(320));
          expect(bounds.top, greaterThanOrEqualTo(0));
          expect(bounds.bottom, lessThanOrEqualTo(720));
          expect(bounds.height, greaterThanOrEqualTo(48));
          expect(MediaQuery.textScalerOf(tester.element(action)).scale(10), 20);
          expect(
            tester.getSemantics(action),
            isSemantics(
              label: label,
              isButton: true,
              hasTapAction: true,
              hasEnabledState: true,
              isEnabled: true,
              isFocusable: true,
            ),
          );
        }

        await show(pending);
        expectReadable(amount);
        expectReadable(pendingGuidance);
        expectAction(pending, pendingLabel);
        final read = Completer<CustomerPayment>();
        remote.paymentGate = read;
        await tester.tap(pending);
        await tester.pump();
        final progress = find.byType(LinearProgressIndicator);
        expect(
          tester.widget<LinearProgressIndicator>(progress).semanticsLabel,
          text(ServiceBookingPaymentText.checking),
        );
        expect(
          tester.getSemantics(progress),
          isSemantics(
            label: text(ServiceBookingPaymentText.checking),
            isLiveRegion: true,
          ),
        );
        expect(tester.widget<FilledButton>(pending).onPressed, isNull);
        remote.livePayment = _initialHostedPayment(booking, status: 'CAPTURED');
        remote.paymentGate = null;
        read.complete(remote.livePayment);
        await tester.pumpAndSettle();
        await show(captured);
        expect(find.byKey(continueKey), findsNothing);
        expectReadable(capturedGuidance);
        expect(
          tester.getSemantics(find.text(capturedGuidance)),
          isSemantics(label: capturedGuidance, isLiveRegion: true),
        );
        expectAction(captured, capturedLabel);
        expect(launcher.payments, isEmpty);
        expect(remote.confirmedRevisions, isEmpty);
        await tester.tap(captured);
        await tester.pumpAndSettle();
        expect(controller.bookingFor(booking.id)?.status, 'REQUESTED');
        expect(find.byKey(confirmKey), findsNothing);
        final requested = find.descendant(
          of: find.byType(Planext4uSummaryHeader),
          matching: find.text(text(ServiceBookingPaymentText.requested)),
        );
        await tester.scrollUntilVisible(requested, -180, scrollable: scroll);
        expect(requested, findsWidgets);
        semantics.dispose();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a retained payment message follows the current locale', (
    tester,
  ) async {
    final booking = _initialHostedBooking();
    final remote = _InitialPaymentBookingRemote(booking)
      ..livePayment = _initialHostedPayment(
        booking,
        paymentId: 'mismatched-payment',
      );
    final controller = ServiceBookingController(remote: remote);
    final locale = ValueNotifier(const Locale('ta'));
    addTearDown(controller.dispose);
    addTearDown(locale.dispose);
    await tester.pumpWidget(
      ValueListenableBuilder<Locale>(
        valueListenable: locale,
        builder: (_, selected, _) => MaterialApp(
          locale: selected,
          supportedLocales: Planext4uLocalizations.supportedLocales,
          localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
          home: ServiceBookingDetailScreen(
            controller: controller,
            initialBooking: booking,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final action = find.byKey(continueKey);
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    const notice = ServiceBookingPaymentText.paymentUnverified;
    const tamil = Planext4uLocalizations(Locale('ta'));
    final original = find.text(tamil.serviceBookingPayment(notice));
    expect(original, findsOneWidget);
    expect(
      tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: original,
                  matching: find.byWidgetPredicate(
                    (widget) =>
                        widget is Semantics &&
                        widget.properties.liveRegion == true,
                  ),
                )
                .first,
          )
          .properties
          .liveRegion,
      isTrue,
    );
    locale.value = const Locale('hi');
    await tester.pumpAndSettle();
    const hindi = Planext4uLocalizations(Locale('hi'));
    expect(find.text(hindi.serviceBookingPayment(notice)), findsOneWidget);
    expect(original, findsNothing);
    expect(remote.paymentReads, [booking.payment.id]);
  });

  test('booked slot accepts the owner’s explicit exhausted action list', () {
    final booking = _initialHostedBooking();
    expect(booking.slot.remaining, 0);
    expect(booking.slot.allowedActions, isEmpty);
    expect(booking.hasPendingHostedPayment, isTrue);

    final raw = _initialHostedBookingJson(
      id: booking.id,
      revision: booking.revision,
      status: booking.status,
      reviewedAdvance: false,
    );
    final slot = raw['slot']! as Map<String, Object?>;
    expect(
      () => ServiceSlot.fromJson({...slot, 'remaining': 1}),
      throwsFormatException,
    );
    expect(
      () => ServiceSlot.fromJson({...slot}..remove('allowed_actions')),
      throwsFormatException,
    );
  });

  testWidgets(
    'restarted booking resumes the exact online advance and explicitly confirms capture',
    (tester) async {
      final booking = _initialHostedBooking(reviewedAdvance: true);
      final remote = _InitialPaymentBookingRemote(booking);
      final journal = MemoryServiceBookingPendingPurchaseStore();
      final controller = ServiceBookingController(
        remote: remote,
        pendingStore: journal,
      );
      addTearDown(controller.dispose);
      final launcher = _InitialPaymentLauncher(
        onLaunch: () {
          remote.livePayment = _initialHostedPayment(
            booking,
            status: 'CAPTURED',
          );
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceBookingScreen(
            controller: controller,
            postalCode: '',
            paymentLauncher: launcher,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bookings'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, booking.offering.name));
      await tester.pumpAndSettle();
      expect(await journal.read(), isNull);
      expect(launcher.payments, isEmpty);
      expect(remote.paymentReads, isEmpty);
      expect(
        find.text('Online payment ${booking.payment.amount.display()}'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(continueKey));
      await tester.tap(find.byKey(continueKey));
      await tester.pumpAndSettle();
      expect(launcher.payments.single.id, booking.payment.id);
      expect(launcher.payments.single.orderReference, booking.id);
      expect(launcher.payments.single.method, CustomerPaymentMethod.paystack);
      expect(launcher.payments.single.amount.amountMinor, 7000);
      expect(
        launcher.payments.single.clientHandoff!.accessCode,
        'fresh-paystack-access',
      );
      expect(remote.paymentReads, [booking.payment.id, booking.payment.id]);
      expect(remote.confirmedRevisions, isEmpty);
      expect(find.byKey(confirmKey), findsOneWidget);
      await tester.ensureVisible(find.byKey(confirmKey));
      await tester.tap(find.byKey(confirmKey));
      await tester.pumpAndSettle();
      expect(controller.bookingFor(booking.id)?.status, 'REQUESTED');
      expect(remote.confirmedRevisions, [booking.revision]);
      expect(remote.paymentReads, [
        booking.payment.id,
        booking.payment.id,
        booking.payment.id,
      ]);
      expect(remote.createdAddressIds, isEmpty);
      expect(await journal.read(), isNull);
      expect(find.byKey(continueKey), findsNothing);
      expect(find.byKey(confirmKey), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'captured booking never launches and a lost committed confirmation is read back',
    (tester) async {
      final booking = _initialHostedBooking();
      final remote = _InitialPaymentBookingRemote(booking)
        ..livePayment = _initialHostedPayment(booking, status: 'RECONCILED')
        ..loseNextConfirmation = true;
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      final launcher = _InitialPaymentLauncher();
      await tester.pumpWidget(
        _initialPaymentDetail(controller, booking, launcher),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(continueKey));
      await tester.tap(find.byKey(continueKey));
      await tester.pumpAndSettle();
      expect(launcher.payments, isEmpty);
      expect(remote.confirmedRevisions, isEmpty);
      final before = remote.bookingReads.length;
      await tester.ensureVisible(find.byKey(confirmKey));
      await tester.tap(find.byKey(confirmKey));
      await tester.pumpAndSettle();
      expect(remote.confirmedRevisions, [booking.revision]);
      expect(remote.bookingReads.skip(before), [booking.id, booking.id]);
      expect(controller.bookingFor(booking.id)?.status, 'REQUESTED');
      expect(find.byKey(confirmKey), findsNothing);
      expect(launcher.payments, isEmpty);
    },
  );

  testWidgets(
    'lost uncommitted confirmation checks owner state before the same revision can retry',
    (tester) async {
      final booking = _initialHostedBooking();
      final remote = _InitialPaymentBookingRemote(booking)
        ..livePayment = _initialHostedPayment(booking, status: 'CAPTURED')
        ..commitBeforeLostReply = false
        ..loseNextConfirmation = true;
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      final launcher = _InitialPaymentLauncher();
      await tester.pumpWidget(
        _initialPaymentDetail(controller, booking, launcher),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(continueKey));
      await tester.tap(find.byKey(continueKey));
      await tester.pumpAndSettle();
      final confirm = find.byKey(confirmKey);
      await tester.ensureVisible(confirm);
      final before = remote.bookingReads.length;
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(remote.bookingReads.skip(before), [booking.id, booking.id]);
      expect(remote.confirmedRevisions, [booking.revision]);
      expect(
        find.textContaining('Appointment confirmation is still pending'),
        findsOneWidget,
      );
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(remote.confirmedRevisions, [booking.revision, booking.revision]);
      expect(controller.bookingFor(booking.id)?.status, 'REQUESTED');
      expect(launcher.payments, isEmpty);
    },
  );

  testWidgets(
    'late exact reads cannot launch across a foreground route or account change',
    (tester) async {
      final booking = _initialHostedBooking();
      final remote = _InitialPaymentBookingRemote(booking);
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      final launcher = _InitialPaymentLauncher();
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _initialPaymentDetail(
          controller,
          booking,
          launcher,
          navigator: navigator,
        ),
      );
      await tester.pumpAndSettle();
      final continueButton = find.byKey(continueKey);
      await tester.ensureVisible(continueButton);
      final oldAction = tester.widget<FilledButton>(continueButton).onPressed!;
      final hold = Completer<CustomerPayment>();
      remote.paymentGate = hold;
      await tester.tap(continueButton);
      await tester.pump();
      oldAction();
      expect(remote.paymentReads, [booking.payment.id]);
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) =>
                const Scaffold(body: Text('Different foreground route')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      hold.complete(remote.livePayment);
      await tester.pumpAndSettle();
      expect(launcher.payments, isEmpty);
      expect(find.text('Different foreground route'), findsOneWidget);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      final secondHold = Completer<CustomerPayment>();
      remote.paymentGate = secondHold;
      await tester.tap(continueButton);
      await tester.pump();
      final newRemote = _InitialPaymentBookingRemote(booking);
      final newController = ServiceBookingController(remote: newRemote);
      addTearDown(newController.dispose);
      final newLauncher = _InitialPaymentLauncher();
      await tester.pumpWidget(
        _initialPaymentDetail(
          newController,
          booking,
          newLauncher,
          navigator: navigator,
        ),
      );
      await tester.pump();
      secondHold.complete(remote.livePayment);
      await tester.pumpAndSettle();
      expect(launcher.payments, isEmpty);
      expect(newLauncher.payments, isEmpty);
      expect(remote.paymentReads, [booking.payment.id, booking.payment.id]);
      expect(newRemote.paymentReads, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'foreign and stale booking or payment evidence cannot launch or confirm',
    () async {
      final booking = _initialHostedBooking(revision: 3);
      final launcher = _InitialPaymentLauncher();
      for (final invalid in [
        _initialHostedBooking(id: 'different-booking', revision: 3),
        _initialHostedBooking(revision: 2),
        _initialHostedBooking(revision: 4),
      ]) {
        final remote = _InitialPaymentBookingRemote(booking)..current = invalid;
        final controller = ServiceBookingController(remote: remote);
        await controller.checkInitialPayment(
          booking,
          routeCurrent: () => true,
          launch: launcher.launch,
        );
        expect(remote.paymentReads, isEmpty);
        expect(remote.confirmedRevisions, isEmpty);
        controller.dispose();
      }
      for (final invalid in [
        _initialHostedPayment(booking, paymentId: 'different-payment'),
        _initialHostedPayment(booking, orderId: 'different-booking'),
        _initialHostedPayment(booking, amountMinor: 1),
        _initialHostedPayment(booking, updatedAt: DateTime.utc(2026, 10, 1)),
      ]) {
        final remote = _InitialPaymentBookingRemote(booking)
          ..livePayment = invalid;
        final controller = ServiceBookingController(remote: remote);
        final result = await controller.checkInitialPayment(
          booking,
          routeCurrent: () => true,
          launch: launcher.launch,
        );
        expect(result?.payment, isNull);
        expect(remote.confirmedRevisions, isEmpty);
        controller.dispose();
      }
      expect(launcher.payments, isEmpty);
    },
  );

  test(
    'full Razorpay uses the exact online total and a terminal payment cannot reopen',
    () async {
      final booking = _initialHostedBooking();
      final remote = _InitialPaymentBookingRemote(booking);
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      final launcher = _InitialPaymentLauncher();
      Future<ServiceInitialPaymentView?> check() =>
          controller.checkInitialPayment(
            booking,
            routeCurrent: () => true,
            launch: launcher.launch,
          );
      await check();
      expect(launcher.payments.single.method, CustomerPaymentMethod.razorpay);
      expect(
        launcher.payments.single.amount.amountMinor,
        booking.price.amountMinor,
      );
      expect(
        launcher.payments.single.clientHandoff!.providerOrderId,
        'fresh-razorpay-order',
      );
      remote.livePayment = _initialHostedPayment(booking, status: 'CAPTURED');
      expect((await check())?.payment?.successful, isTrue);
      remote.livePayment = _initialHostedPayment(booking);
      expect((await check())?.payment, isNull);
      expect(launcher.payments, hasLength(1));
      expect(remote.confirmedRevisions, isEmpty);
    },
  );

  test(
    'initial payment uses an owner GET and confirmation retries retain the exact key and revision',
    () async {
      final booking = _initialHostedBooking();
      final transport = _InitialPaymentTransport(booking);
      final api = ServiceBookingApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: const _BookingAuth(),
        ),
      );
      expect(
        (await api.initialPayment(booking.payment.id)).id,
        booking.payment.id,
      );
      await api.confirmPayment(booking);
      await api.confirmPayment(booking);
      expect(
        transport.requests.first.url.path,
        '/v1/payments/${booking.payment.id}',
      );
      expect(transport.requests.first.method, 'GET');
      final confirms = transport.requests.skip(1).toList();
      expect(confirms.map((r) => r.url.path).toSet(), {
        '/v1/service-bookings/${booking.id}/payment-confirmation',
      });
      expect(confirms.map((r) => r.headers['If-Match']).toSet(), {
        '"${booking.revision}"',
      });
      expect(confirms.map((r) => r.headers['Idempotency-Key']).toSet(), {
        'service-booking-confirm-${booking.id}-${booking.revision}',
      });
      expect(
        confirms.map((r) => jsonDecode(utf8.decode(r.body!))),
        everyElement(isEmpty),
      );
    },
  );
}

Map<String, Object?> _reviewedPriceJson() => {
  'fingerprint': List.filled(64, 'a').join(),
  'offering_revision': 3,
  'price': {'amount_minor': 65000, 'currency': 'INR'},
  'advance': {'amount_minor': 10000, 'currency': 'INR'},
  'payment_mode': 'FULL',
};
ServiceSlotHold _reviewedHold() => ServiceSlotHold.fromJson({
  'id': 'held-reviewed-appointment',
  'slot_id': 'slot-reviewed',
  'offering_id': 'offering-reviewed',
  'status': 'HELD',
  'expires_at': DateTime.now()
      .toUtc()
      .add(const Duration(minutes: 5))
      .toIso8601String(),
  'created_at': DateTime.now().toUtc().toIso8601String(),
  'allowed_actions': ['CREATE_BOOKING', 'RELEASE'],
  'price_quote': _reviewedPriceJson(),
});

Object? _fixture() => jsonDecode(
  File(
    '${_workspaceRoot().path}/packages/api_client/contracts/service_booking.fixture.json',
  ).readAsStringSync(),
);

Directory _workspaceRoot() {
  var directory = Directory.current.absolute;
  while (directory.parent.path != directory.path) {
    if (File(
      '${directory.path}/packages/api_client/contracts/booking.openapi.json',
    ).existsSync()) {
      return directory;
    }
    directory = directory.parent;
  }
  throw StateError('Workspace not found.');
}

final class _BookingAuth implements ApiAuthSession {
  const _BookingAuth();
  @override
  Future<String?> accessToken() async => 'customer-test-token';
  @override
  Future<bool> refresh() async => false;
}

final class _BookingTransport implements ApiTransport {
  _BookingTransport({this.response});

  final Object? Function(TransportRequest)? response;
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    return TransportResponse(
      statusCode: 201,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(
        utf8.encode(jsonEncode(response?.call(request) ?? _fixture())),
      ),
    );
  }
}

Widget _initialPaymentDetail(
  ServiceBookingController controller,
  ServiceBooking booking,
  PaymentProviderLauncher launcher, {
  GlobalKey<NavigatorState>? navigator,
}) => MaterialApp(
  navigatorKey: navigator,
  home: ServiceBookingDetailScreen(
    controller: controller,
    initialBooking: booking,
    paymentLauncher: launcher,
  ),
);

ServiceBooking _initialHostedBooking({
  String id = 'service-booking-synthetic-001',
  int revision = 1,
  String status = 'PENDING_PAYMENT',
  bool reviewedAdvance = false,
}) => ServiceBooking.fromJson(
  _initialHostedBookingJson(
    id: id,
    revision: revision,
    status: status,
    reviewedAdvance: reviewedAdvance,
  ),
);

Map<String, Object?> _initialHostedBookingJson({
  required String id,
  required int revision,
  required String status,
  required bool reviewedAdvance,
}) {
  final raw = (_fixture()! as Map).cast<String, Object?>();
  final currency = reviewedAdvance ? 'NGN' : 'INR';
  Map<String, Object?> amount(int minor) => {
    'amount_minor': minor,
    'currency': currency,
  };
  final offering = {
    ...(raw['offering']! as Map).cast<String, Object?>(),
    'price': amount(20000),
    'advance': amount(10000),
    'payment_mode': reviewedAdvance ? 'ADVANCE' : 'FULL',
  };
  final slot = {
    ...(raw['slot']! as Map).cast<String, Object?>(),
    'price': amount(20000),
    'advance': amount(10000),
    'remaining': 0,
    'allowed_actions': null,
  };
  return {
    ...raw,
    'id': id,
    'revision': revision,
    'status': status,
    'offering': offering,
    'slot': slot,
    'price': amount(20000),
    'amount_due': amount(reviewedAdvance ? 10000 : 20000),
    'allowed_actions': status == 'PENDING_PAYMENT'
        ? ['CONFIRM_PAYMENT', 'CANCEL']
        : ['RESCHEDULE', 'CANCEL'],
    if (reviewedAdvance)
      'tender': {
        'wallet_points': 20,
        'wallet_applied': amount(2000),
        'cash_wallet_applied': amount(1000),
        'external_due': amount(7000),
      },
    'payment': _initialHostedPaymentJson(
      orderId: id,
      paymentId: 'payment-synthetic-service-001',
      amountMinor: reviewedAdvance ? 7000 : 20000,
      currency: currency,
      status: status == 'PENDING_PAYMENT'
          ? 'PROVIDER_ORDER_CREATED'
          : 'CAPTURED',
      updatedAt: DateTime.utc(2026, 11, 6),
      fresh: false,
    ),
  };
}

CustomerPayment _initialHostedPayment(
  ServiceBooking booking, {
  String? paymentId,
  String? orderId,
  String status = 'PROVIDER_ORDER_CREATED',
  int? amountMinor,
  DateTime? updatedAt,
}) => CustomerPayment.fromJson(
  _initialHostedPaymentJson(
    orderId: orderId ?? booking.id,
    paymentId: paymentId ?? booking.payment.id,
    amountMinor: amountMinor ?? booking.payment.amount.amountMinor,
    currency: booking.payment.amount.currency,
    status: status,
    updatedAt: updatedAt ?? DateTime.utc(2026, 11, 6, 0, 1),
    fresh: true,
  ),
);

Map<String, Object?> _initialHostedPaymentJson({
  required String orderId,
  required String paymentId,
  required int amountMinor,
  required String currency,
  required String status,
  required DateTime updatedAt,
  required bool fresh,
}) => {
  'id': paymentId,
  'order_reference': orderId,
  'method': currency == 'INR' ? 'RAZORPAY' : 'PAYSTACK',
  'status': status,
  'amount': {'amount_minor': amountMinor, 'currency': currency},
  'allowed_actions': <String>[],
  'updated_at': updatedAt.toIso8601String(),
  if (status == 'PROVIDER_ORDER_CREATED')
    'client_handoff': currency == 'INR'
        ? {
            'type': 'RAZORPAY_CHECKOUT',
            'public_key': 'rzp_test_fixture',
            'provider_order_id': fresh
                ? 'fresh-razorpay-order'
                : 'stale-razorpay-order',
          }
        : {
            'type': 'PAYSTACK_CHECKOUT',
            'public_key': 'pk_test_fixture',
            'access_code': fresh
                ? 'fresh-paystack-access'
                : 'stale-paystack-access',
            'authorization_url': 'https://checkout.paystack.com/synthetic',
          },
};

final class _InitialPaymentLauncher implements PaymentProviderLauncher {
  _InitialPaymentLauncher({this.onLaunch});
  final VoidCallback? onLaunch;
  final payments = <CustomerPayment>[];
  @override
  Future<void> launch(CustomerPayment payment) async {
    payments.add(payment);
    onLaunch?.call();
  }
}

final class _InitialPaymentTransport implements ApiTransport {
  _InitialPaymentTransport(this.booking);
  final ServiceBooking booking;
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    final value = request.url.path.startsWith('/v1/payments/')
        ? _initialHostedPaymentJson(
            orderId: booking.id,
            paymentId: booking.payment.id,
            amountMinor: booking.payment.amount.amountMinor,
            currency: booking.payment.amount.currency,
            status: 'CAPTURED',
            updatedAt: DateTime.utc(2026, 11, 6),
            fresh: true,
          )
        : _initialHostedBookingJson(
            id: booking.id,
            revision: booking.revision + 1,
            status: 'REQUESTED',
            reviewedAdvance: false,
          );
    return TransportResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(value))),
    );
  }
}

final class _InitialPaymentBookingRemote extends _BookingRemote
    implements ServiceInitialPaymentRemote {
  _InitialPaymentBookingRemote(this.listed)
    : current = listed,
      livePayment = _initialHostedPayment(listed);
  final ServiceBooking listed;
  ServiceBooking current;
  CustomerPayment livePayment;
  Completer<CustomerPayment>? paymentGate;
  bool loseNextConfirmation = false;
  bool commitBeforeLostReply = true;
  final bookingReads = <String>[];
  final paymentReads = <String>[];
  final confirmedRevisions = <int>[];

  @override
  Future<List<ServiceBooking>> bookings() async => [listed];
  @override
  Future<ServiceBooking> booking(String id) async {
    bookingReads.add(id);
    return current;
  }

  @override
  Future<CustomerPayment> initialPayment(String id) async {
    paymentReads.add(id);
    if (paymentGate case final held?) return held.future;
    return livePayment;
  }

  @override
  Future<ServiceBooking> confirmPayment(ServiceBooking booking) async {
    confirmedRevisions.add(booking.revision);
    if (!loseNextConfirmation || commitBeforeLostReply) {
      current = _initialHostedBooking(
        id: booking.id,
        revision: booking.revision + 1,
        status: 'REQUESTED',
        reviewedAdvance: booking.tender != null,
      );
    }
    if (loseNextConfirmation) {
      loseNextConfirmation = false;
      throw const ApiTransportFailure(
        correlationId: 'synthetic-booking-confirmation-reply-lost',
      );
    }
    return current;
  }
}

class _LocatedBookingRemote extends _BookingRemote
    implements ServiceLocationRemote {
  _LocatedBookingRemote() {
    savedAddresses = const [
      CustomerAddress(
        id: home,
        label: 'Home',
        line1: '42 Service Lane',
        locality: 'Chennai',
        postalCode: '600001',
        isDefault: true,
      ),
      CustomerAddress(
        id: office,
        label: 'Office',
        line1: '43 Service Lane',
        locality: 'Chennai',
        postalCode: '600001',
      ),
    ];
  }
  static const home = '23fa4eb6-8c33-45c3-89b5-073530e3c777';
  static const office = '5cb4d3ca-b2f9-409f-b8b4-f3e19de281c6';
  final locationCommands = <(String, String?)>[];
  Completer<List<ServiceOffering>>? delayedOfferings;
  bool requireLocation = true;

  @override
  Future<ServiceLocationPage> serviceLocations({String cursor = ''}) async =>
      requireLocation
      ? const ServiceLocationPage(
          requiresLocation: true,
          items: [
            ServiceDirectoryLocation(
              addressId: home,
              label: 'Home',
              locality: 'Chennai',
              postalCode: '600001',
            ),
            ServiceDirectoryLocation(
              addressId: office,
              label: 'Office',
              locality: 'Chennai',
              postalCode: '600001',
            ),
          ],
        )
      : const ServiceLocationPage(requiresLocation: false, items: []);
  @override
  Future<List<ServiceOffering>> offerings({
    required String postalCode,
    String? categoryId,
    String? viewerAddressId,
  }) {
    locationCommands.add(('offerings', viewerAddressId));
    final delayed = delayedOfferings;
    delayedOfferings = null;
    return delayed?.future ??
        super.offerings(postalCode: postalCode, categoryId: categoryId);
  }

  @override
  Future<ServiceOffering> offering(
    String id, {
    required String postalCode,
    String? viewerAddressId,
  }) {
    locationCommands.add(('offering', viewerAddressId));
    return super.offering(id, postalCode: postalCode);
  }

  @override
  Future<List<ServiceSlot>> slots(
    String offeringId, {
    DateTime? from,
    DateTime? to,
    String? viewerAddressId,
  }) {
    locationCommands.add(('slots', viewerAddressId));
    return super.slots(offeringId, from: from, to: to);
  }

  @override
  Future<ServiceSlotHold> hold({
    required String slotId,
    required String postalCode,
    String? viewerAddressId,
  }) {
    locationCommands.add(('hold', viewerAddressId));
    return super.hold(slotId: slotId, postalCode: postalCode);
  }
}

class _BookingRemote
    implements ServiceBookingRemote, ReviewedServiceBookingRemote {
  _BookingRemote() {
    _booking = _decodeBooking(_baseBooking());
  }

  late ServiceBooking _booking;
  int _revision = 1;
  int _holdSequence = 0;
  int slotRequests = 0;
  final transitions = <String>[];
  final createdAddressIds = <String>[];
  Map<String, Object?>? reviewedPrice;
  final createdFingerprints = <String?>[];
  final releasedHolds = <String>[];
  bool failPriceChanged = false;
  final addressResponses = <Future<List<CustomerAddress>>>[];
  List<CustomerAddress> savedAddresses = const [
    CustomerAddress(
      id: 'address-service-synthetic-001',
      label: 'Service home',
      line1: '42 Service Lane',
      locality: 'Chennai',
      postalCode: '600001',
      isDefault: true,
    ),
  ];

  late final offeringValue = ServiceOffering.fromJson(
    _baseBooking()['offering'],
  );
  late final slotsValue = [
    ServiceSlot.fromJson(_baseBooking()['slot']),
    ServiceSlot.fromJson({
      ...(_baseBooking()['slot']! as Map<String, Object?>),
      'id': 'slot-synthetic-002',
      'starts_at': '2026-08-30T10:00:00Z',
      'ends_at': '2026-08-30T12:00:00Z',
      'service_date': '2026-08-30',
      'remaining': 2,
      'provider_version': 2,
    }),
  ];

  Map<String, Object?> _baseBooking() =>
      (jsonDecode(jsonEncode(_fixture()))! as Map).cast<String, Object?>();

  ServiceBooking _decodeBooking(Map<String, Object?> value) =>
      ServiceBooking.fromJson(value);

  ServiceBooking _transition(
    String status, {
    Set<String> actions = const {},
    ServiceSlot? slot,
    int? rescheduleCount,
    String? startOtp,
    String? photoAssetId,
  }) {
    _revision++;
    transitions.add(status);
    final json = _baseBooking();
    json['revision'] = _revision;
    json['status'] = status;
    json['slot'] = _slotJson(slot ?? _booking.slot);
    json['reschedule_count'] = rescheduleCount ?? _booking.rescheduleCount;
    json['free_reschedules_left'] =
        1 - (rescheduleCount ?? _booking.rescheduleCount);
    json['allowed_actions'] = actions.toList(growable: false);
    json['timeline'] = [
      for (final event in _booking.timeline)
        {
          'status': event.status,
          'actor': event.actor,
          if (event.reason.isNotEmpty) 'reason': event.reason,
          'created_at': event.createdAt.toIso8601String(),
        },
      {
        'status': status,
        'actor': status == 'COMPLETED' ? 'CUSTOMER' : 'PROVIDER',
        'created_at': '2026-08-28T11:00:00Z',
      },
    ];
    if (startOtp != null) json['start_otp'] = startOtp;
    if (photoAssetId != null) {
      json['completion_evidence'] = {
        'photo_asset_id': photoAssetId,
        'captured_at': '2026-08-28T11:00:00Z',
        'submitted_by': 'provider-synthetic-001',
      };
    } else if (_booking.completionEvidence != null) {
      json['completion_evidence'] = {
        'photo_asset_id': _booking.completionEvidence!.photoAssetId,
        'captured_at': _booking.completionEvidence!.capturedAt
            .toIso8601String(),
        'submitted_by': _booking.completionEvidence!.submittedBy,
      };
    }
    _booking = _decodeBooking(json);
    return _booking;
  }

  Map<String, Object?> _slotJson(ServiceSlot slot) => {
    'id': slot.id,
    'offering_id': slot.offeringId,
    'provider_id': slot.providerId,
    'starts_at': slot.startsAt.toIso8601String(),
    'ends_at': slot.endsAt.toIso8601String(),
    'time_zone': slot.timeZone,
    'capacity': slot.capacity,
    'remaining': slot.remaining,
    'buffer_minutes': slot.bufferMinutes,
    'price': {
      'amount_minor': slot.price.amountMinor,
      'currency': slot.price.currency,
    },
    'advance': {
      'amount_minor': slot.advance.amountMinor,
      'currency': slot.advance.currency,
    },
    'allowed_actions': slot.allowedActions.toList(growable: false),
    'policy_version': slot.policyVersion,
    'service_date': slot.serviceDate,
    'provider_version': slot.providerVersion,
  };

  @override
  Future<List<CustomerAddress>> addresses() async => addressResponses.isEmpty
      ? savedAddresses
      : await addressResponses.removeAt(0);
  @override
  Future<List<ServiceOffering>> offerings({
    required String postalCode,
    String? categoryId,
  }) async => postalCode == '600001' ? [offeringValue] : [];
  @override
  Future<ServiceOffering> offering(
    String id, {
    required String postalCode,
  }) async => offeringValue;
  @override
  Future<List<ServiceSlot>> slots(
    String offeringId, {
    DateTime? from,
    DateTime? to,
  }) async {
    slotRequests++;
    return slotsValue;
  }

  @override
  Future<ServiceSlotHold> hold({
    required String slotId,
    required String postalCode,
  }) async {
    _holdSequence++;
    return ServiceSlotHold.fromJson({
      'id': 'hold-synthetic-$_holdSequence',
      'slot_id': slotId,
      'offering_id': offeringValue.id,
      'status': 'HELD',
      'expires_at': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 5))
          .toIso8601String(),
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'allowed_actions': ['RELEASE', 'CREATE_BOOKING'],
      if (reviewedPrice != null) 'price_quote': reviewedPrice,
    });
  }

  @override
  Future<void> releaseHold(String id) async {
    releasedHolds.add(id);
  }

  @override
  Future<List<ServiceBooking>> bookings() async => [_booking];
  @override
  Future<ServiceBooking> booking(String id) async => _booking;
  @override
  Future<ServiceBooking> create({
    required String holdId,
    required ServicePaymentMethod paymentMethod,
    required String addressId,
  }) async {
    if (failPriceChanged) {
      throw const ApiConflictFailure(
        code: 'BOOKING_PRICE_CHANGED',
        message: 'Price changed',
        correlationId: 'reviewed-price',
        retryable: false,
      );
    }
    createdAddressIds.add(addressId);
    return _booking;
  }

  @override
  Future<ServiceBooking> createReviewed({
    required ServiceSlotHold hold,
    required ServicePaymentMethod paymentMethod,
    required String addressId,
  }) {
    createdFingerprints.add(hold.priceQuote?.fingerprint);
    return create(
      holdId: hold.id,
      paymentMethod: paymentMethod,
      addressId: addressId,
    );
  }

  @override
  Future<ServiceBooking> confirmPayment(ServiceBooking booking) async =>
      _transition('REQUESTED', actions: {'RESCHEDULE', 'CANCEL'});
  @override
  Future<ServiceBooking> reschedule({
    required ServiceBooking booking,
    required String holdId,
    required String reason,
  }) async => _transition(
    'REQUESTED',
    actions: {'RESCHEDULE', 'CANCEL'},
    slot: slotsValue.last,
    rescheduleCount: booking.rescheduleCount + 1,
  );
  @override
  Future<ServiceBooking> cancel({
    required ServiceBooking booking,
    required String reason,
  }) async => _transition('CANCELLED');
  @override
  Future<ServiceBooking> providerTransition({
    required ServiceBooking booking,
    required String status,
    String reason = '',
  }) async => _transition(
    status,
    actions: status == 'COMPLETED_PENDING_CONFIRMATION'
        ? {'CONFIRM_COMPLETION', 'DISPUTE'}
        : const {},
    startOtp: status == 'START_OTP_REQUIRED' ? '482613' : booking.startOtp,
  );
  @override
  Future<ServiceBooking> start({
    required ServiceBooking booking,
    required String otp,
  }) async => _transition('IN_PROGRESS');
  @override
  Future<ServiceBooking> complete({
    required ServiceBooking booking,
    required String photoAssetId,
  }) async => _transition(
    'COMPLETED_PENDING_CONFIRMATION',
    actions: {'CONFIRM_COMPLETION', 'DISPUTE'},
    photoAssetId: photoAssetId,
  );
  @override
  Future<ServiceBooking> confirmCompletion(ServiceBooking booking) async =>
      _transition('COMPLETED');
  @override
  Future<ServiceBooking> noShow({
    required ServiceBooking booking,
    required String reason,
  }) async => _transition('CUSTOMER_NO_SHOW');
  @override
  Future<ServiceBooking> dispute({
    required ServiceBooking booking,
    required String reason,
  }) async => _transition('DISPUTED');
}

void reviewedTenderTests() {
  test(
    'service reviewed tender conserves exact money and rejects unsupported method/currency/unsafe amounts',
    () {
      final q = _serviceTenderJson(
        DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );
      final good = ServiceTenderQuote.fromJson(q);
      expect(good.summary.externalDue.amountMinor, 5000);
      for (final change in <Map<String, Object?>>[
        {
          ...q,
          'external_due': {'amount_minor': 5001, 'currency': 'INR'},
        },
        {
          ...q,
          'cash_wallet_applied': {'amount_minor': 3000, 'currency': 'NGN'},
        },
        {...q, 'payment_method': 'WALLET'},
        {...q, 'wallet_points': 9007199254740992},
      ]) {
        expect(
          () => ServiceTenderQuote.fromJson(change),
          throwsFormatException,
        );
      }
      expect(parseServiceWalletMinor('25.50'), 2550);
      expect(parseServiceWalletMinor('0.01'), 1);
      for (final text in ['1.001', '-2', '1e2', 'NaN', '90071992547409.92']) {
        expect(parseServiceWalletMinor(text), isNull);
      }
    },
  );
  test(
    'booking must review exact tender before submitting and rejects response mismatch without forgetting consent',
    () async {
      final remote = _TenderBookingRemote();
      final store = MemoryServiceBookingPendingPurchaseStore();
      final c = ServiceBookingController(remote: remote, pendingStore: store);
      addTearDown(c.dispose);
      await c.loadOfferings(postalCode: '600001');
      await c.selectOffering(remote.offeringValue);
      await c.hold(c.state.slots.first);
      expect(await c.create(ServicePaymentMethod.razorpay), isNull);
      expect(remote.sent, isEmpty);
      expect(
        await c.reviewTender(walletPoints: 20, cashWalletMinor: 3000),
        isNotNull,
      );
      remote.forgeAmount = true;
      expect(await c.create(ServicePaymentMethod.razorpay), isNull);
      expect(c.recoveringTender, isTrue);
      expect(await store.read(), isNotNull);
      expect(await c.hold(c.state.slots.first), isNull);
      expect(remote.sent, hasLength(1));
    },
  );
  test(
    'booking pending consent survives controller restart and expired quote with identical original key and amounts',
    () async {
      final remote = _TenderBookingRemote()..loseResponse = true;
      final store = MemoryServiceBookingPendingPurchaseStore();
      final c = ServiceBookingController(remote: remote, pendingStore: store);
      await c.loadOfferings(postalCode: '600001');
      await c.selectOffering(remote.offeringValue);
      await c.hold(c.state.slots.first);
      await c.reviewTender(walletPoints: 20, cashWalletMinor: 3000);
      expect(await c.create(ServicePaymentMethod.razorpay), isNull);
      final first = remote.sent.single;
      expect(c.recoveringTender, isTrue);
      c.dispose();
      // Persisted original consent is allowed to be expired during recovery. The
      // server determines whether it was previously authorized, never this timer.
      final raw = first.toJson();
      final hold = Map<String, Object?>.from(raw['hold']! as Map);
      final quote = Map<String, Object?>.from(raw['quote']! as Map);
      final expired = DateTime.now()
          .toUtc()
          .subtract(const Duration(hours: 1))
          .toIso8601String();
      hold['expires_at'] = expired;
      quote['expires_at'] = expired;
      raw['hold'] = hold;
      raw['quote'] = quote;
      await store.save(ServiceBookingPendingPurchase.fromJson(raw));
      final restarted = ServiceBookingController(
        remote: remote,
        pendingStore: store,
      );
      addTearDown(restarted.dispose);
      await restarted.restorePending();
      expect(restarted.recoveringTender, isTrue);
      expect(await restarted.selectOffering(remote.offeringValue), isFalse);
      final value = await restarted.recoverPendingBooking();
      expect(value, isNotNull);
      expect(remote.sent.last.idempotencyKey, first.idempotencyKey);
      expect(
        remote.sent.last.quote!.summary.sameAmounts(first.quote!.summary),
        isTrue,
      );
      expect(await store.read(), isNull);
    },
  );
  test(
    'encrypted booking journal scopes accounts, retains unreadable recovery across restart, and purges closed sessions',
    () async {
      final remote = _TenderBookingRemote();
      final h = await remote.hold(
        slotId: remote.slotsValue.first.id,
        postalCode: '600001',
      );
      final q = await remote.tenderQuote(
        h,
        walletPoints: 20,
        cashWalletMinor: 3000,
      );
      final pending = ServiceBookingPendingPurchase(
        hold: h,
        addressId: 'owned-address',
        paymentMethod: q.paymentMethod,
        idempotencyKey: 'booking-stable-consent-001',
        quote: q,
      );
      final records = MemoryBinaryRecordStore();
      final keys = MemoryCacheKeyProvider();
      final encrypted = EncryptedRecordStore(
        records: records,
        keyProvider: keys,
        namespace: 'booking-test',
      );
      const tenant = '00000000-0000-0000-0000-000000000001',
          customer = '00000000-0000-0000-0000-000000000002';
      EncryptedServiceBookingPendingPurchaseStore store(String id) =>
          EncryptedServiceBookingPendingPurchaseStore(
            encrypted,
            tenantId: tenant,
            country: 'IN',
            customerId: id,
          );
      await store(customer).save(pending);
      expect(
        (await store(customer).read())!.idempotencyKey,
        pending.idempotencyKey,
      );
      expect(
        await store('00000000-0000-0000-0000-000000000003').read(),
        isNull,
      );
      const key = 'booking-$tenant-in-$customer';
      records.corrupt(key);
      await expectLater(store(customer).read(), throwsStateError);
      await expectLater(store(customer).read(), throwsStateError);
      expect(records.contains(key), isTrue);
      final closed = store(customer);
      await closed.closeAndPurge();
      await expectLater(closed.save(pending), throwsStateError);
      expect(await store(customer).read(), isNull);
    },
  );
  test(
    'logout during booking journal write never sends the purchase',
    () async {
      final remote = _TenderBookingRemote();
      final store = _SuspendedBookingStore();
      final c = ServiceBookingController(remote: remote, pendingStore: store);
      await c.loadOfferings(postalCode: '600001');
      await c.selectOffering(remote.offeringValue);
      await c.hold(c.state.slots.first);
      await c.reviewTender(walletPoints: 20, cashWalletMinor: 3000);
      final attempt = c.create(ServicePaymentMethod.razorpay);
      await store.entered.future;
      c.dispose();
      await store.closeAndPurge();
      store.release.complete();
      expect(await attempt, isNull);
      expect(remote.sent, isEmpty);
    },
  );
  test(
    'late booking acknowledgement after logout cannot clear a new encrypted session journal',
    () async {
      final records = MemoryBinaryRecordStore(),
          keys = MemoryCacheKeyProvider();
      final encrypted = EncryptedRecordStore(
        records: records,
        keyProvider: keys,
        namespace: 'booking-late-test',
      );
      EncryptedServiceBookingPendingPurchaseStore store() =>
          EncryptedServiceBookingPendingPurchaseStore(
            encrypted,
            tenantId: '00000000-0000-0000-0000-000000000001',
            country: 'IN',
            customerId: '00000000-0000-0000-0000-000000000002',
          );
      final oldStore = store();
      final remote = _TenderBookingRemote()..responseGate = Completer<void>();
      final c = ServiceBookingController(
        remote: remote,
        pendingStore: oldStore,
      );
      await c.loadOfferings(postalCode: '600001');
      await c.selectOffering(remote.offeringValue);
      await c.hold(c.state.slots.first);
      await c.reviewTender(walletPoints: 20, cashWalletMinor: 3000);
      final attempt = c.create(ServicePaymentMethod.razorpay);
      while (remote.sent.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      final original = remote.sent.single;
      await c.loadBookings();
      expect(c.purchaseBusy, isTrue);
      expect(await c.recoverPendingBooking(), isNull);
      expect(await c.create(ServicePaymentMethod.razorpay), isNull);
      expect(remote.sent, hasLength(1));
      c.dispose();
      await oldStore.closeAndPurge();
      final fresh = store();
      final replacement = ServiceBookingPendingPurchase(
        hold: original.hold,
        addressId: original.addressId,
        paymentMethod: original.paymentMethod,
        idempotencyKey: 'new-session-stable-consent-001',
        quote: original.quote,
      );
      await fresh.save(replacement);
      remote.responseGate!.complete();
      expect(await attempt, isNull);
      expect((await fresh.read())!.idempotencyKey, replacement.idempotencyKey);
    },
  );
  testWidgets(
    'reviewed service payment controls remain usable at 200 percent text and show all three tenders',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final remote = _TenderBookingRemote();
      final c = ServiceBookingController(remote: remote);
      addTearDown(c.dispose);
      await c.loadOfferings(postalCode: '600001');
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceOfferingScreen(
            controller: c,
            offering: remote.offeringValue,
            paymentLauncher: const UnavailablePaymentProviderLauncher(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await c.hold(c.state.slots.first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('service-tender-points')),
        300,
      );
      await tester.enterText(
        find.byKey(const ValueKey('service-tender-points')),
        '20',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('service-tender-cash')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('service-tender-cash')),
        '30.00',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('review-service-tender')),
      );
      await tester.tap(find.byKey(const ValueKey('review-service-tender')));
      await tester.pumpAndSettle();
      expect(c.tenderQuote, isNotNull);
      await tester.scrollUntilVisible(
        find.text('Pay securely online'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Wallet money'), findsOneWidget);
      expect(find.text('Pay securely online'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Map<String, Object?> _serviceTenderJson(DateTime expiry) => {
  'fingerprint': List.filled(64, 'b').join(),
  'source_revision': 1,
  'gross': {'amount_minor': 10000, 'currency': 'INR'},
  'wallet_points': 20,
  'wallet_applied': {'amount_minor': 2000, 'currency': 'INR'},
  'cash_wallet_applied': {'amount_minor': 3000, 'currency': 'INR'},
  'external_due': {'amount_minor': 5000, 'currency': 'INR'},
  'payment_method': 'RAZORPAY',
  'expires_at': expiry.toIso8601String(),
};

final class _TenderBookingRemote extends _BookingRemote
    implements ServiceBookingTenderRemote {
  @override
  Map<String, Object?> _baseBooking() {
    final raw = super._baseBooking();
    final amount = {'amount_minor': 10000, 'currency': 'INR'};
    raw['amount_due'] = amount;
    final offering = Map<String, Object?>.from(raw['offering']! as Map);
    offering['advance'] = amount;
    raw['offering'] = offering;
    final slot = Map<String, Object?>.from(raw['slot']! as Map);
    slot['advance'] = amount;
    raw['slot'] = slot;
    final pay = Map<String, Object?>.from(raw['payment']! as Map);
    pay['amount'] = amount;
    raw['payment'] = pay;
    return raw;
  }

  _TenderBookingRemote() {
    final raw = _baseBooking();
    final offering = raw['offering']! as Map<String, Object?>;
    reviewedPrice = {
      'fingerprint': List.filled(64, 'a').join(),
      'offering_revision': 1,
      'price': raw['price'],
      'advance': raw['amount_due'],
      'payment_mode': offering['payment_mode'],
    };
  }
  bool loseResponse = false, forgeAmount = false;
  Completer<void>? responseGate;
  final sent = <ServiceBookingPendingPurchase>[];
  @override
  Future<ServiceSlotHold> hold({
    required String slotId,
    required String postalCode,
  }) async {
    final h = await super.hold(slotId: slotId, postalCode: postalCode);
    return ServiceSlotHold(
      id: h.id,
      slotId: h.slotId,
      offeringId: h.offeringId,
      status: h.status,
      expiresAt: h.expiresAt,
      createdAt: h.createdAt,
      allowedActions: h.allowedActions,
      priceQuote: h.priceQuote,
      tenderReviewAvailable: true,
    );
  }

  @override
  Future<ServiceTenderQuote> tenderQuote(
    ServiceSlotHold hold, {
    required int walletPoints,
    required int cashWalletMinor,
  }) async => ServiceTenderQuote.fromJson(_serviceTenderJson(hold.expiresAt));
  @override
  Future<ServiceBooking> submitPending(
    ServiceBookingPendingPurchase pending,
  ) async {
    sent.add(pending);
    await responseGate?.future;
    if (loseResponse) {
      loseResponse = false;
      throw StateError('Synthetic response lost');
    }
    final raw = _baseBooking();
    final q = pending.quote!;
    raw['tender'] = _serviceTenderJson(q.expiresAt);
    final payment = Map<String, Object?>.from(raw['payment']! as Map);
    payment['amount'] = {
      'amount_minor': forgeAmount ? 10000 : q.summary.externalDue.amountMinor,
      'currency': 'INR',
    };
    payment['method'] = q.paymentMethod;
    raw['payment'] = payment;
    return ServiceBooking.fromJson(raw);
  }
}

final class _SuspendedBookingStore
    implements ServiceBookingPendingPurchaseStore {
  final _memory = MemoryServiceBookingPendingPurchaseStore();
  final entered = Completer<void>(), release = Completer<void>();
  @override
  Future<ServiceBookingPendingPurchase?> read() => _memory.read();
  @override
  Future<void> save(ServiceBookingPendingPurchase value) async {
    entered.complete();
    await release.future;
    await _memory.save(value);
  }

  @override
  Future<void> clear() => _memory.clear();
  @override
  Future<void> closeAndPurge() => _memory.closeAndPurge();
}

void _bookingFundingLabelTests() {
  for (final language in ['en', 'ta']) {
    for (final kind in ['cash', 'points', 'mixed', 'legacy']) {
      testWidgets(
        '$language booking funding label distinguishes $kind at 200% text',
        (tester) async {
          tester.view.physicalSize = const Size(320, 720);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final raw = (_fixture()! as Map).cast<String, Object?>();
          Map<String, Object?> money(int value) => {
            'amount_minor': value,
            'currency': 'INR',
          };
          final external = kind == 'mixed' ? 2000 : 0;
          if (kind != 'legacy') {
            raw['tender'] = {
              'wallet_points': kind == 'points'
                  ? 50
                  : kind == 'mixed'
                  ? 10
                  : 0,
              'wallet_applied': money(
                kind == 'points'
                    ? 5000
                    : kind == 'mixed'
                    ? 1000
                    : 0,
              ),
              'cash_wallet_applied': money(
                kind == 'cash'
                    ? 5000
                    : kind == 'mixed'
                    ? 2000
                    : 0,
              ),
              'external_due': money(external),
            };
            raw['payment'] = {
              ...(raw['payment']! as Map).cast<String, Object?>(),
              'method': kind == 'mixed' ? 'RAZORPAY' : 'WALLET',
              'amount': money(external),
            };
          }
          final booking = ServiceBooking.fromJson(raw);
          final controller = ServiceBookingController(
            remote: _FundingLabelBookingRemote(booking),
          );
          addTearDown(controller.dispose);
          final strings = Planext4uLocalizations(Locale(language));
          final moneyLabel = language == 'en' ? 'Wallet money' : 'வாலெட் பணம்';
          final source = switch (kind) {
            'cash' => moneyLabel,
            'points' => strings.walletRewardPoints,
            'mixed' => '${strings.walletRewardPoints} + $moneyLabel + Razorpay',
            _ => 'Planext points',
          };
          final expected =
              '$source • ${strings.serviceBookingPayment(ServiceBookingPaymentText.captured)}';
          await tester.pumpWidget(
            MaterialApp(
              locale: Locale(language),
              theme: Planext4uTheme.light,
              supportedLocales: Planext4uLocalizations.supportedLocales,
              localizationsDelegates:
                  Planext4uLocalizations.localizationsDelegates,
              home: ServiceBookingDetailScreen(
                controller: controller,
                initialBooking: booking,
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.text(strings.payment),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text(expected), findsOneWidget);
          final paymentLabel = tester.getRect(find.text(strings.payment));
          final fundingValue = tester.getRect(find.text(expected));
          expect(fundingValue.top, greaterThanOrEqualTo(paymentLabel.bottom));
          expect(fundingValue.left, closeTo(paymentLabel.left, 0.1));
          if (kind == 'cash') {
            expect(find.textContaining('Planext points'), findsNothing);
          }
          final requested = strings.serviceBookingPayment(
            ServiceBookingPaymentText.requested,
          );
          final timeline = find.byType(Planext4uTimeline);
          final eventTitle = find.descendant(
            of: timeline,
            matching: find.text(requested),
          );
          await tester.scrollUntilVisible(
            eventTitle,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          final eventTime = find.descendant(
            of: timeline,
            matching: find.textContaining('IST'),
          );
          expect(
            tester.getRect(eventTime).top,
            greaterThanOrEqualTo(tester.getRect(eventTitle).bottom),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

final class _FundingLabelBookingRemote extends _BookingRemote {
  _FundingLabelBookingRemote(this.value);
  final ServiceBooking value;
  @override
  Future<ServiceBooking> booking(String id) async => value;
}
