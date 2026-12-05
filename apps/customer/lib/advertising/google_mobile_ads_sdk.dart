import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'admission.dart';

/// Lazy native bridge. Construction/import does not initialize Mobile Ads,
/// request UMP, or load an ad. CustomerAdsController owns all admission gates.
final class GoogleCustomerAdsSdk implements CustomerAdsSdk {
  GoogleCustomerAdsSdk({
    MethodChannel? configurationChannel,
    Future<AdSize?> Function(int)? adaptiveSize,
    BannerAd Function(String, AdSize, AdRequest, BannerAdListener)?
    bannerFactory,
  }) : _configuration =
           configurationChannel ??
           const MethodChannel('net.planext4u/customer_admob_configuration'),
       _adaptiveSize =
           adaptiveSize ?? AdSize.getLargeAnchoredAdaptiveBannerAdSize,
       _bannerFactory = bannerFactory ?? _createBanner;

  final Future<AdSize?> Function(int) _adaptiveSize;
  final BannerAd Function(String, AdSize, AdRequest, BannerAdListener)
  _bannerFactory;
  static BannerAd _createBanner(
    String id,
    AdSize size,
    AdRequest request,
    BannerAdListener listener,
  ) => BannerAd(adUnitId: id, size: size, request: request, listener: listener);

  final MethodChannel _configuration;
  static Future<void>? _processInitialization;
  final _pending = <BannerAd, Completer<CustomerBanner>>{};

  @override
  Future<NativeAdsConfiguration> nativeConfiguration() async {
    final value = await _configuration.invokeMapMethod<String, Object?>(
      'configuration',
    );
    if (value == null ||
        value['platform'] is! String ||
        value['app_id'] is! String ||
        value['environment'] is! String ||
        value['approved_for_production'] is! bool) {
      throw const FormatException(
        'Native advertising configuration unavailable.',
      );
    }
    return NativeAdsConfiguration(
      platform: value['platform']! as String,
      appId: value['app_id']! as String,
      environment: value['environment']! as String,
      approvedForProduction: value['approved_for_production']! as bool,
    );
  }

  // UMP forms belong to the application, not a banner or authenticated
  // controller. Queue them across SDK instances and recheck the originating
  // lifetime after waits, before each new provider call.
  static Future<void> _umpTail = Future<void>.value();
  Future<T> _ump<T>(bool Function()? allowed, Future<T> Function() operation) {
    final next = _umpTail.then((_) {
      _requireAllowed(allowed);
      return operation();
    });
    _umpTail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  void _requireAllowed(bool Function()? allowed) {
    var active = false;
    try {
      active = allowed?.call() ?? true;
    } catch (_) {}
    if (!active) {
      throw StateError('Advertising privacy action is no longer active.');
    }
  }

  @override
  Future<void> refreshConsent({bool Function()? isAllowed}) =>
      _ump(isAllowed, () async {
        await _refreshConsentInformation();
        _requireAllowed(isAllowed);
        final shown = Completer<void>();
        final form = ConsentForm.loadAndShowConsentFormIfRequired((error) {
          if (shown.isCompleted) return;
          if (error == null) {
            shown.complete();
          } else {
            shown.completeError(
              StateError('Advertising privacy choices unavailable.'),
            );
          }
        });
        await Future.wait<void>([
          form,
          shown.future,
        ]).timeout(const Duration(seconds: 30));
      });

  Future<void> _refreshConsentInformation() async {
    final updated = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () {
        if (!updated.isCompleted) updated.complete();
      },
      (_) {
        if (!updated.isCompleted) {
          updated.completeError(
            StateError('Advertising privacy choices are unavailable.'),
          );
        }
      },
    );
    await updated.future.timeout(const Duration(seconds: 20));
  }

  @override
  Future<bool> canRequestAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<bool> privacyOptionsRequired() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  Future<bool> refreshPrivacyOptions({bool Function()? isAllowed}) =>
      _ump(isAllowed, () async {
        await _refreshConsentInformation();
        _requireAllowed(isAllowed);
        return privacyOptionsRequired();
      });

  @override
  Future<void> showPrivacyOptions({bool Function()? isAllowed}) =>
      _ump(isAllowed, () async {
        final shown = Completer<void>();
        final form = ConsentForm.showPrivacyOptionsForm((error) {
          if (shown.isCompleted) return;
          if (error == null) {
            shown.complete();
          } else {
            shown.completeError(
              StateError('Advertising privacy choices unavailable.'),
            );
          }
        });
        await Future.wait<void>([
          form,
          shown.future,
        ]).timeout(const Duration(seconds: 30));
      });

  @override
  Future<void> initialize() => _processInitialization ??= _initialize();

  static Future<void> _initialize() async {
    try {
      // No mediation, same-app key, user identifiers, or automated crash reports
      // are needed for this nonpersonalized banner integration.
      final ads = MobileAds.instance;
      await ads.disableMediationInitialization();
      await ads.disableSDKCrashReporting();
      await ads.setSameAppKeyEnabled(false);
      await ads.initialize().timeout(const Duration(seconds: 35));
    } catch (_) {
      _processInitialization = null;
      rethrow;
    }
  }

  @override
  void cancelPendingBanner() {
    final pending = Map<BannerAd, Completer<CustomerBanner>>.of(_pending);
    _pending.clear();
    for (final entry in pending.entries) {
      unawaited(entry.key.dispose().catchError((Object _) {}));
      if (!entry.value.isCompleted) {
        entry.value.completeError(StateError('Advertising admission changed.'));
      }
    }
  }

  @override
  Future<CustomerBanner> loadBanner({
    required String adUnitId,
    required int width,
    required bool Function() isAllowed,
    required void Function(String event) onEvent,
  }) async {
    final size = await _adaptiveSize(width);
    if (size == null || !isAllowed()) {
      throw StateError('Advertising size or admission unavailable.');
    }
    final loaded = Completer<CustomerBanner>();
    var finished = false;
    late final BannerAd ad;
    ad = _bannerFactory(
      adUnitId,
      size,
      const AdRequest(nonPersonalizedAds: true),
      BannerAdListener(
        onAdLoaded: (_) {
          if (finished || !_pending.containsKey(ad) || !isAllowed()) {
            unawaited(ad.dispose());
            if (!loaded.isCompleted) {
              loaded.completeError(
                StateError('Advertising admission changed.'),
              );
            }
            return;
          }
          _pending.remove(ad);
          finished = true;
          onEvent('LOADED');
          loaded.complete(_GoogleBanner(ad, size));
        },
        onAdFailedToLoad: (_, error) {
          _pending.remove(ad);
          unawaited(ad.dispose());
          if (finished || loaded.isCompleted) return;
          finished = true;
          onEvent('LOAD_FAILED');
          // Provider messages may contain identifiers; do not expose/log them.
          loaded.completeError(StateError('Advertising is unavailable.'));
        },
        onAdImpression: (_) => onEvent('IMPRESSION'),
        onAdClicked: (_) => onEvent('CLICK'),
      ),
    );
    _pending[ad] = loaded;
    try {
      final results = await Future.wait<Object?>([
        ad.load(),
        loaded.future,
      ], eagerError: true).timeout(const Duration(seconds: 30));
      return results[1]! as CustomerBanner;
    } catch (_) {
      _pending.remove(ad);
      finished = true;
      await ad.dispose();
      rethrow;
    }
  }
}

final class _GoogleBanner implements CustomerBanner {
  _GoogleBanner(this._ad, this._size);
  final BannerAd _ad;
  final AdSize _size;
  bool _disposed = false;
  @override
  Widget get view => _disposed ? const SizedBox.shrink() : AdWidget(ad: _ad);
  @override
  double get width => _size.width.toDouble();
  @override
  double get height => _size.height.toDouble();
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _ad.dispose();
  }
}
