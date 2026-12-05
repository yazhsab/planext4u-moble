import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _requestId = 'emergency-fixture-001';
const _body = 'I am at the south entrance.';
const _unconfirmed =
    'Delivery is unconfirmed. Retry this exact update when connected.';
const _confirmed = 'Emergency update sent.';
const _messageField = ValueKey('emergency-message-body');
const _sendButton = ValueKey('send-emergency-message');

void main() {
  testWidgets(
    'lost acknowledgement and failed refresh preserve the exact emergency update',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 600);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final transport = _EmergencyTransport();
      final controller = _controller(transport);
      addTearDown(controller.dispose);
      await tester.pumpWidget(_screen(controller));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(_messageField), '  $_body  ');
      final submit = tester.widget<IconButton>(find.byKey(_sendButton));
      submit.onPressed!();
      submit.onPressed!();
      await tester.pump();
      expect(transport.posts, hasLength(1));
      final initial = transport.posts.single;
      expect(initial.request.url.path, _path(_requestId));
      expect(initial.request.headers['Authorization'], 'Bearer customer-token');
      final key = initial.request.headers['Idempotency-Key']!;
      expect(IdempotencyKey.isValid(key), isTrue);
      expect(jsonDecode(utf8.decode(initial.request.body!)), {'body': _body});
      expect(
        tester.widget<IconButton>(find.byKey(_sendButton)).onPressed,
        isNull,
      );

      final receipt = _receipt(_requestId);
      transport.items = [receipt];
      initial.reply.completeError(const TransportTimeoutException());
      await tester.pumpAndSettle();
      expect(find.text(_unconfirmed), findsOneWidget);
      expect(_field(tester).controller!.text, '  $_body  ');
      expect(_field(tester).readOnly, isTrue);

      transport.failNextRead = true;
      await tester.tap(find.byTooltip('Refresh responder updates'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Responder updates could not be loaded'),
        findsOneWidget,
      );
      expect(_field(tester).controller!.text, '  $_body  ');
      expect(find.text(_unconfirmed), findsOneWidget);
      await tester.tap(find.byTooltip('Refresh responder updates'));
      await tester.pumpAndSettle();
      expect(_field(tester).controller!.text, '  $_body  ');
      expect(transport.posts, hasLength(1));
      expect(
        transport.reads.map((read) => read.url.path),
        everyElement(_path(_requestId)),
      );

      await tester.tap(find.byTooltip('Retry emergency update'));
      await tester.pump();
      expect(transport.posts, hasLength(2));
      final retry = transport.posts.last;
      expect(retry.request.url, initial.request.url);
      expect(retry.request.headers['Idempotency-Key'], key);
      expect(retry.request.body, initial.request.body);
      retry.reply.complete(_json(201, receipt));
      await tester.pumpAndSettle();
      expect(find.text(_confirmed), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(_body),
        120,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text(_body), findsOneWidget);
      expect(_field(tester).controller!.text, isEmpty);
      expect(_field(tester).readOnly, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('leaving the chat cancels its in-flight send', (tester) async {
    final transport = _EmergencyTransport();
    final controller = _controller(transport);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_screen(controller));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(_messageField), _body);
    await tester.tap(find.byKey(_sendButton));
    await tester.pump();
    final initial = transport.posts.single;

    await tester.pumpWidget(const MaterialApp(home: Text('Another screen')));
    await tester.pumpAndSettle();
    expect(initial.cancellation.isCancelled, isTrue);
    initial.reply.complete(_json(201, _receipt(_requestId)));
    await tester.pumpAndSettle();
    expect(find.text('Another screen'), findsOneWidget);
    expect(find.text(_confirmed), findsNothing);
    expect(transport.posts, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a different request never reuses a pending update', (
    tester,
  ) async {
    const other = 'emergency-fixture-002';
    final transport = _EmergencyTransport();
    final controller = _controller(transport);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_screen(controller));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(_messageField), _body);
    await tester.tap(find.byKey(_sendButton));
    await tester.pump();
    final initial = transport.posts.single;

    await tester.pumpWidget(_screen(controller, id: other));
    await tester.pumpAndSettle();
    expect(initial.cancellation.isCancelled, isTrue);
    expect(_field(tester).controller!.text, isEmpty);
    initial.reply.complete(_json(201, _receipt(_requestId)));
    await tester.pumpAndSettle();
    expect(find.text(_body), findsNothing);
    expect(find.text(_confirmed), findsNothing);
    await tester.enterText(find.byKey(_messageField), _body);
    await tester.tap(find.byKey(_sendButton));
    await tester.pump();
    final current = transport.posts.last;
    expect(current.request.url.path, _path(other));
    expect(
      current.request.headers['Idempotency-Key'],
      isNot(initial.request.headers['Idempotency-Key']),
    );
    current.reply.complete(_json(201, _receipt(other)));
    await tester.pumpAndSettle();
    expect(find.text(_confirmed), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('disposed controller rejects late and subsequent requests', () async {
    final transport = _EmergencyTransport();
    final controller = _controller(transport);
    final key = IdempotencyKey.generate();
    final sending = controller.sendEmergencyMessage(
      _requestId,
      _body,
      idempotencyKey: key,
    );
    final denied = expectLater(sending, throwsStateError);
    await Future<void>.delayed(Duration.zero);
    final initial = transport.posts.single;
    controller.dispose();
    initial.reply.complete(_json(201, _receipt(_requestId)));
    await denied;
    await expectLater(
      controller.sendEmergencyMessage(_requestId, _body, idempotencyKey: key),
      throwsStateError,
    );
    await expectLater(
      controller.emergencyMessages(_requestId),
      throwsStateError,
    );
    expect(transport.posts, hasLength(1));
    expect(transport.reads, isEmpty);
  });

  test(
    'controller rejects a receipt or history from a different request',
    () async {
      final transport = _EmergencyTransport();
      final controller = _controller(transport);
      addTearDown(controller.dispose);
      final sending = controller.sendEmergencyMessage(
        _requestId,
        _body,
        idempotencyKey: IdempotencyKey.generate(),
      );
      final rejected = expectLater(sending, throwsFormatException);
      await Future<void>.delayed(Duration.zero);
      final receipt = _receipt('other-request');
      transport.posts.single.reply.complete(_json(201, receipt));
      await rejected;
      transport.items = [receipt];
      await expectLater(
        controller.emergencyMessages(_requestId),
        throwsFormatException,
      );
    },
  );
}

TextField _field(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(_messageField));

Widget _screen(Phase5Controller controller, {String id = _requestId}) =>
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(2)),
        child: child!,
      ),
      home: EmergencyAssistanceScreen(
        controller: controller,
        request: EmergencyAssistance(
          id: id,
          revision: 1,
          category: 'MEDICAL',
          description: 'Urgent assistance needed',
          priority: 'CRITICAL',
          status: 'OPEN',
          assignedResponder: '',
          locationConsent: true,
          location: EmergencyLocation(
            latitude: 13.08,
            longitude: 80.27,
            accuracyM: 9,
            capturedAt: DateTime.utc(2026, 11, 6),
          ),
          escalationLevel: 0,
          slaDeadline: DateTime.utc(2026, 11, 6),
          allowedActions: const {'UPDATE_LOCATION', 'REVOKE_LOCATION'},
        ),
      ),
    );

Phase5Controller _controller(ApiTransport transport) => Phase5Controller(
  remote: Phase5Api(
    ApiClient(
      baseUrl: Uri.parse('https://api.planext4u.test'),
      transport: transport,
      authSession: const _CustomerSession(),
      retryBudget: const ApiRetryBudget(maxAttempts: 1),
    ),
  ),
);

final class _CustomerSession implements ApiAuthSession {
  const _CustomerSession();
  @override
  Future<String?> accessToken() async => 'customer-token';
  @override
  Future<bool> refresh() async => false;
}

final class _EmergencyTransport implements ApiTransport {
  final reads = <TransportRequest>[];
  final posts =
      <
        ({
          TransportRequest request,
          ApiCancellationToken cancellation,
          Completer<TransportResponse> reply,
        })
      >[];
  bool failNextRead = false;
  List<Map<String, Object?>> items = [];

  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    if (request.method == 'GET') {
      reads.add(request);
      if (failNextRead) {
        failNextRead = false;
        throw const TransportTimeoutException();
      }
      return _json(200, {'items': items});
    }
    final reply = Completer<TransportResponse>();
    posts.add((
      request: request,
      cancellation: cancellationToken,
      reply: reply,
    ));
    return reply.future;
  }
}

String _path(String id) => '/v1/emergency/requests/$id/communications';

Map<String, Object?> _receipt(String requestId) => {
  'id': 'emergency-receipt-001',
  'request_id': requestId,
  'sender_id': 'customer-001',
  'body': _body,
  'status': 'DELIVERED',
  'created_at': '2026-11-06T00:00:00Z',
};

TransportResponse _json(int status, Object payload) => TransportResponse(
  statusCode: status,
  headers: const {'content-type': 'application/json'},
  body: Uint8List.fromList(utf8.encode(jsonEncode(payload))),
);
