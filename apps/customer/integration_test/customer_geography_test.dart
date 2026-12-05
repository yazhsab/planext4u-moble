import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_config/planext4u_config.dart';
import 'package:planext4u_customer/main.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  Map<String, dynamic>? fixture;
  final completed = <Map<String, Object?>>[];
  final screenshotNames = <String>[];

  for (final language in ['en', 'ta']) {
    testWidgets(
      'signed India location and booking journey $language',
      (tester) async {
        fixture ??= (await tester.runAsync(_bootstrap))!;
        final data = fixture!;
        expect(data['country'], 'IN');
        expect(data['currency'], 'INR');
        tester.platformDispatcher.textScaleFactorTestValue = language == 'ta'
            ? 2
            : 1;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // Use one deterministic keyboard client for programmatic native test
        // entry. Real IME callbacks must not overwrite injected edits.
        binding.testTextInput.register();
        addTearDown(binding.testTextInput.unregister);
        final transport = _FixtureTransport();
        final client = ApiClient(
          baseUrl: Uri.parse(data['endpoint'] as String),
          transport: transport,
          authSession: _FixtureSession(data['token'] as String),
          retryBudget: const ApiRetryBudget(maxAttempts: 1),
        );
        late final CatalogLocationController locations;
        final catalogApi = CatalogApi(
          client,
          locationScopeProvider: () => locations.scope,
          onLocationRequired: () => locations.observeRequired(),
        );
        locations = CatalogLocationController(remote: catalogApi);
        final home = CatalogController(
          remote: catalogApi,
          cache: MemoryCustomerHomeCache(),
          locations: locations,
        );
        final market = MarketplaceController(
          remote: catalogApi,
          locations: locations,
        );
        final cart = CartController(remote: CartApi(client));
        final transactions = TransactionController(
          remote: TransactionApi(client),
        );
        final bookings = ServiceBookingController(
          remote: ServiceBookingApi(client),
        );
        addTearDown(() {
          home.dispose();
          market.dispose();
          cart.dispose();
          transactions.dispose();
          bookings.dispose();
          locations.dispose();
          transport.close();
        });
        expect(await tester.runAsync(locations.load), isTrue);
        expect(locations.scope.requiresLocation, isTrue);
        final strings = Planext4uLocalizations(Locale(language));

        Future<void> waitFor(bool Function() ready) async {
          final watch = Stopwatch()..start();
          while (!ready() && watch.elapsed < const Duration(seconds: 20)) {
            await tester.pump(const Duration(milliseconds: 80));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 40)),
            );
          }
          expect(
            ready(),
            isTrue,
            reason:
                'Native journey state did not arrive: '
                'Home=${home.state.status.name}, scope=${locations.scope.revision}, '
                'market=${market.state.status.name}, bookings=${bookings.state.status.name}, '
                'bookingMessage=${bookings.state.message}, tender=${transport.tenderTrace}.',
          );
          expect(tester.takeException(), isNull);
        }

        Future<void> tap(Finder finder) async {
          await waitFor(() => finder.evaluate().isNotEmpty);
          await tester.ensureVisible(finder.first);
          await tester.pumpAndSettle();
          await tester.tap(finder.first);
          await tester.pump();
        }

        Future<void> revealFormControl(Finder finder) async {
          if (finder.evaluate().isNotEmpty) {
            await tester.ensureVisible(finder.first);
          } else {
            final pageScroll = find
                .byWidgetPredicate(
                  (widget) =>
                      widget is Scrollable &&
                      widget.axisDirection == AxisDirection.down,
                )
                .first;
            final position = tester.state<ScrollableState>(pageScroll).position;
            position.jumpTo(position.minScrollExtent);
            await tester.pumpAndSettle();
            await tester.scrollUntilVisible(
              finder,
              250,
              scrollable: pageScroll,
              maxScrolls: 40,
            );
          }
          await tester.pumpAndSettle();
        }

        Future<void> enterFormText(Finder finder, String text) async {
          await revealFormControl(finder);
          await tester.enterText(finder, text);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<EditableText>(
                  find.descendant(
                    of: finder,
                    matching: find.byType(EditableText),
                  ),
                )
                .controller
                .text,
            text,
          );
        }

        Future<void> tapFormControl(Finder finder) async {
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await revealFormControl(finder);
          await tap(finder);
        }

        Future<void> choose(String id) async {
          await tapFormControl(
            find.byKey(const ValueKey('choose-catalog-location')),
          );
          await tap(find.byKey(ValueKey('catalog-location-$id')));
          await waitFor(
            () =>
                locations.scope.location?.addressId == id &&
                home.state.status == CatalogStatus.ready,
          );
        }

        Future<void> capture(String name) async {
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await waitFor(() {
            final pages = find.byType(Scaffold);
            if (pages.evaluate().isEmpty) return false;
            final route = ModalRoute.of(tester.element(pages.last));
            return (route?.isCurrent ?? true) &&
                (route?.animation == null ||
                    route!.animation!.status == AnimationStatus.completed) &&
                (route?.secondaryAnimation == null ||
                    route!.secondaryAnimation!.status ==
                        AnimationStatus.dismissed);
          });
          if (Platform.isIOS) {
            // UIKit snapshots can precede native presentation of the settled
            // Flutter route. Wait for the compositor before sampling it.
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 500)),
            );
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
          final screenshotName = '$language-$name';
          final bytes = await binding.takeScreenshot(screenshotName);
          final directory = Directory(
            '${Directory.systemTemp.path}/p4u-geography-352',
          );
          await tester.runAsync(() async {
            await directory.create(recursive: true);
            await File(
              '${directory.path}/$screenshotName.png',
            ).writeAsBytes(bytes, flush: true);
          });
          screenshotNames.add(screenshotName);
          // Keep large image byte arrays out of the VM-service test result.
          // The host copies these native files before removing the test app.
          binding.reportData!
            ..remove('screenshots')
            ..['native_screenshot_directory'] = directory.path
            ..['native_screenshot_names'] = screenshotNames;
        }

        await tester.pumpWidget(
          CustomerApp(
            key: ValueKey('geography-$language'),
            config: AppConfig.parse(
              rawEnvironment: 'development',
              rawApiBaseUrl: data['endpoint'] as String,
              rawCountry: 'IN',
            ),
            locale: Locale(language),
            catalogController: home,
            marketplaceController: market,
            cartController: cart,
            transactionController: transactions,
            serviceBookingController: bookings,
          ),
        );
        if (Platform.isAndroid) {
          await binding.convertFlutterSurfaceToImage();
          await tester.pump();
        }
        await waitFor(() => home.state.status == CatalogStatus.ready);
        expect(home.state.home?.featuredItems, isEmpty);
        await choose(data['near'] as String);
        expect(
          home.state.home!.featuredItems.map((v) => v.id),
          contains(data['local_item']),
        );
        expect(
          home
              .state
              .home!
              .serviceCollections['local-services']
              ?.items
              .single
              .serviceId,
          data['service'],
        );
        await capture('nearby-home');
        await tap(find.byKey(const ValueKey('home-module-shop')));
        await waitFor(() => market.state.status == MarketplaceStatus.ready);
        expect(
          market.state.results.map((v) => v.id),
          contains(data['local_item']),
        );
        await capture('nearby-catalog');
        await tapFormControl(find.text('Local repair kit'));
        await waitFor(
          () => market.state.selectedItem?.id == data['local_item'],
        );
        await tapFormControl(find.text('Q&A'));
        await tapFormControl(find.text('Ask a question'));
        await enterFormText(
          find.widgetWithText(TextField, 'Your question'),
          'Can this be delivered to my approved location?',
        );
        await tapFormControl(find.text('Submit question'));
        await waitFor(
          () => find
              .text('Your question was sent to the seller.')
              .evaluate()
              .isNotEmpty,
        );
        await tap(find.byType(BackButton));
        await tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(strings.homeTitle),
          ),
        );
        await choose(data['far'] as String);
        expect(
          home.state.home!.featuredItems.map((v) => v.id),
          isNot(contains(data['local_item'])),
        );
        expect(
          home.state.home!.featuredItems.map((v) => v.id),
          contains(data['national_item']),
        );
        expect(home.state.home!.serviceCollections['local-services'], isNull);
        await capture('outside-local-radius');
        await choose(data['near'] as String);
        await tap(find.byKey(const ValueKey('home-module-services')));
        await waitFor(
          () =>
              bookings.directoryLocation?.addressId == data['near'] &&
              bookings.state.offerings.isNotEmpty,
        );
        await capture('service-directory');
        await tap(find.text('Chennai home repair'));
        await waitFor(
          () =>
              bookings.state.slots.isNotEmpty &&
              bookings.state.addresses.isNotEmpty,
        );
        expect(bookings.state.addresses.map((v) => v.id), [data['near']]);
        await tapFormControl(
          find.byKey(ValueKey('service-slot-${data['slot']}')),
        );
        await waitFor(() => bookings.state.hold != null);
        expect(bookings.supportsReviewedTender, isTrue);
        await enterFormText(
          find.byKey(const ValueKey('service-tender-points')),
          '11',
        );
        await tapFormControl(
          find.byKey(const ValueKey('review-service-tender')),
        );
        await waitFor(
          () => bookings.state.status == ServiceBookingStatus.failure,
        );
        expect(bookings.tenderQuote, isNull);
        await enterFormText(
          find.byKey(const ValueKey('service-tender-points')),
          '0',
        );
        await enterFormText(
          find.byKey(const ValueKey('service-tender-cash')),
          '500.00',
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tapFormControl(
          find.byKey(const ValueKey('review-service-tender')),
        );
        await waitFor(
          () => bookings.state.status != ServiceBookingStatus.submitting,
        );
        expect(bookings.tenderQuote, isNotNull, reason: transport.tenderTrace);
        expect(
          bookings.tenderQuote!.summary.cashWalletApplied.amountMinor,
          50000,
        );
        expect(bookings.tenderQuote!.summary.externalDue.amountMinor, 0);
        await capture('reviewed-appointment-ist');
        await tapFormControl(
          find.byKey(const ValueKey('create-service-booking')),
        );
        await waitFor(
          () => find.byType(ServiceBookingDetailScreen).evaluate().isNotEmpty,
        );
        final created = bookings.state.booking!;
        expect(created.serviceAddress?.addressId, data['near']);
        expect(created.status, 'REQUESTED');
        await capture('booked-original-address');
        await revealFormControl(find.text(strings.payment));
        expect(
          find.text(
            '${strings.serviceBookingPayment(ServiceBookingPaymentText.walletMoney)} • '
            '${strings.serviceBookingPayment(ServiceBookingPaymentText.captured)}',
          ),
          findsOneWidget,
        );
        await capture('booked-payment-sources');
        await tap(find.byType(BackButton));
        await tap(find.byType(BackButton));
        await choose(data['far'] as String);
        await tap(find.byKey(const ValueKey('home-module-services')));
        await waitFor(
          () => bookings.directoryLocation?.addressId == data['far'],
        );
        expect(bookings.state.offerings, isEmpty);
        await tap(find.text('Bookings'));
        await waitFor(
          () => bookings.state.bookings.any((v) => v.id == created.id),
        );
        await tapFormControl(
          find.byKey(ValueKey('service-booking-${created.id}')),
        );
        await tapFormControl(find.text('Reschedule'));
        await waitFor(() => bookings.state.slots.isNotEmpty);
        expect(bookings.state.addresses.map((v) => v.id), [data['near']]);
        await capture('reschedule-original-address-ist');
        await tapFormControl(
          find.byKey(ValueKey('reschedule-slot-${data['second_slot']}')),
        );
        await enterFormText(
          find.widgetWithText(TextField, 'Reason'),
          'Customer approved a new appointment time',
        );
        await tapFormControl(find.text('Confirm new time'));
        await waitFor(
          () =>
              bookings.state.booking?.id == created.id &&
              bookings.state.booking?.rescheduleCount == 1,
        );
        expect(bookings.state.booking!.serviceAddress?.addressId, data['near']);
        expect(bookings.state.booking!.slot.id, data['second_slot']);
        expect(bookings.state.booking!.payment.id, created.payment.id);
        expect(
          bookings.state.booking!.tender?.cashWalletApplied.amountMinor,
          50000,
        );
        await capture('rescheduled-once');
        completed.add({
          'locale': language,
          'text_scale': language == 'ta' ? 2 : 1,
          'home_catalog_service_location_verified': true,
          'local_radius_and_national_visibility_verified': true,
          'local_vendor_point_cap_verified': true,
          'reviewed_cash_wallet_minor': 50000,
          'reschedule_retains_original_address_and_payment': true,
        });
        binding.reportData = {
          ...?binding.reportData,
          'status': 'passed',
          'country': 'IN',
          'currency': 'INR',
          'source_sha256': const String.fromEnvironment(
            'GEOGRAPHY_SOURCE_SHA256',
          ),
          'native_journeys': completed,
        };
        await tester.pumpWidget(const SizedBox.shrink());
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
  }
}

// This fixture records only synthetic tender bodies, never credentials or
// headers, so native failures expose the exact client/server contract.
final class _FixtureTransport implements ApiTransport {
  final _delegate = IoApiTransport();
  String? tenderTrace;

  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    final response = await _delegate.send(
      request,
      timeout: timeout,
      cancellationToken: cancellationToken,
    );
    if (request.url.path.endsWith('/tender-quote')) {
      tenderTrace = jsonEncode({
        'request': jsonDecode(utf8.decode(request.body!)),
        'status': response.statusCode,
        'response': jsonDecode(utf8.decode(response.body)),
      });
    }
    return response;
  }

  void close() => _delegate.close();
}

Future<Map<String, dynamic>> _bootstrap() async {
  const raw = String.fromEnvironment('GEOGRAPHY_FIXTURE_BOOTSTRAP');
  final uri = Uri.parse(raw);
  if (uri.scheme != 'http' ||
      !['127.0.0.1', '10.0.2.2'].contains(uri.host) ||
      !uri.path.startsWith('/fixture/')) {
    throw StateError('An isolated local geographic fixture is required.');
  }
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(uri)).close();
    if (response.statusCode != 200) {
      throw StateError('Native bootstrap unavailable.');
    }
    return jsonDecode(await response.transform(utf8.decoder).join())
        as Map<String, dynamic>;
  } finally {
    client.close(force: true);
  }
}

final class _FixtureSession implements ApiAuthSession {
  const _FixtureSession(this.token);
  final String token;
  @override
  Future<String?> accessToken() async => token;
  @override
  Future<bool> refresh() async => false;
}
