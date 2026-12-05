import 'app_locale.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_identity/planext4u_identity.dart';

import 'account_privacy.dart';
import 'account_privacy_screen.dart';
import 'bank_verification.dart';
import 'franchise_bank_screen.dart';
import 'onboarding_documents.dart';
import 'appearance_preferences.dart';
import 'identity_profile.dart';
import 'localization.dart';
import 'notification_preferences.dart';
import 'role_operations.dart';
import 'support.dart';

typedef AuthenticatedRoleBuilder<T extends ChangeNotifier> =
    Widget Function(
      BuildContext context,
      T controller,
      Set<AppRole> roles,
      Future<void> Function() signOut,
      IdentityProfileController identityProfile,
      IdentitySessionManagementController sessionManagement,
      NotificationPreferencesController notificationPreferences,
      SupportController support,
      AppearancePreferencesController appearancePreferences,
      AccountPrivacyController accountPrivacy,
    );

typedef ScopedRoleControllerFactory<T extends ChangeNotifier> =
    T Function(
      ApiClient client,
      String tenantId,
      String country,
      String identityId,
    );

final class RoleApplicationRuntime<T extends ChangeNotifier>
    extends StatefulWidget {
  const RoleApplicationRuntime({
    required this.apiBaseUrl,
    required this.applicationRole,
    required this.environmentLabel,
    required this.development,
    required this.developmentProviderToken,
    this.controllerFactory,
    this.scopedControllerFactory,
    required this.authenticatedBuilder,
    this.apiDiagnostics = const NoopApiDiagnostics(),
    this.identitySession,
    this.appearancePreferences,
    this.accountPrivacyFactory,
    this.country = 'IN',
    this.emailProvider,
    this.phoneProvider,
    this.oauthProvider,
    this.installIdStore,
    this.onAuthenticatedSession,
    this.onSessionEnded,
    super.key,
  }) : assert((controllerFactory == null) != (scopedControllerFactory == null));

  final Uri apiBaseUrl;
  final AppRole applicationRole;
  final String environmentLabel;
  final bool development;
  final String developmentProviderToken;
  final T Function(ApiClient client)? controllerFactory;
  final ScopedRoleControllerFactory<T>? scopedControllerFactory;
  final AuthenticatedRoleBuilder<T> authenticatedBuilder;
  final ApiDiagnostics apiDiagnostics;

  /// Optional account-lifetime dependencies; ownership transfers to runtime.
  final IdentitySessionController? identitySession;
  final AppearancePreferencesController? appearancePreferences;
  final AccountPrivacyControllerFactory? accountPrivacyFactory;
  final String country;
  final EmailIdentityProvider? emailProvider;
  final PhoneOtpProvider? phoneProvider;
  final OAuthIdentityProvider? oauthProvider;
  final InstallIdStore? installIdStore;
  final Future<void> Function(ApiClient client)? onAuthenticatedSession;
  final Future<void> Function(bool unregister)? onSessionEnded;

  @override
  State<RoleApplicationRuntime<T>> createState() =>
      _RoleApplicationRuntimeState<T>();
}

class _RoleApplicationRuntimeState<T extends ChangeNotifier>
    extends State<RoleApplicationRuntime<T>>
    with WidgetsBindingObserver {
  final IoApiTransport _transport = IoApiTransport();
  IdentitySessionController? _session;
  StreamSubscription<IdentitySessionState>? _subscription;
  T? _controller;
  PrivateMediaUploads? _mediaUploads;
  BankVerificationController? _bankVerification;
  BankVerificationApi? _franchiseBank;
  OnboardingDocumentStore? _onboardingDocuments;
  IdentityProfileController? _identityProfile;
  IdentitySessionManagementController? _sessionManagement;
  NotificationPreferencesController? _notificationPreferences;
  SupportController? _support;
  AppearancePreferencesController? _appearancePreferences;
  AccountPrivacyController? _accountPrivacy;
  Object? _failure;
  int _controllerGeneration = 0;
  bool Function()? _controllerScopeActive;
  bool _signingOut = false;
  bool _accountPrivacyOnly = false;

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
            namespace: 'planext4u.${widget.applicationRole.name}.appearance.v1',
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
        final client = ApiClient(
          baseUrl: widget.apiBaseUrl,
          transport: _transport,
          diagnostics: widget.apiDiagnostics,
        );
        final deviceId =
            await (widget.installIdStore ??
                    PlatformInstallIdStore(
                      namespace: 'planext4u.${widget.applicationRole.name}',
                    ))
                .readOrCreate();
        if (!mounted) return;
        session = IdentitySessionController(
          remote: IdentityApi(client),
          store: PlatformSecureSessionStore(
            namespace: 'planext4u.${widget.applicationRole.name}.identity.v1',
          ),
          applicationRole: widget.applicationRole,
          deviceId: deviceId,
          country: widget.country,
          retainAccountPrivacySessions: true,
        );
      }
      _session = session;
      _subscription = session.states.listen((_) {
        if (!mounted) return;
        if (_controllerScopeActive?.call() == false) {
          _disposeScopedControllers();
        }
        setState(() {});
      });
      await session.initialize();
      if (mounted && session.hasAuthorizedSession) _buildController(session);
    } catch (error) {
      _failure = error;
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeLocales(List<Locale>? locales) => _appearanceChanged();

  void _appearanceChanged() {
    if (mounted) setState(() {});
  }

  void _buildController(IdentitySessionController session) {
    if (_signingOut || !mounted || !session.hasAuthorizedSession) return;
    if (_accountPrivacyOnly) _disposeScopedControllers();
    if (_controller != null) return;
    final authentication = session.state.authentication!;
    final generation = _controllerGeneration;
    final epoch = session.lifetimeEpoch;
    bool isScopeActive() {
      final current = session.state.authentication;
      return mounted &&
          generation == _controllerGeneration &&
          identical(session, _session) &&
          !session.isDisposed &&
          session.lifetimeEpoch == epoch &&
          session.hasAuthorizedSession &&
          current?.tenantId == authentication.tenantId &&
          current?.country == authentication.country &&
          current?.identityId == authentication.identityId &&
          current?.session.id == authentication.session.id;
    }

    _controllerScopeActive = isScopeActive;
    final client = ApiClient(
      baseUrl: widget.apiBaseUrl,
      transport: _transport,
      authSession: session,
      isScopeActive: isScopeActive,
      diagnostics: widget.apiDiagnostics,
    );
    _mediaUploads = PrivateMediaUploads(
      client: client,
      allowInsecureDevelopmentUploads: widget.development,
    );
    _bankVerification = BankVerificationController(
      BankVerificationApi(
        client,
        role: widget.applicationRole == AppRole.vendor ? 'vendor' : 'rider',
      ),
    );
    _franchiseBank = BankVerificationApi(client, role: 'franchise');
    _onboardingDocuments = EncryptedOnboardingDocumentStore.platform(
      'onboarding.${widget.applicationRole.name}.${authentication.tenantId}.${authentication.country}.${authentication.identityId}'
          .toLowerCase(),
    );
    _controller =
        widget.scopedControllerFactory?.call(
          client,
          authentication.tenantId,
          authentication.country,
          authentication.identityId,
        ) ??
        widget.controllerFactory!(client);
    _identityProfile = IdentityProfileController(
      expectedRole: widget.applicationRole,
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
      role: widget.applicationRole,
      remote: SupportApi(client),
    );
    _accountPrivacy =
        (widget.accountPrivacyFactory ?? AccountPrivacyController.forAccount)(
          client: client,
          tenantId: authentication.tenantId,
          country: authentication.country,
          identityId: authentication.identityId,
          isScopeActive: isScopeActive,
        );
    final hook = widget.onAuthenticatedSession;
    if (hook != null) {
      unawaited(
        hook(client).catchError((Object _) {
          // Push registration is optional and cannot fail authenticated startup.
        }),
      );
    }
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
    _disposeScopedControllers();
    final auth = session.state.authentication!;
    final generation = _controllerGeneration, epoch = session.lifetimeEpoch;
    bool active() {
      final current = session.state.authentication;
      return mounted &&
          generation == _controllerGeneration &&
          identical(session, _session) &&
          !session.isDisposed &&
          session.lifetimeEpoch == epoch &&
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
      baseUrl: widget.apiBaseUrl,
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

  Future<void> _authenticated() async {
    final session = _session;
    if (session?.hasAuthorizedSession ?? false) {
      _buildController(session!);
      if (mounted) setState(() {});
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    final session = _session;
    if (session == null) return;
    final epoch = session.lifetimeEpoch;
    final generation = _controllerGeneration;
    final documents = _onboardingDocuments;
    final exportCleanup = _accountPrivacy?.exports?.close();
    if (_controller case final RiderOperationsController rider) {
      rider.suspendLocationForSignOut();
    }
    setState(() => _signingOut = true);
    try {
      // Push unregistration needs the still-current old session. The captured
      // client scope already prevents this hook from using a replacement login.
      try {
        await widget.onSessionEnded?.call(true);
      } catch (_) {
        // Local logout must remain available during a provider/network outage.
      }
      if (session.lifetimeEpoch != epoch || session.isDisposed) return;
      if (_controllerGeneration == generation) {
        _disposeScopedControllers(endPush: false);
      }
      try {
        await documents?.clear();
      } catch (_) {
        // Each encrypted document store remains isolated by its owner scope.
      }
      if (session.lifetimeEpoch == epoch && !session.isDisposed) {
        await session.signOut();
      }
    } finally {
      try {
        await exportCleanup;
      } finally {
        if (mounted) setState(() => _signingOut = false);
      }
    }
  }

  void _disposeScopedControllers({bool endPush = true}) {
    // Invalidate clients before disposing notifiers or awaiting any cleanup.
    ++_controllerGeneration;
    _accountPrivacyOnly = false;
    _controllerScopeActive = null;
    if (endPush && _controller != null) {
      final hook = widget.onSessionEnded;
      if (hook != null) {
        unawaited(
          hook(false).catchError((Object _) {
            // A new scope must not retain old push subscriptions on failure.
          }),
        );
      }
    }
    _controller?.dispose();
    _identityProfile?.dispose();
    _sessionManagement?.dispose();
    _notificationPreferences?.dispose();
    _support?.dispose();
    _accountPrivacy?.dispose();
    _mediaUploads?.close();
    _bankVerification?.dispose();
    _bankVerification = null;
    _franchiseBank = null;
    _onboardingDocuments = null;
    _mediaUploads = null;
    _controller = null;
    _identityProfile = null;
    _sessionManagement = null;
    _notificationPreferences = null;
    _support = null;
    _accountPrivacy = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeScopedControllers(endPush: false);
    final endSession = widget.onSessionEnded;
    if (endSession != null) {
      unawaited(
        endSession(false).catchError((Object _) {
          // Optional push cleanup cannot outlive the application with an error.
        }),
      );
    }
    unawaited(_subscription?.cancel());
    unawaited(_session?.dispose());
    _appearancePreferences?.dispose();
    _transport.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final authentication = session?.state.authentication;
    final appearance =
        _appearancePreferences?.state.preferences ??
        AppearancePreferences.defaults();
    if (!_signingOut &&
        session != null &&
        session.hasAuthorizedSession &&
        authentication != null) {
      _buildController(session);
      return PrivateMediaScope(
        uploads: _mediaUploads!,
        bankVerification: _bankVerification!,
        onboardingDocuments: _onboardingDocuments!,
        child: FranchiseBankAccessScope(
          remote: _franchiseBank!,
          child: Builder(
            builder: (context) => widget.authenticatedBuilder(
              context,
              _controller!,
              authentication.roles,
              _signOut,
              _identityProfile!,
              _sessionManagement!,
              _notificationPreferences!,
              _support!,
              _appearancePreferences!,
              _accountPrivacy!,
            ),
          ),
        ),
      );
    }
    if (!_signingOut &&
        session != null &&
        !session.hasAuthorizedSession &&
        session.hasAccountPrivacySession) {
      _buildAccountPrivacyOnly(session);
      return MaterialApp(
        key: ValueKey(
          'account-privacy-only:${session.lifetimeEpoch}:${authentication?.session.id}',
        ),
        debugShowCheckedModeBanner: false,
        theme: Planext4uTheme.forRole(widget.applicationRole),
        darkTheme: Planext4uTheme.forRole(
          widget.applicationRole,
          brightness: Brightness.dark,
        ),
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
      theme: Planext4uTheme.forRole(widget.applicationRole),
      darkTheme: Planext4uTheme.forRole(
        widget.applicationRole,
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
      home: _signingOut
          ? const Scaffold(
              body: Planext4uReadingPane(
                maxWidth: 560,
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          : session == null
          ? _RoleRuntimeState(failure: _failure)
          : Planext4uSignInScreen(
              session: session,
              role: widget.applicationRole,
              development: widget.development,
              developmentProviderToken: widget.developmentProviderToken,
              emailProvider: widget.emailProvider,
              phoneProvider: widget.phoneProvider,
              oauthProvider: widget.oauthProvider,
              onAuthenticated: _authenticated,
            ),
    );
  }
}

final class _RoleRuntimeState extends StatelessWidget {
  const _RoleRuntimeState({this.failure});
  final Object? failure;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Planext4uReadingPane(
      maxWidth: 560,
      child: SafeArea(
        child: Planext4uStatePanel(
          state: failure == null
              ? Planext4uViewState.loading
              : Planext4uViewState.error,
          title: failure == null
              ? 'Restoring secure session'
              : 'Startup failed',
          message: failure == null
              ? 'Checking your encrypted role and permissions.'
              : 'The secure role session could not be initialized.',
        ),
      ),
    ),
  );
}

/// Entry to an existing account, with only the configured methods available.
final class Planext4uSignInScreen extends StatefulWidget {
  const Planext4uSignInScreen({
    required this.session,
    required this.role,
    required this.development,
    required this.developmentProviderToken,
    required this.onAuthenticated,
    this.emailProvider,
    this.phoneProvider,
    this.oauthProvider,
    this.allowApple = false,
    super.key,
  });

  final IdentitySessionController session;
  final AppRole role;
  final bool development;
  final String developmentProviderToken;
  final EmailIdentityProvider? emailProvider;
  final PhoneOtpProvider? phoneProvider;
  final OAuthIdentityProvider? oauthProvider;
  final bool allowApple;
  final Future<void> Function() onAuthenticated;

  @override
  State<Planext4uSignInScreen> createState() => _Planext4uSignInScreenState();
}

class _Planext4uSignInScreenState extends State<Planext4uSignInScreen> {
  final _email = TextEditingController();
  final _secret = TextEditingController();
  bool _busy = false;
  bool _phoneBusy = false;
  bool _showPassword = false;
  bool _usePhone = false;
  String? _message;

  bool get _locked => _busy || _phoneBusy;

  @override
  void dispose() {
    _email.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _finishSignIn() async {
    if (!widget.session.hasAuthorizedSession) {
      throw StateError('Application role is unavailable.');
    }
    await widget.onAuthenticated();
  }

  Future<void> _run(Future<void> Function() authenticate) async {
    if (_locked) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await authenticate();
      if (mounted) await _finishSignIn();
    } catch (_) {
      if (mounted) {
        final message = widget.role == AppRole.customer
            ? 'Check your sign-in details and try again.'
            : 'Check your details and make sure your account has access to this workspace.';
        setState(() => _message = message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithEmail() => _run(() async {
    await widget.session.signInWithEmail(
      provider: widget.emailProvider!,
      email: _email.text.trim(),
      secret: _secret.text,
    );
  });

  Future<void> _signInWith(OAuthVendor vendor) => _run(() async {
    await widget.session.signInWithOAuth(
      provider: widget.oauthProvider!,
      vendor: vendor,
    );
  });

  Future<void> _signInLocally() => _run(() async {
    await widget.session.signInWithEmail(
      provider: _LocalRoleProvider(widget.developmentProviderToken),
      email: 'synthetic@local.invalid',
      secret: 'development-only',
    );
  });

  @override
  Widget build(BuildContext context) {
    final role = widget.role;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final email = widget.emailProvider;
    final phone = widget.phoneProvider;
    final oauth = widget.oauthProvider;
    final showPhone = phone != null && (_usePhone || email == null);
    final hasProvider = email != null || phone != null || oauth != null;
    final (title, description, icon) = switch (role) {
      AppRole.customer => (
        'Welcome back',
        'Shop nearby, book a service and keep track of what you order.',
        Icons.storefront_outlined,
      ),
      AppRole.vendor => (
        'Sign in to your store',
        'Manage orders, bookings and your catalogue.',
        Icons.storefront_outlined,
      ),
      AppRole.rider => (
        'Sign in for deliveries',
        'Manage your duty, delivery tasks and earnings.',
        Icons.two_wheeler_outlined,
      ),
    };
    return Scaffold(
      body: SafeArea(
        child: Planext4uReadingPane(
          maxWidth: 520,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Planext4uIconTile(
                      icon,
                      background: colors.primary,
                      foreground: colors.onPrimary,
                    ),
                    const SizedBox(width: Planext4uSpacing.x3),
                    Expanded(
                      child: Text(
                        role == AppRole.customer
                            ? 'Planext4u'
                            : 'Planext4u ${role.label}',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Planext4uSpacing.x8),
                Semantics(
                  header: true,
                  child: Text(title, style: theme.textTheme.headlineLarge),
                ),
                const SizedBox(height: Planext4uSpacing.x2),
                Text(
                  description,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Planext4uSpacing.x6),
                if (email != null && phone != null) ...[
                  Planext4uSectionPicker<bool>(
                    choices: const [
                      (value: false, label: 'Email', icon: Icons.mail_outline),
                      (value: true, label: 'Phone', icon: Icons.phone_outlined),
                    ],
                    selected: _usePhone,
                    onChanged: _locked
                        ? null
                        : (value) {
                            FocusScope.of(context).unfocus();
                            setState(() {
                              _usePhone = value;
                              _showPassword = false;
                              _message = null;
                            });
                          },
                  ),
                  const SizedBox(height: Planext4uSpacing.x6),
                ],
                if (email != null)
                  Visibility(
                    visible: !showPhone,
                    maintainState: true,
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const ValueKey('role-email'),
                            controller: _email,
                            enabled: !_locked,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'Email address',
                            ),
                          ),
                          const SizedBox(height: Planext4uSpacing.x3),
                          TextField(
                            key: const ValueKey('role-secret'),
                            controller: _secret,
                            enabled: !_locked,
                            obscureText: !_showPassword,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.password],
                            decoration: InputDecoration(
                              labelText: 'Password',
                              suffixIcon: IconButton(
                                tooltip: _showPassword
                                    ? 'Hide password'
                                    : 'Show password',
                                onPressed: _locked
                                    ? null
                                    : () => setState(
                                        () => _showPassword = !_showPassword,
                                      ),
                                icon: Icon(
                                  _showPassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                              ),
                            ),
                            onSubmitted: (_) => _signInWithEmail(),
                          ),
                          const SizedBox(height: Planext4uSpacing.x4),
                          FilledButton(
                            onPressed: _locked ? null : _signInWithEmail,
                            child: Text(
                              role == AppRole.customer
                                  ? 'Sign in with email'
                                  : 'Sign in',
                            ),
                          ),
                          if (email
                              case final PasswordRecoveryProvider provider)
                            PasswordRecoveryButton(
                              emailController: _email,
                              provider: provider,
                              enabled: !_locked,
                            ),
                        ],
                      ),
                    ),
                  ),
                if (phone != null)
                  Visibility(
                    visible: showPhone,
                    maintainState: true,
                    child: PhoneOtpSignInControl(
                      provider: phone,
                      enabled: !_busy,
                      onBusyChanged: (value) {
                        if (mounted) setState(() => _phoneBusy = value);
                      },
                      onVerify: (challengeId, code) async {
                        await widget.session.signInWithPhoneOtp(
                          provider: phone,
                          challengeId: challengeId,
                          code: code,
                        );
                        if (mounted) await _finishSignIn();
                      },
                    ),
                  ),
                if (oauth != null) ...[
                  if (email != null || phone != null)
                    const Divider(height: Planext4uSpacing.x8),
                  OutlinedButton.icon(
                    onPressed: _locked
                        ? null
                        : () => _signInWith(OAuthVendor.google),
                    icon: const Icon(Icons.account_circle_outlined),
                    label: const Text('Continue with Google'),
                  ),
                  if (widget.allowApple) ...[
                    const SizedBox(height: Planext4uSpacing.x2),
                    OutlinedButton.icon(
                      onPressed: _locked
                          ? null
                          : () => _signInWith(OAuthVendor.apple),
                      icon: const Icon(Icons.apple),
                      label: const Text('Continue with Apple'),
                    ),
                  ],
                ],
                if (!hasProvider && !widget.development)
                  const Planext4uStatePanel(
                    state: Planext4uViewState.error,
                    title: 'Sign-in is unavailable',
                    message: 'Sign-in hasn’t been set up for this build.',
                  ),
                if (widget.development) ...[
                  if (hasProvider) const Divider(height: Planext4uSpacing.x8),
                  if (!hasProvider)
                    const Padding(
                      padding: EdgeInsets.only(bottom: Planext4uSpacing.x2),
                      child: Text('Local development build'),
                    ),
                  const SizedBox(height: Planext4uSpacing.x2),
                  if (hasProvider)
                    OutlinedButton(
                      onPressed: _locked ? null : _signInLocally,
                      child: const Text(
                        'Continue with local development account',
                      ),
                    )
                  else
                    FilledButton(
                      onPressed: _locked ? null : _signInLocally,
                      child: const Text(
                        'Continue with local development account',
                      ),
                    ),
                ],
                if (_message case final message?)
                  Padding(
                    padding: const EdgeInsets.only(top: Planext4uSpacing.x3),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.error,
                        ),
                      ),
                    ),
                  ),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(top: Planext4uSpacing.x3),
                    child: LinearProgressIndicator(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared, enumeration-safe recovery control for email-authenticated apps.
final class PasswordRecoveryButton extends StatefulWidget {
  const PasswordRecoveryButton({
    required this.emailController,
    required this.provider,
    this.enabled = true,
    super.key,
  });

  final bool enabled;
  final TextEditingController emailController;
  final PasswordRecoveryProvider provider;

  @override
  State<PasswordRecoveryButton> createState() => _PasswordRecoveryButtonState();
}

class _PasswordRecoveryButtonState extends State<PasswordRecoveryButton> {
  bool _busy = false;
  String? _message;

  Future<void> _request() async {
    if (_busy || !widget.enabled) return;
    final email = widget.emailController.text.trim();
    if (!PasswordRecoveryPolicy.isValidEmail(email)) {
      setState(() => _message = 'Enter a valid email address first.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.provider.requestPasswordReset(email: email);
      if (mounted) {
        setState(
          () => _message =
              'If an account exists for that email, recovery instructions have been sent.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Password recovery is temporarily unavailable. Try again shortly.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextButton(
        key: const ValueKey('forgot-password'),
        onPressed: _busy || !widget.enabled ? null : _request,
        child: const Text('Forgot password?'),
      ),
      if (_message != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Planext4uSpacing.x2),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _message!,
              key: const ValueKey('password-recovery-message'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      if (_busy) const LinearProgressIndicator(),
    ],
  );
}

typedef PhoneOtpVerification =
    Future<void> Function(String challengeId, String code);

/// Shared phone-OTP control used by all three role runtimes.
final class PhoneOtpSignInControl extends StatefulWidget {
  const PhoneOtpSignInControl({
    required this.provider,
    required this.onVerify,
    this.enabled = true,
    this.onBusyChanged,
    super.key,
  });

  final PhoneOtpProvider provider;
  final PhoneOtpVerification onVerify;
  final bool enabled;
  final ValueChanged<bool>? onBusyChanged;

  @override
  State<PhoneOtpSignInControl> createState() => _PhoneOtpSignInControlState();
}

class _PhoneOtpSignInControlState extends State<PhoneOtpSignInControl> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _challengeId;
  String? _message;
  String? _requestedPhone;
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _blocked => _busy || !widget.enabled;

  void _setBusy(bool value) {
    setState(() {
      _busy = value;
      if (value) _message = null;
    });
    widget.onBusyChanged?.call(value);
  }

  Future<void> _request() async {
    if (_blocked) return;
    final phone = _requestedPhone ?? _phone.text.trim();
    if (!PhoneOtpPolicy.isValidPhoneNumber(phone)) {
      setState(
        () =>
            _message = 'Enter a valid phone number including the country code.',
      );
      return;
    }
    _setBusy(true);
    try {
      final challenge = await widget.provider.requestCode(phoneNumber: phone);
      if (!mounted) return;
      if (widget.provider case final AutomaticPhoneOtpProvider provider) {
        if (provider.isAutomaticallyVerified(challenge)) {
          await widget.onVerify(challenge, '');
          return;
        }
      }
      if (mounted) {
        setState(() {
          _challengeId = challenge;
          _requestedPhone = phone;
          _code.clear();
          _message = 'Verification code sent.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'A verification code could not be sent. Try again shortly.',
        );
      }
    } finally {
      if (mounted) _setBusy(false);
    }
  }

  Future<void> _verify() async {
    if (_blocked) return;
    final challenge = _challengeId;
    final code = _code.text.trim();
    if (challenge == null || !PhoneOtpPolicy.isValidCode(code)) {
      setState(() => _message = 'Enter the 4–8 digit verification code.');
      return;
    }
    _setBusy(true);
    try {
      await widget.onVerify(challenge, code);
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Verification failed or this account does not have access.',
        );
      }
    } finally {
      if (mounted) _setBusy(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final requestedPhone = _requestedPhone;
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (requestedPhone == null) ...[
            TextField(
              key: const ValueKey('role-phone'),
              controller: _phone,
              enabled: !_blocked,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.telephoneNumber],
              onSubmitted: (_) => _request(),
              decoration: const InputDecoration(
                labelText: 'Phone number with country code',
                hintText: '+91 98765 43210',
              ),
            ),
            const SizedBox(height: Planext4uSpacing.x4),
          ] else ...[
            Semantics(
              header: true,
              child: Text('Enter your code', style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: Planext4uSpacing.x2),
            Text('We sent a verification code to $requestedPhone.'),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _blocked
                    ? null
                    : () => setState(() {
                        _requestedPhone = null;
                        _challengeId = null;
                        _message = null;
                        _code.clear();
                      }),
                child: const Text('Change phone number'),
              ),
            ),
            TextField(
              key: const ValueKey('role-otp'),
              controller: _code,
              enabled: !_blocked,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.oneTimeCode],
              maxLength: 8,
              decoration: const InputDecoration(
                labelText: 'Verification code',
                counterText: '',
              ),
              onSubmitted: (_) => _verify(),
            ),
            const SizedBox(height: Planext4uSpacing.x4),
            FilledButton(
              key: const ValueKey('role-verify-otp'),
              onPressed: _blocked ? null : _verify,
              child: const Text('Verify and sign in'),
            ),
          ],
          if (requestedPhone == null)
            FilledButton(
              key: const ValueKey('role-request-otp'),
              onPressed: _blocked ? null : _request,
              child: const Text('Send verification code'),
            )
          else
            TextButton(
              key: const ValueKey('role-request-otp'),
              onPressed: _blocked ? null : _request,
              child: const Text('Resend code'),
            ),
          if (_message case final message?)
            Padding(
              padding: const EdgeInsets.only(top: Planext4uSpacing.x2),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  key: const ValueKey('phone-otp-message'),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(top: Planext4uSpacing.x3),
              child: LinearProgressIndicator(),
            ),
        ],
      ),
    );
  }
}

final class _LocalRoleProvider implements EmailIdentityProvider {
  const _LocalRoleProvider(this.token);
  final String token;
  @override
  Future<ProviderAssertion> authenticate({
    required String email,
    required String secret,
  }) async =>
      ProviderAssertion(provider: IdentityProviderKind.local, token: token);
}

/// Session-owned upload lifecycle, disposed alongside authentication.
final class PrivateMediaScope extends InheritedWidget {
  const PrivateMediaScope({
    required this.uploads,
    required this.bankVerification,
    required this.onboardingDocuments,
    required super.child,
    super.key,
  });
  final PrivateMediaUploads uploads;
  final BankVerificationController bankVerification;
  final OnboardingDocumentStore onboardingDocuments;
  static BankVerificationController bankOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PrivateMediaScope>()!
      .bankVerification;
  static OnboardingDocumentStore documentsOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PrivateMediaScope>()!
      .onboardingDocuments;
  static PrivateMediaUploads of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PrivateMediaScope>()!.uploads;
  @override
  bool updateShouldNotify(PrivateMediaScope oldWidget) =>
      uploads != oldWidget.uploads;
}
