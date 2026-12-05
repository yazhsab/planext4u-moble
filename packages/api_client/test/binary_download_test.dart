import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'scope_guard_test.dart' as fixture;

ApiRequest _download() => ApiRequest.get(
  operation: 'account_export.download',
  path: '/v1/me/exports/synthetic/artifact',
);
TransportResponse _bytes([int status = 200]) => TransportResponse(
  statusCode: status,
  headers: const {
    'Content-Type': 'application/octet-stream',
    'Content-Length': '4',
  },
  body: Uint8List.fromList([0, 255, 137, 10]),
);

void main() {
  final changed = throwsA(
    isA<ApiAuthenticationFailure>().having(
      (e) => e.code,
      'code',
      'SESSION_CHANGED',
    ),
  );
  test(
    'binary read keeps bytes exact, authenticated and bounded without bearer URL',
    () async {
      final transport = fixture.ControlledTransport((_) async => _bytes());
      final client = fixture.scopedClient(
        transport,
        fixture.ControlledAuth(),
        () => true,
      );
      final result = await client.sendBytes(_download(), maxBytes: 16);
      expect(result.value.bytes, [0, 255, 137, 10]);
      expect(result.value.contentLength, 4);
      expect(result.value.contentType, 'application/octet-stream');
      final request = transport.requests.single;
      expect(request.headers['Authorization'], 'Bearer original-token');
      expect(request.headers['Accept'], 'application/octet-stream');
      expect(request.headers['Accept-Encoding'], 'identity');
      expect(request.url.query, isEmpty);
      expect(request.maxResponseBytes, 16);
      expect(() => result.value.bytes[0] = 1, throwsUnsupportedError);
    },
  );
  test('binary delayed replacement token never reaches transport', () async {
    var active = true;
    final token = Completer<String?>();
    final auth = fixture.ControlledAuth()..token = () => token.future;
    final transport = fixture.ControlledTransport((_) async => _bytes());
    final result = fixture
        .scopedClient(transport, auth, () => active)
        .sendBytes(_download(), maxBytes: 16);
    final done = expectLater(result, changed);
    active = false;
    token.complete('replacement-token');
    await done;
    expect(transport.requests, isEmpty);
  });
  test('binary refresh cannot retry after originating scope ends', () async {
    var active = true;
    final entered = Completer<void>(), refresh = Completer<bool>();
    final auth = fixture.ControlledAuth()
      ..rotate = () {
        entered.complete();
        return refresh.future;
      };
    final transport = fixture.ControlledTransport(
      (_) async => fixture.reply(401, {
        'error': {
          'code': 'AUTHENTICATION_EXPIRED',
          'message': 'Expired.',
          'correlation_id': 'binary-test',
          'retryable': false,
        },
      }),
    );
    final result = fixture
        .scopedClient(transport, auth, () => active)
        .sendBytes(_download(), maxBytes: 16);
    final done = expectLater(result, changed);
    await entered.future;
    active = false;
    refresh.complete(true);
    await done;
    expect(transport.requests, hasLength(1));
  });
  test('binary response is not delivered after scope switch', () async {
    var active = true;
    final entered = Completer<void>(),
        response = Completer<TransportResponse>();
    final transport = fixture.ControlledTransport((_) {
      entered.complete();
      return response.future;
    });
    final result = fixture
        .scopedClient(transport, fixture.ControlledAuth(), () => active)
        .sendBytes(_download(), maxBytes: 16);
    final done = expectLater(result, changed);
    await entered.future;
    active = false;
    response.complete(_bytes());
    await done;
  });
  test(
    'binary response rejects accepted, empty and partial success codes',
    () async {
      for (final status in [202, 204, 206]) {
        final transport = fixture.ControlledTransport(
          (_) async => _bytes(status),
        );
        await expectLater(
          fixture
              .scopedClient(transport, fixture.ControlledAuth(), () => true)
              .sendBytes(_download(), maxBytes: 16),
          throwsA(isA<ApiContractFailure>()),
        );
        expect(transport.requests, hasLength(1));
      }
    },
  );
  test(
    'binary forged lengths and oversized response cannot escape validation',
    () async {
      for (final length in ['3', '-1', '4,4']) {
        final transport = fixture.ControlledTransport(
          (_) async => TransportResponse(
            statusCode: 200,
            headers: {'Content-Length': length},
            body: Uint8List.fromList([1, 2, 3, 4]),
          ),
        );
        await expectLater(
          fixture
              .scopedClient(transport, fixture.ControlledAuth(), () => true)
              .sendBytes(_download(), maxBytes: 16),
          throwsA(isA<ApiContractFailure>()),
        );
      }
      final transport = fixture.ControlledTransport((_) async => _bytes());
      await expectLater(
        fixture
            .scopedClient(transport, fixture.ControlledAuth(), () => true)
            .sendBytes(_download(), maxBytes: 3),
        throwsA(isA<ApiContractFailure>()),
      );
    },
  );
  test(
    'binary entry rejects anonymous, mutation and unbounded requests before authentication',
    () async {
      final transport = fixture.ControlledTransport((_) async => _bytes());
      final client = fixture.scopedClient(
        transport,
        fixture.ControlledAuth(),
        () => true,
      );
      expect(
        () => client.sendBytes(
          ApiRequest.get(
            operation: 'export.read',
            path: '/v1/export',
            authRequired: false,
          ),
          maxBytes: 16,
        ),
        throwsFormatException,
      );
      expect(
        () => client.sendBytes(
          ApiRequest.command(
            operation: 'export.write',
            method: 'POST',
            path: '/v1/export',
            body: const {},
          ),
          maxBytes: 16,
        ),
        throwsFormatException,
      );
      expect(
        () => client.sendBytes(_download(), maxBytes: (32 << 20) + 1),
        throwsFormatException,
      );
      expect(transport.requests, isEmpty);
    },
  );
  test(
    'binary timeout or retryable503 never restarts a partial download',
    () async {
      for (final mode in ['timeout', 'unavailable']) {
        var delays = 0;
        final transport = fixture.ControlledTransport((_) async {
          if (mode == 'timeout') throw const TransportTimeoutException();
          return fixture.reply(503, {
            'error': {
              'code': 'EXPORT_UNAVAILABLE',
              'message': 'Unavailable.',
              'correlation_id': 'binary-test',
              'retryable': true,
            },
          });
        });
        final client = ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: fixture.ControlledAuth(),
          delay: (_, _) async {
            delays++;
          },
        );
        await expectLater(
          client.sendBytes(_download(), maxBytes: 16),
          throwsA(isA<ApiFailure>()),
        );
        expect(transport.requests, hasLength(1));
        expect(delays, 0);
      }
    },
  );
  test('binary transfer timeout cannot exceed sixty seconds', () {
    final transport = fixture.ControlledTransport((_) async => _bytes());
    final client = fixture.scopedClient(
      transport,
      fixture.ControlledAuth(),
      () => true,
    );
    expect(
      () => client.sendBytes(
        _download(),
        maxBytes: 16,
        timeout: const Duration(seconds: 61),
      ),
      throwsFormatException,
    );
    expect(transport.requests, isEmpty);
  });
  test(
    'real tiny artifact401 uses normal error bound then refreshes exactly once',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var requests = 0, refreshes = 0;
      server.listen((request) async {
        requests++;
        if (request.headers.value(HttpHeaders.authorizationHeader) ==
            'Bearer original-token') {
          request.response.statusCode = 401;
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            '{"error":{"code":"AUTHENTICATION_EXPIRED","message":"Expired authentication requires a fresh token.","correlation_id":"binary-loopback","retryable":false}}',
          );
        } else {
          request.response.headers.contentType = ContentType.binary;
          request.response.contentLength = 4;
          request.response.add([0, 255, 137, 10]);
        }
        await request.response.close();
      });
      final auth = fixture.ControlledAuth();
      auth.rotate = () async {
        refreshes++;
        auth.token = () async => 'rotated-token';
        return true;
      };
      final transport = IoApiTransport();
      addTearDown(() => transport.close(force: true));
      final client = ApiClient(
        baseUrl: Uri.parse('http://127.0.0.1:${server.port}'),
        transport: transport,
        authSession: auth,
      );
      final result = await client.sendBytes(_download(), maxBytes: 4);
      expect(result.value.bytes, [0, 255, 137, 10]);
      expect(refreshes, 1);
      expect(requests, 2);
    },
  );
  test(
    'real oversized error is bounded independently of artifact cap',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var requests = 0;
      server.listen((request) async {
        requests++;
        request.response.statusCode = 503;
        try {
          request.response.add(Uint8List((2 << 20) + 1));
          await request.response.close();
        } catch (_) {}
      });
      final transport = IoApiTransport();
      addTearDown(() => transport.close(force: true));
      final client = ApiClient(
        baseUrl: Uri.parse('http://127.0.0.1:${server.port}'),
        transport: transport,
        authSession: fixture.ControlledAuth(),
      );
      await expectLater(
        client.sendBytes(_download(), maxBytes: 4),
        throwsA(
          isA<ApiContractFailure>().having(
            (e) => e.code,
            'code',
            'RESPONSE_TOO_LARGE',
          ),
        ),
      );
      expect(requests, 1);
    },
  );
  test(
    'real IO per-request binary cap leaves the default response bound unchanged',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        request.response.add([0, 1, 2, 3, 4, 5]);
        await request.response.close();
      });
      final transport = IoApiTransport(maxResponseBytes: 5);
      addTearDown(() => transport.close(force: true));
      TransportRequest request(int? max) => TransportRequest(
        method: 'GET',
        url: Uri.parse('http://127.0.0.1:${server.port}/artifact'),
        headers: const {},
        body: null,
        maxResponseBytes: max,
      );
      final value = await transport.send(
        request(6),
        timeout: const Duration(seconds: 2),
        cancellationToken: ApiCancellationToken(),
      );
      expect(value.body, [0, 1, 2, 3, 4, 5]);
      await expectLater(
        transport.send(
          request(null),
          timeout: const Duration(seconds: 2),
          cancellationToken: ApiCancellationToken(),
        ),
        throwsA(isA<TransportResponseTooLargeException>()),
      );
    },
  );
}
