import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

void main() {
  final changed = throwsA(
    isA<ApiAuthenticationFailure>().having(
      (failure) => failure.code,
      'code',
      'SESSION_CHANGED',
    ),
  );
  ApiRequest mutation() => ApiRequest.command(
    operation: 'scope.write',
    method: 'POST',
    path: '/v1/resource',
    body: {'value': 'original-account'},
    idempotencyKey: 'scope-command-000001',
  );

  test(
    'delayed token from replacement account never reaches transport',
    () async {
      var active = true;
      final token = Completer<String?>();
      final auth = ControlledAuth()..token = () => token.future;
      final transport = ControlledTransport((_) async => ok());
      final client = scopedClient(transport, auth, () => active);
      final result = client.send(mutation(), (value) => value);
      final assertion = expectLater(result, changed);
      active = false;
      token.complete('replacement-account-token');
      await assertion;
      expect(transport.requests, isEmpty);
    },
  );

  test('scope invalidation wins over a delayed secure-session error', () async {
    var active = true;
    final token = Completer<String?>();
    final auth = ControlledAuth()..token = () => token.future;
    final transport = ControlledTransport((_) async => ok());
    final result = scopedClient(
      transport,
      auth,
      () => active,
    ).send(mutation(), (value) => value);
    final assertion = expectLater(result, changed);
    active = false;
    token.completeError(StateError('secure storage unavailable'));
    await assertion;
    expect(transport.requests, isEmpty);
  });

  test(
    'refresh finishing after account switch cannot replay mutation',
    () async {
      var active = true;
      final entered = Completer<void>();
      final refresh = Completer<bool>();
      final auth = ControlledAuth()
        ..rotate = () {
          entered.complete();
          return refresh.future;
        };
      final transport = ControlledTransport(
        (_) async => reply(401, {
          'error': {
            'code': 'AUTHENTICATION_EXPIRED',
            'message': 'Expired.',
            'correlation_id': 'scope-server',
            'retryable': false,
          },
        }),
      );
      final result = scopedClient(
        transport,
        auth,
        () => active,
      ).send(mutation(), (value) => value);
      final assertion = expectLater(result, changed);
      await entered.future;
      active = false;
      auth.token = () async => 'replacement-account-token';
      refresh.complete(true);
      await assertion;
      expect(transport.requests, hasLength(1));
      expect(
        transport.requests.single.headers['Authorization'],
        'Bearer original-token',
      );
    },
  );

  test(
    'in-flight old response is not decoded or delivered to new scope',
    () async {
      var active = true;
      var decoded = false;
      final entered = Completer<void>();
      final response = Completer<TransportResponse>();
      final transport = ControlledTransport((_) {
        entered.complete();
        return response.future;
      });
      final result = scopedClient(transport, ControlledAuth(), () => active)
          .send(mutation(), (value) {
            decoded = true;
            return value;
          });
      final assertion = expectLater(result, changed);
      await entered.future;
      active = false;
      response.complete(ok());
      await assertion;
      expect(decoded, isFalse);
      expect(transport.requests, hasLength(1));
    },
  );

  test(
    'scope changed during retry delay prevents second network attempt',
    () async {
      var active = true;
      final sleeping = Completer<void>();
      final resume = Completer<void>();
      final transport = ControlledTransport(
        (_) async => throw const TransportTimeoutException(),
      );
      final client = ApiClient(
        baseUrl: Uri.parse('https://api.example.test'),
        transport: transport,
        authSession: ControlledAuth(),
        isScopeActive: () => active,
        delay: (_, _) {
          sleeping.complete();
          return resume.future;
        },
      );
      final result = client.send(mutation(), (value) => value);
      final assertion = expectLater(result, changed);
      await sleeping.future;
      active = false;
      resume.complete();
      await assertion;
      expect(transport.requests, hasLength(1));
    },
  );

  test('transport failure after scope switch never retries', () async {
    var active = true;
    final entered = Completer<void>();
    final response = Completer<TransportResponse>();
    final transport = ControlledTransport((_) {
      entered.complete();
      return response.future;
    });
    final result = scopedClient(
      transport,
      ControlledAuth(),
      () => active,
    ).send(mutation(), (value) => value);
    final assertion = expectLater(result, changed);
    await entered.future;
    active = false;
    response.completeError(const TransportTimeoutException());
    await assertion;
    expect(transport.requests, hasLength(1));
  });

  test(
    'unavailable predicate fails closed before token and transport',
    () async {
      var tokenReads = 0;
      final auth = ControlledAuth()
        ..token = () async {
          tokenReads++;
          return 'token';
        };
      final transport = ControlledTransport((_) async => ok());
      await expectLater(
        scopedClient(
          transport,
          auth,
          () => throw StateError('disposed'),
        ).send(mutation(), (value) => value),
        changed,
      );
      expect(tokenReads, 0);
      expect(transport.requests, isEmpty);
    },
  );

  test('default anonymous login client remains usable', () async {
    final transport = ControlledTransport((_) async => ok());
    final client = ApiClient(
      baseUrl: Uri.parse('https://api.example.test'),
      transport: transport,
    );
    await client.send(
      ApiRequest(
        operation: 'identity.exchange',
        method: 'POST',
        path: '/v1/auth/exchange',
        authRequired: false,
        body: {'assertion': 'synthetic'},
      ),
      (value) => value,
    );
    expect(transport.requests, hasLength(1));
    expect(transport.requests.single.headers, isNot(contains('Authorization')));
  });
}

ApiClient scopedClient(
  ApiTransport transport,
  ApiAuthSession auth,
  bool Function() active,
) => ApiClient(
  baseUrl: Uri.parse('https://api.example.test'),
  transport: transport,
  authSession: auth,
  isScopeActive: active,
);
TransportResponse ok() => reply(200, {'ok': true});
TransportResponse reply(int status, Object value) => TransportResponse(
  statusCode: status,
  headers: const {},
  body: Uint8List.fromList(utf8.encode(jsonEncode(value))),
);

final class ControlledAuth implements ApiAuthSession {
  Future<String?> Function() token = () async => 'original-token';
  Future<bool> Function() rotate = () async => false;
  @override
  Future<String?> accessToken() => token();
  @override
  Future<bool> refresh() => rotate();
}

final class ControlledTransport implements ApiTransport {
  ControlledTransport(this.respond);
  final Future<TransportResponse> Function(TransportRequest) respond;
  final List<TransportRequest> requests = [];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) {
    requests.add(request);
    return respond(request);
  }
}
