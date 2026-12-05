import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _topupId = '11111111-1111-4111-8111-111111111111';
const _paymentId = '22222222-2222-4222-8222-222222222222';

Map<String, Object?> _account({
  int balance = 0,
  int reserved = 0,
  bool review = false,
}) => {
  'currency': 'INR',
  'balance_minor': balance,
  'reserved_minor': reserved,
  'available_minor': review
      ? 0
      : (balance - reserved).clamp(0, 9007199254740991),
  'funding_hold_minor': review ? balance.clamp(0, 9007199254740991) : 0,
  'debt_minor': balance < 0 ? -balance : 0,
  'revision': 1,
  'requires_reconciliation': review,
  'entries': <Object?>[],
};
Map<String, Object?> _topup({
  String state = 'PAYMENT_PENDING',
  String paymentStatus = 'PROVIDER_ORDER_CREATED',
  int amount = 10000,
  int credited = 0,
}) => {
  'id': _topupId,
  'amount': {'amount_minor': amount, 'currency': 'INR'},
  'state': state,
  'credited_minor': credited,
  'refunded_minor': 0,
  'expires_at': '2026-11-04T15:00:00Z',
  'created_at': '2026-11-04T14:45:00Z',
  'payment': {
    'id': _paymentId,
    'order_reference': 'cash-topup-$_topupId',
    'method': 'RAZORPAY',
    'status': paymentStatus,
    'amount': {'amount_minor': amount, 'currency': 'INR'},
    'allowed_actions': ['CHECK_STATUS'],
    'updated_at': '2026-11-04T14:46:00Z',
    'client_handoff': {
      'type': 'RAZORPAY_CHECKOUT',
      'public_key': 'rzp_test_cash_wallet',
      'provider_order_id': 'order_cash_wallet',
    },
  },
};

void main() {
  for (final locale in Planext4uLocalizations.supportedLocales) {
    testWidgets('${locale.languageCode} wallet labels fit at 200% text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final semantics = tester.ensureSemantics();
      final strings = Planext4uLocalizations(locale);
      expect(Planext4uLocalizations.hasCompleteTranslation(locale), isTrue);
      if (locale.languageCode != 'en') {
        expect(strings.walletRewardsTitle, isNot('Wallet and rewards'));
        expect(strings.walletRewardPoints, isNot('Reward points'));
        expect(strings.walletAddMoney, isNot('Add money'));
      }
      expect(strings.walletMoneyTitle, isNot(strings.walletRewardPoints));
      final remote = _CashRemote()..balance = 10000;
      final controller = CashWalletController(remote: remote);
      addTearDown(controller.dispose);
      await controller.load();
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: Planext4uLocalizations.supportedLocales,
          localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
          home: Scaffold(
            body: ListView(
              children: [
                CashWalletPanel(
                  controller: controller,
                  paymentLauncher: _Launcher(),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(strings.walletMoneyTitle), findsOneWidget);
      expect(find.text(strings.walletAvailableMoney), findsOneWidget);
      expect(find.text('₹100.00'), findsOneWidget);
      final explanation = find.text(strings.walletMoneyExplanation);
      expect(
        tester.renderObject<RenderParagraph>(explanation).didExceedMaxLines,
        isFalse,
      );
      final add = find.text(strings.walletAddMoney);
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      expect(add.hitTestable(), findsOneWidget);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(AppBar, strings.walletAddMoney),
        findsOneWidget,
      );
      expect(remote.creates, 0);
      semantics.dispose();
      expect(tester.takeException(), isNull);
    });
  }

  test(
    'cash topup with unknown/refund payment never returns a stale handoff',
    () async {
      for (final status in [
        'INITIALIZING',
        'REFUND_SUBMITTED',
        'REFUND_FAILED',
        'UNKNOWN',
      ]) {
        final remote = _CashRemote()..value = _topup(paymentStatus: status);
        final controller = CashWalletController(remote: remote);
        await controller.refreshTopup();
        expect(await controller.continuePayment(), isNull, reason: status);
        controller.dispose();
      }
    },
  );

  test(
    'money balances conserve reservations, live holds and reversal debt',
    () {
      expect(
        CashWalletAccount.fromJson(
          _account(balance: 10000, reserved: 3000),
        ).availableMinor,
        7000,
      );
      expect(
        CashWalletAccount.fromJson(
          _account(balance: -5000, review: true),
        ).debtMinor,
        5000,
      );
      for (final invalid in <Map<String, Object?>>[
        {..._account(balance: 10000, reserved: 3000), 'available_minor': 7001},
        {..._account(balance: -5000, review: true), 'debt_minor': 0},
        {..._account(balance: 10000, review: true), 'available_minor': 1},
        {..._account(balance: 10000), 'currency': 'USD'},
        {..._account(), 'balance_minor': 9007199254740992},
      ]) {
        expect(
          () => CashWalletAccount.fromJson(invalid),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'topup payment binds the exact original reference, amount and provider',
    () {
      final pending = CashWalletTopup.fromJson(_topup());
      expect(pending.confirmedFunding, isFalse);
      for (final payment in <Map<String, Object?>>[
        {
          ..._topup()['payment']! as Map<String, Object?>,
          'order_reference': 'another-funding-authorization',
        },
        {..._topup()['payment']! as Map<String, Object?>, 'method': 'PAYSTACK'},
        {
          ..._topup()['payment']! as Map<String, Object?>,
          'amount': {'amount_minor': 9999, 'currency': 'INR'},
        },
      ]) {
        expect(
          () => CashWalletTopup.fromJson({..._topup(), 'payment': payment}),
          throwsFormatException,
        );
      }
      expect(
        () => CashWalletTopup.fromJson(
          _topup(state: 'CREDITED', credited: 10000),
        ),
        throwsFormatException,
      );
      expect(
        CashWalletTopup.fromJson(
          _topup(state: 'CREDITED', credited: 10000, paymentStatus: 'CAPTURED'),
        ).confirmedFunding,
        isTrue,
      );
    },
  );
  test(
    'cash input never rounds fractions or accepts unsafe currency integers',
    () {
      expect(cashAmountMinor('123.45'), 12345);
      expect(cashAmountMinor('0.01'), 1);
      expect(cashAmountMinor('90071992547409.91'), 9007199254740991);
      for (final value in [
        '0',
        '-1',
        '1.001',
        '1e3',
        '90071992547409.92',
        'NaN',
      ]) {
        expect(cashAmountMinor(value), isNull);
      }
    },
  );
  test(
    'lost funding acknowledgement reuses one consent and refresh is read only',
    () async {
      final remote = _CashRemote()..failCreateOnce = true;
      final controller = CashWalletController(remote: remote);
      addTearDown(controller.dispose);
      await controller.load();
      expect(
        await controller.addMoney(amountMinor: 10000, consent: false),
        isNull,
      );
      expect(remote.creates, 0);
      expect(
        await controller.addMoney(amountMinor: 10000, consent: true),
        isNull,
      );
      expect(
        await controller.addMoney(amountMinor: 10000, consent: true),
        isNotNull,
      );
      expect(remote.keys.toSet().length, 1);
      expect(controller.account!.balanceMinor, 0);
      await controller.refreshTopup();
      await controller.refreshTopup();
      expect(remote.creates, 2);
      expect(remote.retries, 0);
      expect(
        await controller.addMoney(amountMinor: 20000, consent: true),
        isNull,
      );
      expect(remote.creates, 2);
      final handoff = await controller.continuePayment();
      expect(handoff?.pending, isTrue);
      expect(controller.account!.balanceMinor, 0);
      remote.settle();
      await controller.refreshTopup();
      expect(controller.current!.confirmedFunding, isTrue);
      expect(controller.account!.balanceMinor, 10000);
      await controller.addMoney(amountMinor: 10000, consent: true);
      expect(remote.keys.toSet().length, 2);
    },
  );
  test(
    'app restart discovers the original pending topup without another post',
    () async {
      final remote = _CashRemote()..failCreateOnce = true;
      final first = CashWalletController(remote: remote);
      await first.load();
      await first.addMoney(amountMinor: 10000, consent: true);
      first.dispose();
      final restored = CashWalletController(remote: remote);
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.current?.id, _topupId);
      expect(restored.current?.awaitingFunding, isTrue);
      expect(
        await restored.addMoney(amountMinor: 10000, consent: true),
        isNull,
      );
      expect(remote.creates, 1);
      expect(remote.retries, 0);
    },
  );
  test(
    'cash checkout quote shows exact money separate from points and bank',
    () {
      final data = _quoteFixture();
      final total = data['total']! as Map<String, Object?>;
      final cash = {
        ...data,
        'cash_wallet_applied': {'amount_minor': 3200, 'currency': 'INR'},
        'total': {
          ...total,
          'amount_minor': (total['amount_minor']! as int) - 3200,
        },
      };
      expect(CheckoutQuote.fromJson(cash).cashWalletApplied!.amountMinor, 3200);
      expect(
        () => CheckoutQuote.fromJson({
          ...cash,
          'cash_wallet_applied': {'amount_minor': 3201, 'currency': 'INR'},
        }),
        throwsFormatException,
      );
      expect(
        () => CheckoutQuote.fromJson({
          ...cash,
          'cash_wallet_applied': {'amount_minor': 3200, 'currency': 'NGN'},
        }),
        throwsFormatException,
      );
    },
  );
  testWidgets(
    'hosted success is not credit and money consent fits 200 percent text',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final remote = _CashRemote();
      final controller = CashWalletController(remote: remote);
      addTearDown(controller.dispose);
      final launcher = _Launcher();
      await tester.pumpWidget(
        MaterialApp(
          home: CashWalletTopupScreen(
            controller: controller,
            paymentLauncher: launcher,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '100.00');
      await tester.pumpAndSettle();
      final add = find.byKey(const ValueKey('cash-add-money'));
      await tester.scrollUntilVisible(
        add,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(add).onPressed, isNull);
      final consent = find.byType(CheckboxListTile);
      await tester.ensureVisible(consent);
      await tester.pumpAndSettle();
      await tester.tap(consent);
      await tester.pumpAndSettle();
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(launcher.calls, 1);
      expect(remote.creates, 1);
      expect(controller.account!.balanceMinor, 0);
      expect(find.text('Money added'), findsNothing);
      expect(find.text('Waiting for payment confirmation'), findsOneWidget);
      final refresh = find.text('Check top-up status');
      await tester.ensureVisible(refresh);
      await tester.pumpAndSettle();
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(remote.creates, 1);
      remote.settle();
      await controller.refreshTopup();
      await tester.pumpAndSettle();
      expect(find.text('Money added'), findsOneWidget);
      expect(controller.account!.balanceMinor, 10000);
      expect(tester.takeException(), isNull);
    },
  );
}

final class _CashRemote implements CashWalletRemote {
  int creates = 0, retries = 0, balance = 0;
  bool failCreateOnce = false;
  final keys = <String>[];
  Map<String, Object?>? value;
  @override
  Future<CashWalletAccount> cashAccount() async =>
      CashWalletAccount.fromJson(_account(balance: balance));
  @override
  Future<List<CashWalletTopup>> cashTopups() async =>
      value == null ? [] : [CashWalletTopup.fromJson(value)];
  @override
  Future<CashWalletTopup> cashTopup(String id) async =>
      CashWalletTopup.fromJson(value);
  @override
  Future<CashWalletTopup> createCashTopup({
    required int amountMinor,
    required String currency,
    required CustomerPaymentMethod method,
    required String idempotencyKey,
  }) async {
    creates++;
    keys.add(idempotencyKey);
    value = _topup(amount: amountMinor);
    if (failCreateOnce) {
      failCreateOnce = false;
      throw StateError('Lost original response');
    }
    return CashWalletTopup.fromJson(value);
  }

  @override
  Future<CustomerPayment> retryCashPayment(
    String id, {
    required String idempotencyKey,
  }) async {
    retries++;
    return CustomerPayment.fromJson(value!['payment']);
  }

  void settle() {
    value = _topup(
      state: 'CREDITED',
      paymentStatus: 'CAPTURED',
      credited: 10000,
    );
    balance = 10000;
  }
}

final class _Launcher implements PaymentProviderLauncher {
  int calls = 0;
  @override
  Future<void> launch(CustomerPayment payment) async {
    calls++;
  }
}

Map<String, Object?> _quoteFixture() {
  var root = Directory.current.absolute;
  while (!File(
    '${root.path}/packages/api_client/contracts/checkout_quote.fixture.json',
  ).existsSync()) {
    root = root.parent;
  }
  return jsonDecode(
        File(
          '${root.path}/packages/api_client/contracts/checkout_quote.fixture.json',
        ).readAsStringSync(),
      )
      as Map<String, Object?>;
}
