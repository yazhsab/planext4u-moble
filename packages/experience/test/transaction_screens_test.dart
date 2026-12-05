import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  _catalogOrderActionTests();

  testWidgets(
    'checkout identifies both dates of an overnight delivery window',
    (tester) async {
      final start = DateTime.utc(2026, 12, 31, 18);
      final end = DateTime.utc(2026, 12, 31, 19, 30);
      final quote =
          _fixture('checkout_quote.fixture.json')! as Map<String, Object?>;
      final delivery = Map<String, Object?>.from(quote['delivery']! as Map);
      delivery['window_start'] = start.toUtc().toIso8601String();
      delivery['window_end'] = end.toUtc().toIso8601String();
      quote['delivery'] = delivery;
      await tester.pumpWidget(
        MaterialApp(
          home: CheckoutReviewScreen(
            cart: CustomerCart.fromJson(_fixture('commerce_cart.fixture.json')),
            controller: TransactionController(
              remote: _FixtureTransactionRemote(quoteJson: quote),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(CheckoutReviewScreen));
      final locale = MaterialLocalizations.of(context);
      expect(
        find.textContaining(locale.formatShortDate(DateTime(2026, 12, 31))),
        findsOneWidget,
      );
      expect(
        find.textContaining(locale.formatShortDate(DateTime(2027, 1))),
        findsOneWidget,
      );
      expect(find.textContaining('IST'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('changing a delivery time keeps an allowed payment choice', (
    tester,
  ) async {
    final remote = _DeliverySelectionRemote();
    final controller = TransactionController(remote: remote);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: CheckoutReviewScreen(
          cart: CustomerCart.fromJson(_fixture('commerce_cart.fixture.json')),
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final scrollable = find.byType(Scrollable).first;
    final originalSlot = remote.quoteValue.delivery.id;
    final cash = find.text('Cash on delivery').hitTestable();
    await tester.scrollUntilVisible(cash, 220, scrollable: scrollable);
    await tester.tap(cash);
    final change = find
        .byKey(const ValueKey('checkout-change-delivery'))
        .hitTestable();
    await tester.scrollUntilVisible(change, -180, scrollable: scrollable);
    await tester.tap(change);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(remote.requestedSlots, [originalSlot]);

    await tester.tap(change);
    await tester.pumpAndSettle();
    final second = find.byKey(
      ValueKey('checkout-delivery-slot-${remote.secondId}'),
    );
    expect(second, findsOneWidget);
    await tester.tap(second);
    await tester.pumpAndSettle();
    expect(remote.requestedSlots, [originalSlot, remote.secondId]);
    expect(controller.state.quote?.delivery.id, remote.secondId);
    await tester.scrollUntilVisible(cash, 220, scrollable: scrollable);
    final methods = tester.widget<RadioGroup<CustomerPaymentMethod>>(
      find.byType(RadioGroup<CustomerPaymentMethod>),
    );
    expect(methods.groupValue, CustomerPaymentMethod.cod);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tamil delivery picker works at 320 px and 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 670);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final remote = _DeliverySelectionRemote();
    final controller = TransactionController(remote: remote);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ta'),
        supportedLocales: Planext4uLocalizations.supportedLocales,
        localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
        home: CheckoutReviewScreen(
          cart: CustomerCart.fromJson(_fixture('commerce_cart.fixture.json')),
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final change = find
        .byKey(const ValueKey('checkout-change-delivery'))
        .hitTestable();
    await tester.scrollUntilVisible(change, 160);
    await tester.tap(change);
    await tester.pumpAndSettle();
    expect(find.text('விநியோக நேரத்தைத் தேர்ந்தெடுக்கவும்'), findsOneWidget);
    final second = find
        .byKey(ValueKey('checkout-delivery-slot-${remote.secondId}'))
        .hitTestable();
    await tester.scrollUntilVisible(
      second,
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(second);
    await tester.pumpAndSettle();
    expect(controller.state.quote?.delivery.id, remote.secondId);
    expect(tester.takeException(), isNull);
  });

  testWidgets('checkout can add its first serviceable address', (tester) async {
    final remote = _FirstAddressRemote();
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
    expect(controller.state.quote, isNull);
    await tester.tap(find.byKey(const ValueKey('checkout-add-address')));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Home');
    await tester.enterText(fields.at(1), '10 Market Road');
    await tester.enterText(fields.at(3), 'Chennai');
    await tester.enterText(fields.at(4), '600001');
    await tester.tap(find.text('Save').hitTestable());
    await tester.pumpAndSettle();

    expect(remote.savedDraft?.postalCode, '600001');
    expect(controller.state.addresses.single.id, remote.quoteValue.address.id);
    expect(controller.state.quote, same(remote.quoteValue));
    expect(find.textContaining('Place order'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('checkout review fits a narrow viewport at 130% text', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final remote = _FixtureTransactionRemote();
    final cart = CustomerCart.fromJson(_fixture('commerce_cart.fixture.json'));
    await tester.pumpWidget(
      MaterialApp(
        home: CheckoutReviewScreen(
          cart: cart,
          controller: TransactionController(remote: remote),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Secure checkout'), findsOneWidget);
    expect(find.text('Delivery address'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Order review'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Order review'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cash on delivery'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cash on delivery'), findsOneWidget);
    expect(find.textContaining('₹147.85'), findsWidgets);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
    expect(tester, meetsGuideline(labeledTapTargetGuideline));
    expect(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('checkout keeps a line price below its name at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final cartJson =
        _fixture('commerce_cart.fixture.json')! as Map<String, Object?>;
    final line =
        (cartJson['items']! as List<Object?>).single as Map<String, Object?>;
    const name = 'Everyday essentials for a neighbourhood grocery order';
    final remote = _FixtureTransactionRemote(
      quoteJson: {
        ..._fixture('checkout_quote.fixture.json')! as Map<String, Object?>,
        'items': [
          {
            ...line,
            'item_name': name,
            'line_total': {'amount_minor': 12850, 'currency': 'INR'},
          },
        ],
      },
    );
    final controller = TransactionController(remote: remote);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: CheckoutReviewScreen(
          cart: CustomerCart.fromJson(cartJson),
          controller: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      controller.state.quote?.items.single.itemName,
      name,
      reason: controller.state.message,
    );
    final title = find.text(name);
    await tester.scrollUntilVisible(
      find.text('Order review'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(title, findsOneWidget);
    await tester.ensureVisible(find.text('₹128.50'));
    expect(
      tester.getTopLeft(find.text('₹128.50')).dy,
      greaterThan(tester.getBottomLeft(title).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('activity exposes order lifecycle and reconciled points ledger', (
    tester,
  ) async {
    final controller = TransactionController(
      remote: _FixtureTransactionRemote(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CustomerActivityScreen(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('PLACED'), findsOneWidget);
    expect(find.text('Order #ORDER-SY'), findsOneWidget);
    expect(find.textContaining('order-synthetic-001'), findsNothing);
    expect(find.text('₹147.85'), findsOneWidget);
    await tester.tap(find.text('Points'));
    await tester.pumpAndSettle();
    expect(find.text('24000'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('WELCOME REWARD'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('WELCOME REWARD'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('online payment invokes provider handoff and stays recoverable', (
    tester,
  ) async {
    final launcher = _RecordingPaymentLauncher();
    final remote = _FixtureTransactionRemote();
    final cart = CustomerCart.fromJson(_fixture('commerce_cart.fixture.json'));
    await tester.pumpWidget(
      MaterialApp(
        home: CheckoutReviewScreen(
          cart: cart,
          controller: TransactionController(remote: remote),
          paymentLauncher: launcher,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Place order'));
    await tester.pumpAndSettle();
    expect(launcher.payment?.id, remote.paymentValue.id);
    expect(find.text('Check payment status'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wallet exposes referral, refill and reward campaign actions', (
    tester,
  ) async {
    final launcher = _RecordingPaymentLauncher();
    final remote = _FixtureTransactionRemote();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerActivityScreen(
            controller: TransactionController(remote: remote),
            paymentLauncher: launcher,
            initialTab: CustomerActivityTab.wallet,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Invite friends'), findsOneWidget);
    expect(find.textContaining('after their first paid order'), findsNothing);
    expect(find.textContaining('your friend earns'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('First local order'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('First local order'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Refill'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Refill'));
    await tester.pumpAndSettle();
    expect(remote.refillOfferID, 'refill-5000');
    expect(launcher.payment?.id, remote.paymentValue.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'wallet opens current reward status without claiming legacy awards',
    (tester) async {
      final rewards = _WalletRegistrationRemote();
      final controller = TransactionController(
        remote: _FixtureTransactionRemote(),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomerActivityScreen(
              controller: controller,
              initialTab: CustomerActivityTab.wallet,
              registrationRewards: rewards,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('your friend earns'), findsNothing);
      expect(rewards.statusCalls, 0);
      final link = find.byKey(const ValueKey('wallet-registration-rewards'));
      await tester.scrollUntilVisible(
        link,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(rewards.statusCalls, 1);
      expect(
        find.textContaining('This reward program is not currently available.'),
        findsOneWidget,
      );
      expect(rewards.rewardCommands, 0);
      expect(tester.takeException(), isNull);
    },
  );

  for (final locale in Planext4uLocalizations.supportedLocales) {
    testWidgets(
      '${locale.languageCode} wallet referral is readable at 320 px and 200% text',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final controller = TransactionController(
          remote: _FixtureTransactionRemote(),
        );
        addTearDown(controller.dispose);
        final copy = Planext4uLocalizations(locale).walletReferral;
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: Planext4uLocalizations.supportedLocales,
            localizationsDelegates:
                Planext4uLocalizations.localizationsDelegates,
            home: Scaffold(
              body: CustomerActivityScreen(
                controller: controller,
                initialTab: CustomerActivityTab.wallet,
                registrationRewards: _WalletRegistrationRemote(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final card = find.byKey(const ValueKey('wallet-referral'));
        await tester.scrollUntilVisible(
          card,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        expect(find.text(copy(WalletReferralText.invite)), findsOneWidget);
        expect(find.text(copy(WalletReferralText.explanation)), findsOneWidget);
        final code = find.text(copy(WalletReferralText.haveCode));
        await tester.ensureVisible(code);
        await tester.pumpAndSettle();
        await tester.tap(code);
        await tester.pumpAndSettle();
        expect(find.text(copy(WalletReferralText.useCode)), findsOneWidget);
        await tester.tap(
          find.text(
            MaterialLocalizations.of(
              tester.element(find.byType(AlertDialog)),
            ).cancelButtonLabel,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a referral dialog cannot submit to a replacement account', (
    tester,
  ) async {
    final oldRemote = _FixtureTransactionRemote(),
        newRemote = _FixtureTransactionRemote();
    final oldController = TransactionController(remote: oldRemote),
        newController = TransactionController(remote: newRemote);
    addTearDown(oldController.dispose);
    addTearDown(newController.dispose);
    final account = ValueNotifier<TransactionController>(oldController);
    addTearDown(account.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<TransactionController>(
          valueListenable: account,
          builder: (_, controller, child) => Scaffold(
            body: CustomerActivityScreen(
              controller: controller,
              initialTab: CustomerActivityTab.wallet,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final link = find.text('I have a referral code');
    await tester.scrollUntilVisible(
      link,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'OTHERINVITE');
    account.value = newController;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(oldRemote.appliedCodes, isEmpty);
    expect(newRemote.appliedCodes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'checkout replacement cannot launch a late original account payment through the new launcher',
    (tester) async {
      final oldRemote = _FixtureTransactionRemote()
        ..placeWait = Completer<void>();
      final oldController = TransactionController(remote: oldRemote),
          newController = TransactionController(
            remote: _FixtureTransactionRemote(),
          );
      addTearDown(oldController.dispose);
      addTearDown(newController.dispose);
      final oldLauncher = _RecordingPaymentLauncher(),
          newLauncher = _RecordingPaymentLauncher();
      final cart = CustomerCart.fromJson(
        _fixture('commerce_cart.fixture.json'),
      );
      Widget host(
        TransactionController controller,
        PaymentProviderLauncher launcher,
      ) => MaterialApp(
        home: CheckoutReviewScreen(
          cart: cart,
          controller: controller,
          paymentLauncher: launcher,
        ),
      );
      await tester.pumpWidget(host(oldController, oldLauncher));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Place order'));
      await tester.pump();
      await tester.pumpWidget(host(newController, newLauncher));
      await tester.pumpAndSettle();
      oldRemote.placeWait!.complete();
      await tester.pumpAndSettle();
      expect(oldLauncher.payment, isNull);
      expect(newLauncher.payment, isNull);
      expect(newController.state.payment, isNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'wallet replacement cannot launch a late original refill through the new launcher',
    (tester) async {
      final oldRemote = _FixtureTransactionRemote()
        ..refillWait = Completer<void>();
      final oldController = TransactionController(remote: oldRemote),
          newController = TransactionController(
            remote: _FixtureTransactionRemote(),
          );
      addTearDown(oldController.dispose);
      addTearDown(newController.dispose);
      final oldLauncher = _RecordingPaymentLauncher(),
          newLauncher = _RecordingPaymentLauncher();
      Widget host(
        TransactionController controller,
        PaymentProviderLauncher launcher,
      ) => MaterialApp(
        home: Scaffold(
          body: CustomerActivityScreen(
            controller: controller,
            paymentLauncher: launcher,
            initialTab: CustomerActivityTab.wallet,
          ),
        ),
      );
      await tester.pumpWidget(host(oldController, oldLauncher));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Refill'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Refill'));
      await tester.pump();
      await tester.pumpWidget(host(newController, newLauncher));
      await tester.pumpAndSettle();
      oldRemote.refillWait!.complete();
      await tester.pumpAndSettle();
      expect(oldLauncher.payment, isNull);
      expect(newLauncher.payment, isNull);
      expect(newController.state.payment, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('missing provider setup fails safely without losing the order', (
    tester,
  ) async {
    final remote = _FixtureTransactionRemote();
    final cart = CustomerCart.fromJson(_fixture('commerce_cart.fixture.json'));
    await tester.pumpWidget(
      MaterialApp(
        home: CheckoutReviewScreen(
          cart: cart,
          controller: TransactionController(remote: remote),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Place order'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Payment setup is temporarily unavailable'),
      findsOneWidget,
    );
    expect(find.text('Check payment status'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

void _catalogOrderActionTests() {
  testWidgets(
    'activity order rejects cancellation consent after a newer owner refresh',
    (tester) async {
      final original = _catalogOrder(actions: ['REQUEST_CANCELLATION']);
      final remote = _OrderActionRemote(original)
        ..readWait = Completer<CustomerOrder>();
      final controller = TransactionController(remote: remote);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CustomerActivityScreen(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Order #ORDER-SY'));
      await tester.pumpAndSettle();
      expect(find.byType(OrderDetailScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Refresh order'));
      await tester.pump();
      final cancel = find.text('Cancel order');
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(
        find.byType(TextField),
        'Reviewed the previous order',
      );
      remote.readWait!.complete(
        _catalogOrder(
          revision: 2,
          status: 'ACCEPTED',
          actions: ['REQUEST_CANCELLATION'],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      expect(remote.cancelled, isEmpty);
      expect(remote.reads, [original.id]);
      expect(find.text('ACCEPTED'), findsWidgets);
      expect(find.textContaining('Order details changed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'an open rating dialog cannot authorize a replacement owner or order',
    (tester) async {
      final original = _catalogOrder(
        status: 'COMPLETED',
        actions: ['RATE_ORDER'],
      );
      final other = _catalogOrder(
        id: 'other-owner-order-001',
        actions: ['REQUEST_CANCELLATION'],
      );
      final old = _OrderActionRemote(original);
      final replacement = _OrderActionRemote(other);
      final controller = TransactionController(remote: old);
      final otherController = TransactionController(remote: replacement);
      addTearDown(controller.dispose);
      addTearDown(otherController.dispose);
      await tester.pumpWidget(_orderHost(original, controller));
      await tester.pumpAndSettle();
      final rate = find.text('Rate order');
      await tester.ensureVisible(rate);
      await tester.tap(rate);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'Review for original order',
      );
      await tester.pumpWidget(_orderHost(other, otherController));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit rating'));
      await tester.pumpAndSettle();
      expect(old.rated, isEmpty);
      expect(replacement.rated, isEmpty);
      expect(find.text('Order #OTHER-OW'), findsOneWidget);
      expect(find.text('Cancel order'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'one confirmation stays authoritative over a held older read and repeated taps',
    (tester) async {
      final original = _catalogOrder(
        status: 'DELIVERED_PENDING_CONFIRMATION',
        actions: ['CONFIRM_DELIVERY'],
      );
      final remote = _OrderActionRemote(original)
        ..readWait = Completer<CustomerOrder>()
        ..confirmWait = Completer<CustomerOrder>();
      final controller = TransactionController(remote: remote);
      addTearDown(controller.dispose);
      await tester.pumpWidget(_orderHost(original, controller));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Refresh order'));
      await tester.pump();
      final confirm = find.widgetWithText(FilledButton, 'Confirm delivery');
      await tester.ensureVisible(confirm);
      final press = tester.widget<FilledButton>(confirm).onPressed!;
      press();
      press();
      await tester.pump();
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      expect(remote.confirmed, [original]);
      expect(await controller.confirmDelivery(original), isNull);
      remote.confirmWait!.complete(
        _catalogOrder(revision: 2, status: 'COMPLETED'),
      );
      await tester.pump();
      remote.readWait!.complete(original);
      await tester.pumpAndSettle();
      expect(controller.state.order?.revision, 2);
      expect(find.text('COMPLETED'), findsOneWidget);
      expect(confirm, findsNothing);
      expect(remote.confirmed, [original]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a lost return reply reads the exact owner order and submits one original return',
    (tester) async {
      final original = _catalogOrder(
        status: 'COMPLETED',
        actions: ['REQUEST_RETURN'],
      );
      final remote = _OrderActionRemote(original)
        ..committedReturn = _catalogOrder(
          revision: 2,
          status: 'RETURN_REQUESTED',
        );
      final controller = TransactionController(remote: remote);
      addTearDown(controller.dispose);
      await tester.pumpWidget(_orderHost(original, controller));
      await tester.pumpAndSettle();
      final action = find.text('Request return');
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'One item arrived damaged',
      );
      await tester.pump();
      final submit = find.widgetWithText(FilledButton, 'Submit return');
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(remote.returned, hasLength(1));
      expect(remote.returned.single.order, same(original));
      expect(remote.returned.single.reason, 'One item arrived damaged');
      expect(remote.returned.single.lines, [
        {'variant_id': original.lines.single.variantId, 'quantity': 1},
      ]);
      expect(remote.reads, [original.id]);
      expect(find.text('RETURN REQUESTED'), findsOneWidget);
      expect(find.textContaining('could not be confirmed'), findsOneWidget);
      expect(action, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a foreign mutation acknowledgement cannot replace this order or populate activity',
    (tester) async {
      final original = _catalogOrder(
        status: 'DELIVERED_PENDING_CONFIRMATION',
        actions: ['CONFIRM_DELIVERY'],
      );
      final remote = _OrderActionRemote(original)
        ..confirmWait = Completer<CustomerOrder>();
      final controller = TransactionController(remote: remote);
      addTearDown(controller.dispose);
      await tester.pumpWidget(_orderHost(original, controller));
      await tester.pumpAndSettle();
      final confirm = find.text('Confirm delivery');
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pump();
      remote.confirmWait!.complete(
        _catalogOrder(
          id: 'foreign-order-001',
          revision: 2,
          status: 'COMPLETED',
        ),
      );
      await tester.pumpAndSettle();
      expect(remote.reads, [original.id]);
      expect(controller.state.order, isNull);
      expect(controller.state.orders, isEmpty);
      expect(find.text('Order #ORDER-SY'), findsOneWidget);
      expect(find.text('Order #FOREIGN-'), findsNothing);
      expect(confirm, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

CustomerOrder _catalogOrder({
  String id = 'order-synthetic-001',
  int revision = 1,
  String status = 'PLACED',
  List<String> actions = const [],
}) => CustomerOrder.fromJson({
  ...(_fixture('order.fixture.json')! as Map<String, Object?>),
  'id': id,
  'revision': revision,
  'status': status,
  'allowed_actions': actions,
});

Widget _orderHost(CustomerOrder order, TransactionController controller) =>
    MaterialApp(
      home: OrderDetailScreen(order: order, controller: controller),
    );

final class _RecordingPaymentLauncher implements PaymentProviderLauncher {
  CustomerPayment? payment;

  @override
  Future<void> launch(CustomerPayment payment) async {
    this.payment = payment;
  }
}

Object? _fixture(String name) => jsonDecode(
  File(
    '${_workspaceRoot().path}/packages/api_client/contracts/$name',
  ).readAsStringSync(),
);
Directory _workspaceRoot() {
  var directory = Directory.current.absolute;
  while (directory.parent.path != directory.path) {
    if (File(
      '${directory.path}/packages/api_client/contracts/transaction.openapi.json',
    ).existsSync()) {
      return directory;
    }
    directory = directory.parent;
  }
  throw StateError('Workspace not found.');
}

final class _DeliverySelectionRemote extends _FixtureTransactionRemote {
  final secondId = 'slot-synthetic-alternate';
  final requestedSlots = <String>[];

  late final CheckoutQuote _alternateQuote = _loadSecondQuote();

  CheckoutQuote _loadSecondQuote() {
    final original =
        _fixture('checkout_quote.fixture.json')! as Map<String, Object?>;
    return CheckoutQuote.fromJson(<String, Object?>{
      ...original,
      'id': 'quote-synthetic-alternate',
      'delivery': <String, Object?>{
        ...original['delivery']! as Map<String, Object?>,
        'id': secondId,
        'window_start': '2026-08-29T10:00:00Z',
        'window_end': '2026-08-29T14:00:00Z',
      },
    });
  }

  @override
  Future<List<CustomerDeliverySlot>> deliverySlots() async => [
    quoteValue.delivery,
    _alternateQuote.delivery,
  ];

  @override
  Future<CheckoutQuote> quote({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    String? idempotencyKey,
  }) async {
    requestedSlots.add(deliverySlotId);
    return deliverySlotId == secondId ? _alternateQuote : quoteValue;
  }
}

class _FixtureTransactionRemote implements TransactionRemote {
  _FixtureTransactionRemote({Map<String, Object?>? quoteJson})
    : _quoteJson = quoteJson;
  final Map<String, Object?>? _quoteJson;
  late final CheckoutQuote quoteValue = CheckoutQuote.fromJson(
    _quoteJson ?? _fixture('checkout_quote.fixture.json'),
  );
  late final CustomerPayment paymentValue = CustomerPayment.fromJson(
    _fixture('payment.fixture.json'),
  );
  late final CustomerOrder orderValue = CustomerOrder.fromJson(
    _fixture('order.fixture.json'),
  );
  late final WalletAccount walletValue = WalletAccount.fromJson(
    _fixture('wallet.fixture.json'),
  );
  String? refillOfferID;
  final List<String> appliedCodes = [];
  Completer<void>? placeWait, refillWait;
  @override
  Future<List<CustomerAddress>> addresses() async => [quoteValue.address];
  @override
  Future<CustomerAddress> createAddress(
    CustomerAddressDraft value, {
    String? idempotencyKey,
  }) async => quoteValue.address;
  @override
  Future<CustomerAddress> updateAddress(
    CustomerAddress current,
    CustomerAddressDraft value, {
    String? idempotencyKey,
  }) async => current;
  @override
  Future<void> deleteAddress(
    CustomerAddress value, {
    String? idempotencyKey,
  }) async {}
  @override
  Future<List<CustomerDeliverySlot>> deliverySlots() async => [
    quoteValue.delivery,
  ];
  @override
  Future<CheckoutQuote> quote({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    String? idempotencyKey,
  }) async => quoteValue;
  @override
  Future<PlaceOrderResult> place({
    required String quoteId,
    required CustomerPaymentMethod method,
    String? idempotencyKey,
  }) async {
    if (placeWait != null) await placeWait!.future;
    final original = _fixture('order.fixture.json')! as Map<String, Object?>;
    final snapshot = Map<String, Object?>.from(original['snapshot']! as Map);
    snapshot['payment_method'] = method.wireValue;
    return PlaceOrderResult(
      quote: quoteValue,
      payment: paymentValue,
      order: CustomerOrder.fromJson({...original, 'snapshot': snapshot}),
    );
  }

  @override
  Future<CustomerPayment> payment(String id) async => paymentValue;
  @override
  Future<CustomerPayment> retryPayment(
    String id, {
    String? idempotencyKey,
  }) async => paymentValue;
  @override
  Future<List<CustomerOrder>> orders() async => [orderValue];
  @override
  Future<CustomerOrder> order(String id) async => orderValue;
  @override
  Future<WalletAccount> wallet() async => walletValue;
  @override
  Future<WalletExperience> walletExperience() async => WalletExperience(
    account: walletValue,
    referral: const ReferralProfile(
      code: 'P4UTEST001',
      shareUrl: 'https://planext4u.net/referral/P4UTEST001',
      senderPoints: 500,
      recipientPoints: 250,
      rewarded: false,
    ),
    refills: const [
      WalletRefillOffer(
        id: 'refill-5000',
        country: 'IN',
        points: 5000,
        bonusPoints: 250,
        price: CatalogMoney(amountMinor: 50000, currency: 'INR'),
        paymentMethods: [CustomerPaymentMethod.razorpay],
      ),
    ],
    campaigns: [
      RewardCampaign(
        id: 'first-order',
        title: 'First local order',
        description: 'Complete an eligible paid local order.',
        points: 100,
        endsAt: DateTime.utc(2026, 12, 31),
      ),
    ],
  );
  @override
  Future<ReferralProfile> applyReferral(String code) async {
    appliedCodes.add(code);
    return ReferralProfile(
      code: 'P4UTEST001',
      shareUrl: 'https://planext4u.net/referral/P4UTEST001',
      senderPoints: 500,
      recipientPoints: 250,
      pendingCode: code,
      rewarded: false,
    );
  }

  @override
  Future<WalletRefillResult> createWalletRefill({
    required String offerId,
    required CustomerPaymentMethod method,
  }) async {
    refillOfferID = offerId;
    if (refillWait != null) await refillWait!.future;
    final experience = await walletExperience();
    return WalletRefillResult(
      offer: experience.refills.single,
      payment: CustomerPayment(
        id: paymentValue.id,
        orderReference: paymentValue.orderReference,
        method: method,
        status: paymentValue.status,
        amount: experience.refills.single.price,
        allowedActions: paymentValue.allowedActions,
        updatedAt: paymentValue.updatedAt,
        clientHandoff: paymentValue.clientHandoff,
      ),
    );
  }

  @override
  Future<CustomerOrder> cancel({
    required CustomerOrder order,
    required String reason,
  }) async => order;
  @override
  Future<CustomerOrder> confirmDelivery(CustomerOrder order) async => order;
  @override
  Future<CustomerOrder> requestReturn({
    required CustomerOrder order,
    required List<Map<String, Object?>> lines,
    required String reason,
  }) async => order;
  @override
  Future<CustomerOrder> rate({
    required CustomerOrder order,
    required int score,
    required String comment,
  }) async => order;
}

final class _OrderActionRemote extends _FixtureTransactionRemote {
  _OrderActionRemote(this.current);
  CustomerOrder current;
  CustomerOrder? committedReturn;
  Completer<CustomerOrder>? readWait, confirmWait;
  final reads = <String>[];
  final cancelled = <CustomerOrder>[];
  final confirmed = <CustomerOrder>[];
  final rated = <CustomerOrder>[];
  final returned =
      <
        ({CustomerOrder order, List<Map<String, Object?>> lines, String reason})
      >[];

  @override
  Future<List<CustomerOrder>> orders() async => [current];
  @override
  Future<CustomerOrder> order(String id) async {
    reads.add(id);
    if (readWait case final held?) return held.future;
    return current;
  }

  @override
  Future<CustomerOrder> cancel({
    required CustomerOrder order,
    required String reason,
  }) async {
    cancelled.add(order);
    return current;
  }

  @override
  Future<CustomerOrder> confirmDelivery(CustomerOrder order) async {
    confirmed.add(order);
    if (confirmWait case final held?) return held.future;
    return current;
  }

  @override
  Future<CustomerOrder> rate({
    required CustomerOrder order,
    required int score,
    required String comment,
  }) async {
    rated.add(order);
    return current;
  }

  @override
  Future<CustomerOrder> requestReturn({
    required CustomerOrder order,
    required List<Map<String, Object?>> lines,
    required String reason,
  }) async {
    returned.add((order: order, lines: lines, reason: reason));
    if (committedReturn case final value?) {
      current = value;
      throw StateError(
        'Synthetic return response lost after the owner committed it.',
      );
    }
    return current;
  }
}

final class _WalletRegistrationRemote implements RegistrationRewardRemote {
  int statusCalls = 0, rewardCommands = 0;
  @override
  Future<RegistrationRewardStatus> status() async {
    statusCalls++;
    return const RegistrationRewardStatus(
      configured: false,
      country: 'IN',
      registration: RegistrationRewardOutcome(
        kind: 'REGISTRATION',
        state: 'NOT_CONFIGURED',
      ),
      onboarding: RegistrationRewardOutcome(
        kind: 'ONBOARDING',
        state: 'NOT_CONFIGURED',
      ),
    );
  }

  @override
  Future<RegistrationRewardOutcome> recoverRegistration() async {
    rewardCommands++;
    throw StateError('Reward mutation was not requested');
  }

  @override
  Future<RegistrationRewardOutcome> completeOnboarding() async {
    rewardCommands++;
    throw StateError('Reward mutation was not requested');
  }
}

final class _FirstAddressRemote extends _FixtureTransactionRemote {
  CustomerAddressDraft? savedDraft;

  @override
  Future<List<CustomerAddress>> addresses() async => [];

  @override
  Future<CustomerAddress> createAddress(
    CustomerAddressDraft value, {
    String? idempotencyKey,
  }) async {
    savedDraft = value;
    return quoteValue.address;
  }
}
