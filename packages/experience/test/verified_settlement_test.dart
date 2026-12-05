import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _money = {'amount_minor': 18000, 'currency': 'INR'};
Map<String, Object?> _entry({bool? eligible, String? state}) => {
  'id': 'ledger-verified',
  'kind': 'VENDOR_ORDER_SETTLEMENT',
  'reference_id': 'order-purchased',
  'gross': {'amount_minor': 20000, 'currency': 'INR'},
  'commission': {'amount_minor': 2000, 'currency': 'INR'},
  'tax': {'amount_minor': 0, 'currency': 'INR'},
  'net': _money,
  'calculation_version': 'order:prd-finance-v1',
  'available_at': '2099-11-04T00:00:00Z',
  'payout_eligible': ?eligible,
  'payout_state': ?state,
};
Map<String, Object?> _payout({
  String status = 'PENDING',
  int? verified,
  bool review = false,
}) => {
  'id': 'payout-durable',
  'revision': 2,
  'amount': _money,
  'status': status,
  'entry_ids': ['ledger-verified'],
  'attempt_count': 1,
  'verified_paid_minor': ?verified,
  'requires_reconciliation': review,
};
void main() {
  test('server eligibility wins over the device cooling clock', () {
    final allowed = SettlementEntry.fromJson(
      _entry(eligible: true, state: 'AVAILABLE'),
    );
    expect(availablePayoutEntries([allowed], []), [allowed]);
    for (final raw in [
      _entry(),
      _entry(eligible: false, state: 'AVAILABLE'),
      _entry(eligible: true, state: 'COOLING'),
      _entry(eligible: true, state: 'REQUIRES_REVIEW'),
    ]) {
      expect(
        availablePayoutEntries([SettlementEntry.fromJson(raw)], []),
        isEmpty,
      );
    }
  });
  test(
    'uncertain pending and paid requests reserve their original credits',
    () {
      final entry = SettlementEntry.fromJson(
        _entry(eligible: true, state: 'AVAILABLE'),
      );
      for (final status in [
        'PENDING_REVIEW',
        'QUEUED',
        'DISPATCHING',
        'UNKNOWN',
        'PENDING',
        'PAID',
        'REQUIRES_REVIEW',
      ]) {
        expect(
          availablePayoutEntries(
            [entry],
            [PayoutRecord.fromJson(_payout(status: status))],
          ),
          isEmpty,
          reason: status,
        );
      }
      for (final status in ['FAILED', 'CANCELLED']) {
        expect(
          availablePayoutEntries(
            [entry],
            [PayoutRecord.fromJson(_payout(status: status))],
          ),
          [entry],
        );
      }
    },
  );
  test('historical operator PAID cannot display bank confirmed cash', () {
    final legacy = PayoutRecord.fromJson(_payout(status: 'PAID'));
    expect(legacy.isVerifiedPaid, isFalse);
    expect(legacy.displayStatus, 'REQUIRES_REVIEW');
    expect(legacy.requiresReconciliation, isTrue);
  });
  test(
    'known verified cash remains paid despite a contradictory provider status',
    () {
      final paid = PayoutRecord.fromJson(
        _payout(status: 'FAILED', verified: 18000, review: true),
      );
      expect(paid.isVerifiedPaid, isTrue);
      expect(paid.displayStatus, 'PAID');
      expect(paid.reservesEntries, isTrue);
      expect(paid.requiresReconciliation, isTrue);
      for (final amount in [-1, 1, 18001]) {
        expect(
          () => PayoutRecord.fromJson(_payout(verified: amount)),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'vendor and rider request only their exact hosted bank application role',
    () async {
      final transport = _Transport();
      final client = ApiClient(
        baseUrl: Uri.parse('https://api.example.test'),
        transport: transport,
        authSession: const _Auth(),
        retryBudget: const ApiRetryBudget(maxAttempts: 1),
      );
      final vendor = VendorOperationsApi(client);
      final rider = RiderOperationsApi(client);
      await vendor.ledger();
      await rider.ledger();
      await vendor.requestPayout(['ledger-verified']);
      await rider.requestPayout(['ledger-verified']);
      expect(
        transport.requests[0].url.queryParameters['application_role'],
        'VENDOR',
      );
      expect(
        transport.requests[1].url.queryParameters['application_role'],
        'RIDER',
      );
      for (var i = 2; i < 4; i++) {
        final body =
            jsonDecode(utf8.decode(transport.requests[i].body!))
                as Map<String, dynamic>;
        expect(body, {
          'entry_ids': ['ledger-verified'],
          'application_role': i == 2 ? 'VENDOR' : 'RIDER',
        });
        expect(transport.requests[i].headers['Idempotency-Key'], isNotEmpty);
      }
    },
  );
}

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'synthetic-session';
  @override
  Future<bool> refresh() async => false;
}

final class _Transport implements ApiTransport {
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    final response = request.url.path.endsWith('/ledger')
        ? {
            'items': [_entry(eligible: true, state: 'AVAILABLE')],
          }
        : _payout();
    return TransportResponse(
      statusCode: request.url.path.endsWith('/ledger') ? 200 : 201,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(response))),
    );
  }
}
