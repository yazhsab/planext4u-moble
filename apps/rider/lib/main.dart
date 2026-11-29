import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:geolocator/geolocator.dart';
import 'package:planext4u_config/planext4u_config.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_identity/planext4u_identity.dart';
import 'package:planext4u_observability/planext4u_observability.dart';
import 'package:planext4u_storage/planext4u_storage.dart';
import 'package:url_launcher/url_launcher.dart';

import 'pod_capture.dart';
import 'private_onboarding.dart';

Future<void> main() async {
  final startup = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromCompileTime();
  final observability = _observability(config.environment);
  _installRuntimeErrorBoundary(observability.runtimeMetrics);
  runApp(
    PublicStartupGate(
      apiBaseUrl: config.apiBaseUrl,
      role: 'rider',
      country: config.countryCode,
      initialize: () => _initializeRiderRuntime(config, observability),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => observability.runtimeMetrics.firstFrame(
      startup.elapsed,
      application: 'rider',
    ),
  );
}

Future<Widget> _initializeRiderRuntime(
  AppConfig config,
  MobileObservability observability,
) async {
  FirebaseAuth? auth;
  try {
    await Firebase.initializeApp();
    auth = FirebaseAuth.instance;
  } catch (_) {
    // The runtime shows an actionable configuration state outside development.
  }
  final identity = AppIdentity.forBuild(
    application: Planext4uApplication.rider,
    environment: config.environment,
  );
  PrivateMediaUploader? privateUploader;
  HostedBankLinkClient? bankLinks;
  final push = auth == null
      ? null
      : RolePushLifecycle.firebase(
          role: AppRole.rider,
          allowedHost: config.deepLinkHost,
          allowedScheme: identity.customScheme,
        );
  return RoleApplicationRuntime<RiderOperationsController>(
    apiBaseUrl: config.apiBaseUrl,
    country: config.countryCode,
    applicationRole: AppRole.rider,
    environmentLabel: config.environmentLabel,
    development: config.environment == AppEnvironment.development,
    developmentProviderToken: 'synthetic-rider',
    apiDiagnostics: observability.apiDiagnostics,
    emailProvider: auth == null ? null : _FirebaseEmailProvider(auth),
    phoneProvider: auth == null ? null : _FirebasePhoneProvider(auth),
    accountLinkingProvider: auth == null
        ? null
        : FirebaseAccountLinkingProvider(auth),
    onAuthenticatedSession: push?.start,
    onDeviceSettingsReturn: push?.refreshAuthorization,
    onConsentControllerReady: (controller, consents) =>
        controller.bindDeliveryConsents(consents),
    onSessionEnded: (unregister) async {
      bankLinks?.dispose();
      bankLinks = null;
      privateUploader?.dispose();
      privateUploader = null;
      await push?.end(unregister);
    },
    controllerFactory: (client) {
      bankLinks?.dispose();
      final bankOrigin = config.bankLinkLaunchOrigin;
      bankLinks = bankOrigin == null
          ? null
          : HostedBankLinkClient(
              client: client,
              applicationRole: 'rider',
              allowedOrigins: {bankOrigin},
              allowDevelopmentHttp:
                  config.environment == AppEnvironment.development,
            );
      privateUploader?.dispose();
      final origin = config.privateUploadOrigin;
      privateUploader = origin == null
          ? null
          : PrivateMediaUploader(
              client: client,
              allowedOrigins: {origin},
              allowDevelopmentHttp:
                  config.environment == AppEnvironment.development,
            );
      return RiderOperationsController(
        RiderOperationsApi(client),
        commandStore: EncryptedRiderCommandStore(),
        locationTracker: GeolocatorRiderLocationTracker(),
        declineReasonLoader: () => RiderOfferDeclineReasonApi(
          client,
          country: config.countryCode,
        ).fetch(),
        deliveryPolicyLoader: () async {
          final config = await BootstrapApi(client).fetch(
            platform: Platform.isIOS
                ? MobilePlatform.ios
                : MobilePlatform.android,
            appVersion: const String.fromEnvironment(
              'APP_VERSION',
              defaultValue: '0.1.0',
            ),
            locale: 'en',
          );
          return config.consentPolicies
              .where(
                (policy) =>
                    policy.purpose == ConsentPurpose.locationDelivery.wireValue,
              )
              .firstOrNull;
        },
      )..bankLinks = bankLinks;
    },
    onAccountScopeReady: (controller, tenantId, country, identityId) {
      controller.documentProgress = EncryptedPrivateOnboardingProgressStore(
        tenantId: tenantId,
        country: country,
        identityId: identityId,
        applicationRole: 'rider',
      );
      controller.onboardingProgress = EncryptedRiderOnboardingProgressStore(
        tenantId: tenantId,
        country: country,
        identityId: identityId,
      );
    },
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
          config: config,
          controller: controller,
          privateMediaUploader: privateUploader,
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

final class GeolocatorRiderLocationTracker implements RiderLocationTracker {
  StreamSubscription<Position>? _positions;

  @override
  Future<void> start(
    Future<void> Function(RiderTrackedPosition position) onPosition, {
    void Function(Object error)? onError,
  }) async {
    if (_positions != null) return;
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const RiderLocationException(
        RiderLocationIssue.serviceDisabled,
        'Location services must be enabled before going online.',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const RiderLocationException(
        RiderLocationIssue.permissionPermanentlyDenied,
        'Location permission is blocked. Open settings to go on duty.',
      );
    }
    if (permission == LocationPermission.denied) {
      throw const RiderLocationException(
        RiderLocationIssue.permissionDenied,
        'Rider location permission is required while on duty.',
      );
    }

    final settings = Platform.isAndroid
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
    _positions = Geolocator.getPositionStream(locationSettings: settings)
        .listen(
          (position) => unawaited(
            onPosition(
              RiderTrackedPosition(
                latitude: position.latitude,
                longitude: position.longitude,
                accuracyMeters: position.accuracy,
                capturedAt: position.timestamp,
              ),
            ).catchError((Object error) {
              onError?.call(error);
            }),
          ),
          onError: (Object error) {
            onError?.call(error);
          },
        );
  }

  @override
  Future<void> stop() async {
    await _positions?.cancel();
    _positions = null;
  }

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
    this.privateMediaUploader,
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
  final PrivateMediaUploader? privateMediaUploader;
  final IdentityProfileController? identityProfileController;
  final IdentitySessionManagementController? sessionManagementController;
  final NotificationPreferencesController? notificationPreferencesController;
  final SupportController? supportController;
  final AppearancePreferencesController? appearancePreferencesController;
  final AccountPrivacyController? accountPrivacyController;
  final Future<void> Function()? onSignOut;

  @override
  Widget build(BuildContext context) {
    final podCapture = podEvidenceUploader == null
        ? null
        : RiderPodCaptureCoordinator(
            photoSource: podPhotoSource ?? ImagePickerRiderPodPhotoSource(),
            uploader: podEvidenceUploader!,
          );
    final appearance =
        appearancePreferencesController?.state.preferences ??
        AppearancePreferences.defaults();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Planext4u Rider',
      locale: locale ?? appearance.locale,
      theme: Planext4uTheme.light,
      darkTheme: Planext4uTheme.dark,
      themeMode: appearance.themeMode,
      supportedLocales: Planext4uLocalizations.supportedLocales,
      localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
      builder: (context, child) => Planext4uAdaptiveAppBuilder(
        dataSaver: appearance.dataSaver,
        forceReducedMotion: appearance.reduceMotion,
        minimumTextScale: appearance.textScale.minimumScale,
        child: LocalAppLockGate(
          controller: accountPrivacyController?.appLock,
          child: PublishedEducationGate(
            controller: identityProfileController?.education,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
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
                    (privateMediaUploader == null
                        ? null
                        : NativeRiderOnboardingProvider(
                            uploader: privateMediaUploader!,
                            progress: controller!.documentProgress,
                            bankLinks: controller!.bankLinks,
                            verifyBank: controller!.bankLinks == null
                                ? null
                                : () => showHostedBankLinkDialog(
                                    context,
                                    client: controller!.bankLinks!,
                                    launch: (url) => launchUrl(
                                      url,
                                      mode: LaunchMode.externalApplication,
                                    ),
                                  ),
                            capture: (kind) => captureNativeRiderDocument(
                              context,
                              kind,
                              isActive: () => privateMediaUploader!.isActive,
                            ),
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

final class EncryptedRiderCommandStore
    implements RiderCommandStore, ScopedRiderCommandStore {
  EncryptedRiderCommandStore({EncryptedRecordStore? store})
    : _store =
          store ??
          EncryptedRecordStore(
            records: FileBinaryRecordStore(namespace: 'rider-offline-v1'),
            keyProvider: PlatformCacheKeyProvider(
              namespace: 'planext4u.rider.offline.v1',
            ),
            namespace: 'rider-offline-v1',
          );

  String? _scope;
  String get _key => _scope == null
      ? throw StateError('Sign in before reading rider recovery data.')
      : 'commands-$_scope';

  @override
  Future<void> bind(String profileId) async {
    if (!RegExp(r'^[A-Za-z0-9._:-]{1,128}$').hasMatch(profileId)) {
      throw const FormatException('The rider recovery scope is invalid.');
    }
    if (_scope != null && _scope != profileId) {
      throw StateError(
        'Start a new rider session before switching recovery accounts.',
      );
    }
    _scope = profileId;
  }

  final EncryptedRecordStore _store;
  static final Map<String, Future<void>> _writes = {};
  Future<T> _serialized<T>(Future<T> Function() action) {
    final key = _key;
    final next = (_writes[key] ?? Future<void>.value()).then((_) => action());
    _writes[key] = next.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return next;
  }

  @override
  Future<void> enqueue(RiderOfflineCommand command) => _serialized(() async {
    final commands = await _read();
    if (commands.any((value) => value.commandId == command.commandId)) return;
    await _replace([...commands, command]);
  });

  @override
  Future<List<RiderOfflineCommand>> pending() => _serialized(_read);
  Future<List<RiderOfflineCommand>> _read() async {
    final result = await _store.get<List<RiderOfflineCommand>>(_key, (value) {
      if (value is! List<Object?>) {
        throw const FormatException('Rider command queue is invalid.');
      }
      return value
          .map((item) {
            if (item is! Map<String, Object?>) {
              throw const FormatException('Rider command is invalid.');
            }
            final command = RiderOfflineCommand(
              deviceSequence: item['device_sequence']! as int,
              commandId: item['command_id']! as String,
              kind: item['kind']! as String,
              taskId: item['task_id']! as String,
              revision: item['revision']! as int,
              payload: Map<String, Object?>.unmodifiable(
                item['payload'] as Map<String, Object?>? ?? const {},
              ),
            );
            command.validate();
            return command;
          })
          .toList(growable: false);
    });
    if (result.freshness == CacheFreshness.expired ||
        result.freshness == CacheFreshness.corrupt) {
      throw StateError(
        'Stored offline actions could not be recovered. Refresh tasks before continuing.',
      );
    }
    return result.value ?? const [];
  }

  @override
  Future<void> replace(List<RiderOfflineCommand> commands) =>
      _serialized(() => _replace(commands));
  Future<void> _replace(List<RiderOfflineCommand> commands) async {
    if (commands.length > RiderCommandQueuePolicy.maxCommands) {
      throw StateError('Rider offline command queue is full.');
    }
    for (final command in commands) {
      command.validate();
    }
    if (commands.isEmpty) {
      await _store.delete(_key);
      return;
    }
    final now = DateTime.now().toUtc();
    final ordered = [...commands]
      ..sort((a, b) => a.deviceSequence.compareTo(b.deviceSequence));
    await _store.put(
      _key,
      ordered.map((value) => value.toJson()).toList(),
      expiresAt: now.add(const Duration(days: 14)),
      staleUntil: now.add(const Duration(days: 30)),
    );
  }
}

final class _FirebaseEmailProvider
    implements
        EmailIdentityProvider,
        PasswordRecoveryProvider,
        EmailRegistrationProvider {
  const _FirebaseEmailProvider(this._auth);
  final FirebaseAuth _auth;
  @override
  Future<ProviderAssertion> register({
    required String email,
    required String secret,
  }) async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: secret,
    );
    await result.user?.sendEmailVerification();
    return _firebaseAssertion(result.user);
  }

  @override
  Future<ProviderAssertion> authenticate({
    required String email,
    required String secret,
  }) async {
    final result = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: secret,
    );
    final token = await result.user?.getIdToken(true);
    if (token == null || token.length < 8) {
      throw const FormatException('Firebase token is unavailable.');
    }
    return ProviderAssertion(
      provider: IdentityProviderKind.firebase,
      token: token,
    );
  }

  @override
  Future<void> requestPasswordReset({required String email}) =>
      _auth.sendPasswordResetEmail(email: email.trim());
}

final class _FirebasePhoneProvider implements PhoneOtpProvider {
  _FirebasePhoneProvider(this._auth);

  final FirebaseAuth _auth;
  final Map<String, String> _verificationIds = {};

  @override
  Future<String> requestCode({required String phoneNumber}) async {
    if (!PhoneOtpPolicy.isValidPhoneNumber(phoneNumber)) {
      throw const FormatException('The phone number is invalid.');
    }
    final result = Completer<String>();
    await _auth.verifyPhoneNumber(
      phoneNumber: phoneNumber.trim(),
      timeout: const Duration(seconds: 60),
      verificationCompleted: (credential) async {
        try {
          final authenticated = await _auth.signInWithCredential(credential);
          final assertion = await _firebaseAssertion(authenticated.user);
          final challenge =
              'automatic-${DateTime.now().microsecondsSinceEpoch}';
          _verificationIds[challenge] = 'assertion:${assertion.token}';
          if (!result.isCompleted) result.complete(challenge);
        } catch (error, stackTrace) {
          if (!result.isCompleted) result.completeError(error, stackTrace);
        }
      },
      verificationFailed: (error) {
        if (!result.isCompleted) result.completeError(error);
      },
      codeSent: (verificationId, _) {
        final challenge = 'phone-${DateTime.now().microsecondsSinceEpoch}';
        _verificationIds[challenge] = verificationId;
        if (!result.isCompleted) result.complete(challenge);
      },
      codeAutoRetrievalTimeout: (_) {
        if (!result.isCompleted) {
          result.completeError(
            TimeoutException('The verification code timed out.'),
          );
        }
      },
    );
    return result.future.timeout(const Duration(seconds: 75));
  }

  @override
  Future<ProviderAssertion> verifyCode({
    required String challengeId,
    required String code,
  }) async {
    if (!PhoneOtpPolicy.isValidCode(code)) {
      throw const FormatException('The verification code is invalid.');
    }
    final verification = _verificationIds.remove(challengeId);
    if (verification == null) {
      throw const FormatException('The phone verification has expired.');
    }
    if (verification.startsWith('assertion:')) {
      return ProviderAssertion(
        provider: IdentityProviderKind.firebase,
        token: verification.substring('assertion:'.length),
      );
    }
    final credential = PhoneAuthProvider.credential(
      verificationId: verification,
      smsCode: code.trim(),
    );
    final authenticated = await _auth.signInWithCredential(credential);
    return _firebaseAssertion(authenticated.user);
  }
}

Future<ProviderAssertion> _firebaseAssertion(User? user) async {
  final token = await user?.getIdToken(true);
  if (token == null || token.length < 8) {
    throw const FormatException('Firebase token is unavailable.');
  }
  return ProviderAssertion(
    provider: IdentityProviderKind.firebase,
    token: token,
  );
}
