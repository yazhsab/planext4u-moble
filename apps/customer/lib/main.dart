import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_config/planext4u_config.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_identity/planext4u_identity.dart';
import 'package:planext4u_observability/planext4u_observability.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

import 'community_capture.dart';
import 'advertising/runtime.dart';
import 'avatar_capture.dart';
import 'voice_player.dart';
import 'social_rtc.dart';
import 'firebase_identity_providers.dart';
import 'payment_provider_launcher.dart';
import 'push_registration.dart';

Future<void> main() async {
  final startup = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  FirebaseAuth? firebaseAuth;
  FirebaseMessaging? firebaseMessaging;
  try {
    await Firebase.initializeApp();
    firebaseAuth = FirebaseAuth.instance;
    firebaseMessaging = FirebaseMessaging.instance;
  } catch (_) {
    // The sign-in screen shows the provider-unavailable state when needed.
  }
  final config = AppConfig.fromCompileTime();
  final observability = _observability(config.environment);
  _installRuntimeErrorBoundary(observability.runtimeMetrics);
  runApp(
    CustomerRuntime(
      config: config,
      apiDiagnostics: observability.apiDiagnostics,
      firebaseAuth: firebaseAuth,
      firebaseMessaging: firebaseMessaging,
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => observability.runtimeMetrics.firstFrame(
      startup.elapsed,
      application: 'customer',
    ),
  );
}

class CustomerRuntime extends StatefulWidget {
  const CustomerRuntime({
    required this.config,
    this.firebaseAuth,
    this.firebaseMessaging,
    this.communityMediaUploader,
    this.socialRtcProviderFactory,
    this.apiDiagnostics = const NoopApiDiagnostics(),
    this.identitySession,
    this.appearancePreferences,
    this.accountPrivacyFactory,
    super.key,
  });

  final AppConfig config;
  final FirebaseAuth? firebaseAuth;
  final FirebaseMessaging? firebaseMessaging;
  final CommunityMediaUploader? communityMediaUploader;
  final SocialRtcOfferProviderFactory? socialRtcProviderFactory;
  final ApiDiagnostics apiDiagnostics;

  /// Optional account-lifetime dependencies; ownership transfers to runtime.
  final IdentitySessionController? identitySession;
  final AppearancePreferencesController? appearancePreferences;
  final AccountPrivacyControllerFactory? accountPrivacyFactory;

  @override
  State<CustomerRuntime> createState() => _CustomerRuntimeState();
}

class _CustomerRuntimeState extends State<CustomerRuntime>
    with WidgetsBindingObserver {
  final IoApiTransport _transport = IoApiTransport();
  IdentitySessionController? _session;
  StreamSubscription<IdentitySessionState>? _sessionSubscription;
  CatalogController? _catalog;
  CatalogLocationController? _catalogLocations;
  MarketplaceController? _marketplace;
  CartController? _cart;
  TransactionController? _transactions;
  ScopedEncryptedPaymentRecoveryStore? _paymentRecoveryStore;
  ServiceBookingController? _serviceBookings;
  FoodController? _food;
  ServiceBookingPendingPurchaseStore? _pendingServicePurchases;
  FoodPendingPurchaseStore? _pendingFoodPurchases;
  String? _purchaseRecoveryScope;
  String? _controllerSessionId;
  int _controllerEpoch = 0;
  bool Function()? _controllerScopeActive;
  bool _signingOut = false;
  CustomerAdvertisingCoordinator? _advertising;
  SocialController? _social;
  Phase5Controller? _phase5;
  SocialRtcOfferProviderFactory? _socialRtcFactory;
  CommunityMediaCoordinator? _communityMediaCoordinator;
  PrivateMediaUploads? _mediaUploads;
  OnboardingDocumentStore? _pendingCommunityDocuments;
  OnboardingDocumentStore? _pendingAvatars;
  SocialAvatarUploader? _avatarUploader;
  AccountPrivacyController? _accountPrivacy;
  bool _accountPrivacyOnly = false;
  BankVerificationApi? _franchiseBank;
  IdentityProfileController? _identityProfile;
  IdentitySessionManagementController? _sessionManagement;
  NotificationPreferencesController? _notificationPreferences;
  SupportController? _support;
  AppearancePreferencesController? _appearancePreferences;
  BootstrapController? _bootstrap;
  ConsentController? _consent;
  LocationController? _location;
  GeocodingRemote? _geocoding;
  ScopedCustomerLocationStore? _locationStore;
  Object? _startupFailure;
  CustomerPushRegistration? _pushRegistration;
  Uri? _notificationUri;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      final appearance =
          widget.appearancePreferences ??
          AppearancePreferencesController.platform(
            namespace: 'planext4u.customer.appearance.v1',
          );
      _appearancePreferences = appearance;
      appearance.addListener(_appearanceChanged);
      await appearance.load();
      if (!mounted) return;
      final providedSession = widget.identitySession;
      late final IdentitySessionController session;
      if (providedSession != null) {
        session = providedSession;
      } else {
        final identityClient = ApiClient(
          baseUrl: widget.config.apiBaseUrl,
          transport: _transport,
          diagnostics: widget.apiDiagnostics,
        );
        final deviceId = await PlatformInstallIdStore(
          namespace: 'planext4u.customer',
        ).readOrCreate();
        if (!mounted) return;
        session = IdentitySessionController(
          remote: IdentityApi(identityClient),
          store: PlatformSecureSessionStore(
            namespace: 'planext4u.customer.identity.v1',
          ),
          applicationRole: AppRole.customer,
          deviceId: deviceId,
          country: widget.config.country,
          retainAccountPrivacySessions: true,
        );
      }
      _session = session;
      _sessionSubscription = session.states.listen((_) {
        if (!mounted) return;
        if (_controllerScopeActive?.call() == false) {
          _disposeControllers(purgeLocation: true);
        }
        setState(() {});
      });
      await session.initialize();
      if (mounted && session.hasAuthorizedSession) _buildControllers(session);
    } catch (error) {
      _startupFailure = error;
    }
    if (mounted) setState(() {});
  }

  Locale get _resolvedAppLocale => resolveAppLocale(
    preferredLanguageCode: _appearancePreferences?.state.preferences.localeCode,
    deviceLocales: WidgetsBinding.instance.platformDispatcher.locales,
  );

  @override
  void didChangeLocales(List<Locale>? locales) => _appearanceChanged();

  void _appearanceChanged() {
    if (!mounted) return;
    final bootstrap = _bootstrap;
    if (bootstrap != null && _controllerScopeActive?.call() == true) {
      unawaited(bootstrap.setLocale(_resolvedAppLocale.languageCode));
    }
    setState(() {});
  }

  void _buildControllers(IdentitySessionController session) {
    if (_signingOut || !mounted || !session.hasAuthorizedSession) return;
    if (_accountPrivacyOnly) _disposeControllers(purgeLocation: true);
    final authentication = session.state.authentication!;
    final recoveryScope =
        '${authentication.tenantId}.${authentication.country}.${authentication.identityId}';
    if (_catalog != null) {
      if (_purchaseRecoveryScope == recoveryScope &&
          _controllerSessionId == authentication.session.id &&
          _controllerScopeActive?.call() == true) {
        return;
      }
      // Close the previous account's journals before another account can use
      // controllers. Each scoped namespace has independent ciphertext and keys.
      unawaited(
        _purgePurchaseRecovery(
          _pendingFoodPurchases,
          _pendingServicePurchases,
        ).catchError((Object _) {
          // Authentication cleanup must continue if local deletion fails.
        }),
      );
      _disposeControllers(purgeLocation: true);
    }
    _purchaseRecoveryScope = recoveryScope;
    _controllerSessionId = authentication.session.id;
    _locationStore = ScopedCustomerLocationStore.platform(
      tenantId: authentication.tenantId,
      country: authentication.country,
      identityId: authentication.identityId,
    );
    final epoch = ++_controllerEpoch;
    final sessionEpoch = session.lifetimeEpoch;
    bool isScopeActive() {
      final current = session.state.authentication;
      return mounted &&
          epoch == _controllerEpoch &&
          _session == session &&
          !session.isDisposed &&
          session.lifetimeEpoch == sessionEpoch &&
          session.hasAuthorizedSession &&
          current?.tenantId == authentication.tenantId &&
          current?.country == authentication.country &&
          current?.identityId == authentication.identityId &&
          current?.session.id == authentication.session.id;
    }

    _controllerScopeActive = isScopeActive;
    final client = ApiClient(
      baseUrl: widget.config.apiBaseUrl,
      transport: _transport,
      authSession: session,
      isScopeActive: isScopeActive,
      diagnostics: widget.apiDiagnostics,
    );
    late final CatalogLocationController catalogLocations;
    final catalogApi = CatalogApi(
      client,
      postalCodeProvider: () => _location?.state.location?.postalCode,
      locationScopeProvider: () => catalogLocations.scope,
      onLocationRequired: () => catalogLocations.observeRequired(),
    );
    catalogLocations = CatalogLocationController(remote: catalogApi);
    _catalogLocations = catalogLocations;
    _catalog = CatalogController(
      remote: catalogApi,
      cache: MemoryCustomerHomeCache(),
      locations: catalogLocations,
    );
    _marketplace = MarketplaceController(
      remote: catalogApi,
      locations: catalogLocations,
    );
    _cart = CartController(remote: CartApi(client));
    _paymentRecoveryStore = ScopedEncryptedPaymentRecoveryStore.platform(
      tenantId: authentication.tenantId,
      country: authentication.country,
      customerId: authentication.identityId,
      isScopeActive: isScopeActive,
    );
    _transactions = TransactionController(
      remote: TransactionApi(client),
      recoveryStore: _paymentRecoveryStore,
    );
    final pendingServicePurchases = EncryptedServiceBookingPendingPurchaseStore(
      _purchaseRecoveryRecords('service', authentication),
      tenantId: authentication.tenantId,
      country: authentication.country,
      customerId: authentication.identityId,
    );
    final pendingFoodPurchases = EncryptedFoodPendingPurchaseStore(
      _purchaseRecoveryRecords('food', authentication),
      tenantId: authentication.tenantId,
      country: authentication.country,
      customerId: authentication.identityId,
    );
    _pendingServicePurchases = pendingServicePurchases;
    _pendingFoodPurchases = pendingFoodPurchases;
    _serviceBookings = ServiceBookingController(
      remote: ServiceBookingApi(client),
      pendingStore: pendingServicePurchases,
      commandStore: _paymentRecoveryStore,
    );
    _food = FoodController(
      remote: FoodApi(client),
      pendingStore: pendingFoodPurchases,
      postalCodeProvider: () => _location?.state.canContinue == true
          ? _location?.state.location?.postalCode
          : null,
    );
    _social = SocialController(remote: SocialApi(client));
    final phase5Api = Phase5Api(client);
    _socialRtcFactory = () =>
        NativeSocialRtcPeer(iceProvider: phase5Api.callIce);
    _phase5 = Phase5Controller(
      remote: phase5Api,
      currency: session.state.authentication?.country == 'NG' ? 'NGN' : 'INR',
      voicePlayerFactory: NativeSocialVoicePlayer.new,
    );
    final uploads = PrivateMediaUploads(
      client: client,
      allowInsecureDevelopmentUploads:
          widget.config.environment == AppEnvironment.development,
    );
    _mediaUploads = uploads;
    final pendingCommunityDocuments = EncryptedOnboardingDocumentStore.platform(
      'community.pending.customer.${authentication.tenantId}.${authentication.country}.${authentication.identityId}'
          .toLowerCase(),
      allowedKinds: const {'homeImage', 'classifiedImage'},
    );
    _pendingCommunityDocuments = pendingCommunityDocuments;
    final pendingAvatars = EncryptedOnboardingDocumentStore.platform(
      'profile.avatar.pending.customer.${authentication.tenantId}.${authentication.country}.${authentication.identityId}'
          .toLowerCase(),
      allowedKinds: const {'avatar'},
    );
    _pendingAvatars = pendingAvatars;
    _avatarUploader = createNativeSocialAvatarUploader(
      uploads: uploads,
      pendingAvatars: pendingAvatars,
    );
    final communityMediaUploader =
        widget.communityMediaUploader ??
        ApiCommunityMediaUploader(
          uploads,
          pendingDocuments: pendingCommunityDocuments,
        );
    _communityMediaCoordinator = createDeviceCommunityMediaCoordinator(
      uploader: communityMediaUploader,
    );
    _accountPrivacy =
        (widget.accountPrivacyFactory ?? AccountPrivacyController.forAccount)(
          client: client,
          tenantId: authentication.tenantId,
          country: authentication.country,
          identityId: authentication.identityId,
          isScopeActive: isScopeActive,
        );
    _franchiseBank = BankVerificationApi(client, role: 'franchise');
    _identityProfile = IdentityProfileController(
      expectedRole: AppRole.customer,
      remote: IdentityProfileApi(client),
      isScopeActive: isScopeActive,
      applyAppLocale: (locale) async {
        final appearance = _appearancePreferences;
        if (!isScopeActive() || appearance == null || appearance.isDisposed) {
          return false;
        }
        await appearance.setLocale(locale);
        return isScopeActive() &&
            !appearance.isDisposed &&
            appearance.state.preferences.localeCode == locale;
      },
    );
    _sessionManagement = IdentitySessionManagementController(
      IdentitySessionManagementApi(client),
    );
    _notificationPreferences = NotificationPreferencesController(
      NotificationPreferencesApi(client),
    );
    _support = SupportController(
      role: AppRole.customer,
      remote: SupportApi(client),
    );
    final messaging = widget.firebaseMessaging;
    if (messaging != null && _pushRegistration == null) {
      final identity = AppIdentity.forBuild(
        application: Planext4uApplication.customer,
        environment: widget.config.environment,
      );
      _pushRegistration = CustomerPushRegistration(
        messaging: FirebasePushMessaging(messaging),
        remote: PushDeviceApi(client),
        platform: Platform.isIOS ? 'IOS' : 'ANDROID',
        locale: Platform.localeName.replaceAll('_', '-').split('.').first,
        allowedHost: widget.config.deepLinkHost,
        allowedScheme: identity.customScheme,
        onDeepLink: (uri) {
          if (!isScopeActive()) return;
          _notificationUri = uri;
          if (mounted) setState(() {});
        },
      );
      unawaited(_pushRegistration!.start());
    }
    final bootstrapPlatform = Platform.isIOS
        ? MobilePlatform.ios
        : MobilePlatform.android;
    const bootstrapVersion = String.fromEnvironment(
      'APP_VERSION',
      defaultValue: '0.1.0',
    );
    _bootstrap = BootstrapController(
      remote: BootstrapApi(client),
      cache: MemoryBootstrapCache(),
      cacheForLocale: (locale) => ScopedBootstrapCache(
        ScopedConfigurationCache.platform(
          backendOrigin: widget.config.apiBaseUrl.origin,
          tenantId: authentication.tenantId,
          country: authentication.country,
          locale: locale,
          platform: bootstrapPlatform.wireValue,
          appVersion: bootstrapVersion,
        ),
      ),
      platform: bootstrapPlatform,
      appVersion: bootstrapVersion,
      locale: _resolvedAppLocale.languageCode,
    );
    _consent = ConsentController(ConsentApi(client));
    _advertising = CustomerAdvertisingCoordinator(
      remote: CustomerAdvertisingApi(
        client: client,
        platform: Platform.isIOS ? 'iOS' : 'Android',
        isScopeActive: isScopeActive,
      ),
      consent: _consent!,
      bootstrap: _bootstrap!,
      isScopeActive: isScopeActive,
      dataSaver: () =>
          _appearancePreferences?.state.preferences.dataSaver ?? true,
      appearance: _appearancePreferences,
    );
    _location = LocationController(
      platform: const GeolocatorDeviceLocation(),
      remote: ServiceabilityApi(client),
      hasConsent: _hasLocationConsent,
    );
    _geocoding = GeocodingApi(client);
    unawaited(_loadCustomerBootstrap(isScopeActive));
  }

  bool _hasLocationConsent() {
    final policies = _bootstrap?.state.config.consentPolicies ?? const [];
    for (final policy in policies) {
      if (policy.purpose == ConsentPurpose.locationServiceability.wireValue) {
        return _consent?.granted(
              ConsentPurpose.locationServiceability,
              policy.policyVersion,
            ) ??
            false;
      }
    }
    return false;
  }

  void _buildAccountPrivacyOnly(IdentitySessionController session) {
    if (_signingOut ||
        !mounted ||
        session.hasAuthorizedSession ||
        !session.hasAccountPrivacySession) {
      return;
    }
    if (_accountPrivacyOnly &&
        _accountPrivacy != null &&
        _controllerScopeActive?.call() == true) {
      return;
    }
    _disposeControllers(purgeLocation: true);
    final auth = session.state.authentication!;
    final epoch = _controllerEpoch, sessionEpoch = session.lifetimeEpoch;
    bool active() {
      final current = session.state.authentication;
      return mounted &&
          epoch == _controllerEpoch &&
          identical(session, _session) &&
          !session.isDisposed &&
          session.lifetimeEpoch == sessionEpoch &&
          session.hasAccountPrivacySession &&
          !session.hasAuthorizedSession &&
          current?.tenantId == auth.tenantId &&
          current?.country == auth.country &&
          current?.identityId == auth.identityId &&
          current?.session.id == auth.session.id;
    }

    _controllerScopeActive = active;
    _accountPrivacyOnly = true;
    final client = ApiClient(
      baseUrl: widget.config.apiBaseUrl,
      transport: _transport,
      authSession: session.accountPrivacyAuthSession,
      isScopeActive: active,
      diagnostics: widget.apiDiagnostics,
    );
    _accountPrivacy =
        (widget.accountPrivacyFactory ?? AccountPrivacyController.forAccount)(
          client: client,
          tenantId: auth.tenantId,
          country: auth.country,
          identityId: auth.identityId,
          isScopeActive: active,
        );
  }

  Future<void> _loadCustomerBootstrap(bool Function() isScopeActive) async {
    final bootstrap = _bootstrap!, consent = _consent!, location = _location!;
    final store = _locationStore;
    try {
      await Future.wait([bootstrap.load(), consent.load()]);
      if (!isScopeActive()) return;
      if (store == null) return;
      await location.restoreSavedLocation(() async {
        final skipped = await store.readSkipChoice();
        if (!isScopeActive() || skipped) return null;
        return store.read();
      });
    } catch (_) {
      // Each controller exposes a retryable UI state; startup remains available.
    }
  }

  Future<void> _authenticated() async {
    final session = _session;
    if (session != null && session.hasAuthorizedSession) {
      _buildControllers(session);
      if (mounted) setState(() {});
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    final session = _session, sessionEpoch = _session?.lifetimeEpoch;
    final food = _pendingFoodPurchases, services = _pendingServicePurchases;
    final locationStore = _locationStore;
    final exportCleanup = _accountPrivacy?.exports?.close();
    final community = _communityMediaCoordinator,
        documents = _pendingCommunityDocuments;
    final avatar = _avatarUploader,
        avatars = _pendingAvatars,
        push = _pushRegistration;
    _advertising?.revoke();
    _mediaUploads?.close();
    try {
      try {
        try {
          try {
            await exportCleanup;
          } finally {
            await _purgePurchaseRecovery(food, services);
          }
        } finally {
          await locationStore?.purge();
        }
      } finally {
        try {
          await community?.dispose();
          await documents?.clear();
        } finally {
          try {
            await avatar?.dispose();
          } finally {
            await avatars?.clear();
          }
        }
      }
    } finally {
      try {
        await push?.dispose(unregister: true);
      } catch (_) {
        /* Credential revocation continues if cleanup is unavailable. */
      }
      try {
        ++_controllerEpoch;
        // An external authentication change during cleanup belongs to another
        // lifetime. This logout must not revoke that newer login.
        if (identical(session, _session) &&
            session?.lifetimeEpoch == sessionEpoch) {
          await session?.signOut();
        }
      } finally {
        _pushRegistration = null;
        _disposeControllers();
        _signingOut = false;
        if (mounted) setState(() {});
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeControllers();
    unawaited(_sessionSubscription?.cancel());
    unawaited(_session?.dispose());
    unawaited(_pushRegistration?.dispose());
    _appearancePreferences?.dispose();
    _transport.close(force: true);
    super.dispose();
  }

  void _disposeControllers({bool purgeLocation = false}) {
    ++_controllerEpoch;
    _accountPrivacyOnly = false;
    _controllerScopeActive = null;
    _paymentRecoveryStore?.close();
    _paymentRecoveryStore = null;
    final locationStore = _locationStore;
    locationStore?.close();
    _locationStore = null;
    if (purgeLocation && locationStore != null) {
      unawaited(locationStore.purge().catchError((Object _) {}));
    }
    final oldPush = _pushRegistration;
    _pushRegistration = null;
    _notificationUri = null;
    if (oldPush != null) {
      unawaited(oldPush.dispose(unregister: false).catchError((Object _) {}));
    }
    _advertising?.dispose();
    _advertising = null;
    _controllerSessionId = null;
    _catalog?.dispose();
    _marketplace?.dispose();
    _catalogLocations?.dispose();
    _catalogLocations = null;
    _cart?.dispose();
    _transactions?.dispose();
    _serviceBookings?.dispose();
    _food?.dispose();
    _social?.dispose();
    _phase5?.dispose();
    unawaited(_communityMediaCoordinator?.dispose());
    unawaited(_avatarUploader?.dispose());
    _avatarUploader = null;
    _pendingAvatars = null;
    _mediaUploads?.close();
    _mediaUploads = null;
    _pendingCommunityDocuments = null;
    _accountPrivacy?.dispose();
    _identityProfile?.dispose();
    _sessionManagement?.dispose();
    _notificationPreferences?.dispose();
    _support?.dispose();
    _bootstrap?.dispose();
    _consent?.dispose();
    _location?.dispose();
    _catalog = null;
    _marketplace = null;
    _cart = null;
    _transactions = null;
    _serviceBookings = null;
    _food = null;
    _pendingServicePurchases = null;
    _pendingFoodPurchases = null;
    _purchaseRecoveryScope = null;
    _social = null;
    _phase5 = null;
    _communityMediaCoordinator = null;
    _accountPrivacy = null;
    _franchiseBank = null;
    _identityProfile = null;
    _sessionManagement = null;
    _notificationPreferences = null;
    _support = null;
    _bootstrap = null;
    _consent = null;
    _location = null;
    _geocoding = null;
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final authentication = session?.state.authentication;
    final appearance =
        _appearancePreferences?.state.preferences ??
        AppearancePreferences.defaults();
    if (_signingOut) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: Planext4uTheme.light,
        home: Scaffold(
          body: Center(
            child: Semantics(
              label: 'Signing out',
              child: CircularProgressIndicator(),
            ),
          ),
        ),
      );
    }
    if (session != null &&
        session.hasAuthorizedSession &&
        authentication != null) {
      _buildControllers(session);
      return SocialAvatarUploadScope(
        uploader: _avatarUploader!,
        child: FranchiseBankAccessScope(
          remote: _franchiseBank!,
          child: CustomerApp(
            key: ValueKey(
              '${authentication.session.id}:${_notificationUri ?? ''}',
            ),
            config: widget.config,
            advertisingCoordinator: _advertising,
            catalogController: _catalog,
            marketplaceController: _marketplace,
            cartController: _cart,
            transactionController: _transactions,
            serviceBookingController: _serviceBookings,
            foodController: _food,
            socialController: _social,
            phase5Controller: _phase5,
            communityMediaCoordinator: _communityMediaCoordinator,
            socialRtcProviderFactory:
                widget.socialRtcProviderFactory ?? _socialRtcFactory,
            accountPrivacyController: _accountPrivacy,
            identityProfileController: _identityProfile,
            sessionManagementController: _sessionManagement,
            notificationPreferencesController: _notificationPreferences,
            supportController: _support,
            appearancePreferencesController: _appearancePreferences,
            bootstrapController: _bootstrap,
            consentController: _consent,
            locationController: _location,
            geocodingRemote: _geocoding,
            locationStore: _locationStore,
            initialUri: _notificationUri,
            profileDisplayName: authentication.profile.displayName,
            onSignOut: _signOut,
          ),
        ),
      );
    }
    if (session != null &&
        !session.hasAuthorizedSession &&
        session.hasAccountPrivacySession) {
      _buildAccountPrivacyOnly(session);
      return MaterialApp(
        key: ValueKey(
          'account-privacy-only:${session.lifetimeEpoch}:${authentication?.session.id}',
        ),
        debugShowCheckedModeBanner: false,
        theme: Planext4uTheme.light,
        darkTheme: Planext4uTheme.dark,
        themeMode: appearance.themeMode,
        locale: appearance.locale,
        localeListResolutionCallback: appLocaleListResolution,
        supportedLocales: Planext4uLocalizations.supportedLocales,
        localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
        home: AccountPrivacyScreen(
          controller: _accountPrivacy!,
          privacyOnly: true,
          onSignOut: _signOut,
        ),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: appearance.locale,
      theme: Planext4uTheme.light,
      darkTheme: Planext4uTheme.dark,
      themeMode: appearance.themeMode,
      localeListResolutionCallback: appLocaleListResolution,
      supportedLocales: Planext4uLocalizations.supportedLocales,
      localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
      builder: (context, child) => Planext4uAdaptiveAppBuilder(
        dataSaver: appearance.dataSaver,
        forceReducedMotion: appearance.reduceMotion,
        minimumTextScale: appearance.textScale.minimumScale,
        child: child ?? const SizedBox.shrink(),
      ),
      home: session == null
          ? _RuntimeStateScreen(failure: _startupFailure)
          : CustomerSignInScreen(
              session: session,
              firebaseAuth: widget.firebaseAuth,
              development:
                  widget.config.environment == AppEnvironment.development,
              onAuthenticated: _authenticated,
            ),
    );
  }
}

MobileObservability _observability(AppEnvironment environment) =>
    MobileObservability(
      deployment: switch (environment) {
        AppEnvironment.development => TelemetryDeployment.development,
        AppEnvironment.staging => TelemetryDeployment.staging,
        AppEnvironment.production => TelemetryDeployment.production,
      },
      sink: JsonLineTelemetrySink(debugPrint),
    );

void _installRuntimeErrorBoundary(MobileRuntimeMetrics metrics) {
  final previousFlutterHandler = FlutterError.onError;
  FlutterError.onError = (details) {
    metrics.runtimeError(details.exception, fatal: false);
    previousFlutterHandler?.call(details);
  };
  final previousPlatformHandler = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (error, stack) {
    metrics.runtimeError(error, fatal: true);
    return previousPlatformHandler?.call(error, stack) ?? false;
  };
}

class _RuntimeStateScreen extends StatelessWidget {
  const _RuntimeStateScreen({this.failure});
  final Object? failure;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Planext4uStatePanel(
          state: failure == null
              ? Planext4uViewState.loading
              : Planext4uViewState.error,
          title: failure == null
              ? 'Starting Planext4u'
              : 'Secure startup failed',
          message: failure == null
              ? 'Restoring your encrypted session.'
              : 'The secure session could not be initialized. Restart the app.',
        ),
      ),
    ),
  );
}

class CustomerSignInScreen extends StatefulWidget {
  const CustomerSignInScreen({
    required this.session,
    required this.development,
    required this.onAuthenticated,
    this.firebaseAuth,
    super.key,
  });

  final IdentitySessionController session;
  final FirebaseAuth? firebaseAuth;
  final bool development;
  final Future<void> Function() onAuthenticated;

  @override
  State<CustomerSignInScreen> createState() => _CustomerSignInScreenState();
}

class _CustomerSignInScreenState extends State<CustomerSignInScreen> {
  late FirebasePhoneProvider? _phoneProvider = _newPhoneProvider();

  FirebasePhoneProvider? _newPhoneProvider() => switch (widget.firebaseAuth) {
    final auth? => FirebasePhoneProvider(auth),
    null => null,
  };

  @override
  void didUpdateWidget(covariant CustomerSignInScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.firebaseAuth != widget.firebaseAuth) {
      _phoneProvider = _newPhoneProvider();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.firebaseAuth;
    return Planext4uSignInScreen(
      key: ObjectKey(auth),
      session: widget.session,
      role: AppRole.customer,
      development: widget.development,
      developmentProviderToken: 'synthetic-customer',
      emailProvider: auth == null ? null : FirebaseEmailProvider(auth),
      phoneProvider: _phoneProvider,
      oauthProvider: auth == null ? null : FirebaseOAuthProvider(auth),
      allowApple: true,
      onAuthenticated: widget.onAuthenticated,
    );
  }
}

class CustomerApp extends StatefulWidget {
  const CustomerApp({
    required this.config,
    this.advertisingCoordinator,
    this.catalogController,
    this.marketplaceController,
    this.cartController,
    this.transactionController,
    this.serviceBookingController,
    this.foodController,
    this.socialController,
    this.phase5Controller,
    this.communityMediaCoordinator,
    this.socialRtcProviderFactory,
    this.accountPrivacyController,
    this.identityProfileController,
    this.sessionManagementController,
    this.notificationPreferencesController,
    this.supportController,
    this.appearancePreferencesController,
    this.paymentRecoveryStore,
    this.bootstrapController,
    this.consentController,
    this.locationController,
    this.geocodingRemote,
    this.locationStore,
    this.initialUri,
    this.profileDisplayName,
    this.locale,
    this.onSignOut,
    super.key,
  });

  final AppConfig config;
  final CustomerAdvertisingCoordinator? advertisingCoordinator;
  final CatalogController? catalogController;
  final MarketplaceController? marketplaceController;
  final CartController? cartController;
  final TransactionController? transactionController;
  final ServiceBookingController? serviceBookingController;
  final FoodController? foodController;
  final SocialController? socialController;
  final Phase5Controller? phase5Controller;
  final CommunityMediaCoordinator? communityMediaCoordinator;
  final SocialRtcOfferProviderFactory? socialRtcProviderFactory;
  final AccountPrivacyController? accountPrivacyController;
  final IdentityProfileController? identityProfileController;
  final IdentitySessionManagementController? sessionManagementController;
  final NotificationPreferencesController? notificationPreferencesController;
  final SupportController? supportController;
  final AppearancePreferencesController? appearancePreferencesController;
  final PaymentRecoveryStore? paymentRecoveryStore;
  final BootstrapController? bootstrapController;
  final ConsentController? consentController;
  final LocationController? locationController;
  final GeocodingRemote? geocodingRemote;
  final CustomerLocationStore? locationStore;
  final Uri? initialUri;
  final String? profileDisplayName;
  final Locale? locale;
  final Future<void> Function()? onSignOut;

  @override
  State<CustomerApp> createState() => _CustomerAppState();
}

class _CustomerAppState extends State<CustomerApp> {
  final _callNavigatorKey = GlobalKey<NavigatorState>();
  final _locationGateKey = GlobalKey<_CustomerFtuxGateState>();
  late final NativePaymentProviderLauncher _paymentLauncher =
      NativePaymentProviderLauncher();
  late final _AuthenticatedSessionRequiredRemote _requiredRemote =
      _AuthenticatedSessionRequiredRemote();
  late final bool _ownsController = widget.catalogController == null;
  late final CatalogController _catalog =
      widget.catalogController ??
      CatalogController(
        remote: _requiredRemote,
        cache: MemoryCustomerHomeCache(),
      );
  late final bool _ownsMarketplace = widget.marketplaceController == null;
  late final MarketplaceController _marketplace =
      widget.marketplaceController ??
      MarketplaceController(remote: _requiredRemote);
  late final bool _ownsCart = widget.cartController == null;
  late final CartController _cart =
      widget.cartController ?? CartController(remote: _requiredRemote);
  late final bool _ownsTransactions = widget.transactionController == null;
  late final TransactionController _transactions =
      widget.transactionController ??
      TransactionController(
        remote: _requiredRemote,
        recoveryStore:
            widget.paymentRecoveryStore ?? MemoryPaymentRecoveryStore(),
      );
  late final bool _ownsServiceBookings =
      widget.serviceBookingController == null;
  late final ServiceBookingController _serviceBookings =
      widget.serviceBookingController ??
      ServiceBookingController(
        remote: _AuthenticatedServiceBookingRequiredRemote(),
      );
  late final bool _ownsFood = widget.foodController == null;
  late final FoodController _food =
      widget.foodController ??
      FoodController(remote: _AuthenticatedFoodRequiredRemote());
  late final bool _ownsSocial = widget.socialController == null;
  late final SocialController _social =
      widget.socialController ??
      SocialController(remote: _AuthenticatedSocialRequiredRemote());

  @override
  void dispose() {
    if (_ownsController) _catalog.dispose();
    if (_ownsMarketplace) _marketplace.dispose();
    if (_ownsCart) _cart.dispose();
    if (_ownsTransactions) _transactions.dispose();
    if (_ownsServiceBookings) _serviceBookings.dispose();
    if (_ownsFood) _food.dispose();
    if (_ownsSocial) _social.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appearance =
        widget.appearancePreferencesController?.state.preferences ??
        AppearancePreferences.defaults();
    final link = widget.initialUri == null
        ? null
        : CustomerDeepLink.parse(widget.initialUri!);
    final destination = link is CustomerCatalogLink || link is CustomerItemLink
        ? CustomerDestination.explore
        : link is CustomerOrderLink
        ? CustomerDestination.activity
        : CustomerDestination.home;
    final calls = widget.phase5Controller;
    final rtcFactory = widget.socialRtcProviderFactory;
    return MaterialApp(
      navigatorKey: _callNavigatorKey,
      navigatorObservers: [
        if (widget.advertisingCoordinator != null)
          widget.advertisingCoordinator!.routeObserver,
      ],
      debugShowCheckedModeBanner: false,
      title: 'Planext4u Customer',
      locale: widget.locale ?? appearance.locale,
      theme: Planext4uTheme.light,
      darkTheme: Planext4uTheme.dark,
      themeMode: appearance.themeMode,
      localeListResolutionCallback: appLocaleListResolution,
      supportedLocales: Planext4uLocalizations.supportedLocales,
      localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
      builder: (context, child) => Planext4uAdaptiveAppBuilder(
        dataSaver: appearance.dataSaver,
        forceReducedMotion: appearance.reduceMotion,
        minimumTextScale: appearance.textScale.minimumScale,
        child: calls != null && rtcFactory != null
            ? SocialIncomingCallBanner(
                controller: calls,
                onOpen: (call) async {
                  try {
                    await widget.communityMediaCoordinator?.cancelVoice();
                  } catch (_) {}
                  final navigator = _callNavigatorKey.currentState;
                  if (!mounted ||
                      navigator == null ||
                      !identical(widget.phase5Controller, calls) ||
                      !identical(widget.socialRtcProviderFactory, rtcFactory) ||
                      !call.expiresAt.isAfter(DateTime.now().toUtc())) {
                    return;
                  }
                  final provider = rtcFactory();
                  await navigator.push(
                    MaterialPageRoute<void>(
                      builder: (_) => SocialCallScreen(
                        controller: calls,
                        initialCall: call,
                        rtcProvider: provider,
                        incoming: true,
                      ),
                    ),
                  );
                },
                child: child ?? const SizedBox.shrink(),
              )
            : child ?? const SizedBox.shrink(),
      ),
      home: AnimatedBuilder(
        animation: Listenable.merge([
          if (widget.bootstrapController != null) widget.bootstrapController!,
          if (widget.consentController != null) widget.consentController!,
          if (widget.locationController != null) widget.locationController!,
        ]),
        builder: (context, _) {
          final content = Semantics(
            label:
                'Planext4u ${widget.config.environmentLabel} customer application',
            child: CustomerHomeScreen(
              advertisementBuilder:
                  widget.advertisingCoordinator?.buildPlacement,
              controller: _catalog,
              deliveryArea: widget.locationController?.state.location?.label,
              onChangeLocation:
                  widget.locationController == null ||
                      widget.geocodingRemote == null
                  ? null
                  : () async {
                      final gate = _locationGateKey.currentState;
                      if (gate != null) {
                        gate.chooseNewLocation();
                        return;
                      }
                      final location = widget.locationController!;
                      final store = widget.locationStore;
                      final candidate =
                          await showModalBottomSheet<GeocodeCandidate>(
                            context: context,
                            isScrollControlled: true,
                            showDragHandle: true,
                            builder: (_) => _ManualLocationSheet(
                              remote: widget.geocodingRemote!,
                            ),
                          );
                      if (candidate == null ||
                          !context.mounted ||
                          !identical(location, widget.locationController) ||
                          !identical(store, widget.locationStore)) {
                        return;
                      }
                      await location.selectManual(
                        candidate.toServiceLocation(DateTime.now()),
                      );
                      if (context.mounted &&
                          identical(location, widget.locationController) &&
                          identical(store, widget.locationStore) &&
                          location.state.canContinue &&
                          location.state.location != null) {
                        try {
                          await store?.write(location.state.location!);
                        } catch (_) {
                          if (context.mounted &&
                              identical(location, widget.locationController) &&
                              identical(store, widget.locationStore)) {
                            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(
                                content: Text(
                                  Planext4uLocalizations.of(
                                    context,
                                  ).locationOnboarding(
                                    LocationOnboardingText.locationSaveFailed,
                                  ),
                                ),
                              ),
                            );
                          }
                        }
                        if (context.mounted &&
                            identical(location, widget.locationController) &&
                            identical(store, widget.locationStore)) {
                          final savedLocation = _catalog.locations;
                          if (savedLocation?.scope.location != null) {
                            savedLocation!.clear();
                          } else {
                            await _catalog.loadHome();
                          }
                        }
                      }
                    },
              initialDestination: destination,
              initialItemId: link is CustomerItemLink ? link.itemId : null,
              marketplaceController: _marketplace,
              cartController: _cart,
              transactionController: _transactions,
              serviceBookingController: _serviceBookings,
              foodController: _food,
              socialController: _social,
              phase5Controller: widget.phase5Controller,
              communityMediaCoordinator: widget.communityMediaCoordinator,
              socialRtcProviderFactory: widget.socialRtcProviderFactory,
              accountPrivacyController: widget.accountPrivacyController,
              identityProfileController: widget.identityProfileController,
              onPrivacyChoices:
                  widget.consentController == null ||
                      widget.bootstrapController == null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ConsentPreferencesScreen(
                          controller: widget.consentController!,
                          bootstrap: widget.bootstrapController!,
                          advertisingPrivacyOptionsBuilder: widget
                              .advertisingCoordinator
                              ?.buildPrivacyOptions,
                        ),
                      ),
                    ),
              sessionManagementController: widget.sessionManagementController,
              notificationPreferencesController:
                  widget.notificationPreferencesController,
              supportController: widget.supportController,
              appearancePreferencesController:
                  widget.appearancePreferencesController,
              openCommunityInitially: link is CustomerCommunityLink,
              initialCommunityTab: link is CustomerCommunityLink ? link.tab : 0,
              openSocialInitially: link is CustomerSocialLink,
              initialSocialPostId: link is CustomerSocialLink
                  ? link.postId
                  : null,
              paymentLauncher: _paymentLauncher,
              profileDisplayName: widget.profileDisplayName,
              onSignOut: widget.onSignOut,
              homeSections:
                  widget.bootstrapController?.state.config.homeSections ??
                  const [],
            ),
          );
          final bootstrap = widget.bootstrapController;
          if (bootstrap == null) return content;
          final consent = widget.consentController;
          final location = widget.locationController;
          final geocoding = widget.geocodingRemote;
          Widget gated = content;
          if (consent != null && location != null && geocoding != null) {
            gated = _CustomerFtuxGate(
              key: _locationGateKey,
              bootstrap: bootstrap.state.config,
              consent: consent,
              location: location,
              geocoding: geocoding,
              locationStore: widget.locationStore,
              child: content,
            );
          }
          return BootstrapGateView(
            state: bootstrap.state,
            onRetry: bootstrap.load,
            child: gated,
          );
        },
      ),
    );
  }
}

class _CustomerFtuxGate extends StatefulWidget {
  const _CustomerFtuxGate({
    required this.bootstrap,
    required this.consent,
    required this.location,
    required this.geocoding,
    required this.child,
    this.locationStore,
    super.key,
  });

  final BootstrapConfig bootstrap;
  final ConsentController consent;
  final LocationController location;
  final GeocodingRemote geocoding;
  final CustomerLocationStore? locationStore;
  final Widget child;

  @override
  State<_CustomerFtuxGate> createState() => _CustomerFtuxGateState();
}

class _CustomerFtuxGateState extends State<_CustomerFtuxGate> {
  bool _busy = false;
  bool _continueWithoutLocation = false;
  bool _restoringChoice = true;
  int _scopeEpoch = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreChoice());
  }

  Future<void> _restoreChoice() async {
    final epoch = _scopeEpoch, store = widget.locationStore;
    var skip = false;
    try {
      skip = await store?.readSkipChoice() ?? false;
    } catch (_) {
      // An unavailable preference requires a fresh explicit choice, never
      // permission, coordinates or a barrier to the account/privacy routes.
    }
    if (!mounted ||
        epoch != _scopeEpoch ||
        !identical(store, widget.locationStore)) {
      return;
    }
    setState(() {
      _restoringChoice = false;
      _continueWithoutLocation = skip;
    });
    if (skip) widget.location.retry();
  }

  Future<void> _skipLocation() async {
    final epoch = ++_scopeEpoch, store = widget.locationStore;
    setState(() {
      _continueWithoutLocation = true;
      _restoringChoice = false;
      _busy = false;
      _error = null;
    });
    // retry resets the selected fix and invalidates every older operation.
    widget.location.retry();
    try {
      await store?.writeSkipChoice(true);
    } catch (_) {
      if (mounted &&
          epoch == _scopeEpoch &&
          identical(store, widget.locationStore)) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              Planext4uLocalizations.of(
                context,
              ).locationOnboarding(LocationOnboardingText.choiceSaveFailed),
            ),
          ),
        );
      }
    }
  }

  void chooseNewLocation() {
    ++_scopeEpoch;
    setState(() {
      _continueWithoutLocation = false;
      _restoringChoice = false;
      _busy = false;
      _error = null;
    });
    // Reopening the choice grants no permission and preserves the last durable
    // choice until the user successfully selects a replacement or skips again.
    widget.location.retry();
  }

  @override
  void didUpdateWidget(covariant _CustomerFtuxGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.consent, widget.consent) ||
        !identical(oldWidget.location, widget.location) ||
        !identical(oldWidget.locationStore, widget.locationStore)) {
      _scopeEpoch++;
      _continueWithoutLocation = false;
      _busy = false;
      _error = null;
      _restoringChoice = true;
      unawaited(_restoreChoice());
    }
  }

  Widget _withLocationSkip(Widget content) => Scaffold(
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: content),
          Planext4uActionBar(
            child: TextButton(
              key: const ValueKey('continue-without-location'),
              onPressed: _skipLocation,
              child: Text(
                Planext4uLocalizations.of(
                  context,
                ).locationOnboarding(LocationOnboardingText.skip),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  ConsentPolicy? get _locationPolicy {
    for (final policy in widget.bootstrap.consentPolicies) {
      if (policy.purpose == ConsentPurpose.locationServiceability.wireValue) {
        return policy;
      }
    }
    return null;
  }

  Future<void> _grantLocationConsent() async {
    final policy = _locationPolicy;
    if (policy == null || _busy) return;
    final consent = widget.consent;
    final epoch = _scopeEpoch;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await consent.setConsent(
        purpose: ConsentPurpose.locationServiceability,
        granted: true,
        policyVersion: policy.policyVersion,
      );
    } catch (_) {
      if (mounted && epoch == _scopeEpoch) {
        _error = 'CONSENT_SAVE_FAILED';
      }
    } finally {
      if (mounted && epoch == _scopeEpoch) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _useCurrentLocation() async {
    final location = widget.location;
    final store = widget.locationStore;
    final epoch = _scopeEpoch;
    await location.useCurrentLocation();
    if (!mounted || epoch != _scopeEpoch) return;
    await _saveSelectedLocation(location, store);
  }

  Future<void> _chooseManualLocation() async {
    final location = widget.location;
    final store = widget.locationStore;
    final epoch = _scopeEpoch;
    final candidate = await showModalBottomSheet<GeocodeCandidate>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ManualLocationSheet(remote: widget.geocoding),
    );
    if (candidate == null || !mounted || epoch != _scopeEpoch) return;
    await location.selectManual(candidate.toServiceLocation(DateTime.now()));
    if (!mounted || epoch != _scopeEpoch) return;
    await _saveSelectedLocation(location, store);
  }

  Future<void> _saveSelectedLocation(
    LocationController location,
    CustomerLocationStore? store,
  ) async {
    final epoch = _scopeEpoch;
    final state = location.state;
    if (state.canContinue && state.location != null) {
      try {
        await store?.write(state.location!);
      } catch (_) {
        if (mounted &&
            epoch == _scopeEpoch &&
            identical(location, widget.location) &&
            identical(store, widget.locationStore)) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text(
                Planext4uLocalizations.of(
                  context,
                ).locationOnboarding(LocationOnboardingText.locationSaveFailed),
              ),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_continueWithoutLocation) return widget.child;
    final copy = Planext4uLocalizations.of(context).locationOnboarding;
    if (_restoringChoice) {
      return _withLocationSkip(
        SingleChildScrollView(
          child: Planext4uStatePanel(
            state: Planext4uViewState.loading,
            title: copy(LocationOnboardingText.restoring),
            message: copy(LocationOnboardingText.checkingPreferences),
          ),
        ),
      );
    }
    final policy = _locationPolicy;
    if (policy == null) {
      return _withLocationSkip(
        SingleChildScrollView(
          child: Planext4uStatePanel(
            state: Planext4uViewState.error,
            title: copy(LocationOnboardingText.policyUnavailable),
            message: copy(LocationOnboardingText.policyUnavailableMessage),
          ),
        ),
      );
    }
    if (widget.consent.loading) {
      return _withLocationSkip(
        SingleChildScrollView(
          child: Planext4uStatePanel(
            state: Planext4uViewState.loading,
            title: copy(LocationOnboardingText.loadingPrivacy),
            message: copy(LocationOnboardingText.checkingPreferences),
          ),
        ),
      );
    }
    if (!widget.consent.granted(
      ConsentPurpose.locationServiceability,
      policy.policyVersion,
    )) {
      return _withLocationSkip(
        Planext4uReadingPane(
          maxWidth: 520,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 40, 24, 20),
            children: [
              Planext4uPageLead(
                title: copy(LocationOnboardingText.introTitle),
                description: copy(LocationOnboardingText.introDescription),
                icon: Icons.location_on_outlined,
                illustrationTile: 0,
              ),
              const SizedBox(height: Planext4uSpacing.x6),
              FilledButton.icon(
                onPressed: _busy ? null : _grantLocationConsent,
                icon: const Icon(Icons.check_circle_outline),
                label: Text(copy(LocationOnboardingText.allowServiceability)),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: Planext4uSpacing.x3),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(copy(LocationOnboardingText.consentSaveFailed)),
                  ),
                ),
              if (_busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      );
    }
    if (widget.location.state.canContinue) return widget.child;
    return _withLocationSkip(
      LocationGateView(
        state: widget.location.state,
        onUseCurrent: () => unawaited(_useCurrentLocation()),
        onChooseManual: () => unawaited(_chooseManualLocation()),
        onRetry: widget.location.retry,
        onOpenSettings: () => unawaited(
          widget.location.state.status == LocationStatus.serviceDisabled
              ? widget.location.openLocationSettings()
              : widget.location.openAppSettings(),
        ),
        child: widget.child,
      ),
    );
  }
}

class _ManualLocationSheet extends StatefulWidget {
  const _ManualLocationSheet({required this.remote});
  final GeocodingRemote remote;

  @override
  State<_ManualLocationSheet> createState() => _ManualLocationSheetState();
}

class _ManualLocationSheetState extends State<_ManualLocationSheet> {
  final _query = TextEditingController();
  List<GeocodeCandidate> _items = const [];
  bool _loading = false;
  bool _failed = false;
  bool _searched = false;
  int _queryEpoch = 0;

  @override
  void didUpdateWidget(covariant _ManualLocationSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.remote, widget.remote)) return;
    ++_queryEpoch;
    _query.clear();
    _items = const [];
    _failed = false;
    _searched = false;
    _loading = false;
  }

  @override
  void dispose() {
    ++_queryEpoch;
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_query.text.trim().length < 2 || _loading) return;
    final query = _query.text.trim(), epoch = ++_queryEpoch;
    final remote = widget.remote;
    setState(() {
      _loading = true;
      _failed = false;
      _searched = false;
    });
    try {
      final values = await remote.search(query);
      if (mounted && epoch == _queryEpoch && identical(remote, widget.remote)) {
        setState(() {
          _items = values;
          _searched = true;
        });
      }
    } catch (_) {
      if (mounted && epoch == _queryEpoch) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted && epoch == _queryEpoch) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = Planext4uLocalizations.of(context).locationOnboarding;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final height =
        (MediaQuery.sizeOf(context).height -
                bottom -
                MediaQuery.paddingOf(context).top)
            .clamp(0.0, double.infinity) *
        .85;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SizedBox(
          height: height,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              Semantics(
                header: true,
                child: Text(
                  copy(LocationOnboardingText.manualTitle),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              TextField(
                controller: _query,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: copy(LocationOnboardingText.manualLabel),
                  prefixIcon: const Icon(Icons.search),
                ),
                onChanged: (_) => setState(() {
                  ++_queryEpoch;
                  _items = const [];
                  _failed = false;
                  _searched = false;
                  _loading = false;
                }),
                onSubmitted: (_) => _search(),
              ),
              FilledButton(
                onPressed: _loading || _query.text.trim().length < 2
                    ? null
                    : _search,
                child: Text(copy(LocationOnboardingText.search)),
              ),
              if (_loading) const LinearProgressIndicator(),
              if (_failed)
                Semantics(
                  liveRegion: true,
                  child: Text(copy(LocationOnboardingText.searchFailed)),
                ),
              if (!_loading &&
                  !_failed &&
                  _searched &&
                  _items.isEmpty &&
                  _query.text.trim().length >= 2)
                Semantics(
                  liveRegion: true,
                  child: Text(copy(LocationOnboardingText.noMatches)),
                ),
              for (final candidate in _items)
                ListTile(
                  leading: const Planext4uIconTile(Icons.place_outlined),
                  trailing: const Icon(Icons.chevron_right),
                  title: Text(candidate.label),
                  subtitle: candidate.source == 'GOOGLE_MAPS'
                      ? Text(
                          'Google Maps',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                ? Colors.white
                                : const Color(0xFF5E5E5E),
                          ),
                        )
                      : null,
                  onTap: () => Navigator.of(context).pop(candidate),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _AuthenticatedSocialRequiredRemote implements SocialRemote {
  Never _required() => throw const ApiAuthenticationFailure(
    code: 'AUTHENTICATION_REQUIRED',
    message: 'Sign in to continue.',
    correlationId: 'local-auth-boundary',
  );

  @override
  Future<SocialFeedPage> feed({String? cursor, int limit = 20}) async =>
      _required();
  @override
  Future<SocialPost> post(String id) async => _required();
  @override
  Future<SocialPost> createPost(String body) async => _required();
  @override
  Future<SocialPost> setLike(SocialPost post, bool active) async => _required();
  @override
  Future<SocialPost> setSave(SocialPost post, bool active) async => _required();
  @override
  Future<List<SocialComment>> comments(String postId) async => _required();
  @override
  Future<SocialComment> createComment(
    String postId,
    String body, {
    String? parentId,
  }) async => _required();
  @override
  Future<void> report(
    String postId,
    String reason, {
    String details = '',
  }) async => _required();
}

final class _AuthenticatedServiceBookingRequiredRemote
    implements ServiceBookingRemote {
  Never _required() => throw const ApiAuthenticationFailure(
    code: 'AUTHENTICATION_REQUIRED',
    message: 'Sign in to continue.',
    correlationId: 'local-auth-boundary',
  );

  @override
  Future<List<CustomerAddress>> addresses() async => _required();
  @override
  Future<List<ServiceOffering>> offerings({
    required String postalCode,
    String? categoryId,
  }) async => _required();
  @override
  Future<ServiceOffering> offering(
    String id, {
    required String postalCode,
  }) async => _required();
  @override
  Future<List<ServiceSlot>> slots(
    String offeringId, {
    DateTime? from,
    DateTime? to,
  }) async => _required();
  @override
  Future<ServiceSlotHold> hold({
    required String slotId,
    required String postalCode,
  }) async => _required();
  @override
  Future<void> releaseHold(String id) async => _required();
  @override
  Future<List<ServiceBooking>> bookings() async => _required();
  @override
  Future<ServiceBooking> booking(String id) async => _required();
  @override
  Future<ServiceBooking> create({
    required String holdId,
    required ServicePaymentMethod paymentMethod,
    required String addressId,
  }) async => _required();
  @override
  Future<ServiceBooking> confirmPayment(ServiceBooking booking) async =>
      _required();
  @override
  Future<ServiceBooking> reschedule({
    required ServiceBooking booking,
    required String holdId,
    required String reason,
  }) async => _required();
  @override
  Future<ServiceBooking> cancel({
    required ServiceBooking booking,
    required String reason,
  }) async => _required();
  @override
  Future<ServiceBooking> providerTransition({
    required ServiceBooking booking,
    required String status,
    String reason = '',
  }) async => _required();
  @override
  Future<ServiceBooking> start({
    required ServiceBooking booking,
    required String otp,
  }) async => _required();
  @override
  Future<ServiceBooking> complete({
    required ServiceBooking booking,
    required String photoAssetId,
  }) async => _required();
  @override
  Future<ServiceBooking> confirmCompletion(ServiceBooking booking) async =>
      _required();
  @override
  Future<ServiceBooking> noShow({
    required ServiceBooking booking,
    required String reason,
  }) async => _required();
  @override
  Future<ServiceBooking> dispute({
    required ServiceBooking booking,
    required String reason,
  }) async => _required();
}

final class _AuthenticatedFoodRequiredRemote implements FoodRemote {
  Never _required() => throw const ApiAuthenticationFailure(
    code: 'AUTHENTICATION_REQUIRED',
    message: 'Sign in to continue.',
    correlationId: 'local-auth-boundary',
  );

  @override
  Future<List<FoodRestaurant>> restaurants(String postalCode) async =>
      _required();
  @override
  Future<List<FoodMenuItem>> menu(String restaurantId) async => _required();
  @override
  Future<FoodCart> priceCart({
    required String restaurantId,
    required String postalCode,
    required List<FoodCartLineRequest> lines,
  }) async => _required();
  @override
  Future<FoodOrder> placeOrder(String cartId, String paymentMethod) async =>
      _required();
  @override
  Future<List<FoodOrder>> orders() async => _required();
  @override
  Future<FoodOrder> order(String id) async => _required();
}

final class _AuthenticatedSessionRequiredRemote
    implements CatalogRemote, CartRemote, TransactionRemote {
  Never _required() => throw const ApiAuthenticationFailure(
    code: 'AUTHENTICATION_REQUIRED',
    message: 'Sign in to continue.',
    correlationId: 'local-auth-boundary',
  );

  @override
  Future<CatalogPage<CatalogCategory>> categories() async => _required();

  @override
  Future<CustomerHomeProjection> home() async => _required();

  @override
  Future<CatalogItem> item(String id) async => _required();

  @override
  Future<CatalogPage<CatalogItem>> items({
    String? categoryId,
    String? cursor,
    int limit = 20,
  }) async => _required();

  @override
  Future<CatalogPage<CatalogItem>> search({
    required String query,
    String? categoryId,
    String? cursor,
    int limit = 20,
  }) async => _required();

  @override
  Future<CustomerCart> getCart() async => _required();

  @override
  Future<CustomerCart> removeItem({
    required String variantId,
    required int expectedRevision,
    String? idempotencyKey,
  }) async => _required();

  @override
  Future<CustomerCart> setItem({
    required String variantId,
    required int quantity,
    required int expectedRevision,
    String? idempotencyKey,
  }) async => _required();

  @override
  Future<List<CustomerAddress>> addresses() async => _required();
  @override
  Future<CustomerAddress> createAddress(
    CustomerAddressDraft value, {
    String? idempotencyKey,
  }) async => _required();
  @override
  Future<CustomerAddress> updateAddress(
    CustomerAddress current,
    CustomerAddressDraft value, {
    String? idempotencyKey,
  }) async => _required();
  @override
  Future<void> deleteAddress(
    CustomerAddress value, {
    String? idempotencyKey,
  }) async => _required();
  @override
  Future<List<CustomerDeliverySlot>> deliverySlots() async => _required();
  @override
  Future<CheckoutQuote> quote({
    required int cartRevision,
    required String addressId,
    required String deliverySlotId,
    required String promotionCode,
    required int walletPoints,
    String? idempotencyKey,
  }) async => _required();
  @override
  Future<PlaceOrderResult> place({
    required String quoteId,
    required CustomerPaymentMethod method,
    String? idempotencyKey,
  }) async => _required();
  @override
  Future<CustomerPayment> payment(String id) async => _required();
  @override
  Future<CustomerPayment> retryPayment(
    String id, {
    String? idempotencyKey,
  }) async => _required();
  @override
  Future<List<CustomerOrder>> orders() async => _required();
  @override
  Future<CustomerOrder> order(String id) async => _required();
  @override
  Future<CustomerOrder> cancel({
    required CustomerOrder order,
    required String reason,
  }) async => _required();
  @override
  Future<CustomerOrder> confirmDelivery(CustomerOrder order) async =>
      _required();
  @override
  Future<CustomerOrder> requestReturn({
    required CustomerOrder order,
    required List<Map<String, Object?>> lines,
    required String reason,
  }) async => _required();
  @override
  Future<CustomerOrder> rate({
    required CustomerOrder order,
    required int score,
    required String comment,
  }) async => _required();
  @override
  Future<WalletAccount> wallet() async => _required();
  @override
  Future<WalletExperience> walletExperience() async => _required();
  @override
  Future<ReferralProfile> applyReferral(String code) async => _required();
  @override
  Future<WalletRefillResult> createWalletRefill({
    required String offerId,
    required CustomerPaymentMethod method,
  }) async => _required();
}

EncryptedRecordStore _purchaseRecoveryRecords(
  String kind,
  IdentityAuthentication authentication,
) {
  final namespace =
      'customer-$kind-purchase.${authentication.tenantId}.${authentication.country}.${authentication.identityId}'
          .toLowerCase();
  return EncryptedRecordStore(
    records: FileBinaryRecordStore(namespace: namespace),
    keyProvider: PlatformCacheKeyProvider(namespace: 'planext4u.$namespace.v1'),
    namespace: namespace,
  );
}

Future<void> _purgePurchaseRecovery(
  FoodPendingPurchaseStore? food,
  ServiceBookingPendingPurchaseStore? services,
) => Future.wait<void>([
  if (food != null) food.closeAndPurge(),
  if (services != null) services.closeAndPurge(),
]);
