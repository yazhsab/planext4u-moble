import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

import 'catalog_test.dart' as catalog_fixture;
import 'payment_recovery_test.dart' as recovery_fixture;

CatalogController _catalog() => CatalogController(
  remote: catalog_fixture.FixedCatalogRemote(
    CustomerHomeProjection.fromJson(catalog_fixture.homeJson()),
  ),
  cache: MemoryCustomerHomeCache(),
);
Widget _host(
  CatalogController catalog,
  TransactionController controller,
  _Launcher launcher, {
  ServiceBookingController? bookings,
  GlobalKey<NavigatorState>? navigatorKey,
}) => MaterialApp(
  navigatorKey: navigatorKey,
  supportedLocales: Planext4uLocalizations.supportedLocales,
  localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
  home: CustomerHomeScreen(
    controller: catalog,
    transactionController: controller,
    paymentLauncher: launcher,
    serviceBookingController: bookings,
  ),
);

void main() {
  testWidgets('Tamil profile opens the full wallet title at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const locale = Locale('ta');
    const strings = Planext4uLocalizations(locale);
    final catalog = _catalog();
    final controller = TransactionController(remote: _Remote());
    addTearDown(catalog.dispose);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: Planext4uLocalizations.supportedLocales,
        localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
        home: CustomerHomeScreen(
          controller: catalog,
          transactionController: controller,
          initialDestination: CustomerDestination.profile,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final entry = find.byKey(const ValueKey('open-customer-wallet'));
    await tester.scrollUntilVisible(entry, 120);
    await Scrollable.ensureVisible(tester.element(entry), alignment: 0.4);
    await tester.pumpAndSettle();
    expect(entry.hitTestable(), findsOneWidget);
    expect(
      find.descendant(
        of: entry,
        matching: find.text(strings.walletRewardsSummary),
      ),
      findsOneWidget,
    );
    await tester.tap(entry);
    await tester.pumpAndSettle();
    final title = find.descendant(
      of: find.byType(AppBar),
      matching: find.text(strings.walletRewardsTitle),
    );
    final paragraph = tester.renderObject<RenderParagraph>(title);
    final titleBoxes = paragraph.getBoxesForSelection(
      TextSelection(
        baseOffset: 0,
        extentOffset: strings.walletRewardsTitle.length,
      ),
    );
    expect(titleBoxes, isNotEmpty);
    expect(titleBoxes.last.bottom, lessThanOrEqualTo(paragraph.size.height));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'lost catalog ACK before payment ID survives restart and renders Home and Account recovery safely',
    (tester) async {
      final f = recovery_fixture.Fixture(), remote = _Remote();
      final old = TransactionController(
        remote: remote,
        recoveryStore: f.store(recovery_fixture.customerA),
      );
      await old.createQuote(
        cartRevision: 1,
        addressId: 'address-synthetic-001',
        slotId: 'slot-synthetic-001',
      );
      expect(await old.place(CustomerPaymentMethod.razorpay), isNull);
      final command = await f.store(recovery_fixture.customerA).readCommand();
      expect(command?.kind, 'CATALOG_ORDER');
      old.dispose();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: f.store(recovery_fixture.customerA),
      );
      final catalog = _catalog();
      addTearDown(controller.dispose);
      addTearDown(catalog.dispose);
      await tester.pumpWidget(_host(catalog, controller, _Launcher()));
      await tester.pumpAndSettle();
      expect(controller.state.paymentConfirmationPending, isTrue);
      expect(controller.state.payment, isNull);
      expect(find.byType(MaterialBanner), findsOneWidget);
      expect(
        find.text('Payment status is temporarily unavailable.'),
        findsOneWidget,
      );
      expect(find.text('Retry payment'), findsNothing);
      expect(find.text('Check status'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Check status'));
      await tester.pumpAndSettle();
      expect(
        (await f.store(recovery_fixture.customerA).readCommand())!.key,
        command!.key,
      );
      expect(remote.placeKeys.toSet(), {command.key});
      await tester.tap(find.byIcon(Icons.person_outline));
      await tester.pumpAndSettle();
      expect(find.byType(MaterialBanner), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'foreign-kind pending command preserves the original wallet or booking review instruction',
    (tester) async {
      final f = recovery_fixture.Fixture();
      final store = f.store(recovery_fixture.customerA);
      await store.saveCommand(
        PaymentCommandAttempt(
          kind: 'CASH_TOPUP',
          key: 'original-cash-topup-key',
          terms: {
            'operation': 'CREATE',
            'amount_minor': 1000,
            'currency': 'INR',
            'payment_method': 'RAZORPAY',
            'consented': true,
          },
        ),
      );
      final remote = _Remote();
      final controller = TransactionController(
        remote: remote,
        recoveryStore: store,
      );
      final catalog = _catalog();
      addTearDown(controller.dispose);
      addTearDown(catalog.dispose);
      await tester.pumpWidget(_host(catalog, controller, _Launcher()));
      await tester.pumpAndSettle();
      expect(controller.state.payment, isNull);
      expect(controller.state.paymentConfirmationPending, isTrue);
      expect(
        find.textContaining('Open its original wallet or booking'),
        findsOneWidget,
      );
      expect(find.text('Retry payment'), findsNothing);
      expect(remote.placeKeys, isEmpty);
      expect((await store.readCommand())?.kind, 'CASH_TOPUP');
      expect(tester.takeException(), isNull);
    },
  );
  for (final rebind in [true, false]) {
    testWidgets(
      'delayed recovery address cannot open an old service route after ${rebind ? 'account/controller replacement' : 'booking controller disposal before rebuild'}',
      (tester) async {
        final f = recovery_fixture.Fixture();
        final store = f.store(recovery_fixture.customerA);
        await store.saveCommand(
          PaymentCommandAttempt(
            kind: 'BOOKING_BALANCE',
            key: 'original-booking-key',
            terms: {'booking_id': 'booking-a'},
          ),
        );
        final remoteA = _Remote()
          ..addressesWait = Completer<List<CustomerAddress>>();
        final a = TransactionController(remote: remoteA, recoveryStore: store),
            b = TransactionController(remote: _Remote());
        final serviceA = _ServiceRemote(), serviceB = _ServiceRemote();
        final bookingsA = ServiceBookingController(remote: serviceA),
            bookingsB = ServiceBookingController(remote: serviceB);
        final catalog = _catalog();
        final oldLauncher = _Launcher(), newLauncher = _Launcher();
        addTearDown(a.dispose);
        addTearDown(b.dispose);
        addTearDown(() {
          if (!bookingsA.isDisposed) bookingsA.dispose();
        });
        addTearDown(bookingsB.dispose);
        addTearDown(catalog.dispose);
        await tester.pumpWidget(
          _host(catalog, a, oldLauncher, bookings: bookingsA),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.person_outline));
        await tester.pumpAndSettle();
        final bookingEntry = find.text('Local service bookings');
        await tester.scrollUntilVisible(bookingEntry.hitTestable(), 120);
        await tester.tap(bookingEntry);
        await tester.pump();
        expect(remoteA.addressReads, 1);
        if (rebind) {
          await tester.pumpWidget(
            _host(catalog, b, newLauncher, bookings: bookingsB),
          );
          await tester.pumpAndSettle();
        } else {
          bookingsA.dispose();
        }
        remoteA.addressesWait!.complete([
          CheckoutQuote.fromJson(
            _fixture('checkout_quote.fixture.json'),
          ).address,
        ]);
        await tester.pumpAndSettle();
        expect(find.byType(ServiceBookingScreen), findsNothing);
        expect(serviceA.calls, 0);
        expect(serviceB.calls, 0);
        expect(oldLauncher.ids, isEmpty);
        expect(newLauncher.ids, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final replaceController in [true, false]) {
    testWidgets(
      'late Home retry cannot launch through a ${replaceController ? 'replacement controller' : 'replacement launcher'}',
      (tester) async {
        final remoteA = _Remote()..retryWait = Completer<CustomerPayment>();
        final store = MemoryPaymentRecoveryStore();
        await store.save('payment-synthetic-001');
        final a = TransactionController(remote: remoteA, recoveryStore: store),
            b = TransactionController(remote: _Remote());
        final catalog = _catalog();
        final oldLauncher = _Launcher(), newLauncher = _Launcher();
        addTearDown(a.dispose);
        addTearDown(b.dispose);
        addTearDown(catalog.dispose);
        await tester.pumpWidget(_host(catalog, a, oldLauncher));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Retry payment'));
        await tester.pump();
        expect(remoteA.retries, 1);
        await tester.pumpWidget(
          _host(catalog, replaceController ? b : a, newLauncher),
        );
        await tester.pumpAndSettle();
        final reads = remoteA.paymentReads;
        remoteA.retryWait!.complete(_payment('PROVIDER_ORDER_CREATED'));
        await tester.pumpAndSettle();
        expect(oldLauncher.ids, isEmpty);
        expect(newLauncher.ids, isEmpty);
        expect(remoteA.paymentReads, reads);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'covered Home retry never opens bank checkout and releases its busy latch when uncovered',
    (tester) async {
      final remote = _Remote()..retryWait = Completer<CustomerPayment>();
      final store = MemoryPaymentRecoveryStore();
      await store.save('payment-synthetic-001');
      final controller = TransactionController(
            remote: remote,
            recoveryStore: store,
          ),
          catalog = _catalog();
      final launcher = _Launcher();
      final navigator = GlobalKey<NavigatorState>();
      addTearDown(controller.dispose);
      addTearDown(catalog.dispose);
      await tester.pumpWidget(
        _host(catalog, controller, launcher, navigatorKey: navigator),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry payment'));
      await tester.pump();
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Privacy review')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      remote.retryWait!.complete(_payment('PROVIDER_ORDER_CREATED'));
      await tester.pumpAndSettle();
      expect(launcher.ids, isEmpty);
      expect(find.text('Privacy review'), findsOneWidget);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Check status'))
            .onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('terminal retry ACK never opens a stale native checkout', (
    tester,
  ) async {
    final remote = _Remote()..retryStatus = 'CAPTURED';
    final store = MemoryPaymentRecoveryStore();
    await store.save('payment-synthetic-001');
    final controller = TransactionController(
      remote: remote,
      recoveryStore: store,
    );
    final catalog = _catalog(), launcher = _Launcher();
    addTearDown(controller.dispose);
    addTearDown(catalog.dispose);
    await tester.pumpWidget(_host(catalog, controller, launcher));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry payment'));
    await tester.pumpAndSettle();
    expect(remote.retries, 1);
    expect(launcher.ids, isEmpty);
    expect(controller.state.payment?.successful, isTrue);
    expect(tester.takeException(), isNull);
  });
}

Object? _fixture(String name) {
  var d = Directory.current.absolute;
  while (d.parent.path != d.path) {
    final file = File('${d.path}/packages/api_client/contracts/$name');
    if (file.existsSync()) return jsonDecode(file.readAsStringSync());
    d = d.parent;
  }
  throw StateError('Fixture unavailable');
}

CustomerPayment _payment(String status) {
  final value = Map<String, Object?>.from(
    _fixture('payment.fixture.json')! as Map,
  );
  value['status'] = status;
  value['allowed_actions'] = status == 'FAILED_RETRYABLE'
      ? ['RETRY']
      : ['CHECK_STATUS'];
  return CustomerPayment.fromJson(value);
}

final class _Launcher implements PaymentProviderLauncher {
  final ids = <String>[];
  @override
  Future<void> launch(CustomerPayment payment) async {
    ids.add(payment.id);
  }
}

final class _Remote implements TransactionRemote {
  final placeKeys = <String?>[];
  int retries = 0, paymentReads = 0;
  String retryStatus = 'PROVIDER_ORDER_CREATED';
  Completer<CustomerPayment>? retryWait;
  Completer<List<CustomerAddress>>? addressesWait;
  int addressReads = 0;
  @override
  Future<List<CustomerAddress>> addresses() async {
    addressReads++;
    if (addressesWait != null) return addressesWait!.future;
    return [
      CheckoutQuote.fromJson(_fixture('checkout_quote.fixture.json')).address,
    ];
  }

  @override
  Future<CheckoutQuote> quote({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    String? idempotencyKey,
  }) async => CheckoutQuote.fromJson(_fixture('checkout_quote.fixture.json'));
  @override
  Future<PlaceOrderResult> place({
    required String quoteId,
    required CustomerPaymentMethod method,
    String? idempotencyKey,
  }) async {
    placeKeys.add(idempotencyKey);
    throw StateError('Original response unavailable before payment ID');
  }

  @override
  Future<CustomerPayment> payment(String id) async {
    paymentReads++;
    return _payment('FAILED_RETRYABLE');
  }

  @override
  Future<CustomerPayment> retryPayment(
    String id, {
    String? idempotencyKey,
  }) async {
    retries++;
    if (retryWait != null) return retryWait!.future;
    return _payment(retryStatus);
  }

  @override
  Future<List<CustomerOrder>> orders() async => [];
  @override
  Future<WalletExperience> walletExperience() async => const WalletExperience(
    account: WalletAccount(balance: 0, entries: []),
    referral: ReferralProfile(
      code: 'P4UTEST001',
      shareUrl: '',
      senderPoints: 500,
      recipientPoints: 250,
      rewarded: false,
    ),
    refills: [],
    campaigns: [],
  );
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError(invocation.memberName.toString());
}

final class _ServiceRemote implements ServiceBookingRemote {
  int calls = 0;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls++;
    throw UnsupportedError(invocation.memberName.toString());
  }
}
