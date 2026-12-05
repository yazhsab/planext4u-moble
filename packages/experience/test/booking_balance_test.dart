import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_experience/src/booking_balance_card.dart';

const bookingId = '11111111-1111-4111-8111-111111111111';
const intentId = '22222222-2222-4222-8222-222222222222';
const paymentId = '33333333-3333-4333-8333-333333333333';

Map<String, Object?> balanceJson({
  String state = 'AVAILABLE',
  bool withPayment = false,
  List<String>? methods,
}) => {
  'booking_id': bookingId,
  'booking_revision': 7,
  'price': {'amount_minor': 50000, 'currency': 'INR'},
  'advance': {'amount_minor': 10000, 'currency': 'INR'},
  'balance': {'amount_minor': 40000, 'currency': 'INR'},
  'state': state,
  'allowed_methods':
      methods ?? (state == 'AVAILABLE' ? ['RAZORPAY'] : <String>[]),
  if (state != 'AVAILABLE') 'intent_id': intentId,
  if (state != 'AVAILABLE') 'expires_at': '2026-11-04T10:00:00Z',
  if (withPayment)
    'payment': {
      'id': paymentId,
      'order_reference': 'booking-balance-$intentId',
      'method': 'RAZORPAY',
      'status': state == 'SETTLED' ? 'CAPTURED' : 'PROVIDER_ORDER_CREATED',
      'amount': {'amount_minor': 40000, 'currency': 'INR'},
      'allowed_actions': ['CHECK_STATUS'],
      'updated_at': '2026-11-04T09:45:00Z',
      'client_handoff': {
        'type': 'RAZORPAY_CHECKOUT',
        'public_key': 'rzp_test_balance',
        'provider_order_id': 'order_balance',
      },
    },
};

void main() {
  test(
    'unknown/refund balance payment keeps a barrier and never resumes or retries',
    () {
      for (final status in [
        'INITIALIZING',
        'REFUND_SUBMITTED',
        'REFUND_FAILED',
        'UNKNOWN',
      ]) {
        final source = balanceJson(state: 'PAYMENT_PENDING', withPayment: true);
        final payment = source['payment']! as Map<String, Object?>;
        source['payment'] = {
          ...payment,
          'status': status,
          'allowed_actions': ['RETRY'],
        };
        final value = BookingBalance.fromJson(source);
        expect(value.canResume, isFalse, reason: status);
        expect(value.canRetry, isFalse, reason: status);
        expect(value.canAuthorize, isFalse, reason: status);
      }
    },
  );

  test('balance amounts and provider authorization must reconcile', () {
    expect(BookingBalance.fromJson(balanceJson()).balance.amountMinor, 40000);
    for (final bad in <Map<String, Object?>>[
      {
        ...balanceJson(),
        'balance': {'amount_minor': 39999, 'currency': 'INR'},
      },
      {
        ...balanceJson(),
        'balance': {'amount_minor': 40000, 'currency': 'NGN'},
      },
      {...balanceJson(), 'booking_revision': 0},
      {...balanceJson(), 'state': 'UNVERIFIED_PAID'},
      {...balanceJson(), 'state': 'SETTLED'},
      {...balanceJson(), 'state': 'REFUNDED'},
      {
        ...balanceJson(),
        'allowed_methods': ['WALLET'],
      },
      {
        ...balanceJson(),
        'allowed_methods': ['RAZORPAY', 'RAZORPAY'],
      },
      {
        ...balanceJson(state: 'PAYMENT_PENDING', withPayment: true),
        'intent_id': 'different',
      },
    ]) {
      expect(() => BookingBalance.fromJson(bad), throwsFormatException);
    }
  });

  test(
    'API uses the authenticated balance route and sends no client amount',
    () async {
      final transport = _BalanceTransport();
      final remote = ServiceBookingApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: const _BalanceAuth(),
        ),
      );
      await remote.balance(bookingId);
      await remote.collectBalance(
        bookingId: bookingId,
        expectedRevision: 7,
        method: CustomerPaymentMethod.razorpay,
        idempotencyKey: 'stable-balance-consent-key',
      );
      expect(transport.requests.map((r) => r.method), ['GET', 'POST']);
      expect(
        transport.requests.last.url.path,
        '/v1/service-bookings/$bookingId/balance',
      );
      expect(
        transport.requests.last.headers['Idempotency-Key'],
        'stable-balance-consent-key',
      );
      expect(jsonDecode(utf8.decode(transport.requests.last.body!)), {
        'expected_revision': 7,
        'payment_method': 'RAZORPAY',
      });
    },
  );

  test(
    'refresh and restored pending checkout never create another payment',
    () async {
      final remote = _BalanceRemote()
        ..value = BookingBalance.fromJson(
          balanceJson(state: 'PAYMENT_PENDING', withPayment: true),
        );
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      await controller.refreshBalance(bookingId);
      await controller.refreshBalance(bookingId);
      expect(remote.reads, 2);
      expect(remote.collects, 0);
      expect(controller.balanceFor(bookingId)!.canResume, isTrue);
      expect(
        await controller.collectBalance(
          bookingId,
          CustomerPaymentMethod.razorpay,
        ),
        isNull,
      );
      expect(remote.collects, 0);
    },
  );

  test(
    'customer retries preserve consent key, exact revision and single in-flight request',
    () async {
      final remote = _BalanceRemote();
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      await controller.refreshBalance(bookingId);
      remote.failCollect = true;
      expect(
        await controller.collectBalance(
          bookingId,
          CustomerPaymentMethod.razorpay,
        ),
        isNull,
      );
      remote.failCollect = false;
      remote.pending = Completer<BookingBalance>();
      final first = controller.collectBalance(
        bookingId,
        CustomerPaymentMethod.razorpay,
      );
      expect(
        await controller.collectBalance(
          bookingId,
          CustomerPaymentMethod.razorpay,
        ),
        isNull,
      );
      remote.pending!.complete(
        BookingBalance.fromJson(balanceJson(state: 'AUTHORIZED')),
      );
      await first;
      expect(remote.collects, 2);
      expect(remote.keys.toSet().length, 1);
      expect(remote.expectedRevisions, [7, 7]);
    },
  );

  test(
    'expired checkout requires new consent with a stable successor key',
    () async {
      final remote = _BalanceRemote()
        ..value = BookingBalance.fromJson(
          balanceJson(state: 'EXPIRED', methods: ['RAZORPAY']),
        );
      final first = ServiceBookingController(remote: remote);
      await first.refreshBalance(bookingId);
      remote.failCollect = true;
      await first.collectBalance(bookingId, CustomerPaymentMethod.razorpay);
      first.dispose();
      final restored = ServiceBookingController(remote: remote);
      addTearDown(restored.dispose);
      await restored.refreshBalance(bookingId);
      await restored.collectBalance(bookingId, CustomerPaymentMethod.razorpay);
      expect(remote.keys[0], remote.keys[1]);
      expect(remote.keys[0], contains(intentId));
    },
  );

  test(
    'review or unavailable methods prevent authorization and provider retries',
    () async {
      final remote = _BalanceRemote()
        ..value = BookingBalance.fromJson(
          balanceJson(
            state: 'REVIEW_REQUIRED',
            withPayment: true,
            methods: ['RAZORPAY'],
          ),
        );
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      await controller.refreshBalance(bookingId);
      expect(
        await controller.collectBalance(
          bookingId,
          CustomerPaymentMethod.razorpay,
        ),
        isNull,
      );
      expect(await controller.retryBalancePayment(bookingId), isNull);
      expect(remote.collects, 0);
      expect(remote.retries, 0);
    },
  );

  testWidgets(
    'booking balance requires explicit amount consent and waits for provider authority',
    (tester) async {
      final remote = _BalanceRemote();
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      final launcher = _Launcher();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                BookingBalanceCard(
                  bookingId: bookingId,
                  controller: controller,
                  paymentLauncher: launcher,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final pay = find.widgetWithText(FilledButton, 'Pay ₹400.00');
      expect(tester.widget<FilledButton>(pay).onPressed, isNull);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.ensureVisible(pay);
      await tester.tap(pay);
      await tester.pumpAndSettle();
      expect(remote.collects, 1);
      expect(launcher.payments, [paymentId]);
      expect(find.text('Balance paid'), findsNothing);
      expect(find.text('Continue secure payment'), findsOneWidget);
      remote.value = BookingBalance.fromJson(
        balanceJson(state: 'SETTLED', withPayment: true),
      );
      await tester.ensureVisible(find.text('Refresh balance status'));
      await tester.tap(find.text('Refresh balance status'));
      await tester.pumpAndSettle();
      expect(find.text('Balance paid'), findsOneWidget);
      expect(remote.collects, 1);
    },
  );

  testWidgets(
    'restored checkout can resume without another authorization at 200% text',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final remote = _BalanceRemote()
        ..value = BookingBalance.fromJson(
          balanceJson(state: 'PAYMENT_PENDING', withPayment: true),
        );
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      final launcher = _Launcher();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                BookingBalanceCard(
                  bookingId: bookingId,
                  controller: controller,
                  paymentLauncher: launcher,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final resume = find.text('Continue secure payment');
      await tester.ensureVisible(resume);
      await tester.pumpAndSettle();
      await tester.tap(resume);
      await tester.pumpAndSettle();
      expect(remote.collects, 0);
      expect(launcher.payments, [paymentId]);
      expect(tester.takeException(), isNull);
    },
  );
}

class _BalanceRemote
    implements ServiceBookingRemote, ServiceBookingBalanceRemote {
  BookingBalance value = BookingBalance.fromJson(balanceJson());
  int reads = 0, collects = 0, retries = 0;
  bool failCollect = false;
  Completer<BookingBalance>? pending;
  final List<String> keys = [];
  final List<int> expectedRevisions = [];
  @override
  Future<BookingBalance> balance(String bookingId) async {
    reads++;
    return value;
  }

  @override
  Future<BookingBalance> collectBalance({
    required String bookingId,
    required int expectedRevision,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  }) async {
    collects++;
    keys.add(idempotencyKey);
    expectedRevisions.add(expectedRevision);
    if (failCollect) throw StateError('Lost authorization response');
    if (pending != null) return pending!.future;
    value = BookingBalance.fromJson(
      balanceJson(state: 'PAYMENT_PENDING', withPayment: true),
    );
    return value;
  }

  @override
  Future<CustomerPayment> retryBalancePayment(
    String paymentId, {
    required String idempotencyKey,
  }) async {
    retries++;
    return value.payment!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(invocation.memberName.toString());
}

class _Launcher implements PaymentProviderLauncher {
  final List<String> payments = [];
  @override
  Future<void> launch(CustomerPayment payment) async {
    payments.add(payment.id);
  }
}

class _BalanceAuth implements ApiAuthSession {
  const _BalanceAuth();
  @override
  Future<String?> accessToken() async => 'synthetic-customer-token';
  @override
  Future<bool> refresh() async => false;
}

class _BalanceTransport implements ApiTransport {
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    return TransportResponse(
      statusCode: request.method == 'GET' ? 200 : 202,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(
        utf8.encode(
          jsonEncode(
            balanceJson(
              state: request.method == 'GET' ? 'AVAILABLE' : 'AUTHORIZED',
            ),
          ),
        ),
      ),
    );
  }
}
