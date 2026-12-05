import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_config/planext4u_config.dart';
import 'package:planext4u_customer/main.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  testWidgets('manual Google results display provider attribution', (
    tester,
  ) async {
    final fixture = await _FtuxFixture.create();
    fixture.geocoding.responses['600001'] = Future.value(const [
      GeocodeCandidate(
        id: 'synthetic-place',
        label: 'Chennai 600001, India',
        locality: 'Chennai',
        postalCode: '600001',
        latitude: 13.08,
        longitude: 80.27,
        source: 'GOOGLE_MAPS',
      ),
    ]);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow serviceability check').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose location manually').hitTestable());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '600001');
    await tester.pump();
    await tester.tap(find.text('Search').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Chennai 600001, India'), findsOneWidget);
    expect(find.text('Google Maps'), findsOneWidget);
    expect(fixture.locationStore.writes, 0);
    expect(fixture.serviceability.calls, 0);
    expect(tester.takeException(), isNull);
  });
  for (final brightness in Brightness.values) {
    testWidgets(
      'location introduction and permission choice have an opaque $brightness page',
      (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final fixture = await _FtuxFixture.create();
        await tester.pumpWidget(fixture.app());
        await tester.pumpAndSettle();
        void expectOpaquePage(String title) {
          final surfaces = tester.widgetList<Material>(
            find.ancestor(
              of: find.text(title),
              matching: find.byType(Material),
            ),
          );
          expect(
            surfaces.any((surface) => surface.color?.a == 1),
            isTrue,
            reason:
                'Location setup must paint its themed page instead of exposing the native black window.',
          );
        }

        expectOpaquePage('Find what is available nearby');
        await tester.scrollUntilVisible(
          find.text('Allow serviceability check'),
          200,
        );
        await tester.tap(find.text('Allow serviceability check'));
        await tester.pumpAndSettle();
        expectOpaquePage('Find services near you');
        expect(
          tester.getCenter(find.text('Find services near you')).dx,
          closeTo(
            tester.view.physicalSize.width / tester.view.devicePixelRatio / 2,
            1,
          ),
          reason: 'The location page must fill and center within the viewport.',
        );
        expect(find.text('Continue without location'), findsOneWidget);
        fixture.expectNoLocationEffects();
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'optional location can be skipped to reach policies and reward status without location effects',
    (tester) async {
      final fixture = await _FtuxFixture.create();
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      expect(find.text('Find what is available nearby'), findsOneWidget);

      await tester.tap(find.text('Continue without location'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      expect(find.text('Synthetic FTUX customer'), findsOneWidget);
      final privacy = find.byKey(
        const ValueKey('customer-consent-preferences'),
      );
      await tester.scrollUntilVisible(privacy.hitTestable(), 160);
      await tester.tap(privacy);
      await tester.pumpAndSettle();
      expect(find.text('Terms of service'), findsOneWidget);
      expect(find.text('Privacy policy'), findsOneWidget);
      expect(
        tester.widgetList<Switch>(find.byType(Switch)).every((s) => !s.value),
        isTrue,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      final rewards = find.byKey(const ValueKey('open-registration-rewards'));
      await tester.scrollUntilVisible(rewards.hitTestable(), -160);
      await tester.tap(rewards);
      await tester.pumpAndSettle();
      expect(find.text('Your account rewards'), findsOneWidget);
      expect(fixture.rewards.reads, 1);
      expect(fixture.rewards.writes, 0);
      fixture.expectNoLocationEffects();
      expect(fixture.consentRemote.writes, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('location can be skipped after an explicit consent grant', (
    tester,
  ) async {
    final fixture = await _FtuxFixture.create();
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Allow serviceability check'),
      200,
    );
    await tester.tap(find.text('Allow serviceability check'));
    await tester.pumpAndSettle();
    expect(find.text('Use my location'), findsOneWidget);
    expect(fixture.consentRemote.writes, 1);
    await tester.tap(find.text('Continue without location'));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsOneWidget);
    fixture.expectNoLocationEffects();
    expect(fixture.consentRemote.writes, 1);
  });

  testWidgets('missing optional location policy permits account access', (
    tester,
  ) async {
    final fixture = await _FtuxFixture.create(locationPolicy: false);
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    expect(find.text('Location policy unavailable'), findsOneWidget);
    await tester.tap(find.text('Continue without location'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('customer-consent-preferences')),
      200,
    );
    expect(
      find.byKey(const ValueKey('customer-consent-preferences')),
      findsOneWidget,
    );
    fixture.expectNoLocationEffects();
    expect(fixture.consentRemote.writes, 0);
  });

  testWidgets('location skip resets when account controllers change', (
    tester,
  ) async {
    final first = await _FtuxFixture.create();
    await tester.pumpWidget(first.app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue without location'));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsOneWidget);
    final second = await _FtuxFixture.create();
    await tester.pumpWidget(second.app());
    await tester.pumpAndSettle();
    expect(find.text('Find what is available nearby'), findsOneWidget);
    expect(find.text('Account'), findsNothing);
    first.expectNoLocationEffects();
    second.expectNoLocationEffects();
    expect(first.consentRemote.writes + second.consentRemote.writes, 0);
  });

  testWidgets(
    'an account remembers its skip after a complete app widget restart',
    (tester) async {
      final storage = _FtuxLocationStore();
      final first = await _FtuxFixture.create(locationStore: storage);
      await tester.pumpWidget(first.app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('continue-without-location')));
      await tester.pumpAndSettle();
      expect(storage.skip, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final restarted = await _FtuxFixture.create(locationStore: storage);
      await tester.pumpWidget(restarted.app());
      await tester.pumpAndSettle();
      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Continue without location'), findsNothing);
      expect(storage.skipWrites, 1);
      first.expectNoLocationEffects();
      restarted.expectNoLocationEffects();
      expect(restarted.consentRemote.writes, 0);
    },
  );
  testWidgets(
    'a skipped account can explicitly reopen onboarding and remember a manual replacement',
    (tester) async {
      final fixture = await _FtuxFixture.create();
      fixture.geocoding.responses['Chennai'] = Future.value(const [
        GeocodeCandidate(
          id: 'new-area',
          label: 'Chennai test area',
          locality: 'Chennai',
          postalCode: '600001',
          latitude: 13,
          longitude: 80,
        ),
      ]);
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('continue-without-location')));
      await tester.pumpAndSettle();
      expect(fixture.locationStore.skip, isTrue);
      await tester.tap(find.text('Choose location manually').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Allow serviceability check'), findsOneWidget);
      expect(fixture.locationStore.skip, isTrue);
      fixture.expectNoLocationEffects();
      await tester.tap(find.text('Allow serviceability check').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose location manually').hitTestable());
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Chennai');
      await tester.pump();
      await tester.tap(find.text('Search').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chennai test area').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Chennai test area'), findsOneWidget);
      expect(fixture.locationStore.skip, isFalse);
      expect(fixture.locationStore.writes, 1);
      expect(fixture.serviceability.calls, 1);
      expect(fixture.consentRemote.writes, 1);
      expect(fixture.platform.calls, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'an existing location can be replaced by an explicit skip without another GPS request',
    (tester) async {
      final fixture = await _FtuxFixture.create();
      await fixture.consent.setConsent(
        purpose: ConsentPurpose.locationServiceability,
        granted: true,
        policyVersion: 'ftux-policy-v1',
      );
      await fixture.location.selectManual(
        ServiceLocation(
          latitude: 13,
          longitude: 80,
          accuracyMetres: 0,
          capturedAt: DateTime.now().toUtc(),
          label: 'Existing selected area',
        ),
      );
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Existing selected area').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Find services near you'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('continue-without-location')));
      await tester.pumpAndSettle();
      expect(find.text('Account'), findsOneWidget);
      expect(fixture.locationStore.skip, isTrue);
      expect(fixture.locationStore.writes, 0);
      expect(fixture.location.state.location, isNull);
      expect(fixture.platform.calls, isEmpty);
      expect(fixture.serviceability.calls, 1);
    },
  );

  testWidgets(
    'a delayed old account choice cannot open the replacement account',
    (tester) async {
      final first = await _FtuxFixture.create();
      first.locationStore.skipReadGate = Completer<bool>();
      await tester.pumpWidget(first.app());
      await tester.pump();
      final next = await _FtuxFixture.create();
      await tester.pumpWidget(next.app());
      await tester.pumpAndSettle();
      first.locationStore.skipReadGate!.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('Find what is available nearby'), findsOneWidget);
      expect(find.text('Account'), findsNothing);
      next.expectNoLocationEffects();
    },
  );
  testWidgets(
    'skip remains available while a preference is loading and beats its late result',
    (tester) async {
      final fixture = await _FtuxFixture.create();
      fixture.locationStore.skipReadGate = Completer<bool>();
      await tester.pumpWidget(fixture.app());
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('continue-without-location')));
      await tester.pumpAndSettle();
      fixture.locationStore.skipReadGate!.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Find what is available nearby'), findsNothing);
      expect(fixture.locationStore.skip, isTrue);
      fixture.expectNoLocationEffects();
    },
  );
  testWidgets(
    'failed preference storage preserves account access without claiming it was saved',
    (tester) async {
      final fixture = await _FtuxFixture.create();
      fixture.locationStore.writeFailure = StateError(
        'PRIVATE storage details',
      );
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('continue-without-location')));
      await tester.pumpAndSettle();
      expect(find.text('Account'), findsOneWidget);
      expect(
        find.textContaining('could not be saved on this device'),
        findsOneWidget,
      );
      expect(find.textContaining('PRIVATE'), findsNothing);
      expect(fixture.locationStore.skip, isFalse);
      fixture.expectNoLocationEffects();
      expect(fixture.consentRemote.writes, 0);
    },
  );
  testWidgets(
    'skip cancels a held GPS result before serviceability or saving',
    (tester) async {
      final fixture = await _FtuxFixture.create();
      fixture.platform.positionGate = Completer<ServiceLocation>();
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Allow serviceability check').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use my location').hitTestable());
      await tester.pump();
      expect(fixture.platform.calls, contains('currentLocation'));
      await tester.tap(find.byKey(const ValueKey('continue-without-location')));
      await tester.pumpAndSettle();
      fixture.platform.positionGate!.complete(
        ServiceLocation(
          latitude: 13.08,
          longitude: 80.27,
          accuracyMetres: 10,
          capturedAt: DateTime.now().toUtc(),
          label: 'Late ignored position',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Account'), findsOneWidget);
      expect(fixture.location.state.location, isNull);
      expect(fixture.location.state.canContinue, isFalse);
      expect(fixture.serviceability.calls, 0);
      expect(fixture.locationStore.writes, 0);
      expect(fixture.locationStore.skipWrites, 1);
    },
  );
  testWidgets(
    'manual search discards a prior query response without selecting old coordinates',
    (tester) async {
      final fixture = await _FtuxFixture.create();
      final old = Completer<List<GeocodeCandidate>>();
      fixture.geocoding.responses['Old query'] = old.future;
      await tester.pumpWidget(fixture.app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Allow serviceability check').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose location manually').hitTestable());
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Old query');
      await tester.pump();
      await tester.tap(find.text('Search').hitTestable());
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'New query');
      await tester.pump();
      expect(
        find.text('No serviceable locations matched that search.'),
        findsNothing,
      );
      await tester.tap(find.text('Search').hitTestable());
      await tester.pumpAndSettle();
      old.complete(const [
        GeocodeCandidate(
          id: 'old-area',
          label: 'OLD PRIVATE AREA',
          locality: 'Old',
          postalCode: '600001',
          latitude: 13,
          longitude: 80,
        ),
      ]);
      await tester.pumpAndSettle();
      expect(fixture.geocoding.queries, ['Old query', 'New query']);
      expect(find.text('OLD PRIVATE AREA'), findsNothing);
      expect(
        find.text('No serviceable locations matched that search.'),
        findsOneWidget,
      );
      expect(fixture.serviceability.calls, 0);
      expect(fixture.locationStore.writes, 0);
      expect(fixture.platform.calls, isEmpty);
    },
  );

  for (final locale in Planext4uLocalizations.supportedLocales) {
    final strings = Planext4uLocalizations(locale);
    final copy = strings.locationOnboarding;
    testWidgets(
      '${locale.languageCode} optional location choice works at 320px and 200 percent text',
      (tester) async {
        _smallLocationViewport(tester);
        final fixture = await _FtuxFixture.create();
        await tester.pumpWidget(fixture.app(locale: locale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.text(copy(LocationOnboardingText.skip)).hitTestable(),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('continue-without-location')),
        );
        await tester.pumpAndSettle();
        expect(find.text(strings.accountTitle), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(fixture.locationStore.skip, isTrue);
        fixture.expectNoLocationEffects();
        expect(fixture.consentRemote.writes, 0);
        await tester.tap(find.text(strings.chooseManually).hitTestable());
        await tester.pumpAndSettle();
        expect(
          find.text(copy(LocationOnboardingText.introTitle)),
          findsOneWidget,
        );
        expect(fixture.locationStore.skip, isTrue);
        fixture.expectNoLocationEffects();
        expect(fixture.consentRemote.writes, 0);
      },
    );
    testWidgets(
      '${locale.languageCode} manual location search fits large text and an open keyboard',
      (tester) async {
        _smallLocationViewport(tester);
        final fixture = await _FtuxFixture.create();
        await tester.pumpWidget(fixture.app(locale: locale));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find
              .text(copy(LocationOnboardingText.allowServiceability))
              .hitTestable(),
          200,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 100,
        );
        await tester.tap(
          find
              .text(copy(LocationOnboardingText.allowServiceability))
              .hitTestable(),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(strings.chooseManually).hitTestable(),
          200,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 100,
        );
        await tester.tap(find.text(strings.chooseManually).hitTestable());
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        addTearDown(tester.view.resetViewInsets);
        await tester.pump();
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.byType(TextField),
          -120,
          scrollable: find.byType(Scrollable).last,
          maxScrolls: 100,
        );
        await tester.enterText(find.byType(TextField), 'Chennai');
        await tester.pump();
        expect(find.text(copy(LocationOnboardingText.noMatches)), findsNothing);
        await tester.scrollUntilVisible(
          find.text(copy(LocationOnboardingText.search)).hitTestable(),
          150,
          scrollable: find.byType(Scrollable).last,
          maxScrolls: 100,
        );
        await tester.tap(
          find.text(copy(LocationOnboardingText.search)).hitTestable(),
        );
        await tester.pumpAndSettle();
        expect(fixture.geocoding.calls, 1);
        expect(
          find.text(copy(LocationOnboardingText.noMatches)),
          findsOneWidget,
        );
        expect(fixture.serviceability.calls, 0);
        expect(fixture.platform.calls, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('explicit location consent and GPS still verify serviceability', (
    tester,
  ) async {
    final fixture = await _FtuxFixture.create();
    await tester.pumpWidget(fixture.app());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Allow serviceability check'),
      200,
    );
    await tester.tap(find.text('Allow serviceability check'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsOneWidget);
    expect(fixture.consentRemote.writes, 1);
    expect(fixture.platform.calls, [
      'service',
      'checkPermission',
      'requestPermission',
      'currentLocation',
    ]);
    expect(fixture.serviceability.calls, 1);
    expect(fixture.locationStore.writes, 1);
    expect(fixture.location.state.canContinue, isTrue);
    expect(fixture.geocoding.calls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'locale-only refresh preserves skipped location and Account route, while explicit authority refresh still gates',
    (tester) async {
      final remote = _DelayedFtuxBootstrap();
      final fixture = await _FtuxFixture.create(bootstrapRemote: remote);
      final appearance = AppearancePreferencesController(
        _FtuxAppearanceStore(),
      );
      await appearance.load();
      void localeChanged() => unawaited(
        fixture.bootstrap.setLocale(
          appearance.state.preferences.localeCode ?? 'en',
        ),
      );
      appearance.addListener(localeChanged);
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: appearance,
          builder: (_, _) => fixture.app(appearance: appearance),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue without location'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      final shell = tester.state(find.byType(CustomerHomeScreen));
      final entry = find.byKey(
        const ValueKey('customer-appearance-preferences'),
      );
      await tester.scrollUntilVisible(entry, 200);
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.tap(entry);
      await tester.pumpAndSettle();
      final language = find.byKey(const ValueKey('appearance-language-SYSTEM'));
      await tester.scrollUntilVisible(language.hitTestable(), 120);
      await tester.tap(language);
      await tester.pumpAndSettle();
      await tester.tap(find.text(appLocaleLabels['ta']!).last);
      await tester.pumpAndSettle();
      expect(fixture.bootstrap.state.status, BootstrapStatus.ready);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(CustomerHomeScreen), findsOneWidget);
      expect(
        identical(tester.state(find.byType(CustomerHomeScreen)), shell),
        isTrue,
      );
      expect(find.text('Find what is available nearby'), findsNothing);
      // The Account scroll position is retained too; reveal its header.
      await tester.scrollUntilVisible(
        find.text('Synthetic FTUX customer'),
        -200,
      );
      await tester.pumpAndSettle();
      expect(find.text('Synthetic FTUX customer'), findsOneWidget);
      expect(find.text('Find what is available nearby'), findsNothing);
      expect(
        identical(tester.state(find.byType(CustomerHomeScreen)), shell),
        isTrue,
      );
      remote.responses[0].complete(
        await _FtuxBootstrap(
          true,
        ).fetch(platform: MobilePlatform.ios, appVersion: '1', locale: 'ta'),
      );
      await tester.pumpAndSettle();
      expect(
        identical(tester.state(find.byType(CustomerHomeScreen)), shell),
        isTrue,
      );
      expect(find.text('Synthetic FTUX customer'), findsOneWidget);
      await appearance.setLocale('hi');
      await tester.pumpAndSettle();
      expect(fixture.bootstrap.state.status, BootstrapStatus.ready);
      expect(
        identical(tester.state(find.byType(CustomerHomeScreen)), shell),
        isTrue,
      );
      remote.responses[1].completeError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(fixture.bootstrap.state.status, BootstrapStatus.offline);
      expect(
        identical(tester.state(find.byType(CustomerHomeScreen)), shell),
        isTrue,
      );
      expect(find.text('Synthetic FTUX customer'), findsOneWidget);
      expect(find.text('Find what is available nearby'), findsNothing);
      final authority = fixture.bootstrap.load();
      await tester.pump();
      expect(find.text('Loading Planext4u'), findsOneWidget);
      expect(find.byType(CustomerHomeScreen), findsNothing);
      final blocked = await _FtuxBootstrap(
        true,
      ).fetch(platform: MobilePlatform.ios, appVersion: '1', locale: 'ta');
      remote.responses[2].complete(
        BootstrapConfig.fromJson({...blocked.toJson(), 'maintenance': true}),
      );
      await authority;
      await tester.pumpAndSettle();
      expect(fixture.bootstrap.state.config.maintenance, isTrue);
      expect(find.byType(CustomerHomeScreen), findsNothing);
      fixture.expectNoLocationEffects();
      expect(fixture.consentRemote.writes, 0);
      appearance.removeListener(localeChanged);
      await tester.pumpWidget(const SizedBox());
      appearance.dispose();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('customer shell uses the selected supported locale', (
    tester,
  ) async {
    tester.platformDispatcher.localeTestValue = const Locale('bn');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final remote = SyntheticCatalogRemote();

    await tester.pumpWidget(
      CustomerApp(
        config: AppConfig.parse(
          rawEnvironment: 'development',
          rawApiBaseUrl: 'http://localhost:8080',
        ),
        locale: const Locale('bn'),
        catalogController: CatalogController(
          remote: remote,
          cache: MemoryCustomerHomeCache(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('হোম'), findsWidgets);
    expect(find.text('দোকান'), findsWidgets);
  });

  testWidgets('home discovery remains usable at 200% text on a small phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final remote = SyntheticCatalogRemote();
    await tester.pumpWidget(
      CustomerApp(
        config: AppConfig.parse(
          rawEnvironment: 'development',
          rawApiBaseUrl: 'http://localhost:8080',
        ),
        catalogController: CatalogController(
          remote: remote,
          cache: MemoryCustomerHomeCache(),
        ),
        marketplaceController: MarketplaceController(remote: remote),
        cartController: CartController(remote: SyntheticCartRemote()),
      ),
    );
    await tester.pumpAndSettle();
    final shop = find.byKey(const ValueKey('home-module-shop')).hitTestable();
    expect(shop, findsOneWidget);
    await tester.tap(shop);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('marketplace-search-field')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('home location action wraps at 200% text', (tester) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final remote = SyntheticCatalogRemote();
    final catalog = CatalogController(
      remote: remote,
      cache: MemoryCustomerHomeCache(),
    );
    addTearDown(catalog.dispose);
    final cart = CartController(remote: SyntheticCartRemote());
    addTearDown(cart.dispose);
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: CustomerHomeScreen(
          controller: catalog,
          cartController: cart,
          onChangeLocation: () => opened = true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final location = find.text('Choose location manually');
    expect(tester.widget<Text>(location).maxLines, 2);
    await tester.tap(location);
    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders customer home and navigation from catalog projection', (
    tester,
  ) async {
    final remote = SyntheticCatalogRemote();
    final controller = CatalogController(
      remote: remote,
      cache: MemoryCustomerHomeCache(),
    );
    final marketplace = MarketplaceController(remote: remote);
    await tester.pumpWidget(
      CustomerApp(
        config: AppConfig.parse(
          rawEnvironment: 'development',
          rawApiBaseUrl: 'http://localhost:8080',
        ),
        catalogController: controller,
        marketplaceController: marketplace,
        cartController: CartController(remote: SyntheticCartRemote()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Explore nearby'), findsOneWidget);
    expect(find.text('Socio'), findsWidgets);
    expect(find.text('Services'), findsWidgets);
    expect(find.text('Account'), findsOneWidget);
    const cartButton = ValueKey('open-customer-cart');
    expect(find.byKey(cartButton), findsOneWidget);
    expect(find.byKey(const ValueKey('home-module-shop')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-module-socio')), findsOneWidget);

    final searchField = find.byKey(const ValueKey('marketplace-search-field'));
    await tester.tap(find.byKey(const ValueKey('home-search')));
    await tester.pumpAndSettle();
    expect(tester.widget<SearchBar>(searchField).focusNode?.hasFocus, isTrue);
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();

    final category = find.text('Daily needs').hitTestable();
    await tester.scrollUntilVisible(
      category,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(category);
    await tester.pumpAndSettle();
    expect(marketplace.state.selectedCategoryId, 'daily-needs');
    expect(find.text('Search local products and services'), findsOneWidget);
    expect(tester.widget<SearchBar>(searchField).focusNode?.hasFocus, isFalse);
    expect(find.text('Fresh milk'), findsOneWidget);
    expect(find.text('₹65.00'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Services'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );
    expect(find.byKey(const ValueKey('home-module-shop')), findsNothing);

    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Planext4u customer'), findsOneWidget);

    await tester.tap(find.byKey(cartButton));
    await tester.pumpAndSettle();
    expect(find.text('Your cart is empty'), findsOneWidget);
  });

  for (final textScale in const [1.3, 2.0]) {
    testWidgets(
      'customer product grid fits a narrow Android viewport at ${textScale}x text',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          CustomerApp(
            config: AppConfig.parse(
              rawEnvironment: 'development',
              rawApiBaseUrl: 'http://localhost:8080',
            ),
            catalogController: CatalogController(
              remote: SyntheticCatalogRemote(),
              cache: MemoryCustomerHomeCache(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        for (var index = 0; index < 6; index++) {
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -420),
          );
          await tester.pumpAndSettle();
        }
        expect(find.text('Fresh milk'), findsOneWidget);
        expect(find.text('₹65.00'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('customer uses a navigation rail in an expanded window', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 748);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final remote = SyntheticCatalogRemote();
    await tester.pumpWidget(
      CustomerApp(
        config: AppConfig.parse(
          rawEnvironment: 'development',
          rawApiBaseUrl: 'http://localhost:8080',
        ),
        catalogController: CatalogController(
          remote: remote,
          cache: MemoryCustomerHomeCache(),
        ),
        marketplaceController: MarketplaceController(remote: remote),
      ),
    );
    await tester.pumpAndSettle();
    final rail = find.byType(NavigationRail);
    expect(rail, findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(
      find.descendant(
        of: rail,
        matching: find.byIcon(Icons.shopping_bag_outlined),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationRail>(rail).selectedIndex, 1);
    expect(
      find.byKey(const ValueKey('marketplace-search-field')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('catalog deep link opens the explore destination', (
    tester,
  ) async {
    final remote = SyntheticCatalogRemote();
    await tester.pumpWidget(
      CustomerApp(
        config: AppConfig.parse(
          rawEnvironment: 'development',
          rawApiBaseUrl: 'http://localhost:8080',
        ),
        catalogController: CatalogController(
          remote: remote,
          cache: MemoryCustomerHomeCache(),
        ),
        marketplaceController: MarketplaceController(remote: remote),
        cartController: CartController(remote: SyntheticCartRemote()),
        paymentRecoveryStore: MemoryPaymentRecoveryStore(),
        initialUri: Uri.parse('https://dev.planext4u.net/app/catalog'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Search local products and services'), findsOneWidget);
    expect(find.text('Fresh milk'), findsOneWidget);
  });

  testWidgets('product detail adapts from a narrow phone to a wide window', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final remote = SyntheticCatalogRemote();

    await tester.pumpWidget(
      CustomerApp(
        config: AppConfig.parse(
          rawEnvironment: 'development',
          rawApiBaseUrl: 'http://localhost:8080',
        ),
        catalogController: CatalogController(
          remote: remote,
          cache: MemoryCustomerHomeCache(),
        ),
        marketplaceController: MarketplaceController(remote: remote),
        cartController: CartController(remote: SyntheticCartRemote()),
        paymentRecoveryStore: MemoryPaymentRecoveryStore(),
        initialUri: Uri.parse(
          'https://dev.planext4u.net/app/catalog/items/item-milk',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Product details'), findsOneWidget);
    expect(find.text('Verified local seller'), findsOneWidget);
    expect(find.text('500 ml'), findsOneWidget);
    expect(find.text('Add to cart'), findsOneWidget);
    expect(tester, meetsGuideline(androidTapTargetGuideline));
    expect(tester, meetsGuideline(labeledTapTargetGuideline));
    expect(tester, meetsGuideline(textContrastGuideline));
    final media = find.byKey(const ValueKey('item-milk'));
    final title = find.text('Fresh milk');
    expect(
      tester.getTopLeft(title).dy,
      greaterThan(tester.getBottomLeft(media).dy),
    );

    tester.view.physicalSize = const Size(900, 900);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(title).dx,
      greaterThan(tester.getTopRight(media).dx),
    );
    expect(find.text('Add to cart').hitTestable(), findsOneWidget);

    semantics.dispose();
    expect(tester.takeException(), isNull);
  });
}

void _smallLocationViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

final class _FtuxFixture {
  _FtuxFixture(this.bootstrap, {_FtuxLocationStore? locationStore})
    : locationStore = locationStore ?? _FtuxLocationStore();
  final BootstrapController bootstrap;
  final consentRemote = _FtuxConsent();
  late final consent = ConsentController(consentRemote);
  final platform = _FtuxLocationPlatform();
  final serviceability = _FtuxServiceability();
  late final location = LocationController(
    platform: platform,
    remote: serviceability,
    hasConsent: () => consent.granted(
      ConsentPurpose.locationServiceability,
      'ftux-policy-v1',
    ),
  );
  final geocoding = _FtuxGeocoding();
  final _FtuxLocationStore locationStore;
  final rewards = _FtuxRewards();
  late final phase5 = Phase5Controller(remote: _FtuxPhase5(rewards));
  final catalog = CatalogController(
    remote: SyntheticCatalogRemote(),
    cache: MemoryCustomerHomeCache(),
  );

  static Future<_FtuxFixture> create({
    bool locationPolicy = true,
    BootstrapRemote? bootstrapRemote,
    _FtuxLocationStore? locationStore,
  }) async {
    final bootstrap = BootstrapController(
      remote: bootstrapRemote ?? _FtuxBootstrap(locationPolicy),
      cache: MemoryBootstrapCache(),
      platform: MobilePlatform.ios,
      appVersion: '1.0.0',
      locale: 'en',
    );
    final result = _FtuxFixture(bootstrap, locationStore: locationStore);
    await Future.wait([bootstrap.load(), result.consent.load()]);
    return result;
  }

  CustomerApp app({
    AppearancePreferencesController? appearance,
    Locale? locale,
  }) => CustomerApp(
    locale: locale,
    appearancePreferencesController: appearance,
    config: AppConfig.parse(
      rawEnvironment: 'development',
      rawApiBaseUrl: 'http://localhost:8080',
    ),
    catalogController: catalog,
    bootstrapController: bootstrap,
    consentController: consent,
    locationController: location,
    geocodingRemote: geocoding,
    locationStore: locationStore,
    phase5Controller: phase5,
    profileDisplayName: 'Synthetic FTUX customer',
    paymentRecoveryStore: MemoryPaymentRecoveryStore(),
  );

  void expectNoLocationEffects() {
    expect(platform.calls, isEmpty);
    expect(serviceability.calls, 0);
    expect(geocoding.calls, 0);
    expect(locationStore.writes, 0);
    expect(location.state.location, isNull);
    expect(location.state.decision, isNull);
    expect(location.state.canContinue, isFalse);
  }
}

final class _FtuxBootstrap implements BootstrapRemote {
  _FtuxBootstrap(this.locationPolicy);
  final bool locationPolicy;
  @override
  Future<BootstrapConfig> fetch({
    required MobilePlatform platform,
    required String appVersion,
    required String locale,
  }) async => BootstrapConfig(
    revision: 1,
    publishedAt: DateTime.utc(2026, 11, 5),
    updateGate: UpdateGate.none,
    latestVersion: '1.0.0',
    maintenance: false,
    locale: 'en',
    supportedLocales: const ['en'],
    consentPolicies: [
      const ConsentPolicy(
        purpose: 'TERMS_OF_SERVICE',
        policyVersion: 'ftux-policy-v1',
        required: true,
      ),
      const ConsentPolicy(
        purpose: 'PRIVACY_POLICY',
        policyVersion: 'ftux-policy-v1',
        required: true,
      ),
      if (locationPolicy)
        const ConsentPolicy(
          purpose: 'LOCATION_SERVICEABILITY',
          policyVersion: 'ftux-policy-v1',
          required: false,
        ),
    ],
    flags: const {},
    homeSections: const [],
  );
}

final class _FtuxConsent implements ConsentRemote {
  int writes = 0;
  final List<ConsentEvidence> values = [];
  @override
  Future<List<ConsentEvidence>> list() async => values.toList();
  @override
  Future<ConsentEvidence> record({
    required ConsentPurpose purpose,
    required bool granted,
    required String policyVersion,
  }) async {
    writes++;
    final value = ConsentEvidence(
      evidenceId: 'synthetic-consent-$writes',
      purpose: purpose,
      granted: granted,
      policyVersion: policyVersion,
      recordedAt: DateTime.utc(2026, 11, 5),
      version: writes,
    );
    values.add(value);
    return value;
  }
}

final class _FtuxLocationPlatform implements DeviceLocationPlatform {
  final List<String> calls = [];
  Completer<ServiceLocation>? positionGate;
  @override
  Future<bool> serviceEnabled() async {
    calls.add('service');
    return true;
  }

  @override
  Future<LocationPermissionState> checkPermission() async {
    calls.add('checkPermission');
    return LocationPermissionState.denied;
  }

  @override
  Future<LocationPermissionState> requestPermission() async {
    calls.add('requestPermission');
    return LocationPermissionState.granted;
  }

  @override
  Future<ServiceLocation> currentLocation() async {
    calls.add('currentLocation');
    if (positionGate != null) return positionGate!.future;
    return ServiceLocation(
      latitude: 13.0827,
      longitude: 80.2707,
      accuracyMetres: 10,
      capturedAt: DateTime.now().toUtc(),
      label: 'Synthetic test location',
    );
  }

  @override
  Future<bool> openAppSettings() async {
    calls.add('appSettings');
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    calls.add('locationSettings');
    return true;
  }
}

final class _FtuxServiceability implements ServiceabilityRemote {
  int calls = 0;
  @override
  Future<ServiceabilityDecision> check(ServiceLocation location) async {
    calls++;
    return const ServiceabilityDecision(
      serviceable: true,
      reasonCode: 'SYNTHETIC_TEST',
    );
  }
}

final class _FtuxGeocoding implements GeocodingRemote {
  int calls = 0;
  final queries = <String>[];
  final responses = <String, Future<List<GeocodeCandidate>>>{};
  @override
  Future<List<GeocodeCandidate>> search(String query) async {
    calls++;
    queries.add(query);
    return responses[query] ?? const [];
  }
}

final class _FtuxLocationStore implements CustomerLocationStore {
  int writes = 0;
  int skipReads = 0, skipWrites = 0;
  bool skip = false;
  Completer<bool>? skipReadGate;
  Completer<void>? skipWriteGate;
  Object? readFailure, writeFailure;
  @override
  Future<ServiceLocation?> read() async => null;
  @override
  Future<void> write(ServiceLocation value) async {
    writes++;
    skip = false;
  }

  @override
  Future<bool> readSkipChoice() async {
    skipReads++;
    if (readFailure case final error?) throw error;
    return skipReadGate?.future ?? skip;
  }

  @override
  Future<void> writeSkipChoice(bool value) async {
    skipWrites++;
    if (writeFailure case final error?) throw error;
    await skipWriteGate?.future;
    skip = value;
  }
}

final class _FtuxRewards implements RegistrationRewardRemote {
  int reads = 0, writes = 0;
  @override
  Future<RegistrationRewardStatus> status() async {
    reads++;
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
    writes++;
    throw StateError('No reward command is expected while browsing.');
  }

  @override
  Future<RegistrationRewardOutcome> completeOnboarding() async {
    writes++;
    throw StateError('No reward command is expected while browsing.');
  }
}

final class _FtuxPhase5 implements Phase5Remote, RegistrationRewardProvider {
  _FtuxPhase5(this.registrationRewards);
  @override
  final RegistrationRewardRemote registrationRewards;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected community effect in location introduction.');
}

final class SyntheticCatalogRemote implements CatalogRemote {
  final homeValue = CustomerHomeProjection(
    categories: const [
      CatalogCategory(id: 'daily-needs', name: 'Daily needs', priority: 10),
    ],
    featuredItems: const [
      CatalogItem(
        id: 'item-milk',
        categoryId: 'daily-needs',
        name: 'Fresh milk',
        summary: 'One litre',
        price: CatalogMoney(amountMinor: 6500, currency: 'INR'),
        available: true,
        sellerName: 'Kovai Fresh Foods',
        verifiedLocalSeller: true,
        description: 'Fresh local milk delivered chilled.',
        specifications: {'Origin': 'Coimbatore'},
        ratingAverage: 4.8,
        reviewCount: 126,
        variants: [
          CatalogVariant(
            id: 'variant-milk-500ml',
            label: '500 ml',
            price: CatalogMoney(amountMinor: 3500, currency: 'INR'),
            available: true,
            stockQuantity: 20,
            maxPerOrder: 5,
          ),
          CatalogVariant(
            id: 'variant-milk-1l',
            label: '1 litre',
            price: CatalogMoney(amountMinor: 6500, currency: 'INR'),
            available: true,
            stockQuantity: 10,
            maxPerOrder: 5,
          ),
        ],
      ),
    ],
    projectionStatus: ProjectionStatus.fresh,
    generatedAt: DateTime.utc(2026, 8, 27, 10),
  );

  @override
  Future<CustomerHomeProjection> home() async => homeValue;

  @override
  Future<CatalogPage<CatalogCategory>> categories() async => CatalogPage(
    items: homeValue.categories,
    hasMore: false,
    projectionStatus: ProjectionStatus.fresh,
    generatedAt: homeValue.generatedAt,
  );

  @override
  Future<CatalogItem> item(String id) async => homeValue.featuredItems.single;

  @override
  Future<CatalogPage<CatalogItem>> items({
    String? categoryId,
    String? cursor,
    int limit = 20,
  }) async => CatalogPage(
    items: homeValue.featuredItems,
    hasMore: false,
    projectionStatus: ProjectionStatus.fresh,
    generatedAt: homeValue.generatedAt,
  );

  @override
  Future<CatalogPage<CatalogItem>> search({
    required String query,
    String? categoryId,
    String? cursor,
    int limit = 20,
  }) => items();
}

final class SyntheticCartRemote implements CartRemote {
  CustomerCart get value => CustomerCart.fromJson({
    'id': 'cart-customer-1',
    'revision': 1,
    'items': const [],
    'subtotal': {'amount_minor': 0, 'currency': 'INR'},
    'discount': {'amount_minor': 0, 'currency': 'INR'},
    'tax': {'amount_minor': 0, 'currency': 'INR'},
    'fees': {'amount_minor': 0, 'currency': 'INR'},
    'total': {'amount_minor': 0, 'currency': 'INR'},
    'pricing_status': 'CURRENT',
    'allowed_actions': const [],
    'updated_at': '2026-08-27T10:00:00Z',
  });

  @override
  Future<CustomerCart> getCart() async => value;

  @override
  Future<CustomerCart> removeItem({
    required String variantId,
    required int expectedRevision,
    String? idempotencyKey,
  }) async => value;

  @override
  Future<CustomerCart> setItem({
    required String variantId,
    required int quantity,
    required int expectedRevision,
    String? idempotencyKey,
  }) async => value;
}

final class _FtuxAppearanceStore implements AppearancePreferencesStore {
  @override
  Future<AppearancePreferences?> read() async => null;
  @override
  Future<void> write(AppearancePreferences value) async {}
}

final class _DelayedFtuxBootstrap implements BootstrapRemote {
  int calls = 0;
  final responses = <Completer<BootstrapConfig>>[];
  @override
  Future<BootstrapConfig> fetch({
    required MobilePlatform platform,
    required String appVersion,
    required String locale,
  }) {
    if (calls++ == 0) {
      return _FtuxBootstrap(
        true,
      ).fetch(platform: platform, appVersion: appVersion, locale: locale);
    }
    final c = Completer<BootstrapConfig>();
    responses.add(c);
    return c.future;
  }
}
