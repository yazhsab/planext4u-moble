import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const orderId = '11111111-1111-4111-8111-111111111111';
const shipmentA = '22222222-2222-4222-8222-222222222222';
const shipmentB = '33333333-3333-4333-8333-333333333333';

Map<String, Object?> _shipment(String id, String vendor, String status) => {
  'id': id,
  'vendor_id': vendor,
  'revision': 3,
  'status': status,
  'lines': [
    {
      'variant_id': 'variant-$vendor',
      'vendor_id': vendor,
      'item_name': vendor == 'merchant-a' ? 'Rice' : 'Soap',
      'variant_name': 'Standard',
      'quantity': 2,
      'line_total': {'amount_minor': 1000, 'currency': 'INR'},
    },
  ],
  'total': {'amount_minor': 1000, 'currency': 'INR'},
  'amount_due': {'amount_minor': 950, 'currency': 'INR'},
  'wallet_applied': {'amount_minor': 50, 'currency': 'INR'},
  'allowed_actions': status == 'DELIVERED' ? ['CONFIRM_DELIVERY'] : [],
  'timeline': [
    {
      'status': status,
      'actor': 'PLATFORM',
      'created_at': '2026-11-04T10:00:00Z',
    },
  ],
  if (status == 'DELIVERED')
    'proof': {'policy_version': 'pod-v1', 'otp_verified': true},
  'created_at': '2026-11-04T10:00:00Z',
  'updated_at': '2026-11-04T10:00:00Z',
};

Map<String, Object?> _order() {
  var root = Directory.current;
  while (!File(
    '${root.path}/packages/api_client/contracts/order.fixture.json',
  ).existsSync()) {
    if (root.parent.path == root.path) throw StateError('Workspace not found.');
    root = root.parent;
  }
  final json =
      jsonDecode(
            File(
              '${root.path}/packages/api_client/contracts/order.fixture.json',
            ).readAsStringSync(),
          )
          as Map<String, Object?>;
  json['id'] = orderId;
  json['status'] = 'PLACED';
  json['shipments'] = [
    _shipment(shipmentA, 'merchant-a', 'DELIVERED'),
    _shipment(shipmentB, 'merchant-b', 'PLACED'),
  ];
  json['proof'] = {
    'policy_version': 'aggregate-must-not-display',
    'otp_verified': true,
  };
  return json;
}

Map<String, Object?> _conversation(
  String shipment, {
  String body = 'Shipment-private update',
}) => {
  'id': 'conversation-$shipment',
  'order_id': orderId,
  'shipment_id': shipment,
  'expires_at': DateTime.now()
      .toUtc()
      .add(const Duration(hours: 1))
      .toIso8601String(),
  'blocked': false,
  'messages': [
    {
      'id': 'message-$shipment',
      'sender_id': 'sender',
      'body': body,
      'redacted': false,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    },
  ],
};

Map<String, Object?> _tracking(String shipment, {bool stale = false}) => {
  'order_id': orderId,
  'shipment_id': shipment,
  'delivery_id': 'delivery-$shipment',
  'status': 'ASSIGNED',
  'updated_at': DateTime.now().toUtc().toIso8601String(),
  'location': {
    'point': {'latitude': 13.0827, 'longitude': 80.2707},
    'accuracy_m': 8,
    'captured_at': DateTime.now()
        .toUtc()
        .subtract(Duration(minutes: stale ? 3 : 0))
        .toIso8601String(),
  },
};

void main() {
  test('mixed shipment states and proof remain independent and owned', () {
    final order = CustomerOrder.fromJson(_order());
    expect(order.status, 'PLACED');
    expect(order.shipments.map((value) => value.status), [
      'DELIVERED',
      'PLACED',
    ]);
    expect(order.shipments.first.proof?.otpVerified, isTrue);
    expect(order.shipments.last.proof, isNull);
    expect(order.shipments.first.lines.single.itemName, 'Rice');
    expect(order.shipments.last.lines.single.itemName, 'Soap');
    final invalid = _shipment(shipmentA, 'merchant-a', 'PLACED');
    (invalid['lines'] as List).single['vendor_id'] = 'merchant-b';
    expect(
      () => CustomerOrderShipment.fromJson(invalid),
      throwsFormatException,
    );
    final duplicate = _order()
      ..['shipments'] = [
        _shipment(shipmentA, 'merchant-a', 'PLACED'),
        _shipment(shipmentA, 'merchant-b', 'PLACED'),
      ];
    expect(() => CustomerOrder.fromJson(duplicate), throwsFormatException);
  });

  test(
    'tracking refuses invalid coordinates and does not treat stale data as live',
    () {
      expect(
        ShipmentTracking.fromJson(
          _tracking(shipmentA, stale: true),
        ).location!.freshAt(DateTime.now()),
        isFalse,
      );
      final invalid = _tracking(shipmentA);
      ((invalid['location'] as Map)['point'] as Map)['latitude'] = 130.0;
      expect(() => ShipmentTracking.fromJson(invalid), throwsFormatException);
    },
  );

  test(
    'customer API binds tracking, chat and confirmation to the exact shipment',
    () async {
      final transport = _Transport([
        _tracking(shipmentA),
        _conversation(shipmentA),
        _order(),
        _tracking(shipmentB),
      ]);
      final remote = TransactionApi(_client(transport));
      await remote.shipmentTracking(orderId, shipmentA);
      await remote.shipmentConversation(orderId, shipmentA);
      await remote.confirmShipment(
        orderId,
        CustomerOrder.fromJson(_order()).shipments.first,
        idempotencyKey: 'shipment-confirm-stable01',
      );
      expect(
        transport.requests[0].url.path,
        '/v1/orders/$orderId/shipments/$shipmentA/tracking',
      );
      expect(
        transport.requests[1].url.path,
        '/v1/orders/$orderId/shipments/$shipmentA/conversation',
      );
      expect(transport.requests[2].headers['If-Match'], '"3"');
      expect(
        transport.requests[2].headers['Idempotency-Key'],
        'shipment-confirm-stable01',
      );
      await expectLater(
        remote.shipmentTracking(orderId, shipmentA),
        throwsFormatException,
      );
    },
  );

  test(
    'vendor commands include shipment identity and reject a switched response',
    () async {
      Map<String, Object?> queue(String shipment, int revision) => {
        'id': orderId,
        'kind': 'PRODUCT',
        'shipment_id': shipment,
        'revision': revision,
        'status': 'PLACED',
        'title': 'Owned shipment',
        'customer_label': 'Customer',
        'total': {'amount_minor': 1000, 'currency': 'INR'},
        'allowed_actions': ['ACCEPTED'],
        'lines': [],
        'updated_at': '2026-11-04T10:00:00Z',
      };
      final transport = _Transport([queue(shipmentB, 4)]);
      final api = VendorOperationsApi(_client(transport));
      await expectLater(
        api.transitionQueue(
          VendorWorkItem.fromJson(queue(shipmentA, 3)),
          'ACCEPTED',
          idempotencyKey: 'vendor-shipment-command01',
        ),
        throwsFormatException,
      );
      expect(jsonDecode(utf8.decode(transport.requests.single.body!)), {
        'status': 'ACCEPTED',
        'shipment_id': shipmentA,
      });
    },
  );

  test(
    'rider chat never falls back to order-wide chat for a shipment task',
    () async {
      final remote = _RiderRemote();
      final controller = RiderOperationsController(remote);
      await controller.openChat(orderId, shipmentId: shipmentA);
      expect(remote.legacyCalls, 0);
      expect(controller.state.conversation?.shipmentId, shipmentA);
      remote.sendFailure = true;
      await controller.sendMessage('Same update');
      remote.sendFailure = false;
      await controller.sendMessage('Same update');
      expect(remote.keys[0], remote.keys[1]);
      controller.dispose();
    },
  );

  test('late rider chat cannot replace the newly selected shipment', () async {
    final remote = _RiderRemote()..pendingA = Completer<OrderConversation>();
    final controller = RiderOperationsController(remote);
    final first = controller.openChat(orderId, shipmentId: shipmentA);
    await controller.openChat(orderId, shipmentId: shipmentB);
    remote.pendingA!.complete(
      OrderConversation.fromJson(
        _conversation(shipmentA, body: 'Other shipment message'),
      ),
    );
    await first;
    expect(controller.state.conversation?.shipmentId, shipmentB);
    expect(
      controller.state.conversation?.messages.single.body,
      'Shipment-private update',
    );
    controller.dispose();
  });

  testWidgets(
    'mixed order shows each shipment and suppresses aggregate delivery proof',
    (tester) async {
      final controller = TransactionController(remote: _CustomerRemote());
      await tester.pumpWidget(
        MaterialApp(
          home: OrderDetailScreen(
            order: CustomerOrder.fromJson(_order()),
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Shipment 1 • DELIVERED'), findsOneWidget);
      expect(find.textContaining('Shipment 2 • PLACED'), findsOneWidget);
      expect(find.text('Proof of delivery verified'), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('customer-shipment-$shipmentA')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Shipment delivery evidence verified'), findsOneWidget);
      expect(find.text('Confirm this shipment delivery'), findsOneWidget);
      expect(find.textContaining('Shipment $shipmentB'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets(
    'verified carrier evidence belongs to the exact shipment without rider polling',
    (tester) async {
      final json = _order();
      final first =
          _shipment(shipmentA, 'merchant-a', 'DELIVERED_PENDING_CONFIRMATION')
            ..['allowed_actions'] = ['CONFIRM_DELIVERY']
            ..['timeline'] = [
              {
                'status': 'DELIVERED_PENDING_CONFIRMATION',
                'actor': 'CARRIER',
                'reason': 'Carrier delivery evidence verified',
                'created_at': '2026-11-04T10:00:00Z',
              },
            ];
      (json['shipments'] as List)[0] = first;
      final order = CustomerOrder.fromJson(json);
      final remote = _CustomerRemote()..orderRecord = order;
      final controller = TransactionController(remote: remote);
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: OrderDetailScreen(order: order, controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Carrier delivery verified'), findsNothing);
        await tester.tap(
          find.byKey(const ValueKey('customer-shipment-$shipmentA')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Carrier delivery verified'), findsOneWidget);
        expect(find.text('Confirm this shipment delivery'), findsOneWidget);
        expect(find.byType(ShipmentConversationScreen), findsNothing);
        expect(remote.trackingReads, 0);
        expect(remote.chatReads, 0);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('customer-shipment-$shipmentB')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Carrier delivery verified'), findsNothing);
        expect(remote.trackingReads, 1);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    },
  );

  testWidgets(
    'shipment view hides stale locations and stops polling on background',
    (tester) async {
      final remote = _CustomerRemote()..stale = true;
      final controller = TransactionController(remote: remote);
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerShipmentScreen(
            orderId: orderId,
            shipment: CustomerOrder.fromJson(_order()).shipments.first,
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('A fresh rider location is not currently available.'),
        findsOneWidget,
      );
      expect(find.textContaining('13.08270'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      final reads = remote.trackingReads;
      await tester.pump(const Duration(seconds: 30));
      expect(remote.trackingReads, reads);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets(
    'vendor shipment chat retry reuses command key and retains the unsent body',
    (tester) async {
      var fail = true;
      final keys = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: ShipmentConversationScreen(
            orderId: orderId,
            shipmentId: shipmentA,
            load: () async =>
                OrderConversation.fromJson(_conversation(shipmentA)),
            send: (conversation, body, key) async {
              keys.add(key);
              if (fail) throw StateError('ambiguous transport');
              return ChatMessageRecord(
                id: 'new-message',
                senderId: 'vendor',
                body: body,
                redacted: false,
                createdAt: DateTime.now().toUtc(),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('vendor-shipment-chat-message')),
        'Packing now',
      );
      await tester.tap(find.text('Send shipment message'));
      await tester.pumpAndSettle();
      expect(find.text('Packing now'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Send shipment message'));
      await tester.pumpAndSettle();
      expect(keys[0], keys[1]);
      expect(find.text('Packing now'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final replaceAccount in [false, true]) {
    testWidgets('shipment chat discards a late reply after replacing the '
        '${replaceAccount ? 'account' : 'shipment'}', (tester) async {
      final lateReply = Completer<ChatMessageRecord>();
      final firstOwner = Object();
      final nextOwner = replaceAccount ? Object() : firstOwner;
      final nextShipment = replaceAccount ? shipmentA : shipmentB;
      final field = find.byType(TextField);
      Widget host(String shipment, Object owner, String history) => MaterialApp(
        home: ShipmentConversationScreen(
          orderId: orderId,
          shipmentId: shipment,
          scope: owner,
          load: () async => OrderConversation.fromJson(
            _conversation(shipment, body: history),
          ),
          send: (_, _, _) => lateReply.future,
        ),
      );

      try {
        await tester.pumpWidget(host(shipmentA, firstOwner, 'First history'));
        await tester.pumpAndSettle();
        expect(find.text('First history'), findsOneWidget);
        await tester.enterText(field, 'Old account draft');
        await tester.tap(find.text('Send shipment message'));
        await tester.pump();
        expect(find.text('Sending…'), findsOneWidget);

        await tester.pumpWidget(host(nextShipment, nextOwner, 'New history'));
        await tester.pumpAndSettle();
        expect(find.text('First history'), findsNothing);
        expect(find.text('New history'), findsOneWidget);
        final draft = tester.widget<TextField>(field).controller!;
        expect(draft.text, isEmpty);
        await tester.enterText(field, 'New draft');

        lateReply.complete(_message('Old account draft'));
        await tester.pumpAndSettle();
        expect(draft.text, 'New draft');
        expect(find.text('Old account draft'), findsNothing);
        expect(find.text('New history'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }

  for (final confirmed in [true, false]) {
    testWidgets(
      'shipment chat ${confirmed ? 'settles a confirmed send' : 'keeps an uncertain send retryable'} after resume',
      (tester) async {
        final response = Completer<ChatMessageRecord>();
        final keys = <String>[];
        final field = find.byType(TextField);
        final body = 'Packing now';
        var reads = 0;
        var delivered = false;
        final message = _message(body);
        final binding = tester.binding;
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: ShipmentConversationScreen(
                orderId: orderId,
                shipmentId: shipmentA,
                load: () async {
                  reads++;
                  return OrderConversation.fromJson(
                    _conversation(
                      shipmentA,
                      body: delivered ? body : 'Earlier history',
                    ),
                  );
                },
                send: (_, text, key) async {
                  expect(text, body);
                  keys.add(key);
                  return keys.length == 1 ? response.future : message;
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Earlier history'), findsOneWidget);
          await tester.enterText(field, body);
          await tester.tap(find.text('Send shipment message'));
          await tester.pump();
          for (final state in [
            AppLifecycleState.inactive,
            AppLifecycleState.hidden,
            AppLifecycleState.paused,
          ]) {
            binding.handleAppLifecycleStateChanged(state);
          }
          await tester.pump();
          expect(find.text('Earlier history'), findsNothing);
          expect(field, findsNothing);
          for (final state in [
            AppLifecycleState.hidden,
            AppLifecycleState.inactive,
            AppLifecycleState.resumed,
          ]) {
            binding.handleAppLifecycleStateChanged(state);
          }
          if (confirmed) {
            delivered = true;
            response.complete(message);
          } else {
            response.completeError(StateError('Lost response'));
          }
          await tester.pumpAndSettle();
          expect(reads, 2);
          final draft = tester.widget<TextField>(field).controller!;
          expect(draft.text, confirmed ? isEmpty : body);
          if (!confirmed) {
            expect(
              find.text('Delivery is unconfirmed. Retry the same message.'),
              findsOneWidget,
            );
            await tester.tap(find.text('Send shipment message'));
            await tester.pumpAndSettle();
            expect(keys, [keys.first, keys.first]);
            expect(draft.text, isEmpty);
          }
          expect(find.text(body), findsOneWidget);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );
  }

  testWidgets(
    'customer shipment retry survives scrolling away from the embedded chat',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 440));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final remote = _CustomerRemote()..sendFailure = true;
      final controller = TransactionController(remote: remote);
      addTearDown(controller.dispose);
      final list = find.byType(Scrollable).first;
      final send = find.text('Send shipment message');
      final field = find.byKey(const ValueKey('shipment-chat-message'));
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: CustomerShipmentScreen(
              orderId: orderId,
              shipment: CustomerOrder.fromJson(_order()).shipments.first,
              controller: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(send, 200, scrollable: list);
        await tester.enterText(field, 'Please leave it at the gate');
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(remote.keys, hasLength(1));
        await tester.drag(list, const Offset(0, 1500));
        await tester.pumpAndSettle();
        expect(find.text('Shipment $shipmentA').hitTestable(), findsOneWidget);
        expect(field.hitTestable(), findsNothing);

        await tester.scrollUntilVisible(send, 200, scrollable: list);
        await tester.pumpAndSettle();
        final draft = tester.widget<TextField>(field).controller!;
        expect(draft.text, 'Please leave it at the gate');
        final pendingOrder = remote.pendingOrder = Completer<CustomerOrder>();
        final binding = tester.binding;
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          binding.handleAppLifecycleStateChanged(state);
          await tester.pump();
        }
        pendingOrder.complete(CustomerOrder.fromJson(_order()));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          send.hitTestable(),
          200,
          scrollable: list,
        );
        expect(tester.widget<TextField>(field).controller, same(draft));
        expect(draft.text, 'Please leave it at the gate');
        expect(
          find.text('Delivery is unconfirmed. Retry the same message.'),
          findsOneWidget,
        );
        remote.sendFailure = false;
        await tester.tap(send.hitTestable());
        await tester.pumpAndSettle();
        expect(remote.keys, [remote.keys.first, remote.keys.first]);
        expect(draft.text, isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets('shipment chat rejects oversized UTF-8 drafts before sending', (
    tester,
  ) async {
    final sends = <String>[];
    final field = find.byType(TextField);
    final send = find.widgetWithText(FilledButton, 'Send shipment message');
    final tooLong = '${'அ' * 333}ab';
    final exactLimit = '${'அ' * 333}a';
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: ShipmentConversationScreen(
            orderId: orderId,
            shipmentId: shipmentA,
            load: () async =>
                OrderConversation.fromJson(_conversation(shipmentA)),
            send: (_, body, _) async {
              sends.add(body);
              return _message(body);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(field, tooLong);
      await tester.pumpAndSettle();
      expect(find.text('Shorten this message to send it.'), findsOneWidget);
      expect(tester.widget<FilledButton>(send).onPressed, isNull);
      expect(tester.widget<TextField>(field).controller!.text, tooLong);
      expect(sends, isEmpty);

      await tester.enterText(field, exactLimit);
      await tester.pumpAndSettle();
      expect(find.text('Shorten this message to send it.'), findsNothing);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(sends, [exactLimit]);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'Tamil shipment chat composer stays reachable in a narrow keyboard viewport',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 460));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      try {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ta'),
            supportedLocales: Planext4uLocalizations.supportedLocales,
            localizationsDelegates:
                Planext4uLocalizations.localizationsDelegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(2),
                viewInsets: const EdgeInsets.only(bottom: 210),
              ),
              child: child!,
            ),
            home: ShipmentConversationScreen(
              orderId: orderId,
              shipmentId: shipmentA,
              load: () async =>
                  OrderConversation.fromJson(_conversation(shipmentA)),
              send: (_, body, _) async => _message(body),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('சரக்கு உரையாடல்'), findsOneWidget);
        final field = find.byType(TextField);
        final chatScroll = find
            .descendant(
              of: find.byKey(const ValueKey('shipment-chat-scroll')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          field.hitTestable(),
          100,
          scrollable: chatScroll,
        );
        expect(find.text('இந்தச் சரக்கிற்கான செய்தி'), findsOneWidget);
        await tester.enterText(field, 'வருகிறேன்');
        await tester.pumpAndSettle();
        final send = find.text('சரக்குச் செய்தியை அனுப்பவும்');
        await tester.scrollUntilVisible(
          send.hitTestable(),
          80,
          scrollable: chatScroll,
        );
        await tester.pumpAndSettle();
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(field).controller!.text, isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}

ChatMessageRecord _message(String body) => ChatMessageRecord(
  id: 'new-message',
  senderId: 'synthetic-participant',
  body: body,
  redacted: false,
  createdAt: DateTime.now().toUtc(),
);

final class _CustomerRemote
    implements TransactionRemote, TransactionShipmentRemote {
  bool stale = false;
  bool sendFailure = false;
  CustomerOrder? orderRecord;
  Completer<CustomerOrder>? pendingOrder;
  int trackingReads = 0;
  int chatReads = 0;
  final keys = <String>[];
  @override
  Future<CustomerOrder> order(String id) async =>
      pendingOrder?.future ?? orderRecord ?? CustomerOrder.fromJson(_order());
  @override
  Future<ShipmentTracking> shipmentTracking(
    String order,
    String shipment,
  ) async {
    trackingReads++;
    return ShipmentTracking.fromJson(_tracking(shipment, stale: stale));
  }

  @override
  Future<OrderConversation> shipmentConversation(
    String order,
    String shipment,
  ) async {
    chatReads++;
    return OrderConversation.fromJson(_conversation(shipment));
  }

  @override
  Future<ChatMessageRecord> sendShipmentMessage(
    String conversation,
    String body, {
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    if (sendFailure) throw StateError('Lost response');
    return _message(body);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _RiderRemote
    implements RiderOperationsRemote, RiderShipmentChatRemote {
  int legacyCalls = 0;
  bool sendFailure = false;
  Completer<OrderConversation>? pendingA;
  final keys = <String>[];
  @override
  Future<OrderConversation> conversation(String id) async {
    legacyCalls++;
    throw StateError('unsafe aggregate chat');
  }

  @override
  Future<OrderConversation> shipmentConversation(
    String order,
    String shipment,
  ) async {
    if (shipment == shipmentA && pendingA != null) return pendingA!.future;
    return OrderConversation.fromJson(_conversation(shipment));
  }

  @override
  Future<ChatMessageRecord> sendShipmentMessage(
    String id,
    String body, {
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    if (sendFailure) throw StateError('ambiguous transport');
    return ChatMessageRecord(
      id: 'new',
      senderId: 'rider',
      body: body,
      redacted: false,
      createdAt: DateTime.now().toUtc(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
