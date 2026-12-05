import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_config/planext4u_config.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_identity/planext4u_identity.dart';
import 'package:planext4u_identity/firebase_identity.dart';
import 'package:planext4u_observability/planext4u_observability.dart';
import 'package:url_launcher/url_launcher.dart';

import 'duty_end_store.dart';
import 'pickup_intent_store.dart';
import 'pod_capture.dart';
import 'pod_photo_store.dart';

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
    application: Planext4uApplication.rider,
    environment: config.environment,
  );
  final observability = _observability(config.environment);
  _installRuntimeErrorBoundary(observability.runtimeMetrics);
  // Startup can continue if cleanup temporarily fails. No code reads the old
  // record, and the next app launch will attempt both removals again.
  unawaited(retireLegacyRiderOfflineCommands().catchError((Object _) {}));
  final push = auth == null
      ? null
      : RolePushLifecycle.firebase(
          role: AppRole.rider,
          allowedHost: config.deepLinkHost,
          allowedScheme: identity.customScheme,
        );
  runApp(
    RoleApplicationRuntime<RiderOperationsController>(
      apiBaseUrl: config.apiBaseUrl,
      country: config.country,
      applicationRole: AppRole.rider,
      environmentLabel: config.environmentLabel,
      development: config.environment == AppEnvironment.development,
      developmentProviderToken: 'synthetic-rider',
      apiDiagnostics: observability.apiDiagnostics,
      emailProvider: auth == null ? null : FirebaseEmailProvider(auth),
      phoneProvider: auth == null ? null : FirebasePhoneProvider(auth),
      oauthProvider: auth == null ? null : FirebaseOAuthProvider(auth),
      onAuthenticatedSession: push?.start,
      onSessionEnded: push?.end,
      scopedControllerFactory: (client, tenantId, country, identityId) =>
          RiderOperationsController(
            RiderOperationsApi(client),
            pickupIntents: EncryptedRiderPickupIntentStore.platform(
              tenantId: tenantId,
              country: country,
              identityId: identityId,
            ),
            completionIntents: EncryptedRiderTaskIntentStore.completionPlatform(
              tenantId: tenantId,
              country: country,
              identityId: identityId,
            ),
            endDutyIntents: EncryptedRiderEndDutyIntentStore.platform(
              tenantId: tenantId,
              country: country,
              identityId: identityId,
            ),
            photoJournal: EncryptedRiderPodPhotoJournal.platform(
              tenantId: tenantId,
              country: country,
              identityId: identityId,
            ),
            locationTracker: GeolocatorRiderLocationTracker(),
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
          ) => RiderApp(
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
            onNavigate: RiderMapsLauncher.open,
            podPhotoSource: ImagePickerRiderPodPhotoSource(),
            onSignOut: signOut,
          ),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => observability.runtimeMetrics.firstFrame(
      startup.elapsed,
      application: 'rider',
    ),
  );
}

abstract final class RiderMapsLauncher {
  static Future<void> open(RiderTask task) async {
    final destination = task.navigationDestination;
    if (destination == null) {
      throw const FormatException(
        'The server did not provide a safe navigation destination.',
      );
    }
    final uri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${destination.latitude},${destination.longitude}',
      'travelmode': 'driving',
    });
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw StateError('No supported navigation application is available.');
    }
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

final class GeolocatorRiderLocationTracker
    implements RiderLocationFailureTracker {
  StreamSubscription<Position>? _positions;
  StreamSubscription<ServiceStatus>? _serviceStatus;
  Future<void>? _starting;
  Future<void>? _stopping;
  int _generation = 0;

  @override
  Future<void> start(
    Future<void> Function(RiderTrackedPosition position) onPosition,
  ) => startWithFailureReporting(onPosition, (_) {});

  @override
  Future<void> startWithFailureReporting(
    Future<void> Function(RiderTrackedPosition position) onPosition,
    void Function(RiderLocationException error) onFailure,
  ) {
    final pending = _starting;
    if (pending != null) return pending;
    if (_positions != null) return Future<void>.value();
    final generation = ++_generation;
    late final Future<void> starting;
    starting = _start(generation, onPosition, onFailure).whenComplete(() {
      if (identical(_starting, starting)) _starting = null;
    });
    return _starting = starting;
  }

  Future<void> _start(
    int generation,
    Future<void> Function(RiderTrackedPosition position) onPosition,
    void Function(RiderLocationException error) onFailure,
  ) async {
    void fail(RiderLocationException issue) {
      if (generation != _generation) return;
      unawaited(stop());
      onFailure(issue);
    }

    try {
      await _stopping;
      if (generation != _generation) return;
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (generation != _generation) return;
      if (!enabled) throw _serviceDisabled;

      var permission = await Geolocator.checkPermission();
      if (generation != _generation) return;
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (generation != _generation) return;
      }
      switch (permission) {
        case LocationPermission.deniedForever:
          throw const RiderLocationException(
            RiderLocationIssue.permissionPermanentlyDenied,
            'Location permission is blocked. Open settings to go on duty.',
          );
        case LocationPermission.denied:
          throw _permissionDenied;
        case LocationPermission.unableToDetermine:
          throw _unavailable;
        case LocationPermission.always:
        case LocationPermission.whileInUse:
          break;
      }

      final serviceStatus = Geolocator.getServiceStatusStream().listen(
        (status) {
          if (status == ServiceStatus.disabled) fail(_serviceDisabled);
        },
        onError: (Object error) => fail(_locationFailure(error)),
        onDone: () => fail(_unavailable),
      );
      if (generation != _generation) {
        await _cancel(serviceStatus);
        return;
      }
      _serviceStatus = serviceStatus;
      final positions =
          Geolocator.getPositionStream(
            locationSettings: _locationSettings(),
          ).listen(
            (position) {
              if (generation != _generation) return;
              final tracked = RiderTrackedPosition(
                latitude: position.latitude,
                longitude: position.longitude,
                accuracyMeters: position.accuracy,
                capturedAt: position.timestamp,
              );
              // The controller owns delivery failures for position updates.
              unawaited(
                Future<void>.sync(() => onPosition(tracked)).catchError((_) {}),
              );
            },
            onError: (Object error) => fail(_locationFailure(error)),
            onDone: () => fail(_unavailable),
          );
      if (generation != _generation) {
        await _cancel(positions);
        return;
      }
      _positions = positions;
    } catch (error) {
      if (generation != _generation) return;
      await stop();
      throw _locationFailure(error);
    }
  }

  @override
  Future<void> stop() {
    _generation++;
    _starting = null;
    final positions = _positions;
    final serviceStatus = _serviceStatus;
    _positions = null;
    _serviceStatus = null;
    if (positions == null && serviceStatus == null) {
      return _stopping ?? Future<void>.value();
    }
    late final Future<void> stopping;
    stopping = Future.wait<void>([_cancel(positions), _cancel(serviceStatus)])
        .then<void>((_) {})
        .whenComplete(() {
          if (identical(_stopping, stopping)) _stopping = null;
        });
    return _stopping = stopping;
  }

  static Future<void> _cancel<T>(StreamSubscription<T>? subscription) async {
    try {
      await subscription?.cancel();
    } catch (_) {
      // Platform teardown can fail after the session has already ended.
    }
  }

  static const _serviceDisabled = RiderLocationException(
    RiderLocationIssue.serviceDisabled,
    'Location services are disabled. Enable them to share rider location.',
  );
  static const _permissionDenied = RiderLocationException(
    RiderLocationIssue.permissionDenied,
    'Rider location permission is required while on duty.',
  );
  static const _unavailable = RiderLocationException(
    RiderLocationIssue.unavailable,
    'Rider location is unavailable. Try again when your location is available.',
  );

  static RiderLocationException _locationFailure(Object error) =>
      switch (error) {
        RiderLocationException() => error,
        LocationServiceDisabledException() => _serviceDisabled,
        PermissionDeniedException() => _permissionDenied,
        _ => _unavailable,
      };

  static LocationSettings _locationSettings() => Platform.isAndroid
      ? AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 25,
          intervalDuration: const Duration(seconds: 15),
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'Planext4u rider is on duty',
            notificationText:
                'Location is shared for assignments and delivery safety.',
            notificationChannelName: 'Rider duty location',
            setOngoing: true,
            enableWakeLock: false,
            enableWifiLock: false,
          ),
        )
      : AppleSettings(
          accuracy: LocationAccuracy.high,
          activityType: ActivityType.otherNavigation,
          distanceFilter: 25,
          pauseLocationUpdatesAutomatically: true,
          showBackgroundLocationIndicator: true,
          allowBackgroundLocationUpdates: true,
        );

  @override
  Future<void> openAppSettings() async {
    await Geolocator.openAppSettings();
  }

  @override
  Future<void> openServiceSettings() async {
    await Geolocator.openLocationSettings();
  }
}

class RiderApp extends StatelessWidget {
  const RiderApp({
    required this.config,
    this.privateMediaUploads,
    this.bankVerificationController,
    this.onboardingDocuments,
    this.controller,
    this.grantedRoles = const {AppRole.rider},
    this.capabilities = const {
      RoleCapability.riderDuty,
      RoleCapability.riderAssignments,
      RoleCapability.riderEarnings,
      RoleCapability.riderEmergency,
      RoleCapability.profile,
    },
    this.featureFlags = const {
      'rider_assignments': true,
      'rider_earnings': true,
      'rider_emergency': true,
    },
    this.onNavigate,
    this.onCapturePhoto,
    this.onCaptureSignature,
    this.podPhotoSource,
    this.podEvidenceUploader,
    this.locale,
    this.onboardingProvider,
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
  final RiderOperationsController? controller;
  final Set<AppRole> grantedRoles;
  final Set<RoleCapability> capabilities;
  final Map<String, bool> featureFlags;
  final RiderNavigationAction? onNavigate;
  final RiderEvidenceCapture? onCapturePhoto;
  final RiderSignatureEvidenceUpload? onCaptureSignature;
  final RiderPodPhotoSource? podPhotoSource;
  final RiderPodEvidenceUploader? podEvidenceUploader;
  final Locale? locale;
  final RiderOnboardingProvider? onboardingProvider;
  final IdentityProfileController? identityProfileController;
  final IdentitySessionManagementController? sessionManagementController;
  final NotificationPreferencesController? notificationPreferencesController;
  final SupportController? supportController;
  final AppearancePreferencesController? appearancePreferencesController;
  final AccountPrivacyController? accountPrivacyController;
  final Future<void> Function()? onSignOut;

  @override
  Widget build(BuildContext context) {
    final evidenceUploader =
        podEvidenceUploader ??
        (privateMediaUploads == null
            ? null
            : ApiRiderPodUploader(
                privateMediaUploads!,
                photos: controller?.photoJournal,
              ));
    final podCapture = evidenceUploader == null
        ? null
        : RiderPodCaptureCoordinator(
            photoSource: podPhotoSource ?? ImagePickerRiderPodPhotoSource(),
            uploader: evidenceUploader,
          );
    final appearance =
        appearancePreferencesController?.state.preferences ??
        AppearancePreferences.defaults();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Planext4u Rider',
      locale: locale ?? appearance.locale,
      theme: Planext4uTheme.forRole(AppRole.rider),
      darkTheme: Planext4uTheme.forRole(
        AppRole.rider,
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
        applicationRole: AppRole.rider,
        grantedRoles: grantedRoles,
        capabilities: capabilities,
        featureFlags: featureFlags,
        environmentLabel: config.environmentLabel,
        onSignOut: onSignOut,
        destinationBuilder: controller == null
            ? null
            : (context, destination) => RiderOperationsView(
                controller: controller!,
                destination: destination,
                onboardingProvider:
                    onboardingProvider ??
                    (privateMediaUploads == null
                        ? null
                        : PrivateRiderOnboardingProvider(
                            privateMediaUploads!,
                            ImagePickerPrivateDocumentSource(context),
                            documents: onboardingDocuments,
                            bankProvider: bankVerificationController == null
                                ? null
                                : (holderName) async {
                                    final account =
                                        await showOnboardingBankVerification(
                                          context,
                                          controller:
                                              bankVerificationController!,
                                          holderName: holderName,
                                        );
                                    if (account == null) {
                                      throw StateError(
                                        'Bank verification cancelled.',
                                      );
                                    }
                                    return account.reference;
                                  },
                          )),
                onNavigate: onNavigate,
                onCapturePhoto: onCapturePhoto ?? podCapture?.capturePhoto,
                onCaptureSignature:
                    onCaptureSignature ?? podCapture?.uploadSignature,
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
