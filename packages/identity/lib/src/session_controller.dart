import 'dart:async';

import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_core/planext4u_core.dart';

import 'identity_api.dart';
import 'identity_models.dart';
import 'identity_providers.dart';
import 'role_router.dart';
import 'session_store.dart';

enum IdentitySessionStatus {
  uninitialized,
  signedOut,
  authenticating,
  authenticated,
  offlineAuthenticated,
  offlineRecoveryRequired,
  roleDenied,
  expired,
}

final class IdentitySessionState {
  const IdentitySessionState({required this.status, this.authentication});

  final IdentitySessionStatus status;
  final IdentityAuthentication? authentication;
}

abstract interface class ConnectivityProbe {
  Future<bool> isOnline();
}

final class AlwaysOnlineConnectivity implements ConnectivityProbe {
  const AlwaysOnlineConnectivity();

  @override
  Future<bool> isOnline() async => true;
}

typedef IdentityClock = DateTime Function();

final class IdentitySessionController implements ApiAuthSession {
  IdentitySessionController({
    required IdentityRemote remote,
    required SecureSessionStore store,
    required AppRole applicationRole,
    required String deviceId,
    required String country,
    ConnectivityProbe connectivity = const AlwaysOnlineConnectivity(),
    IdentityClock clock = _utcNow,
    this.refreshSkew = const Duration(minutes: 1),
    this.retainAccountPrivacySessions = false,
  }) : _remote = remote,
       _store = store,
       _applicationRole = applicationRole,
       _deviceId = deviceId,
       _country = country,
       _connectivity = connectivity,
       _clock = clock {
    if (deviceId.isEmpty || !RegExp(r'^[A-Z]{2}$').hasMatch(country)) {
      throw const FormatException('Identity device configuration is invalid.');
    }
  }

  final IdentityRemote _remote;
  final SecureSessionStore _store;
  final AppRole _applicationRole;
  final String _deviceId;
  final String _country;
  final ConnectivityProbe _connectivity;
  final IdentityClock _clock;
  final Duration refreshSkew;
  final bool retainAccountPrivacySessions;
  final StreamController<IdentitySessionState> _states =
      StreamController.broadcast(sync: true);

  IdentitySessionState _state = const IdentitySessionState(
    status: IdentitySessionStatus.uninitialized,
  );
  Future<bool>? _refreshInFlight;
  Future<void>? _initializeInFlight;
  Future<void> _storeTail = Future<void>.value();
  int _lifetimeEpoch = 0;
  bool _disposed = false;

  IdentitySessionState get state => _state;

  /// Changes on every login attempt, logout and disposal, including re-login
  /// as the same identity. Ordinary refresh-token rotation retains the epoch.
  int get lifetimeEpoch => _lifetimeEpoch;
  bool get isDisposed => _disposed;

  bool get hasAuthorizedSession {
    final authentication = _state.authentication;
    return !_disposed && authentication != null && _roleAllowed(authentication);
  }

  /// Purpose-limited credential eligibility. This never grants access to an
  /// application's operational controllers or changes hasAuthorizedSession.
  bool get hasAccountPrivacySession {
    final authentication = _state.authentication;
    return !_disposed &&
        retainAccountPrivacySessions &&
        authentication != null &&
        _accountPrivacyEligible(authentication);
  }

  late final ApiAuthSession accountPrivacyAuthSession =
      _AccountPrivacyAuthSession(this);
  bool _accountPrivacyEligible(IdentityAuthentication auth) {
    final now = _clock().toUtc();
    return retainAccountPrivacySessions &&
        auth.country == _country &&
        auth.session.country == _country &&
        auth.session.current &&
        auth.session.revokedAt == null &&
        auth.session.expiresAt.isAfter(now) &&
        auth.tokens.refreshExpiresAt.isAfter(now) &&
        auth.tokens.refreshToken.length >= 8 &&
        auth.accountPrivacyCredentialHasBoundClaims;
  }

  Future<String?> _accountPrivacyAccessToken() async {
    final epoch = _lifetimeEpoch;
    _requireCurrent(epoch);
    if (_state.status == IdentitySessionStatus.uninitialized) {
      await initialize();
      _requireCurrent(epoch);
    }
    var auth = _state.authentication;
    if (auth == null || !_accountPrivacyEligible(auth)) return null;
    // Use the valid original credential up to its actual expiry. An early
    // refresh must not erase it merely because fresh empty-role issuance is
    // unsupported by the issuer.
    if (auth.tokens.accessExpiresAt.isAfter(_clock().toUtc())) {
      return auth.tokens.accessToken;
    }
    await _refreshAccountPrivacy();
    _requireCurrent(epoch);
    final current = _state.authentication;
    return current != null &&
            _sameScope(auth, current) &&
            _accountPrivacyEligible(current) &&
            current.tokens.accessExpiresAt.isAfter(_clock().toUtc())
        ? current.tokens.accessToken
        : null;
  }

  Future<bool> _refreshAccountPrivacy() {
    final auth = _state.authentication;
    if (_disposed || auth == null || !_accountPrivacyEligible(auth)) {
      return Future<bool>.value(false);
    }
    final active = _refreshInFlight;
    if (active != null) return active;
    final operation = _performRefresh(_lifetimeEpoch, accountPrivacy: true);
    _refreshInFlight = operation;
    return operation.whenComplete(() {
      if (identical(_refreshInFlight, operation)) _refreshInFlight = null;
    });
  }

  Stream<IdentitySessionState> get states => _states.stream;

  Future<void> initialize() {
    if (_disposed || _state.status != IdentitySessionStatus.uninitialized) {
      return Future<void>.value();
    }
    final active = _initializeInFlight;
    if (active != null) return active;
    final operation = _initialize(_lifetimeEpoch);
    _initializeInFlight = operation;
    return operation.whenComplete(() {
      if (identical(_initializeInFlight, operation)) _initializeInFlight = null;
    });
  }

  Future<void> _initialize(int epoch) async {
    IdentityAuthentication? restored;
    try {
      restored = await _stored(epoch, _store.read);
    } catch (_) {
      if (_isCurrent(epoch)) {
        _emit(
          const IdentitySessionState(status: IdentitySessionStatus.signedOut),
        );
      }
      return;
    }
    if (!_isCurrent(epoch)) return;
    if (restored == null) {
      _emit(
        const IdentitySessionState(status: IdentitySessionStatus.signedOut),
      );
      return;
    }
    if (!_roleAllowed(restored)) {
      if (_accountPrivacyEligible(restored)) {
        _emit(
          IdentitySessionState(
            status: IdentitySessionStatus.roleDenied,
            authentication: restored,
          ),
        );
        if (!restored.tokens.accessExpiresAt.isAfter(_clock().toUtc())) {
          await _refreshAccountPrivacy();
        }
        return;
      }
      _emit(
        IdentitySessionState(
          status: IdentitySessionStatus.roleDenied,
          authentication: restored,
        ),
      );
      return;
    }
    final now = _clock().toUtc();
    if (!restored.tokens.refreshExpiresAt.isAfter(now)) {
      await _stored(epoch, _store.clear);
      if (_isCurrent(epoch)) {
        _emit(
          const IdentitySessionState(status: IdentitySessionStatus.expired),
        );
      }
      return;
    }
    if (restored.tokens.accessExpiresAt.isAfter(now.add(refreshSkew))) {
      final online = await _connectivity.isOnline();
      if (!_isCurrent(epoch)) return;
      _emit(
        IdentitySessionState(
          status: online
              ? IdentitySessionStatus.authenticated
              : IdentitySessionStatus.offlineAuthenticated,
          authentication: restored,
        ),
      );
      return;
    }
    _emit(
      IdentitySessionState(
        status: IdentitySessionStatus.offlineRecoveryRequired,
        authentication: restored,
      ),
    );
    await refresh();
  }

  Future<IdentitySessionState> signInWithPhoneOtp({
    required PhoneOtpProvider provider,
    required String challengeId,
    required String code,
  }) async =>
      _signIn(() => provider.verifyCode(challengeId: challengeId, code: code));

  Future<IdentitySessionState> signInWithEmail({
    required EmailIdentityProvider provider,
    required String email,
    required String secret,
  }) async =>
      _signIn(() => provider.authenticate(email: email, secret: secret));

  Future<IdentitySessionState> signInWithOAuth({
    required OAuthIdentityProvider provider,
    required OAuthVendor vendor,
  }) async => _signIn(() => provider.authenticate(vendor));

  Future<IdentitySessionState> _signIn(
    Future<ProviderAssertion> Function() acquire,
  ) async {
    _requireCurrent(_lifetimeEpoch);
    final epoch = _newLifetime();
    // A failed replacement login must not leave the previous lifetime's
    // credentials available for a later process restart.
    final purge = _stored<void>(epoch, _store.clear);
    _emit(
      const IdentitySessionState(status: IdentitySessionStatus.authenticating),
    );
    IdentityAuthentication? acquired;
    try {
      await purge;
      _requireCurrent(epoch);
      final assertion = await acquire();
      _requireCurrent(epoch);
      final authentication = await _remote.exchange(
        assertion: assertion,
        deviceId: _deviceId,
        country: _country,
      );
      acquired = authentication;
      _requireCurrent(epoch);
      if (!_roleAllowed(authentication)) {
        if (_accountPrivacyEligible(authentication) &&
            authentication.tokens.accessExpiresAt.isAfter(_clock().toUtc())) {
          await _stored(epoch, () => _store.write(authentication));
          _requireCurrent(epoch);
          return _emit(
            IdentitySessionState(
              status: IdentitySessionStatus.roleDenied,
              authentication: authentication,
            ),
          );
        }
        await _bestEffortRevoke(authentication.tokens.refreshToken);
        _requireCurrent(epoch);
        await _stored(epoch, _store.clear);
        _requireCurrent(epoch);
        return _emit(
          const IdentitySessionState(status: IdentitySessionStatus.roleDenied),
        );
      }
      await _stored(epoch, () => _store.write(authentication));
      _requireCurrent(epoch);
      return _emit(
        IdentitySessionState(
          status: IdentitySessionStatus.authenticated,
          authentication: authentication,
        ),
      );
    } catch (_) {
      if (!_isCurrent(epoch)) {
        if (acquired != null) {
          unawaited(_bestEffortRevoke(acquired.tokens.refreshToken));
        }
        _requireCurrent(epoch);
      }
      _emit(
        const IdentitySessionState(status: IdentitySessionStatus.signedOut),
      );
      rethrow;
    }
  }

  @override
  Future<String?> accessToken() async {
    final epoch = _lifetimeEpoch;
    _requireCurrent(epoch);
    if (_state.status == IdentitySessionStatus.uninitialized) {
      await initialize();
      _requireCurrent(epoch);
    }
    final authentication = _state.authentication;
    if (authentication == null || !_roleAllowed(authentication)) return null;
    final now = _clock().toUtc();
    if (!authentication.tokens.accessExpiresAt.isAfter(now.add(refreshSkew))) {
      final refreshed = await refresh();
      _requireCurrent(epoch);
      if (!refreshed) {
        final current = _state.authentication;
        if (current != null &&
            _sameScope(authentication, current) &&
            current.tokens.accessExpiresAt.isAfter(_clock().toUtc())) {
          return current.tokens.accessToken;
        }
        return null;
      }
    }
    _requireCurrent(epoch);
    final current = _state.authentication;
    return current != null && _sameScope(authentication, current)
        ? current.tokens.accessToken
        : null;
  }

  @override
  Future<bool> refresh() {
    if (_disposed ||
        _state.authentication == null ||
        !_roleAllowed(_state.authentication!)) {
      return Future<bool>.value(false);
    }
    final active = _refreshInFlight;
    if (active != null) return active;
    final operation = _performRefresh(_lifetimeEpoch);
    _refreshInFlight = operation;
    return operation.whenComplete(() {
      if (identical(_refreshInFlight, operation)) _refreshInFlight = null;
    });
  }

  Future<bool> _performRefresh(int epoch, {bool accountPrivacy = false}) async {
    final authentication = _state.authentication;
    if (authentication == null ||
        (accountPrivacy
            ? !_accountPrivacyEligible(authentication)
            : !_roleAllowed(authentication))) {
      return false;
    }
    final now = _clock().toUtc();
    try {
      if (!authentication.tokens.refreshExpiresAt.isAfter(now)) {
        await _stored(epoch, _store.clear);
        if (_isCurrent(epoch)) {
          _emit(
            const IdentitySessionState(status: IdentitySessionStatus.expired),
          );
        }
        return false;
      }
      final online = await _connectivity.isOnline();
      if (!_isCurrent(epoch)) return false;
      if (!online) {
        _emitOffline(authentication);
        return false;
      }
      final rotated = await _remote.refresh(authentication.tokens.refreshToken);
      if (!_isCurrent(epoch)) {
        unawaited(_bestEffortRevoke(rotated.tokens.refreshToken));
        return false;
      }
      if ((accountPrivacy
              ? !_accountPrivacyEligible(rotated)
              : !_roleAllowed(rotated)) ||
          !_sameScope(authentication, rotated)) {
        await _stored(epoch, _store.clear);
        if (_isCurrent(epoch)) {
          _emit(
            const IdentitySessionState(
              status: IdentitySessionStatus.roleDenied,
            ),
          );
        }
        return false;
      }
      await _stored(epoch, () => _store.write(rotated));
      if (!_isCurrent(epoch)) return false;
      _emit(
        IdentitySessionState(
          status: _roleAllowed(rotated)
              ? IdentitySessionStatus.authenticated
              : IdentitySessionStatus.roleDenied,
          authentication: rotated,
        ),
      );
      return true;
    } on ApiAuthenticationFailure {
      if (!_isCurrent(epoch)) return false;
      await _stored(epoch, _store.clear);
      if (_isCurrent(epoch)) {
        _emit(
          const IdentitySessionState(status: IdentitySessionStatus.signedOut),
        );
      }
      return false;
    } catch (_) {
      if (_isCurrent(epoch)) _emitOffline(authentication);
      return false;
    }
  }

  void _emitOffline(IdentityAuthentication authentication) {
    _emit(
      IdentitySessionState(
        status: authentication.tokens.accessExpiresAt.isAfter(_clock().toUtc())
            ? IdentitySessionStatus.offlineAuthenticated
            : IdentitySessionStatus.offlineRecoveryRequired,
        authentication: authentication,
      ),
    );
  }

  Future<void> signOut() async {
    if (_disposed) return;
    final refreshToken = _state.authentication?.tokens.refreshToken;
    _newLifetime();
    // Queue the purge before publishing logout: a subsequent login's write is
    // ordered after it, even if an earlier secure-storage write is still pending.
    final purge = _stored<void>(null, _store.clear);
    _emit(const IdentitySessionState(status: IdentitySessionStatus.signedOut));
    try {
      await purge;
    } finally {
      if (refreshToken != null) await _bestEffortRevoke(refreshToken);
    }
  }

  int _newLifetime() {
    _refreshInFlight = null;
    _initializeInFlight = null;
    return ++_lifetimeEpoch;
  }

  bool _isCurrent(int epoch) => !_disposed && _lifetimeEpoch == epoch;

  void _requireCurrent(int epoch) {
    if (!_isCurrent(epoch)) {
      throw const ApiAuthenticationFailure(
        code: 'SESSION_CHANGED',
        message: 'Your session changed. Sign in again to continue.',
        correlationId: 'identity-session',
      );
    }
  }

  Future<T> _stored<T>(int? epoch, Future<T> Function() operation) {
    final next = _storeTail.then((_) {
      if (epoch != null) _requireCurrent(epoch);
      return operation();
    });
    _storeTail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  bool _sameScope(IdentityAuthentication left, IdentityAuthentication right) =>
      left.identityId == right.identityId &&
      left.tenantId == right.tenantId &&
      left.country == right.country &&
      left.session.id == right.session.id;

  Future<void> _bestEffortRevoke(String refreshToken) async {
    try {
      await _remote.revoke(refreshToken);
    } catch (_) {
      // Local credentials are purged even when the network revoke is unavailable.
    }
  }

  bool _roleAllowed(IdentityAuthentication authentication) =>
      authentication.country == _country &&
      IdentityRoleRouter.decide(
        applicationRole: _applicationRole,
        grantedRoles: authentication.roles,
      ).isAllowed;

  IdentitySessionState _emit(IdentitySessionState next) {
    if (_disposed) return _state;
    _state = next;
    if (!_states.isClosed) _states.add(next);
    return next;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _newLifetime();
    await _storeTail;
    await _states.close();
  }
}

DateTime _utcNow() => DateTime.now().toUtc();

final class _AccountPrivacyAuthSession implements ApiAuthSession {
  const _AccountPrivacyAuthSession(this.owner);
  final IdentitySessionController owner;
  @override
  Future<String?> accessToken() => owner._accountPrivacyAccessToken();
  @override
  Future<bool> refresh() => owner._refreshAccountPrivacy();
}
