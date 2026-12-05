import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _duty = '12345678-1234-4234-a234-123456789012';
const _otherDuty = '12345678-1234-4234-a234-123456789013';

void main() {
  test('GPS sends only the captured sample to the exact duty path', () async {
    final transport = _DutyTransport();
    final cancellation = ApiCancellationToken();
    final capturedAt = DateTime.utc(2026, 11, 6, 10, 2);
    await _api(transport).updateLocationWithCancellation(
      _duty,
      _position(capturedAt),
      cancellation,
    );
    final request = transport.requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/v1/rider/duties/$_duty/location');
    expect(request.headers['Authorization'], 'Bearer rider-access-token');
    expect(jsonDecode(utf8.decode(request.body!)), {
      'sequence': 5,
      'point': {'latitude': 13, 'longitude': 80},
      'accuracy_m': 10,
      'captured_at': '2026-11-06T10:02:00.000Z',
    });
  });

  test('end duty is bodyless and reuses a key per duty and revision', () async {
    final transport = _DutyTransport();
    final api = _api(transport);
    final original = RiderEndDutyIntent(dutyId: _duty, revision: 5);
    await api.endDuty(original);
    await api.endDuty(RiderEndDutyIntent.fromJson(original.toJson()));
    await api.endDuty(RiderEndDutyIntent(dutyId: _duty, revision: 6));
    await api.endDuty(RiderEndDutyIntent(dutyId: _otherDuty, revision: 5));
    final requests = transport.requests;
    expect(requests.map((request) => request.url.path), [
      '/v1/rider/duties/$_duty/end',
      '/v1/rider/duties/$_duty/end',
      '/v1/rider/duties/$_duty/end',
      '/v1/rider/duties/$_otherDuty/end',
    ]);
    expect(requests.map((request) => request.headers['If-Match']), [
      '"5"',
      '"5"',
      '"6"',
      '"5"',
    ]);
    expect(requests.every((request) => request.body == null), isTrue);
    final keys = requests
        .map((request) => request.headers['Idempotency-Key'])
        .toList();
    expect(keys[0], keys[1]);
    expect(keys.toSet(), hasLength(3));
  });

  test('missing bound routes never cause an unbound retry', () async {
    final transport = _DutyTransport(missing: true);
    final api = _api(transport);
    final missing = throwsA(
      isA<ApiFailure>().having((e) => e.statusCode, 'status', 404),
    );
    await expectLater(
      api.updateLocation(_duty, _position(DateTime.utc(2026))),
      missing,
    );
    await expectLater(
      api.endDuty(RiderEndDutyIntent(dutyId: _duty, revision: 1)),
      missing,
    );
    expect(transport.requests.map((request) => request.url.path), [
      '/v1/rider/duties/$_duty/location',
      '/v1/rider/duties/$_duty/end',
    ]);
  });
}

RiderLocationCommand _position(DateTime capturedAt) => RiderLocationCommand(
  sequence: 5,
  latitude: 13,
  longitude: 80,
  accuracyMeters: 10,
  capturedAt: capturedAt,
);

RiderOperationsApi _api(ApiTransport transport) => RiderOperationsApi(
  ApiClient(
    baseUrl: Uri.parse('https://api.planext4u.test'),
    transport: transport,
    authSession: const _RiderAuth(),
    retryBudget: const ApiRetryBudget(maxAttempts: 1),
  ),
);

final class _RiderAuth implements ApiAuthSession {
  const _RiderAuth();
  @override
  Future<String?> accessToken() async => 'rider-access-token';
  @override
  Future<bool> refresh() async => false;
}

final class _DutyTransport implements ApiTransport {
  _DutyTransport({this.missing = false});
  final bool missing;
  final requests = <TransportRequest>[];

  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    final path = request.url.pathSegments;
    final revision = request.headers['If-Match']?.replaceAll('"', '');
    final body = missing
        ? {'code': 'ROUTE_NOT_FOUND', 'detail': 'Route not found.'}
        : path.last == 'end'
        ? {
            'id': path[3],
            'revision': int.parse(revision!) + 1,
            'status': 'ENDED',
            'zone_id': '600001',
            'active_tasks': 0,
            'last_seen_at': '2026-11-06T10:02:00Z',
          }
        : <String, Object?>{};
    return TransportResponse(
      statusCode: missing ? 404 : 200,
      headers: const {'Content-Type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(body))),
    );
  }
}
