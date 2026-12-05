import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

Map<String, Object?> _code({
  String state = 'READY',
  String? code = '123456',
  String order = 'order-1',
  int revision = 1,
}) => {
  'task_id': 'task-1',
  'order_id': order,
  'revision': revision,
  'state': state,
  'code': ?code,
  'expires_at': '2026-11-05T10:00:00Z',
};
void main() {
  test('expired or locked server states never carry a displayable code', () {
    for (final state in ['EXPIRED', 'LOCKED']) {
      expect(
        () => CustomerDeliveryCode.fromJson(_code(state: state)),
        throwsFormatException,
      );
      expect(
        CustomerDeliveryCode.fromJson(_code(state: state, code: null)).code,
        isNull,
      );
    }
    for (final code in [null, '12345', '1234567', '1a3456']) {
      expect(
        () => CustomerDeliveryCode.fromJson(_code(code: code)),
        throwsFormatException,
      );
    }
  });
  test(
    'authenticated API enforces order scope and exact reissue revision',
    () async {
      final transport = _Transport([
        {
          'items': [_code()],
        },
        {
          'task_id': 'task-1',
          'revision': 2,
          'expires_at': '2026-11-05T10:01:00Z',
        },
      ]);
      final api = _api(transport);
      expect((await api.deliveryCodes('order-1')).single.code, '123456');
      await api.reissueDeliveryCode(
        'order-1',
        'task-1',
        1,
        idempotencyKey: 'delivery-code-request-fixed',
      );
      expect(
        transport.requests[0].url.path,
        '/v1/orders/order-1/delivery-codes',
      );
      final request = transport.requests[1];
      expect(
        request.url.path,
        '/v1/orders/order-1/delivery-codes/task-1/reissue',
      );
      expect(jsonDecode(utf8.decode(request.body!)), {'expected_revision': 1});
      expect(request.headers['Idempotency-Key'], 'delivery-code-request-fixed');
      expect(
        jsonEncode(
          transport.requests
              .skip(1)
              .map((r) => jsonDecode(utf8.decode(r.body!)))
              .toList(),
        ),
        isNot(contains('123456')),
      );
    },
  );
  test('API rejects another order and duplicated task codes', () async {
    for (final response in [
      {
        'items': [_code(order: 'another-order')],
      },
      {
        'items': [_code(), _code()],
      },
    ]) {
      await expectLater(
        _api(_Transport([response])).deliveryCodes('order-1'),
        throwsA(isA<ApiContractFailure>()),
      );
    }
  });
  test(
    'reveal is explicit and source failures clear previous secrets',
    () async {
      final remote = _Remote();
      final controller = CustomerDeliveryCodesController(
        remote: remote,
        orderId: 'order-1',
      );
      expect(remote.reads, 0);
      await controller.reveal();
      expect(controller.items.single.code, '123456');
      remote.failRead = true;
      await controller.reveal();
      expect(controller.items, isEmpty);
      expect(controller.revealed, isFalse);
      expect(controller.message, contains('could not be verified'));
      controller.dispose();
    },
  );
  test(
    'lost reissue acknowledgement preserves the same revision-bound retry key',
    () async {
      final remote = _Remote()..failReissue = true;
      final controller = CustomerDeliveryCodesController(
        remote: remote,
        orderId: 'order-1',
      );
      await controller.reveal();
      await controller.reissue(controller.items.single);
      expect(controller.items, isEmpty);
      expect(controller.message, contains('not confirmed'));
      await controller.reveal();
      remote.failReissue = false;
      await controller.reissue(controller.items.single);
      expect(remote.keys, hasLength(2));
      expect(remote.keys.toSet(), hasLength(1));
      expect(controller.items.single.revision, 2);
      expect(remote.revisions, [1, 1]);
      controller.dispose();
    },
  );
  test(
    'hide invalidates a late response and disposal cannot publish a code',
    () async {
      final remote = _Remote()
        ..pending = Completer<List<CustomerDeliveryCode>>();
      final controller = CustomerDeliveryCodesController(
        remote: remote,
        orderId: 'order-1',
      );
      final first = controller.reveal();
      controller.hide();
      remote.pending!.complete([CustomerDeliveryCode.fromJson(_code())]);
      await first;
      expect(controller.items, isEmpty);
      expect(controller.revealed, isFalse);
      remote.pending = Completer<List<CustomerDeliveryCode>>();
      final second = controller.reveal();
      controller.dispose();
      remote.pending!.complete([CustomerDeliveryCode.fromJson(_code())]);
      await second;
      expect(controller.items, isEmpty);
    },
  );
  testWidgets(
    'code stays hidden until requested and hides when app backgrounds',
    (tester) async {
      final remote = _Remote();
      final controller = CustomerDeliveryCodesController(
        remote: remote,
        orderId: 'order-1',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomerDeliveryCodesPanel(controller: controller),
          ),
        ),
      );
      expect(remote.reads, 0);
      expect(find.text('123 456'), findsNothing);
      await tester.tap(find.text('Show delivery code'));
      await tester.pumpAndSettle();
      expect(find.text('123 456'), findsOneWidget);
      expect(remote.reads, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(find.text('123 456'), findsNothing);
      expect(find.text('Show delivery code'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(remote.reads, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}

DeliveryCodesApi _api(_Transport transport) => DeliveryCodesApi(
  ApiClient(
    baseUrl: Uri.parse('https://api.example.test'),
    transport: transport,
    authSession: const _Auth(),
    retryBudget: const ApiRetryBudget(maxAttempts: 1),
  ),
);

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
      headers: const {
        'content-type': 'application/json',
        'cache-control': 'no-store',
      },
      body: Uint8List.fromList(utf8.encode(jsonEncode(responses.removeAt(0)))),
    );
  }
}

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'authenticated-customer';
  @override
  Future<bool> refresh() async => false;
}

final class _Remote implements DeliveryCodesRemote {
  int reads = 0, revision = 1;
  bool failRead = false, failReissue = false;
  final keys = <String>[], revisions = <int>[];
  Completer<List<CustomerDeliveryCode>>? pending;
  @override
  Future<List<CustomerDeliveryCode>> deliveryCodes(String orderId) async {
    reads++;
    if (failRead) {
      throw const ApiTransportFailure(
        correlationId: 'delivery-code-private-read',
      );
    }
    return pending?.future ??
        [CustomerDeliveryCode.fromJson(_code(revision: revision))];
  }

  @override
  Future<void> reissueDeliveryCode(
    String orderId,
    String taskId,
    int expectedRevision, {
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    revisions.add(expectedRevision);
    if (failReissue) {
      throw const ApiTransportFailure(correlationId: 'delivery-code-lost-ack');
    }
    revision++;
  }
}
