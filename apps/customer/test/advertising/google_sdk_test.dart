import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:planext4u_customer/advertising/google_mobile_ads_sdk.dart';

class FakeConsent extends ConsentInformation {
  bool fail = false;
  bool allowed = true;
  ConsentRequestParameters? parameters;
  @override
  void requestConsentInfoUpdate(
    ConsentRequestParameters params,
    OnConsentInfoUpdateSuccessListener successListener,
    OnConsentInfoUpdateFailureListener failureListener,
  ) {
    parameters = params;
    if (fail) {
      failureListener(
        FormError(errorCode: 1, message: 'private provider detail'),
      );
    } else {
      successListener();
    }
  }

  @override
  Future<bool> canRequestAds() async => allowed;
  @override
  Future<PrivacyOptionsRequirementStatus>
  getPrivacyOptionsRequirementStatus() async =>
      PrivacyOptionsRequirementStatus.required;
  @override
  Future<ConsentStatus> getConsentStatus() async => ConsentStatus.unknown;
  @override
  Future<bool> isConsentFormAvailable() async => true;
  @override
  Future<void> reset() async {}
}

class FakeNativeBanner extends BannerAd {
  FakeNativeBanner(
    String id,
    AdSize size,
    AdRequest request,
    BannerAdListener listener,
  ) : super(adUnitId: id, size: size, request: request, listener: listener);
  int loads = 0;
  int disposals = 0;
  bool fail = false;
  @override
  Future<void> load() async {
    loads++;
  }

  @override
  Future<void> dispose() async {
    disposals++;
  }

  void received() => listener.onAdLoaded?.call(this);
  void failed() => listener.onAdFailedToLoad?.call(
    this,
    LoadAdError(1, 'synthetic', 'private-native-provider-detail', null),
  );
}

class DelayedConsent extends FakeConsent {
  final entered = Completer<void>();
  OnConsentInfoUpdateSuccessListener? release;
  int updates = 0;
  @override
  void requestConsentInfoUpdate(
    ConsentRequestParameters params,
    OnConsentInfoUpdateSuccessListener successListener,
    OnConsentInfoUpdateFailureListener failureListener,
  ) {
    parameters = params;
    updates++;
    release = successListener;
    entered.complete();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const config = MethodChannel('synthetic/config');
  // UMP form APIs have no custom arguments; a StandardMethodCodec can safely
  // inspect these channel requests without contacting native providers.
  const ump = MethodChannel('plugins.flutter.io/google_mobile_ads/ump');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() {
    messenger.setMockMethodCallHandler(config, null);
    messenger.setMockMethodCallHandler(ump, null);
  });
  test(
    'withdrawal during actual UMP info update prevents initial provider form',
    () async {
      final original = ConsentInformation.instance;
      addTearDown(() => ConsentInformation.instance = original);
      final fake = DelayedConsent();
      ConsentInformation.instance = fake;
      final forms = <String>[];
      messenger.setMockMethodCallHandler(ump, (call) async {
        forms.add(call.method);
        return null;
      });
      var allowed = true;
      final sdk = GoogleCustomerAdsSdk(configurationChannel: config);
      final operation = sdk.refreshConsent(isAllowed: () => allowed);
      final assertion = expectLater(operation, throwsStateError);
      await fake.entered.future;
      allowed = false;
      fake.release!();
      await assertion;
      expect(fake.updates, 1);
      expect(forms, isEmpty);
    },
  );

  test(
    'explicit privacy refresh updates authority without initial consent form or Ads initialization',
    () async {
      final original = ConsentInformation.instance;
      addTearDown(() => ConsentInformation.instance = original);
      final fake = FakeConsent();
      ConsentInformation.instance = fake;
      final forms = <String>[];
      messenger.setMockMethodCallHandler(ump, (call) async {
        forms.add(call.method);
        return null;
      });
      final sdk = GoogleCustomerAdsSdk(configurationChannel: config);
      expect(await sdk.refreshPrivacyOptions(isAllowed: () => true), isTrue);
      expect(fake.parameters, isNotNull);
      expect(forms, isEmpty);
      await sdk.showPrivacyOptions(isAllowed: () => true);
      expect(forms, ['UserMessagingPlatform#showPrivacyOptionsForm']);
    },
  );

  test(
    'queued stale privacy form cannot run after another SDK instance finishes UMP',
    () async {
      final original = ConsentInformation.instance;
      addTearDown(() => ConsentInformation.instance = original);
      final fake = DelayedConsent();
      ConsentInformation.instance = fake;
      final forms = <String>[];
      messenger.setMockMethodCallHandler(ump, (call) async {
        forms.add(call.method);
        return null;
      });
      final first = GoogleCustomerAdsSdk(configurationChannel: config);
      final second = GoogleCustomerAdsSdk(configurationChannel: config);
      final updating = first.refreshPrivacyOptions(isAllowed: () => true);
      await fake.entered.future;
      var active = true;
      final showing = second.showPrivacyOptions(isAllowed: () => active);
      final assertion = expectLater(showing, throwsStateError);
      active = false;
      fake.release!();
      expect(await updating, isTrue);
      await assertion;
      expect(fake.updates, 1);
      expect(forms, isEmpty);
    },
  );

  test(
    'construction and native configuration lookup do not invoke Google SDK',
    () async {
      var calls = 0;
      messenger.setMockMethodCallHandler(config, (call) async {
        calls++;
        expect(call.method, 'configuration');
        return {
          'platform': 'Android',
          'app_id': 'ca-app-pub-3940256099942544~3347511713',
          'environment': 'development',
          'approved_for_production': false,
        };
      });
      final sdk = GoogleCustomerAdsSdk(configurationChannel: config);
      expect(calls, 0);
      final actual = await sdk.nativeConfiguration();
      expect(calls, 1);
      expect(actual.environment, 'development');
      expect(actual.approvedForProduction, isFalse);
    },
  );
  test(
    'native malformed configuration fails without invented fallback IDs',
    () async {
      messenger.setMockMethodCallHandler(
        config,
        (_) async => {'platform': 'Android'},
      );
      final sdk = GoogleCustomerAdsSdk(configurationChannel: config);
      await expectLater(sdk.nativeConfiguration(), throwsFormatException);
    },
  );
  test(
    'UMP refresh uses no raw user/device identifiers or debug overrides',
    () async {
      final original = ConsentInformation.instance;
      addTearDown(() => ConsentInformation.instance = original);
      final fake = FakeConsent();
      ConsentInformation.instance = fake;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(ump, (call) async {
        calls.add(call.method);
        return null;
      });
      final sdk = GoogleCustomerAdsSdk(configurationChannel: config);
      await sdk.refreshConsent();
      expect(fake.parameters!.consentSyncId, isNull);
      expect(fake.parameters!.consentDebugSettings, isNull);
      expect(fake.parameters!.tagForUnderAgeOfConsent, isNull);
      expect(calls, ['UserMessagingPlatform#loadAndShowConsentFormIfRequired']);
      expect(await sdk.canRequestAds(), isTrue);
      expect(await sdk.privacyOptionsRequired(), isTrue);
      await sdk.showPrivacyOptions();
      expect(calls.last, 'UserMessagingPlatform#showPrivacyOptionsForm');
    },
  );
  test(
    'failed current UMP refresh never trusts historical canRequestAds cache',
    () async {
      final original = ConsentInformation.instance;
      addTearDown(() => ConsentInformation.instance = original);
      ConsentInformation.instance = FakeConsent()
        ..fail = true
        ..allowed = true;
      var forms = 0;
      messenger.setMockMethodCallHandler(ump, (_) async {
        forms++;
        return null;
      });
      final sdk = GoogleCustomerAdsSdk(configurationChannel: config);
      await expectLater(sdk.refreshConsent(), throwsStateError);
      expect(forms, 0);
    },
  );
  test(
    'withdrawal during adaptive sizing starts no delayed banner load',
    () async {
      final size = Completer<AdSize?>();
      var created = 0;
      var allowed = true;
      final sdk = GoogleCustomerAdsSdk(
        adaptiveSize: (_) => size.future,
        bannerFactory: (id, s, r, l) {
          created++;
          return FakeNativeBanner(id, s, r, l);
        },
      );
      final pending = sdk.loadBanner(
        adUnitId: 'ca-app-pub-3940256099942544/9214589741',
        width: 320,
        isAllowed: () => allowed,
        onEvent: (_) {},
      );
      final assertion = expectLater(pending, throwsStateError);
      allowed = false;
      size.complete(AdSize.banner);
      await assertion;
      expect(created, 0);
    },
  );
  test(
    'pending native banner is disposed immediately and late callbacks are ignored',
    () async {
      late FakeNativeBanner banner;
      final events = <String>[];
      final sdk = GoogleCustomerAdsSdk(
        adaptiveSize: (_) async => AdSize.banner,
        bannerFactory: (id, s, r, l) => banner = FakeNativeBanner(id, s, r, l),
      );
      final pending = sdk.loadBanner(
        adUnitId: 'ca-app-pub-3940256099942544/9214589741',
        width: 320,
        isAllowed: () => true,
        onEvent: events.add,
      );
      final assertion = expectLater(pending, throwsStateError);
      await Future<void>.delayed(Duration.zero);
      expect(banner.request.nonPersonalizedAds, isTrue);
      expect(banner.loads, 1);
      sdk.cancelPendingBanner();
      await assertion;
      expect(banner.disposals, greaterThanOrEqualTo(1));
      banner.received();
      banner.failed();
      await Future<void>.delayed(Duration.zero);
      expect(events, isEmpty);
    },
  );
  test(
    'actual native failure stays generic and a successful handle disposes once',
    () async {
      late FakeNativeBanner banner;
      final sdk = GoogleCustomerAdsSdk(
        adaptiveSize: (_) async => AdSize.banner,
        bannerFactory: (id, s, r, l) => banner = FakeNativeBanner(id, s, r, l),
      );
      final pending = sdk.loadBanner(
        adUnitId: 'ca-app-pub-3940256099942544/9214589741',
        width: 320,
        isAllowed: () => true,
        onEvent: (_) {},
      );
      final assertion = expectLater(
        pending,
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'Advertising is unavailable.',
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      banner.failed();
      await assertion;
      final success = sdk.loadBanner(
        adUnitId: 'ca-app-pub-3940256099942544/9214589741',
        width: 320,
        isAllowed: () => true,
        onEvent: (_) {},
      );
      await Future<void>.delayed(Duration.zero);
      banner.received();
      final handle = await success;
      expect(handle.width, 320);
      expect(handle.height, 50);
      await handle.dispose();
      await handle.dispose();
      expect(banner.disposals, 1);
    },
  );
}
