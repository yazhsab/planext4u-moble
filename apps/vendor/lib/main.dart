import 'dart:async';
import 'dart:ui';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_config/planext4u_config.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_identity/planext4u_identity.dart';
import 'package:planext4u_identity/firebase_identity.dart';
import 'package:planext4u_observability/planext4u_observability.dart';

Future<void> main() async {
  final startup = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  FirebaseAuth? auth;
  try {
    await Firebase.initializeApp();
    auth = FirebaseAuth.instance;
  } catch (_) {
    // The runtime shows an actionable configuration state outside development.
  }
  final config = AppConfig.fromCompileTime();
  final identity = AppIdentity.forBuild(
    application: Planext4uApplication.vendor,
    environment: config.environment,
  );
  final observability = _observability(config.environment);
  _installRuntimeErrorBoundary(observability.runtimeMetrics);
  final push = auth == null
      ? null
      : RolePushLifecycle.firebase(
          role: AppRole.vendor,
          allowedHost: config.deepLinkHost,
          allowedScheme: identity.customScheme,
        );
  runApp(
    RoleApplicationRuntime<VendorOperationsController>(
      apiBaseUrl: config.apiBaseUrl,
      country: config.country,
      applicationRole: AppRole.vendor,
      environmentLabel: config.environmentLabel,
      development: config.environment == AppEnvironment.development,
      developmentProviderToken: 'synthetic-vendor',
      apiDiagnostics: observability.apiDiagnostics,
      emailProvider: auth == null ? null : FirebaseEmailProvider(auth),
      phoneProvider: auth == null ? null : FirebasePhoneProvider(auth),
      oauthProvider: auth == null ? null : FirebaseOAuthProvider(auth),
      onAuthenticatedSession: push?.start,
      onSessionEnded: push?.end,
      controllerFactory: (client) => VendorOperationsController(
        VendorOperationsApi(client),
        catalogCurrency: config.country == 'NG' ? 'NGN' : 'INR',
      ),
      authenticatedBuilder:
          (
            context,
            controller,
            roles,
            signOut,
            identityProfile,
            sessionManagement,
            notificationPreferences,
            support,
            appearancePreferences,
            accountPrivacy,
          ) => VendorApp(
            privateMediaUploads: PrivateMediaScope.of(context),
            bankVerificationController: PrivateMediaScope.bankOf(context),
            onboardingDocuments: PrivateMediaScope.documentsOf(context),
            config: config,
            controller: controller,
            grantedRoles: roles,
            identityProfileController: identityProfile,
            sessionManagementController: sessionManagement,
            notificationPreferencesController: notificationPreferences,
            supportController: support,
            appearancePreferencesController: appearancePreferences,
            accountPrivacyController: accountPrivacy,
            onSignOut: signOut,
          ),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => observability.runtimeMetrics.firstFrame(
      startup.elapsed,
      application: 'vendor',
    ),
  );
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

class VendorApp extends StatelessWidget {
  const VendorApp({
    required this.config,
    this.privateMediaUploads,
    this.bankVerificationController,
    this.onboardingDocuments,
    this.controller,
    this.grantedRoles = const {AppRole.vendor},
    this.capabilities = const {
      RoleCapability.vendorOverview,
      RoleCapability.vendorOrders,
      RoleCapability.vendorBookings,
      RoleCapability.vendorCatalog,
      RoleCapability.vendorPromotions,
      RoleCapability.vendorEarnings,
      RoleCapability.profile,
    },
    this.featureFlags = const {
      'vendor_orders': true,
      'vendor_catalog': true,
      'vendor_bookings': true,
      'vendor_promotions': true,
      'vendor_earnings': true,
    },
    this.locale,
    this.onboardingProvider,
    this.serviceEvidenceCapture,
    this.identityProfileController,
    this.sessionManagementController,
    this.notificationPreferencesController,
    this.supportController,
    this.appearancePreferencesController,
    this.accountPrivacyController,
    this.onSignOut,
    super.key,
  });

  final AppConfig config;
  final PrivateMediaUploads? privateMediaUploads;
  final BankVerificationController? bankVerificationController;
  final OnboardingDocumentStore? onboardingDocuments;
  final VendorOperationsController? controller;
  final Set<AppRole> grantedRoles;
  final Set<RoleCapability> capabilities;
  final Map<String, bool> featureFlags;
  final Locale? locale;
  final VendorOnboardingProvider? onboardingProvider;
  final VendorServiceEvidenceCapture? serviceEvidenceCapture;
  final IdentityProfileController? identityProfileController;
  final IdentitySessionManagementController? sessionManagementController;
  final NotificationPreferencesController? notificationPreferencesController;
  final SupportController? supportController;
  final AppearancePreferencesController? appearancePreferencesController;
  final AccountPrivacyController? accountPrivacyController;
  final Future<void> Function()? onSignOut;

  @override
  Widget build(BuildContext context) {
    final appearance =
        appearancePreferencesController?.state.preferences ??
        AppearancePreferences.defaults();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Planext4u Vendor',
      locale: locale ?? appearance.locale,
      theme: Planext4uTheme.forRole(AppRole.vendor),
      darkTheme: Planext4uTheme.forRole(
        AppRole.vendor,
        brightness: Brightness.dark,
      ),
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
      home: AuthenticatedRoleShell(
        applicationRole: AppRole.vendor,
        grantedRoles: grantedRoles,
        capabilities: capabilities,
        featureFlags: featureFlags,
        environmentLabel: config.environmentLabel,
        onSignOut: onSignOut,
        destinationBuilder: controller == null
            ? null
            : (context, destination) => VendorOperationsView(
                controller: controller!,
                destination: destination,
                bankVerificationController: bankVerificationController,
                onboardingProvider:
                    onboardingProvider ??
                    (privateMediaUploads == null
                        ? null
                        : PrivateVendorOnboardingProvider(
                            privateMediaUploads!,
                            ImagePickerPrivateDocumentSource(context),
                            documents: onboardingDocuments,
                            bankProvider: bankVerificationController == null
                                ? null
                                : () async {
                                    final account =
                                        await showOnboardingBankVerification(
                                          context,
                                          controller:
                                              bankVerificationController!,
                                          holderName:
                                              controller!
                                                  .state
                                                  .application
                                                  ?.contactName ??
                                              '',
                                        );
                                    if (account == null) {
                                      throw StateError(
                                        'Bank verification cancelled.',
                                      );
                                    }
                                    return VendorOnboardingBankAccount(
                                      reference: account.reference,
                                      holderName: account.holderName,
                                      last4: account.last4,
                                      ifsc: account.ifsc,
                                    );
                                  },
                          )),
                serviceEvidenceCapture:
                    serviceEvidenceCapture ??
                    (privateMediaUploads == null
                        ? null
                        : (item) async {
                            final uploader = ApiVendorServiceEvidenceUploader(
                              privateMediaUploads!,
                            );
                            final resumed = await uploader.resume(item);
                            if (resumed != null) return resumed;
                            if (!context.mounted) return null;
                            final captured = await ImagePickerPrivateDocumentSource(
                              context,
                              purpose: PrivateMediaPurpose.serviceCompletion,
                              explanation:
                                  'Photograph the completed service with the customer’s consent. Avoid faces and personal documents. The photo is uploaded privately for completion review.',
                            ).capture('SERVICE_COMPLETION');
                            if (captured == null) return null;
                            return uploader.upload(
                              item: item,
                              evidence: captured,
                            );
                          }),
                identityProfileController: identityProfileController,
                sessionManagementController: sessionManagementController,
                notificationPreferencesController:
                    notificationPreferencesController,
                supportController: supportController,
                appearancePreferencesController:
                    appearancePreferencesController,
                accountPrivacyController: accountPrivacyController,
              ),
      ),
    );
  }
}
