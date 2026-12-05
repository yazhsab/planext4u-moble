import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _id = '11111111-1111-4111-8111-111111111111';
Map<String, Object?> _json({
  String id = _id,
  String kind = 'SERVICE',
  int revision = 3,
  String status = 'START_OTP_REQUIRED',
  List<String> actions = const ['START'],
}) => {
  'id': id,
  'kind': kind,
  'revision': revision,
  'status': status,
  'title': 'Deep cleaning',
  'customer_label': 'Customer',
  'total': {'amount_minor': 20000, 'currency': 'INR'},
  'allowed_actions': actions,
  'lines': <Object?>[],
  'starts_at': '2026-11-03T10:00:00Z',
  'updated_at': '2026-11-03T09:00:00Z',
};
VendorWorkItem _item({
  String kind = 'SERVICE',
  int revision = 3,
  String status = 'START_OTP_REQUIRED',
  List<String> actions = const ['START'],
}) => VendorWorkItem.fromJson(
  _json(kind: kind, revision: revision, status: status, actions: actions),
);
const _shipment = '22222222-2222-4222-8222-222222222222';
const _approval = '33333333-3333-4333-8333-333333333333';
const _binding = '44444444-4444-4444-8444-444444444444';
const _expires = '2026-11-07T03:00:00Z';
const _boundAt = '2026-11-07T02:59:00Z';

VendorWorkItem _carrierItem({int revision = 7}) => VendorWorkItem.fromJson({
  ..._json(
    kind: 'PRODUCT',
    revision: revision,
    status: 'READY_FOR_HANDOVER',
    actions: [],
  ),
  'shipment_id': _shipment,
  'carrier_shipping': true,
});

Map<String, Object?> _handoff({
  bool bound = false,
  String approval = _approval,
  String expires = _expires,
}) => {
  'approval_id': approval,
  'expires_at': expires,
  if (bound) 'binding_id': _binding,
  if (bound) 'bound_at': _boundAt,
};

void main() {
  testWidgets('order types filter one authorized queue and exclude bookings', (
    tester,
  ) async {
    final remote = _Remote()
      ..additionalWork = [
        VendorWorkItem.fromJson({
          ..._json(id: _shipment, kind: 'PRODUCT', actions: []),
          'title': 'Grocery delivery',
        }),
        VendorWorkItem.fromJson({
          ..._json(id: _approval, kind: 'FOOD', actions: []),
          'title': 'Lunch delivery',
        }),
      ];
    final controller = VendorOperationsController(remote);
    addTearDown(controller.dispose);
    await _screen(tester, controller, orders: true);

    expect(find.text('Grocery delivery'), findsOneWidget);
    expect(find.text('Lunch delivery'), findsOneWidget);
    expect(find.text('Deep cleaning'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Food'));
    await tester.pumpAndSettle();
    expect(find.text('Grocery delivery'), findsNothing);
    expect(find.text('Lunch delivery'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Products'));
    await tester.pumpAndSettle();
    expect(find.text('Grocery delivery'), findsOneWidget);
    expect(find.text('Lunch delivery'), findsNothing);
    expect(remote.keys, isEmpty);
  });

  test('carrier BOUND response requires an actual binding receipt', () async {
    final transport = _Transport([
      _handoff(),
      {'state': 'BOUND'},
    ]);
    final api = VendorOperationsApi(_client(transport));
    final item = _carrierItem();
    final handoff = (await api.carrierHandoff(item))!;
    await expectLater(
      api.bindCarrier(item, handoff),
      throwsA(isA<ApiContractFailure>()),
    );
  });

  test(
    'carrier read rejects a changed queue before returning old data',
    () async {
      final remote = _CarrierRemote();
      final controller = VendorOperationsController(remote);
      addTearDown(controller.dispose);
      await controller.loadAll();
      final item = controller.state.work.single;
      remote.pendingRead = Completer<VendorCarrierHandoff?>();
      final result = controller.carrierHandoff(item);
      final rejected = expectLater(result, throwsStateError);
      remote.item = _carrierItem(revision: 8);
      await controller.loadAll();
      remote.pendingRead!.complete(VendorCarrierHandoff.fromJson(_handoff()));
      await rejected;
    },
  );

  test('carrier confirmation rejects a late reply after disposal', () async {
    final remote = _CarrierRemote();
    final controller = VendorOperationsController(remote);
    await controller.loadAll();
    final item = controller.state.work.single;
    final handoff = (await controller.carrierHandoff(item))!;
    remote.pendingBinding = Completer<VendorCarrierHandoff>();
    final result = controller.confirmCarrierHandoff(item, handoff);
    final rejected = expectLater(result, throwsStateError);
    controller.dispose();
    remote.pendingBinding!.complete(
      VendorCarrierHandoff.fromJson(_handoff(bound: true)),
    );
    await rejected;
    expect(controller.queueCommandBusy, isFalse);
  });

  test('carrier confirmation cannot acknowledge an unbound reply', () async {
    final remote = _CarrierRemote();
    final controller = VendorOperationsController(remote);
    addTearDown(controller.dispose);
    await controller.loadAll();
    final item = controller.state.work.single;
    final handoff = (await controller.carrierHandoff(item))!;
    remote.confirmedReply = handoff;
    await expectLater(
      controller.confirmCarrierHandoff(item, handoff),
      throwsFormatException,
    );
    expect(controller.queueCommandBusy, isFalse);
  });

  test(
    'carrier recovery preserves the exact reviewed approval expiry',
    () async {
      final remote = _CarrierRemote();
      final controller = VendorOperationsController(remote);
      addTearDown(controller.dispose);
      await controller.loadAll();
      final item = controller.state.work.single;
      final handoff = (await controller.carrierHandoff(item))!;
      remote.recoveredExpiry = '2026-11-07T04:00:00Z';
      await expectLater(
        controller.confirmCarrierHandoff(item, handoff),
        throwsA(isA<ApiTimeoutFailure>()),
      );
      expect(remote.writes, 1);
    },
  );

  test('carrier recovery cannot return old data after disposal', () async {
    final remote = _CarrierRemote();
    final controller = VendorOperationsController(remote);
    await controller.loadAll();
    final item = controller.state.work.single;
    final handoff = (await controller.carrierHandoff(item))!;
    remote.pendingRead = Completer<VendorCarrierHandoff?>();
    final result = controller.confirmCarrierHandoff(item, handoff);
    final rejected = expectLater(result, throwsA(isA<ApiTimeoutFailure>()));
    await Future<void>.delayed(Duration.zero);
    expect(remote.reads, 2);
    controller.dispose();
    remote.pendingRead!.complete(
      VendorCarrierHandoff.fromJson(_handoff(bound: true)),
    );
    await rejected;
    expect(controller.queueCommandBusy, isFalse);
  });

  test(
    'carrier API binds the exact shipment and reuses the approval command key',
    () async {
      final transport = _Transport([
        _handoff(),
        {'binding_id': _binding, 'state': 'BOUND', 'updated_at': _boundAt},
      ]);
      final api = VendorOperationsApi(_client(transport));
      final item = _carrierItem();
      final handoff = (await api.carrierHandoff(item))!;
      final read = transport.requests.single;
      expect(read.url.path, '/v1/vendor/queue/PRODUCT/$_id/carrier');
      expect(read.url.queryParameters['shipment_id'], _shipment);
      expect(read.headers['If-Match'], '"7"');
      final bound = await api.bindCarrier(item, handoff);
      expect(bound.bindingId, _binding);
      final write = transport.requests.last;
      expect(write.url.path, read.url.path);
      expect(write.headers['If-Match'], '"7"');
      expect(write.headers['Idempotency-Key'], 'carrier-$_approval');
      expect(jsonDecode(utf8.decode(write.body!)), {
        'approval_id': _approval,
        'shipment_id': _shipment,
      });
      await expectLater(api.carrierHandoff(_item()), throwsStateError);
      expect(transport.requests, hasLength(2));
    },
  );

  test(
    'carrier confirmation recovers only the same approved binding',
    () async {
      final remote = _CarrierRemote();
      final controller = VendorOperationsController(remote);
      await controller.loadAll();
      final item = controller.state.work.single;
      final first = (await controller.carrierHandoff(item))!;
      final recovered = await controller.confirmCarrierHandoff(item, first);
      expect(recovered.bindingId, _binding);
      expect(remote.reads, 2);
      expect(remote.writes, 1);
      expect(controller.queueCommandBusy, isFalse);
      remote.recoveredApproval = '55555555-5555-4555-8555-555555555555';
      await expectLater(
        controller.confirmCarrierHandoff(item, first),
        throwsA(isA<ApiTimeoutFailure>()),
      );
      remote.item = _carrierItem(revision: 8);
      await controller.loadAll();
      await expectLater(
        controller.confirmCarrierHandoff(item, first),
        throwsStateError,
      );
      expect(remote.writes, 2);
      controller.dispose();
    },
  );

  testWidgets('carrier handoff closes when the Vendor owner is replaced', (
    tester,
  ) async {
    final first = _CarrierRemote();
    final second = _CarrierRemote();
    final original = VendorOperationsController(first);
    final replacement = VendorOperationsController(second);
    try {
      await original.loadAll();
      await replacement.loadAll();
      await _screen(tester, original, orders: true);
      await tester.tap(find.text('Deep cleaning'));
      await tester.pumpAndSettle();
      final entry = find.text('Carrier shipping');
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.text('Confirm handoff'), findsOneWidget);
      await _screen(tester, replacement, orders: true);
      expect(find.text('Confirm handoff'), findsNothing);
      expect(first.writes, 0);
      expect(second.reads, 0);
      expect(second.writes, 0);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      original.dispose();
      replacement.dispose();
    }
  });

  testWidgets(
    'vendor order shows a recoverable carrier handoff at large text',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final remote = _CarrierRemote();
      final controller = VendorOperationsController(remote);
      await controller.loadAll();
      await _screen(tester, controller, orders: true);
      await tester.tap(find.text('Deep cleaning'));
      await tester.pumpAndSettle();
      final entry = find.text('Carrier shipping');
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm handoff'));
      await tester.pumpAndSettle();
      expect(find.text('Carrier handoff confirmed.'), findsOneWidget);
      expect(remote.writes, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  test('service queue decodes the accepted provider destination snapshot', () {
    final json = _json(status: 'ACCEPTED', actions: ['PROVIDER_EN_ROUTE']);
    json['service_address'] = {
      'address_id': '33333333-3333-4333-8333-333333333333',
      'revision': 2,
      'label': 'Home',
      'line1': '21 Market Road',
      'postal_code': '600001',
      'locality': 'Chennai',
      'country': 'IN',
    };
    final address = VendorWorkItem.fromJson(json).serviceAddress!;
    expect(address.addressId, '33333333-3333-4333-8333-333333333333');
    expect(address.displayLines, ['21 Market Road', 'Chennai 600001', 'IN']);
    expect(_item().serviceAddress, isNull);
  });
  test(
    'owned queue lines retain variants quantities and preparation notes',
    () {
      final json = _json(kind: 'FOOD');
      json['lines'] = [
        {
          'name': 'Vegetable meal',
          'quantity': 2,
          'variant': 'Family',
          'options': ['Extra rice'],
          'note': 'No chilli',
        },
      ];
      final line = VendorWorkItem.fromJson(json).lines.single;
      expect(line.name, 'Vegetable meal');
      expect(line.quantity, 2);
      expect(line.variant, 'Family');
      expect(line.options, ['Extra rice']);
      expect(line.note, 'No chilli');
      json['lines'] = [
        {'name': 'Invalid quantity', 'quantity': 0, 'options': <String>[]},
      ];
      expect(() => VendorWorkItem.fromJson(json), throwsFormatException);
    },
  );
  test(
    'canonical queue hides unsupported final customer/rider transitions and validates revisions',
    () {
      final item = _item(
        kind: 'PRODUCT',
        actions: ['PACKING', 'DELIVERED', 'COMPLETED'],
      );
      expect(item.allowedActions, {'PACKING'});
      expect(item.isAuthoritativeQueueItem, isTrue);
      expect(
        () => VendorWorkItem.fromJson(_json(revision: 0)),
        throwsFormatException,
      );
      expect(
        () => VendorWorkItem.fromJson(_json(kind: 'INTERNAL')),
        throwsFormatException,
      );
    },
  );
  test(
    'API loads all bounded pages and sends revisioned canonical OTP commands',
    () async {
      final transport = _Transport([
        {
          'items': [_json()],
          'next_cursor': 'scope-bound-next',
        },
        {
          'items': [
            _json(id: '22222222-2222-4222-8222-222222222222', kind: 'FOOD'),
          ],
        },
        _json(
          revision: 4,
          status: 'IN_PROGRESS',
          actions: ['COMPLETION_EVIDENCE_REQUIRED'],
        ),
      ]);
      final api = VendorOperationsApi(_client(transport));
      final queue = await api.work();
      expect(queue, hasLength(2));
      expect(
        transport.requests[1].url.queryParameters['cursor'],
        'scope-bound-next',
      );
      await api.transitionQueue(
        queue.first,
        'START',
        idempotencyKey: 'queue-start-stable-key',
        otp: '123456',
      );
      final request = transport.requests.last;
      expect(request.url.path, '/v1/vendor/queue/SERVICE/$_id/transition');
      expect(request.headers['If-Match'], '"3"');
      expect(request.headers['Idempotency-Key'], 'queue-start-stable-key');
      expect(jsonDecode(utf8.decode(request.body!)), {
        'status': 'START',
        'otp': '123456',
      });
      await expectLater(api.transitionWork(_id, 'COMPLETED'), throwsStateError);
      expect(transport.requests, hasLength(3));
    },
  );
  test(
    'queue rejects repeated cursors and duplicate authoritative references',
    () async {
      final transport = _Transport([
        {
          'items': [_json()],
          'next_cursor': 'repeat',
        },
        {
          'items': [_json()],
          'next_cursor': 'repeat',
        },
      ]);
      await expectLater(
        VendorOperationsApi(_client(transport)).work(),
        throwsFormatException,
      );
    },
  );
  test('history filter is sent on every authoritative queue page', () async {
    final transport = _Transport([
      {
        'items': [_json(status: 'COMPLETED', actions: [])],
        'next_cursor': 'history-next',
      },
      {
        'items': [
          _json(
            id: '22222222-2222-4222-8222-222222222222',
            status: 'DECLINED',
            actions: [],
          ),
        ],
      },
    ]);
    final queue = await VendorOperationsApi(
      _client(transport),
    ).queue(VendorQueueView.history);
    expect(queue.map((item) => item.status), ['COMPLETED', 'DECLINED']);
    expect(
      transport.requests.map((request) => request.url.queryParameters['view']),
      everyElement('history'),
    );
    expect(
      transport.requests.last.url.queryParameters['cursor'],
      'history-next',
    );
  });
  test(
    'switching queue views clears old rows and ignores a late history response',
    () async {
      final remote = _HistoryRemote();
      final controller = VendorOperationsController(remote);
      await controller.loadAll();
      remote.pendingViews[VendorQueueView.history] =
          Completer<List<VendorWorkItem>>();
      final history = controller.selectQueueView(VendorQueueView.history);
      expect(controller.state.queueView, VendorQueueView.history);
      expect(controller.state.queueStatus, OperationsStatus.loading);
      expect(controller.state.work, isEmpty);
      await controller.selectQueueView(VendorQueueView.active);
      remote.pendingViews[VendorQueueView.history]!.complete([
        _item(status: 'COMPLETED', actions: []),
      ]);
      await history;
      expect(controller.state.queueView, VendorQueueView.active);
      expect(controller.state.work.single.status, 'START_OTP_REQUIRED');
      expect(controller.state.queueStatus, OperationsStatus.ready);
      controller.dispose();
    },
  );
  test(
    'an old workspace refresh cannot overwrite the selected history view',
    () async {
      final remote = _HistoryRemote();
      final controller = VendorOperationsController(remote);
      await controller.loadAll();
      remote.pendingViews[VendorQueueView.active] =
          Completer<List<VendorWorkItem>>();
      final refresh = controller.loadAll();
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      await controller.selectQueueView(VendorQueueView.history);
      remote.pendingViews[VendorQueueView.active]!.complete([_item()]);
      await refresh;
      expect(controller.state.queueView, VendorQueueView.history);
      expect(controller.state.work.single.status, 'COMPLETED');
      controller.dispose();
    },
  );
  testWidgets(
    'history is shared across orders and bookings and retry never shows active rows as history',
    (tester) async {
      final remote = _HistoryRemote()..historyOffline = true;
      final controller = VendorOperationsController(remote);
      await controller.loadAll();
      await _screen(tester, controller);
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(controller.state.queueView, VendorQueueView.history);
      expect(controller.state.work, isEmpty);
      expect(find.text('History unavailable'), findsOneWidget);
      remote.historyOffline = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(controller.state.work.single.status, 'COMPLETED');
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      await _screen(tester, controller, orders: true);
      expect(controller.state.queueView, VendorQueueView.history);
      expect(find.text('No Orders history'), findsOneWidget);
      await tester.tap(find.text('Active'));
      await tester.pumpAndSettle();
      expect(controller.state.queueView, VendorQueueView.active);
      expect(remote.views, [
        VendorQueueView.active,
        VendorQueueView.history,
        VendorQueueView.history,
        VendorQueueView.active,
      ]);
      expect(remote.legacyWrites, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
  test(
    'ambiguous command retries keep the key; stale revisions refresh without a legacy write',
    () async {
      final remote = _Remote()..failure = 'offline';
      final controller = VendorOperationsController(remote);
      await controller.loadAll();
      final item = controller.state.work.single;
      await controller.transitionWork(item, 'START', otp: '123456');
      expect(controller.state.status, OperationsStatus.offline);
      remote.failure = '';
      await controller.transitionWork(item, 'START', otp: '123456');
      expect(remote.keys[0], remote.keys[1]);
      expect(remote.legacyWrites, 0);
      expect(controller.state.work.single.revision, 4);
      remote.failure = 'conflict';
      remote.item = _item(
        revision: 7,
        status: 'COMPLETION_EVIDENCE_REQUIRED',
        actions: ['COMPLETE_WITH_EVIDENCE'],
      );
      await controller.transitionWork(
        controller.state.work.single,
        'COMPLETION_EVIDENCE_REQUIRED',
      );
      expect(controller.state.status, OperationsStatus.failure);
      expect(controller.state.work.single.revision, 7);
      expect(remote.legacyWrites, 0);
      controller.dispose();
    },
  );
  test(
    'concurrent taps submit once and completion failure after sign-out is safe',
    () async {
      final remote = _Remote()..pending = Completer<void>();
      final controller = VendorOperationsController(remote);
      await controller.loadAll();
      final first = controller.transitionWork(
        controller.state.work.single,
        'START',
        otp: '123456',
      );
      await controller.transitionWork(
        controller.state.work.single,
        'START',
        otp: '123456',
      );
      expect(remote.keys, hasLength(1));
      controller.dispose();
      remote.pending!.complete();
      await first;
    },
  );
  test(
    'large active queue fails explicitly instead of dropping further pages',
    () async {
      final transport = _Transport([
        for (var page = 0; page < 5; page++)
          {
            'items': [
              for (var index = 0; index < 100; index++)
                _json(
                  id: '11111111-1111-4111-8111-${(page * 100 + index).toRadixString(16).padLeft(12, '0')}',
                ),
            ],
            'next_cursor': 'page-${page + 1}',
          },
      ]);
      await expectLater(
        VendorOperationsApi(_client(transport)).work(),
        throwsA(isA<VendorQueueLimitException>()),
      );
      expect(transport.requests, hasLength(5));
    },
  );
  testWidgets('authoritative booking queue and OTP fit at 200 percent text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = VendorOperationsController(_Remote());
    await controller.loadAll();
    await _screen(tester, controller);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start with OTP').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
  testWidgets(
    'service start requires the customer OTP and cancel submits nothing',
    (tester) async {
      final remote = _Remote();
      final controller = VendorOperationsController(remote);
      await controller.loadAll();
      await _screen(tester, controller);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start with OTP').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(remote.keys, isEmpty);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start with OTP').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('vendor-service-start-otp')),
        '12',
      );
      await tester.tap(find.byKey(const ValueKey('vendor-queue-confirm')));
      await tester.pumpAndSettle();
      expect(remote.keys, isEmpty);
      await tester.enterText(
        find.byKey(const ValueKey('vendor-service-start-otp')),
        '123456',
      );
      await tester.tap(find.byKey(const ValueKey('vendor-queue-confirm')));
      await tester.pumpAndSettle();
      expect(remote.otp, '123456');
      expect(remote.keys, hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
  testWidgets(
    'booking photo capture is required and a successful upload resumes after command failure',
    (tester) async {
      final remote = _Remote()
        ..item = _item(
          status: 'COMPLETION_EVIDENCE_REQUIRED',
          actions: ['COMPLETE_WITH_EVIDENCE'],
        )
        ..failure = 'offline';
      final controller = VendorOperationsController(remote);
      await controller.loadAll();
      var captures = 0;
      await _screen(
        tester,
        controller,
        capture: (_) async {
          captures++;
          return '33333333-3333-4333-8333-333333333333';
        },
      );
      Future<void> complete() async {
        await tester.tap(find.byType(PopupMenuButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Upload completion photo').last);
        await tester.pumpAndSettle();
      }

      await complete();
      expect(captures, 1);
      expect(remote.photo, '33333333-3333-4333-8333-333333333333');
      remote.failure = '';
      await complete();
      expect(captures, 1);
      expect(remote.keys[0], remote.keys[1]);
      expect(remote.legacyWrites, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}

Future<void> _screen(
  WidgetTester tester,
  VendorOperationsController controller, {
  VendorServiceEvidenceCapture? capture,
  bool orders = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: VendorOperationsView(
          controller: controller,
          serviceEvidenceCapture: capture,
          destination: orders
              ? const RoleDestination(
                  id: 'orders',
                  label: 'Orders',
                  icon: Icons.shopping_bag,
                  capability: RoleCapability.vendorOrders,
                )
              : const RoleDestination(
                  id: 'bookings',
                  label: 'Bookings',
                  icon: Icons.calendar_month,
                  capability: RoleCapability.vendorBookings,
                ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

ApiClient _client(_Transport transport) => ApiClient(
  baseUrl: Uri.parse('https://api.example.test'),
  transport: transport,
  authSession: const _Auth(),
  retryBudget: const ApiRetryBudget(maxAttempts: 1),
);

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'vendor-token';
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

final class _Remote implements VendorOperationsRemote, VendorQueueRemote {
  VendorWorkItem item = _item();
  List<VendorWorkItem> additionalWork = const [];
  String failure = '';
  Completer<void>? pending;
  final keys = <String>[];
  int legacyWrites = 0;
  String otp = '', photo = '';
  @override
  Future<VendorApplication> application() async => const VendorApplication(
    id: 'vendor',
    revision: 1,
    status: 'APPROVED',
    businessName: 'Verified Vendor',
    documents: [],
    zoneCount: 1,
    bankStatus: 'VERIFIED',
    verified: true,
    allowedActions: {},
  );
  @override
  Future<Map<String, Object?>> dashboard() async => {};
  @override
  Future<List<VendorCatalogItem>> catalog() async => [];
  @override
  Future<List<VendorWorkItem>> work() async => [item, ...additionalWork];
  @override
  Future<VendorWorkItem> transitionWork(String id, String status) async {
    legacyWrites++;
    throw StateError('legacy must not run');
  }

  @override
  Future<VendorWorkItem> transitionQueue(
    VendorWorkItem value,
    String status, {
    required String idempotencyKey,
    String reason = '',
    String otp = '',
    String photoAssetId = '',
  }) async {
    keys.add(idempotencyKey);
    this.otp = otp;
    photo = photoAssetId;
    await pending?.future;
    if (failure == 'offline') {
      throw const ApiTransportFailure(correlationId: 'vendor-offline');
    }
    if (failure == 'conflict') {
      throw const ApiConflictFailure(
        code: 'REVISION_CONFLICT',
        message: 'Changed',
        correlationId: 'vendor-conflict',
        retryable: false,
        statusCode: 409,
      );
    }
    return item = _item(
      revision: value.revision + 1,
      status: 'IN_PROGRESS',
      actions: ['COMPLETION_EVIDENCE_REQUIRED'],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _HistoryRemote extends _Remote implements VendorQueueHistoryRemote {
  final views = <VendorQueueView>[];
  final pendingViews = <VendorQueueView, Completer<List<VendorWorkItem>>>{};
  bool historyOffline = false;
  @override
  Future<List<VendorWorkItem>> queue(VendorQueueView view) async {
    views.add(view);
    final pending = pendingViews[view];
    if (pending != null) return pending.future;
    if (view == VendorQueueView.history) {
      if (historyOffline) {
        throw const ApiTransportFailure(correlationId: 'history-offline');
      }
      return [_item(status: 'COMPLETED', actions: [])];
    }
    return work();
  }
}

final class _CarrierRemote extends _Remote
    implements VendorCarrierHandoffRemote {
  _CarrierRemote() {
    item = _carrierItem();
  }

  int reads = 0, writes = 0;
  String recoveredApproval = _approval;
  String recoveredExpiry = _expires;
  Completer<VendorCarrierHandoff?>? pendingRead;
  Completer<VendorCarrierHandoff>? pendingBinding;
  VendorCarrierHandoff? confirmedReply;

  @override
  Future<VendorCarrierHandoff?> carrierHandoff(VendorWorkItem item) async {
    reads++;
    if (pendingRead != null) return pendingRead!.future;
    return VendorCarrierHandoff.fromJson(
      _handoff(
        bound: writes > 0,
        approval: recoveredApproval,
        expires: recoveredExpiry,
      ),
    );
  }

  @override
  Future<VendorCarrierHandoff> bindCarrier(
    VendorWorkItem item,
    VendorCarrierHandoff handoff,
  ) async {
    writes++;
    if (pendingBinding != null) return pendingBinding!.future;
    if (confirmedReply != null) return confirmedReply!;
    throw const ApiTimeoutFailure(correlationId: 'carrier-lost-response');
  }
}
