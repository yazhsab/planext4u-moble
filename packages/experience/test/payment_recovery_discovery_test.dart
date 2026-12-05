import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const id = '11111111-1111-4111-8111-111111111111';
Map<String, Object?> page({String status = 'INITIALIZING'}) => {
  'items': [
    {'payment_id': id, 'status': status, 'created_at': '2026-10-01T00:00:00Z'},
  ],
  'as_of': '2026-11-05T00:00:00Z',
  'terminal_since': '2026-10-29T00:00:00Z',
  'next_cursor': 'opaque-same-scope',
};
void main() {
  test(
    'minimal recovery API sends only bounded cursor, never any legacy or actor ID',
    () async {
      final transport = Transport(page());
      final api = PaymentRecoveryDiscoveryApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.invalid'),
          transport: transport,
          authSession: Auth(),
        ),
      );
      final result = await api.paymentRecovery(cursor: 'opaque-current-actor');
      expect(result.items.single.paymentId, id);
      expect(result.items.single.unresolved, isTrue);
      expect(transport.request!.url.path, '/v1/payments/recovery');
      expect(transport.request!.url.queryParameters, {
        'limit': '50',
        'cursor': 'opaque-current-actor',
      });
      expect(transport.request!.body, isNull);
      expect(transport.request!.headers['Cache-Control'], 'no-store');
    },
  );
  test(
    'all new/unknown/init/refund states remain unresolved regardless of entry age',
    () {
      for (final status in [
        'INITIALIZING',
        'REFUNDING',
        'UNKNOWN',
        'SIGNATURE_INVALID',
        'REFUND_FAILED',
        'FUTURE_STATE',
      ]) {
        expect(
          CustomerPaymentRecoveryPage.fromJson(
            page(status: status),
          ).items.single.unresolved,
          isTrue,
          reason: status,
        );
      }
      for (final status in confirmedPaymentTerminalStatuses) {
        expect(
          CustomerPaymentRecoveryPage.fromJson(
            page(status: status),
          ).items.single.unresolved,
          isFalse,
        );
      }
    },
  );
  test(
    'private payload additions, malformed and duplicate entries never become ownership proof',
    () {
      final original = page();
      for (final value in [
        {...original, 'customer_id': 'foreign'},
        {...original, 'as_of': 'invalid'},
        {...original, 'next_cursor': 'unsafe cursor'},
        {...original, 'terminal_since': '2027-01-01T00:00:00Z'},
        {
          ...original,
          'items': [
            ...(original['items']! as List),
            ...(original['items']! as List),
          ],
        },
        {
          ...original,
          'items': [
            {
              'payment_id': id,
              'status': 'CAPTURED',
              'created_at': '2026-10-01T00:00:00Z',
              'provider_reference': 'private',
            },
          ],
        },
      ]) {
        expect(
          () => CustomerPaymentRecoveryPage.fromJson(value),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'accepted/pending HTTP is not a completed recovery enumeration',
    () async {
      final api = PaymentRecoveryDiscoveryApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.invalid'),
          transport: Transport(page(), status: 202),
          authSession: Auth(),
        ),
      );
      await expectLater(api.paymentRecovery(), throwsFormatException);
    },
  );
}

class Auth implements ApiAuthSession {
  @override
  Future<String?> accessToken() async => 'synthetic-token';
  @override
  Future<bool> refresh() async => false;
}

class Transport implements ApiTransport {
  Transport(this.value, {this.status = 200});
  final Object value;
  final int status;
  TransportRequest? request;
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    this.request = request;
    return TransportResponse(
      statusCode: status,
      headers: const {},
      body: Uint8List.fromList(utf8.encode(jsonEncode(value))),
    );
  }
}
