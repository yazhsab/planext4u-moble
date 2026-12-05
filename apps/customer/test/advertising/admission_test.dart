import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_customer/advertising/admission.dart';

const app = 'ca-app-pub-3940256099942544~3347511713';
const unit = 'ca-app-pub-3940256099942544/9214589741';
const productionApp = 'ca-app-pub-1234567890123456~1234567890';
const productionUnit = 'ca-app-pub-1234567890123456/1234567891';
PublishedAdPlacement placement({
  String name = 'HOME_BANNER',
  String appId = app,
  String adUnitId = unit,
  bool diagnostics = false,
  DateTime? expiry,
}) => PublishedAdPlacement(
  enabled: true,
  platform: 'Android',
  applicationScope: 'CUSTOMER',
  name: name,
  policyId: '11111111-1111-4111-8111-111111111111',
  revision: 1,
  appId: appId,
  adUnitId: adUnitId,
  format: 'BANNER',
  advertisingConsentVersion: 'advertising-v1',
  diagnosticsAllowed: diagnostics,
  admissionToken: diagnostics ? 'opaque-private-admission' : null,
  admissionExpiresAt: expiry,
  validUntil: DateTime.utc(2030),
);

class FakeBanner implements CustomerBanner {
  int disposals = 0;
  @override
  Widget get view => const SizedBox();
  @override
  double get width => 320;
  @override
  double get height => 50;
  @override
  Future<void> dispose() async {
    disposals++;
  }
}

class FakeSdk implements CustomerAdsSdk {
  NativeAdsConfiguration native = const NativeAdsConfiguration(
    platform: 'Android',
    appId: app,
    environment: 'development',
    approvedForProduction: false,
  );
  final calls = <String>[];
  bool allowed = true;
  bool privacyRequired = false;
  Completer<void>? consent;
  Completer<bool>? privacyUpdate;
  Completer<void>? initialization;
  Completer<CustomerBanner>? loading;
  final banners = <FakeBanner>[];
  void Function(String)? event;
  @override
  Future<NativeAdsConfiguration> nativeConfiguration() async {
    calls.add('native');
    return native;
  }

  @override
  Future<void> refreshConsent({bool Function()? isAllowed}) async {
    calls.add('UMP');
    await consent?.future;
  }

  @override
  Future<bool> canRequestAds() async {
    calls.add('canRequestAds');
    return allowed;
  }

  @override
  Future<bool> privacyOptionsRequired() async {
    calls.add('privacyRequired');
    return privacyRequired;
  }

  @override
  Future<bool> refreshPrivacyOptions({bool Function()? isAllowed}) async {
    calls.add('privacyRefresh');
    return privacyUpdate == null ? privacyRequired : privacyUpdate!.future;
  }

  @override
  Future<void> showPrivacyOptions({bool Function()? isAllowed}) async {
    calls.add('privacyForm');
  }

  @override
  Future<void> initialize() async {
    calls.add('initialize');
    await initialization?.future;
  }

  @override
  void cancelPendingBanner() {}
  @override
  Future<CustomerBanner> loadBanner({
    required String adUnitId,
    required int width,
    required bool Function() isAllowed,
    required void Function(String event) onEvent,
  }) async {
    calls.add('load:$adUnitId');
    event = onEvent;
    if (loading != null) return loading!.future;
    final b = FakeBanner();
    banners.add(b);
    onEvent('LOADED');
    return b;
  }
}

void main() {
  test(
    'unconfigured or advertising declined invokes no SDK entry point',
    () async {
      final sdk = FakeSdk();
      var consent = false;
      final c = CustomerAdsController(
        sdk: sdk,
        hasAdvertisingConsent: (_) => consent,
        hasAnalyticsConsent: () => true,
      );
      addTearDown(c.dispose);
      await c.update(null, width: 320);
      await c.update(placement(), width: 320);
      expect(sdk.calls, isEmpty);
      consent = true;
      await c.update(placement(), width: 320);
      expect(c.state, CustomerAdsState.ready);
      expect(
        sdk.calls.indexOf('UMP'),
        lessThan(sdk.calls.indexOf('initialize')),
      );
      expect(sdk.calls.where((v) => v.startsWith('load:')), ['load:$unit']);
    },
  );
  test(
    'UMP denial never initializes, privacy options remain accessible',
    () async {
      final sdk = FakeSdk()
        ..allowed = false
        ..privacyRequired = true;
      final c = CustomerAdsController(
        sdk: sdk,
        hasAdvertisingConsent: (_) => true,
        hasAnalyticsConsent: () => false,
      );
      addTearDown(c.dispose);
      await c.update(placement(), width: 320);
      expect(c.banner, isNull);
      expect(sdk.calls, isNot(contains('initialize')));
      expect(c.privacyOptionsRequired, isTrue);
      await c.showPrivacyOptions();
      expect(sdk.calls.last, 'privacyForm');
      expect(c.banner, isNull);
    },
  );
  test('withdrawal during UMP prevents later initialization', () async {
    final sdk = FakeSdk()..consent = Completer<void>();
    var granted = true;
    final c = CustomerAdsController(
      sdk: sdk,
      hasAdvertisingConsent: (_) => granted,
      hasAnalyticsConsent: () => false,
    );
    addTearDown(c.dispose);
    final f = c.update(placement(), width: 320);
    await Future<void>.delayed(Duration.zero);
    granted = false;
    c.revoke();
    sdk.consent!.complete();
    await f;
    expect(sdk.calls, isNot(contains('initialize')));
  });
  test(
    'withdrawal during init prevents load, late loaded ad is disposed',
    () async {
      final sdk = FakeSdk()..initialization = Completer<void>();
      final c = CustomerAdsController(
        sdk: sdk,
        hasAdvertisingConsent: (_) => true,
        hasAnalyticsConsent: () => false,
      );
      addTearDown(c.dispose);
      final f = c.update(placement(), width: 320);
      await Future<void>.delayed(Duration.zero);
      c.revoke();
      sdk.initialization!.complete();
      await f;
      expect(sdk.calls.where((v) => v.startsWith('load:')), isEmpty);
      sdk.loading = Completer<CustomerBanner>();
      final second = c.update(placement(), width: 320);
      await Future<void>.delayed(Duration.zero);
      c.revoke();
      final b = FakeBanner();
      sdk.loading!.complete(b);
      await second;
      expect(b.disposals, 1);
      expect(c.banner, isNull);
    },
  );
  test(
    'native mismatch and unapproved or sample production app IDs fail closed',
    () async {
      final sdk = FakeSdk();
      final c = CustomerAdsController(
        sdk: sdk,
        hasAdvertisingConsent: (_) => true,
        hasAnalyticsConsent: () => false,
      );
      addTearDown(c.dispose);
      await c.update(
        placement(appId: productionApp, adUnitId: productionUnit),
        width: 320,
      );
      expect(sdk.calls, ['native']);
      sdk.calls.clear();
      sdk.native = const NativeAdsConfiguration(
        platform: 'Android',
        appId: productionApp,
        environment: 'production',
        approvedForProduction: false,
      );
      await c.update(
        placement(appId: productionApp, adUnitId: productionUnit),
        width: 320,
      );
      expect(sdk.calls, ['native']);
      sdk.calls.clear();
      sdk.native = const NativeAdsConfiguration(
        platform: 'Android',
        appId: app,
        environment: 'production',
        approvedForProduction: true,
      );
      await c.update(placement(), width: 320);
      expect(sdk.calls, ['native']);
    },
  );
  test('approved production uses only exact published unit', () async {
    final sdk = FakeSdk()
      ..native = const NativeAdsConfiguration(
        platform: 'Android',
        appId: productionApp,
        environment: 'production',
        approvedForProduction: true,
      );
    final c = CustomerAdsController(
      sdk: sdk,
      hasAdvertisingConsent: (_) => true,
      hasAnalyticsConsent: () => false,
    );
    addTearDown(c.dispose);
    await c.update(
      placement(appId: productionApp, adUnitId: productionUnit),
      width: 320,
    );
    expect(sdk.calls.where((v) => v.startsWith('load:')), [
      'load:$productionUnit',
    ]);
  });
  test(
    'diagnostics need independent live analytics opt-in and unexpired admission',
    () async {
      final sdk = FakeSdk();
      var analytics = false;
      var now = DateTime.utc(2026, 11, 5);
      final events = <String>[];
      final c = CustomerAdsController(
        sdk: sdk,
        hasAdvertisingConsent: (_) => true,
        hasAnalyticsConsent: () => analytics,
        now: () => now,
        diagnostic: (p, event) async {
          events.add(event);
        },
      );
      addTearDown(c.dispose);
      await c.update(
        placement(
          diagnostics: true,
          expiry: now.add(const Duration(seconds: 30)),
        ),
        width: 320,
      );
      expect(c.state, CustomerAdsState.ready);
      expect(events, isEmpty);
      analytics = true;
      sdk.event!('IMPRESSION');
      await Future<void>.delayed(Duration.zero);
      expect(events, ['IMPRESSION']);
      analytics = false;
      sdk.event!('CLICK');
      expect(events, ['IMPRESSION']);
      analytics = true;
      now = now.add(const Duration(seconds: 31));
      sdk.event!('CLICK');
      expect(events, ['IMPRESSION']);
      c.revoke();
      sdk.event!('IMPRESSION');
      expect(events, ['IMPRESSION']);
    },
  );
  test(
    'duplicate admissions share UMP and init; stale generation cannot show',
    () async {
      final sdk = FakeSdk()..consent = Completer<void>();
      final c = CustomerAdsController(
        sdk: sdk,
        hasAdvertisingConsent: (_) => true,
        hasAnalyticsConsent: () => false,
      );
      addTearDown(c.dispose);
      final a = c.update(placement(), width: 320);
      await Future<void>.delayed(Duration.zero);
      final b = c.update(placement(), width: 320);
      await Future<void>.delayed(Duration.zero);
      sdk.consent!.complete();
      await Future.wait([a, b]);
      expect(sdk.calls.where((v) => v == 'UMP').length, 1);
      expect(sdk.calls.where((v) => v == 'initialize').length, 1);
      expect(sdk.banners.length, 1);
    },
  );
  test(
    'prior UMP privacy form remains user-initiated after withdrawal or policy off',
    () async {
      final sdk = FakeSdk()..privacyRequired = true;
      var granted = true;
      final c = CustomerAdsController(
        sdk: sdk,
        hasAdvertisingConsent: (_) => granted,
        hasAnalyticsConsent: () => false,
      );
      addTearDown(c.dispose);
      await c.update(placement(), width: 320);
      final before = sdk.calls.length;
      granted = false;
      c.revoke();
      await c.update(null, width: 320);
      expect(c.privacyOptionsRequired, isTrue);
      expect(sdk.calls.length, before);
      await c.showPrivacyOptions();
      expect(sdk.calls.last, 'privacyForm');
      expect(sdk.calls.length, before + 2);
      expect(c.banner, isNull);
      final initial = CustomerAdsController(
        sdk: sdk,
        hasAdvertisingConsent: (_) => false,
        hasAnalyticsConsent: () => false,
      );
      addTearDown(initial.dispose);
      final untouched = sdk.calls.length;
      await initial.showPrivacyOptions();
      expect(sdk.calls.length, untouched);
    },
  );
  test('disabled/malformed response cannot enter SDK', () async {
    final sdk = FakeSdk();
    final c = CustomerAdsController(
      sdk: sdk,
      hasAdvertisingConsent: (_) => true,
      hasAnalyticsConsent: () => true,
    );
    addTearDown(c.dispose);
    final d = PublishedAdPlacement.fromJson({
      'enabled': false,
      'platform': 'Android',
      'application_scope': 'CUSTOMER',
      'placement': 'HOME_BANNER',
      'diagnostics_allowed': false,
      'personalized': false,
    });
    await c.update(d, width: 320);
    expect(sdk.calls, isEmpty);
    expect(
      () => PublishedAdPlacement.fromJson({'enabled': true}),
      throwsFormatException,
    );
  });
  test(
    'allfive PRD banner surfaces admitted; unknown placement stays closed',
    () async {
      final sdk = FakeSdk();
      final c = CustomerAdsController(
        sdk: sdk,
        hasAdvertisingConsent: (_) => true,
        hasAnalyticsConsent: () => false,
      );
      addTearDown(c.dispose);
      for (final name in [
        'HOME_BANNER',
        'SOCIAL_FEED_BANNER',
        'CLASSIFIEDS_BANNER',
        'CATALOG_BANNER',
        'SERVICE_DIRECTORY_BANNER',
      ]) {
        await c.update(placement(name: name), width: 320);
        expect(c.state, CustomerAdsState.ready, reason: name);
      }
      final before = sdk.calls.length;
      await c.update(placement(name: 'UNSUPPORTED_BANNER'), width: 320);
      expect(c.banner, isNull);
      expect(sdk.calls.length, before);
    },
  );
}
