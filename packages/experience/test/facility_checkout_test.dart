import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

Map<String, Object?> _fixture(String name) {
  var root = Directory.current.absolute;
  while (!File(
    '${root.path}/packages/api_client/contracts/$name',
  ).existsSync()) {
    if (root.parent.path == root.path) throw StateError('Workspace not found');
    root = root.parent;
  }
  return jsonDecode(
        File(
          '${root.path}/packages/api_client/contracts/$name',
        ).readAsStringSync(),
      )
      as Map<String, Object?>;
}

Map<String, Object?> _quote({bool facility = true, int cash = 0}) {
  final value = _fixture('checkout_quote.fixture.json');
  if (facility) {
    value['fulfillment_mode'] = 'Q_COMMERCE';
    value['fulfillment_summary'] = {
      'mode': 'Q_COMMERCE',
      'facility_label': 'Chennai North hub',
    };
  }
  if (cash > 0) {
    value['cash_wallet_applied'] = {'amount_minor': cash, 'currency': 'INR'};
    value['total'] = {'amount_minor': 14785 - cash, 'currency': 'INR'};
  }
  return value;
}

void main() {
  test(
    'warehouse quote sends exact mixed tender and no internal route proof',
    () async {
      final transport = _Transport(_quote(cash: 123));
      final api = TransactionApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: const _Auth(),
          retryBudget: const ApiRetryBudget(maxAttempts: 1),
        ),
      );
      final result = await api.quoteFromFacility(
        cartRevision: 4,
        addressId: 'address-1',
        deliverySlotId: 'slot-1',
        promotionCode: 'LOCAL10',
        walletPoints: 17,
        cashWalletMinor: 123,
        idempotencyKey: 'warehouse-quote-fixed-key',
      );
      final request = transport.requests.single;
      expect(request.url.path, '/v1/checkout/quotes');
      expect(jsonDecode(utf8.decode(request.body!)), {
        'cart_revision': 4,
        'address_id': 'address-1',
        'delivery_slot_id': 'slot-1',
        'fulfillment_mode': 'Q_COMMERCE',
        'promotion_code': 'LOCAL10',
        'wallet_points': 17,
        'cash_wallet_minor': 123,
      });
      expect(request.headers['Idempotency-Key'], 'warehouse-quote-fixed-key');
      expect(result.fulfillment.facilityLabel, 'Chennai North hub');
      expect(result.cashWalletApplied?.amountMinor, 123);
    },
  );
  test('warehouse summary requires matching server mode and facility', () {
    for (final summary in [
      null,
      {'mode': 'STANDARD', 'facility_label': 'Wrong mode'},
      {'mode': 'Q_COMMERCE'},
      {'mode': 'Q_COMMERCE', 'facility_label': ''},
    ]) {
      expect(
        () =>
            CheckoutQuote.fromJson(_quote()..['fulfillment_summary'] = summary),
        throwsFormatException,
      );
    }
    expect(
      () => CheckoutQuote.fromJson(
        _quote()..['fulfillment_mode'] = 'UNREVIEWED_MODE',
      ),
      throwsFormatException,
    );
    expect(
      CheckoutQuote.fromJson(_quote(facility: false)).fulfillment.mode,
      CustomerFulfillmentMode.standard,
    );
  });
  test(
    'requested warehouse delivery never silently falls back to standard',
    () async {
      final remote = _Remote()..mismatch = true;
      final controller = TransactionController(remote: remote);
      expect(
        await controller.createQuote(
          cartRevision: 1,
          addressId: 'a',
          slotId: 's',
          fulfillmentMode: CustomerFulfillmentMode.facility,
        ),
        isFalse,
      );
      expect(controller.state.quote, isNull);
      expect(controller.state.message, contains('Choose standard delivery'));
      expect(remote.standardCalls, 0);
      controller.dispose();
    },
  );
  test(
    'warehouse cash and points stay together in the accepted quote',
    () async {
      final remote = _Remote();
      final controller = TransactionController(remote: remote);
      expect(
        await controller.createQuote(
          cartRevision: 1,
          addressId: remote.base.address.id,
          slotId: remote.base.delivery.id,
          walletPoints: 18,
          cashWalletMinor: 123,
          fulfillmentMode: CustomerFulfillmentMode.facility,
        ),
        isTrue,
      );
      expect(remote.points, 18);
      expect(remote.cash, 123);
      expect(controller.state.quote?.cashWalletApplied?.amountMinor, 123);
      expect(remote.standardCalls, 0);
      controller.dispose();
    },
  );
  test(
    'an older warehouse response cannot replace a newer standard quote',
    () async {
      final remote = _Remote()..pending = Completer<CheckoutQuote>();
      final controller = TransactionController(remote: remote);
      final first = controller.createQuote(
        cartRevision: 1,
        addressId: remote.base.address.id,
        slotId: remote.base.delivery.id,
        fulfillmentMode: CustomerFulfillmentMode.facility,
      );
      expect(
        await controller.createQuote(
          cartRevision: 1,
          addressId: remote.base.address.id,
          slotId: remote.base.delivery.id,
        ),
        isTrue,
      );
      remote.pending!.complete(CheckoutQuote.fromJson(_quote()));
      expect(await first, isFalse);
      expect(
        controller.state.quote?.fulfillment.mode,
        CustomerFulfillmentMode.standard,
      );
      controller.dispose();
    },
  );
  test(
    'a legacy adapter cannot perform an unreviewed warehouse request',
    () async {
      final controller = TransactionController(remote: _LegacyRemote());
      expect(controller.supportsFacilityCheckout, isFalse);
      expect(
        await controller.createQuote(
          cartRevision: 1,
          addressId: 'a',
          slotId: 's',
          fulfillmentMode: CustomerFulfillmentMode.facility,
        ),
        isFalse,
      );
      expect(controller.state.quote, isNull);
      controller.dispose();
    },
  );
  testWidgets(
    'customer explicitly chooses warehouse delivery and sees the verified facility',
    (tester) async {
      final remote = _Remote();
      final controller = TransactionController(remote: remote);
      await tester.pumpWidget(
        MaterialApp(
          home: CheckoutReviewScreen(
            cart: CustomerCart.fromJson(_fixture('commerce_cart.fixture.json')),
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Warehouse delivery'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Warehouse delivery'));
      await tester.pumpAndSettle();
      expect(
        controller.state.quote?.fulfillment.mode,
        CustomerFulfillmentMode.facility,
      );
      expect(find.text('Fulfilled by Chennai North hub'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}

final class _Transport implements ApiTransport {
  _Transport(this.response);
  final Object response;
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
      body: Uint8List.fromList(utf8.encode(jsonEncode(response))),
    );
  }
}

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'test-customer-token';
  @override
  Future<bool> refresh() async => false;
}

class _LegacyRemote implements TransactionRemote {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
    'Unexpected legacy method ${invocation.memberName}',
  );
}

final class _Remote extends _LegacyRemote implements FacilityTenderRemote {
  final base = CheckoutQuote.fromJson(_quote(facility: false));
  bool mismatch = false;
  int standardCalls = 0, points = 0, cash = 0;
  Completer<CheckoutQuote>? pending;
  @override
  Future<CheckoutQuote> quoteFromFacility({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    required int cashWalletMinor,
    String? idempotencyKey,
  }) async {
    points = walletPoints;
    cash = cashWalletMinor;
    return pending?.future ??
        CheckoutQuote.fromJson(
          _quote(facility: !mismatch, cash: cashWalletMinor),
        );
  }

  @override
  Future<CheckoutQuote> quote({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    String? idempotencyKey,
  }) async {
    standardCalls++;
    return base;
  }

  @override
  Future<List<CustomerAddress>> addresses() async => [base.address];
  @override
  Future<List<CustomerDeliverySlot>> deliverySlots() async => [base.delivery];
  @override
  Future<WalletExperience> walletExperience() async => WalletExperience(
    account: WalletAccount.fromJson(_fixture('wallet.fixture.json')),
    referral: const ReferralProfile(
      code: 'TEST-REFERRAL',
      shareUrl: 'https://example.test/referral',
      senderPoints: 0,
      recipientPoints: 0,
      rewarded: false,
    ),
    refills: const [],
    campaigns: const [],
  );
}
