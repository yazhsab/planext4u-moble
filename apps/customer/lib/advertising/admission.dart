import 'dart:async';
import 'privacy_history.dart';

import 'package:flutter/widgets.dart';

/// A current server placement, never a local fallback or a loyalty reward.
final class PublishedAdPlacement {
  const PublishedAdPlacement({
    required this.enabled,
    required this.platform,
    required this.applicationScope,
    required this.name,
    this.policyId,
    this.revision,
    this.appId,
    this.adUnitId,
    this.format,
    this.advertisingConsentVersion,
    this.diagnosticsAllowed = false,
    this.admissionToken,
    this.admissionExpiresAt,
    this.personalized = false,
    this.validUntil,
  });

  factory PublishedAdPlacement.fromJson(Object? json) {
    if (json is! Map<String, Object?> ||
        json['enabled'] is! bool ||
        json['platform'] is! String ||
        json['application_scope'] is! String ||
        json['placement'] is! String ||
        json['diagnostics_allowed'] is! bool ||
        json['personalized'] is! bool) {
      throw const FormatException('Advertising placement is unavailable.');
    }
    String? optionalString(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! String) {
        throw const FormatException('Advertising placement is unavailable.');
      }
      return value;
    }

    final revision = json['revision'];
    if (revision != null && (revision is! int || revision < 1)) {
      throw const FormatException('Advertising placement is unavailable.');
    }
    final rawValidUntil = optionalString('valid_until');
    final validUntil = rawValidUntil == null
        ? null
        : DateTime.tryParse(rawValidUntil);
    if (rawValidUntil != null && (validUntil == null || !validUntil.isUtc)) {
      throw const FormatException('Advertising placement is unavailable.');
    }
    final rawExpiry = optionalString('admission_expires_at');
    final expiry = rawExpiry == null ? null : DateTime.tryParse(rawExpiry);
    if (rawExpiry != null && (expiry == null || !expiry.isUtc)) {
      throw const FormatException('Advertising placement is unavailable.');
    }
    return PublishedAdPlacement(
      enabled: json['enabled']! as bool,
      platform: json['platform']! as String,
      applicationScope: json['application_scope']! as String,
      name: json['placement']! as String,
      policyId: optionalString('policy_id'),
      revision: revision as int?,
      appId: optionalString('app_id'),
      adUnitId: optionalString('ad_unit_id'),
      format: optionalString('format'),
      advertisingConsentVersion: optionalString(
        'required_advertising_consent_version',
      ),
      diagnosticsAllowed: json['diagnostics_allowed']! as bool,
      admissionToken: optionalString('admission_token'),
      admissionExpiresAt: expiry,
      personalized: json['personalized']! as bool,
      validUntil: validUntil,
    );
  }

  final bool enabled;
  final String platform;
  final String applicationScope;
  final String name;
  final String? policyId;
  final int? revision;
  final String? appId;
  final String? adUnitId;
  final String? format;
  final String? advertisingConsentVersion;
  final bool diagnosticsAllowed;
  final String? admissionToken;
  final DateTime? admissionExpiresAt;
  final bool personalized;
  final DateTime? validUntil;
}

final class NativeAdsConfiguration {
  const NativeAdsConfiguration({
    required this.platform,
    required this.appId,
    required this.environment,
    required this.approvedForProduction,
  });
  final String platform;
  final String appId;
  final String environment;
  final bool approvedForProduction;
}

abstract interface class CustomerBanner {
  Widget get view;
  double get width;
  double get height;
  Future<void> dispose();
}

abstract interface class CustomerAdsSdk {
  Future<NativeAdsConfiguration> nativeConfiguration();
  Future<void> refreshConsent({bool Function()? isAllowed});
  Future<bool> canRequestAds();
  Future<bool> privacyOptionsRequired();
  Future<void> showPrivacyOptions({bool Function()? isAllowed});
  Future<bool> refreshPrivacyOptions({bool Function()? isAllowed});
  Future<void> initialize();
  void cancelPendingBanner();
  Future<CustomerBanner> loadBanner({
    required String adUnitId,
    required int width,
    required bool Function() isAllowed,
    required void Function(String event) onEvent,
  });
}

enum CustomerAdsState { hidden, consent, loading, ready, unavailable }

/// Every SDK entry point is behind current published placement + explicit
/// first-party advertising consent. UMP is additional authority, never a
/// replacement for that choice. Analytics does not unlock advertising.
final class CustomerAdsController extends ChangeNotifier {
  CustomerAdsController({
    required CustomerAdsSdk sdk,
    required bool Function(String policyVersion) hasAdvertisingConsent,
    required bool Function() hasAnalyticsConsent,
    DateTime Function()? now,
    AdPrivacyHistory? privacyHistory,
    bool Function()? isPrivacyActionAllowed,
    Future<void> Function(PublishedAdPlacement, String)? diagnostic,
  }) : _sdk = sdk,
       _hasAdvertisingConsent = hasAdvertisingConsent,
       _hasAnalyticsConsent = hasAnalyticsConsent,
       _now = now ?? DateTime.now,
       _history = privacyHistory ?? AdPrivacyHistory.memory(),
       _ownsHistory = privacyHistory == null,
       _privacyAllowed = isPrivacyActionAllowed ?? _alwaysPrivacyAllowed,
       _diagnostic = diagnostic;

  final CustomerAdsSdk _sdk;
  final AdPrivacyHistory _history;
  final bool _ownsHistory;
  final bool Function() _privacyAllowed;
  final bool Function(String) _hasAdvertisingConsent;
  final bool Function() _hasAnalyticsConsent;
  final DateTime Function() _now;
  final Future<void> Function(PublishedAdPlacement, String)? _diagnostic;
  DateTime? _observedAt;
  CustomerBanner? _banner;
  CustomerAdsState _state = CustomerAdsState.hidden;
  bool _privacyOptionsRequired = false;
  bool _privacyOptionsBusy = false;
  bool _disposed = false;
  int _generation = 0;
  int? _pendingLoadGeneration;
  Timer? _expiry;
  Future<void>? _initializing;
  Future<void>? _consentRefreshing;

  CustomerAdsState get state => _state;
  CustomerBanner? get banner => _banner;
  bool get privacyOptionsRequired => _privacyOptionsRequired;
  bool get privacyOptionsBusy => _privacyOptionsBusy;

  bool _eligible(PublishedAdPlacement? p) {
    if (_disposed || p == null || !p.enabled || p.personalized) return false;
    if (p.validUntil == null || !_now().isBefore(p.validUntil!)) return false;
    final version = p.advertisingConsentVersion;
    final app = p.appId;
    final unit = p.adUnitId;
    if (p.applicationScope != 'CUSTOMER' ||
        !const {'Android', 'iOS'}.contains(p.platform) ||
        !const {
          'HOME_BANNER',
          'SOCIAL_FEED_BANNER',
          'CLASSIFIEDS_BANNER',
          'CATALOG_BANNER',
          'SERVICE_DIRECTORY_BANNER',
        }.contains(p.name) ||
        p.format != 'BANNER' ||
        !RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
        ).hasMatch(p.policyId ?? '') ||
        (p.revision ?? 0) < 1 ||
        version == null ||
        version.isEmpty ||
        !_hasAdvertisingConsent(version) ||
        app == null ||
        unit == null ||
        !RegExp(r'^ca-app-pub-[0-9]{16}~[0-9]{10}$').hasMatch(app) ||
        !RegExp(r'^ca-app-pub-[0-9]{16}/[0-9]{10}$').hasMatch(unit) ||
        app.substring(0, app.indexOf('~')) !=
            unit.substring(0, unit.indexOf('/'))) {
      return false;
    }
    final observed = _observedAt;
    return observed != null &&
        !_now().isBefore(observed) &&
        _now().difference(observed) < const Duration(minutes: 1);
  }

  bool _current(int generation, PublishedAdPlacement p) =>
      !_disposed && generation == _generation && _eligible(p);

  /// Only call with a freshly fetched authenticated server response. A null or
  /// unavailable response removes an existing ad immediately; no cached fallback.
  Future<void> update(
    PublishedAdPlacement? placement, {
    required int width,
  }) async {
    if (_disposed) return;
    final generation = ++_generation;
    if (_pendingLoadGeneration != null) {
      _pendingLoadGeneration = null;
      _sdk.cancelPendingBanner();
    }
    _expiry?.cancel();
    _observedAt = _now();
    await _removeBanner();
    if (_disposed || generation != _generation) return;
    if (!_currentIfPresent(generation, placement) ||
        width < 120 ||
        width > 2048) {
      _setState(CustomerAdsState.hidden);
      return;
    }
    final p = placement!;
    // Do not keep a placement alive across provider/policy revocation forever.
    // A screen/resume refresh may explicitly acquire another current admission.
    final remaining = p.validUntil!.difference(_now());
    _expiry = Timer(
      remaining < const Duration(minutes: 1)
          ? remaining
          : const Duration(minutes: 1),
      revoke,
    );
    try {
      if (!await _history.load()) {
        if (!_disposed) _setState(CustomerAdsState.unavailable);
        return;
      }
      if (!_current(generation, p)) return;
      final native = await _sdk.nativeConfiguration();
      if (!_current(generation, p)) return;
      if (native.platform != p.platform ||
          native.appId != p.appId ||
          !const {
            'development',
            'staging',
            'production',
          }.contains(native.environment) ||
          (native.environment == 'production' &&
              (!native.approvedForProduction ||
                  native.appId.startsWith('ca-app-pub-3940256099942544')))) {
        _setState(CustomerAdsState.unavailable);
        return;
      }
      if (!await _history.noteAttempt()) {
        if (!_disposed) _setState(CustomerAdsState.unavailable);
        return;
      }
      if (!_current(generation, p)) return;
      _setState(CustomerAdsState.consent);
      await (_consentRefreshing ??= _sdk.refreshConsent(
        isAllowed: () => _current(generation, p),
      ));
      if (!_current(generation, p)) return;
      _privacyOptionsRequired = await _sdk.privacyOptionsRequired();
      if (!_current(generation, p)) return;
      if (!await _history.recordRequired(_privacyOptionsRequired)) {
        if (!_disposed) _setState(CustomerAdsState.unavailable);
        return;
      }
      if (!_current(generation, p)) {
        if (!_disposed) notifyListeners();
        return;
      }
      final canRequest = await _sdk.canRequestAds();
      if (!_current(generation, p)) return;
      if (!canRequest) {
        _setState(CustomerAdsState.hidden);
        return;
      }
      _setState(CustomerAdsState.loading);
      await (_initializing ??= _sdk.initialize());
      if (!_current(generation, p)) return;
      // Consent can change while initialization awaits the platform SDK.
      final stillAllowed = await _sdk.canRequestAds();
      if (!_current(generation, p)) return;
      if (!stillAllowed) {
        _setState(CustomerAdsState.hidden);
        return;
      }
      final unit = native.environment == 'production'
          ? p.adUnitId!
          : p.platform == 'Android'
          ? 'ca-app-pub-3940256099942544/9214589741'
          : 'ca-app-pub-3940256099942544/2435281174';
      _emit(p, 'REQUESTED', generation);
      _pendingLoadGeneration = generation;
      final loaded = await _sdk.loadBanner(
        adUnitId: unit,
        width: width,
        isAllowed: () => _current(generation, p),
        onEvent: (event) => _emit(p, event, generation),
      );
      if (_pendingLoadGeneration == generation) _pendingLoadGeneration = null;
      if (!_current(generation, p)) {
        await loaded.dispose();
        return;
      }
      _banner = loaded;
      _setState(CustomerAdsState.ready);
    } catch (_) {
      if (_pendingLoadGeneration == generation) _pendingLoadGeneration = null;
      if (!_disposed && generation == _generation) {
        _initializing = null;
        _consentRefreshing = null;
        await _removeBanner();
        _setState(CustomerAdsState.unavailable);
      }
    }
  }

  bool _currentIfPresent(int generation, PublishedAdPlacement? p) =>
      p != null && _current(generation, p);

  void _emit(PublishedAdPlacement p, String event, int generation) {
    if (!_current(generation, p) ||
        !p.diagnosticsAllowed ||
        !_hasAnalyticsConsent() ||
        _diagnostic == null ||
        p.admissionToken == null ||
        p.admissionToken!.isEmpty ||
        p.admissionExpiresAt == null ||
        !_now().isBefore(p.admissionExpiresAt!) ||
        !const {
          'REQUESTED',
          'LOADED',
          'IMPRESSION',
          'CLICK',
          'LOAD_FAILED',
        }.contains(event)) {
      return;
    }
    // Optional best-effort diagnostics are never financial revenue receipts.
    unawaited(_diagnostic(p, event).catchError((Object _) {}));
  }

  Future<void> showPrivacyOptions() async {
    if (_disposed || _privacyOptionsBusy || !_privacyAllowed()) return;
    _privacyOptionsBusy = true;
    notifyListeners();
    int? generation;
    bool active() =>
        !_disposed && generation == _generation && _privacyAllowed();
    try {
      if (!await _history.load() ||
          !_history.participated ||
          _disposed ||
          !_privacyAllowed()) {
        return;
      }
      revoke();
      generation = _generation;
      // A deliberate privacy action refreshes UMP only. It does not present the
      // initial ad-consent form or initialize/load Mobile Ads, and no saved
      // marker is ever interpreted as a consent grant.
      final required = await _sdk.refreshPrivacyOptions(isAllowed: active);
      if (!active()) return;
      if (!await _history.recordRequired(required) || !active()) return;
      _privacyOptionsRequired = required;
      if (!required) return;
      await _sdk.showPrivacyOptions(isAllowed: active);
    } catch (_) {
      // No fallback to a cached provider grant or automatic ad reload.
    } finally {
      _privacyOptionsBusy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Call synchronously on logout, first-party withdrawal, backgrounding, route
  /// removal, scope change or current-policy/config refresh failure.
  void revoke() {
    if (_disposed) return;
    ++_generation;
    if (_pendingLoadGeneration != null) {
      _pendingLoadGeneration = null;
      _sdk.cancelPendingBanner();
    }
    _expiry?.cancel();
    _observedAt = null;
    unawaited(_removeBanner());
    _setState(CustomerAdsState.hidden);
  }

  Future<void> _removeBanner() async {
    final old = _banner;
    _banner = null;
    if (old != null) {
      try {
        await old.dispose();
      } catch (_) {
        /* No stale banner survives. */
      }
    }
  }

  void _setState(CustomerAdsState value) {
    if (_disposed) return;
    _state = value;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    revoke();
    _disposed = true;
    if (_ownsHistory) _history.dispose();
    super.dispose();
  }
}

bool _alwaysPrivacyAllowed() => true;
