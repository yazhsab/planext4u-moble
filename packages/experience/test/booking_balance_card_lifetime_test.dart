import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_experience/src/booking_balance_card.dart';

import 'booking_balance_test.dart' as fixture;

const _a = '11111111-1111-4111-8111-111111111111';
const _b = '44444444-4444-4444-8444-444444444444';

BookingBalance _balance(
  String id, {
  String state = 'AVAILABLE',
  String? paymentStatus,
}) {
  final value = fixture.balanceJson(
    state: state,
    withPayment: state == 'PAYMENT_PENDING',
  );
  value['booking_id'] = id;
  if (paymentStatus != null) {
    final payment = value['payment']! as Map<String, Object?>;
    payment['status'] = paymentStatus;
    payment['allowed_actions'] = ['RETRY'];
  }
  return BookingBalance.fromJson(value);
}

Widget _host(
  ServiceBookingController controller,
  _Launcher launcher, {
  String id = _a,
}) => MaterialApp(
  home: Scaffold(
    body: ListView(
      children: [
        BookingBalanceCard(
          bookingId: id,
          controller: controller,
          paymentLauncher: launcher,
        ),
      ],
    ),
  ),
);

Future<void> _authorize(WidgetTester tester) async {
  await tester.ensureVisible(find.byType(CheckboxListTile));
  await tester.tap(find.byType(CheckboxListTile));
  await tester.pump();
  final pay = find.widgetWithText(FilledButton, 'Pay ₹400.00');
  await tester.ensureVisible(pay);
  await tester.tap(pay);
  await tester.pump();
}

void main() {
  testWidgets(
    'late collect for controller A never launches through replacement controller B or its launcher',
    (tester) async {
      final remoteA = _Remote()..collectWait = Completer<BookingBalance>(),
          remoteB = _Remote();
      final a = ServiceBookingController(remote: remoteA),
          b = ServiceBookingController(remote: remoteB);
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      final oldLauncher = _Launcher(), newLauncher = _Launcher();
      await tester.pumpWidget(_host(a, oldLauncher));
      await tester.pumpAndSettle();
      await _authorize(tester);
      expect(remoteA.collects, 1);
      await tester.pumpWidget(_host(b, newLauncher));
      await tester.pumpAndSettle();
      remoteA.collectWait!.complete(_balance(_a, state: 'PAYMENT_PENDING'));
      await tester.pumpAndSettle();
      expect(oldLauncher.ids, isEmpty);
      expect(newLauncher.ids, isEmpty);
      expect(remoteB.collects, 0);
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'booking ID replacement fences old collect and retains the pending original booking barrier',
    (tester) async {
      final remote = _Remote()..collectWait = Completer<BookingBalance>();
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      final launcher = _Launcher();
      await tester.pumpWidget(_host(controller, launcher));
      await tester.pumpAndSettle();
      await _authorize(tester);
      await tester.pumpWidget(_host(controller, launcher, id: _b));
      await tester.pumpAndSettle();
      remote.collectWait!.complete(_balance(_a, state: 'PAYMENT_PENDING'));
      await tester.pumpAndSettle();
      expect(launcher.ids, isEmpty);
      expect(remote.collectedIds, [_a]);
      expect(controller.balanceFor(_b)?.bookingId, _b);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'launcher replacement alone invalidates pending collect and consent',
    (tester) async {
      final remote = _Remote()..collectWait = Completer<BookingBalance>();
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      final oldLauncher = _Launcher(), newLauncher = _Launcher();
      await tester.pumpWidget(_host(controller, oldLauncher));
      await tester.pumpAndSettle();
      await _authorize(tester);
      await tester.pumpWidget(_host(controller, newLauncher));
      await tester.pump(const Duration(milliseconds: 300));
      remote.collectWait!.complete(_balance(_a, state: 'PAYMENT_PENDING'));
      await tester.pumpAndSettle();
      expect(oldLauncher.ids, isEmpty);
      expect(newLauncher.ids, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'old retry dialog cannot authorize after controller replacement',
    (tester) async {
      final remoteA = _Remote()
        ..values[_a] = _balance(
          _a,
          state: 'PAYMENT_PENDING',
          paymentStatus: 'FAILED_RETRYABLE',
        );
      final remoteB = _Remote();
      final a = ServiceBookingController(remote: remoteA),
          b = ServiceBookingController(remote: remoteB);
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      final oldLauncher = _Launcher(), newLauncher = _Launcher();
      await tester.pumpWidget(_host(a, oldLauncher));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Retry checkout'));
      await tester.tap(find.text('Retry checkout'));
      await tester.pumpAndSettle();
      expect(find.text('Retry this checkout?'), findsOneWidget);
      await tester.pumpWidget(_host(b, newLauncher));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Retry checkout'));
      await tester.pumpAndSettle();
      expect(remoteA.retries, 0);
      expect(remoteB.retries, 0);
      expect(oldLauncher.ids, isEmpty);
      expect(newLauncher.ids, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'late native completion never refreshes the replacement booking controller',
    (tester) async {
      final remoteA = _Remote()
            ..values[_a] = _balance(_a, state: 'PAYMENT_PENDING'),
          remoteB = _Remote();
      final a = ServiceBookingController(remote: remoteA),
          b = ServiceBookingController(remote: remoteB);
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      final oldLauncher = _Launcher()..wait = Completer<void>(),
          newLauncher = _Launcher();
      await tester.pumpWidget(_host(a, oldLauncher));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue secure payment'));
      await tester.tap(find.text('Continue secure payment'));
      await tester.pump();
      expect(oldLauncher.ids.length, 1);
      await tester.pumpWidget(_host(b, newLauncher));
      await tester.pumpAndSettle();
      final aReads = remoteA.reads, bReads = remoteB.reads;
      oldLauncher.wait!.complete();
      await tester.pumpAndSettle();
      expect(remoteA.reads, aReads);
      expect(remoteB.reads, bReads);
      expect(newLauncher.ids, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'same-price replacement booking always requires fresh explicit consent',
    (tester) async {
      final remote = _Remote();
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      final launcher = _Launcher();
      await tester.pumpWidget(_host(controller, launcher));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
      await tester.pumpWidget(_host(controller, launcher, id: _b));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isFalse,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Pay ₹400.00'),
            )
            .onPressed,
        isNull,
      );
      expect(remote.collects, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'stale consent callback cannot collect a newly updated balance before the widget rebuilds',
    (tester) async {
      final remote = _Remote();
      final controller = ServiceBookingController(remote: remote);
      addTearDown(controller.dispose);
      final launcher = _Launcher();
      await tester.pumpWidget(_host(controller, launcher));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      final oldCallback = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Pay ₹400.00'),
          )
          .onPressed!;
      final changed = fixture.balanceJson();
      changed['booking_revision'] = 8;
      changed['price'] = {'amount_minor': 60000, 'currency': 'INR'};
      changed['balance'] = {'amount_minor': 50000, 'currency': 'INR'};
      remote.values[_a] = BookingBalance.fromJson(changed);
      await controller.refreshBalance(_a);
      // Deliberately invoke the original button before pumping the scheduled
      // listener rebuild which normally resets consent.
      oldCallback();
      await tester.pumpAndSettle();
      expect(remote.collects, 0);
      expect(launcher.ids, isEmpty);
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isFalse,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Pay ₹500.00'),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'saved unknown balance command offers exact original recovery and hides new consent',
    (tester) async {
      final journal = MemoryPaymentCommandJournalStore();
      final original = _balance(_a);
      final attempt = BookingBalanceCommand.collect(
        original,
        CustomerPaymentMethod.razorpay,
        'original-balance-key-12345',
      );
      await journal.saveCommand(attempt);
      final remote = _Remote();
      final controller = ServiceBookingController(
        remote: remote,
        commandStore: journal,
      );
      addTearDown(controller.dispose);
      final launcher = _Launcher();
      await tester.pumpWidget(_host(controller, launcher));
      await tester.pumpAndSettle();
      expect(find.text('Recover original payment'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(remote.collects, 0);
      await tester.ensureVisible(find.text('Recover original payment'));
      await tester.tap(find.text('Recover original payment'));
      await tester.pumpAndSettle();
      expect(remote.keys, [attempt.key]);
      expect(await journal.readCommand(), isNull);
      expect(launcher.ids, [fixture.paymentId]);
      expect(tester.takeException(), isNull);
    },
  );
}

final class _Launcher implements PaymentProviderLauncher {
  final ids = <String>[];
  Completer<void>? wait;
  @override
  Future<void> launch(CustomerPayment payment) async {
    ids.add(payment.id);
    if (wait != null) await wait!.future;
  }
}

final class _Remote
    implements ServiceBookingRemote, ServiceBookingBalanceRemote {
  final values = <String, BookingBalance>{};
  int collects = 0, retries = 0, reads = 0;
  final collectedIds = <String>[], keys = <String>[];
  Completer<BookingBalance>? collectWait;
  @override
  Future<BookingBalance> balance(String bookingId) async {
    reads++;
    return values[bookingId] ?? _balance(bookingId);
  }

  @override
  Future<BookingBalance> collectBalance({
    required String bookingId,
    required int expectedRevision,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  }) async {
    collects++;
    collectedIds.add(bookingId);
    keys.add(idempotencyKey);
    final result = collectWait == null
        ? _balance(bookingId, state: 'PAYMENT_PENDING')
        : await collectWait!.future;
    values[bookingId] = result;
    return result;
  }

  @override
  Future<CustomerPayment> retryBalancePayment(
    String paymentId, {
    required String idempotencyKey,
  }) async {
    retries++;
    return values.values.first.payment!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(invocation.memberName.toString());
}
