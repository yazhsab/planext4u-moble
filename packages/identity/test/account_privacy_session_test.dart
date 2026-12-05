import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_identity/planext4u_identity.dart';

import 'identity_session_test.dart' as fixture;

// Routing-only fixtures: signatures are synthetic. These tests do not prove
// fresh empty-role issuance or live database role-removal reachability.
String jwt(IdentityAuthentication auth, List<String> claimsRoles) {
  String part(Object v) =>
      base64UrlEncode(utf8.encode(jsonEncode(v))).replaceAll('=', '');
  return '${part({'alg': 'RS256', 'typ': 'JWT', 'kid': 'synthetic-key'})}.${part({'sub': auth.identityId, 'sid': auth.session.id, 'tenant_id': auth.tenantId, 'country': auth.country, 'roles': claimsRoles, 'exp': auth.tokens.accessExpiresAt.millisecondsSinceEpoch ~/ 1000})}.${base64UrlEncode(List<int>.filled(256, 1)).replaceAll('=', '')}';
}

IdentityAuthentication credential(
  DateTime now, {
  Set<AppRole> roles = const {AppRole.vendor},
  List<String> originalRoles = const ['VENDOR'],
  DateTime? accessExpiry,
}) {
  final base = fixture.authentication(
    now,
    roles: roles,
    accessExpiresAt: accessExpiry,
  );
  return IdentityAuthentication(
    identityId: base.identityId,
    tenantId: base.tenantId,
    country: base.country,
    roles: roles,
    profile: base.profile,
    session: base.session,
    tokens: IdentityTokens(
      accessToken: jwt(base, originalRoles),
      accessExpiresAt: base.tokens.accessExpiresAt,
      refreshToken: base.tokens.refreshToken,
      refreshExpiresAt: base.tokens.refreshExpiresAt,
    ),
  );
}

IdentitySessionController controller(
  IdentityRemote remote,
  SecureSessionStore store,
  DateTime Function() clock, {
  bool enabled = true,
  bool online = true,
}) => IdentitySessionController(
  remote: remote,
  store: store,
  applicationRole: AppRole.customer,
  deviceId: 'synthetic-device',
  country: 'IN',
  retainAccountPrivacySessions: enabled,
  connectivity: fixture.FixedConnectivity(online),
  clock: clock,
);

void main() {
  final now = DateTime.utc(2030);
  test(
    'wrong app role opt-in retains only a purpose-limited privacy credential',
    () async {
      final auth = credential(now),
          remote = fixture.FakeRemote(credential(now)),
          store = MemorySecureSessionStore();
      final c = controller(remote, store, () => now);
      addTearDown(c.dispose);
      final result = await c.signInWithEmail(
        provider: fixture.FakeEmailProvider(),
        email: 'synthetic@example.test',
        secret: 'synthetic-password',
      );
      expect(result.status, IdentitySessionStatus.roleDenied);
      expect(c.hasAuthorizedSession, isFalse);
      expect(c.hasAccountPrivacySession, isTrue);
      expect(await c.accessToken(), isNull);
      expect(await c.refresh(), isFalse);
      expect(
        await c.accountPrivacyAuthSession.accessToken(),
        auth.tokens.accessToken,
      );
      expect(store.hasSession, isTrue);
      expect(remote.revokedTokens, isEmpty);
    },
  );
  test(
    'retained empty role metadata requires original bound nonguest claim, not fresh empty-role issuance',
    () async {
      final auth = credential(
        now,
        roles: const {},
        originalRoles: const ['CUSTOMER'],
      );
      final store = MemorySecureSessionStore();
      await store.write(auth);
      final remote = fixture.FakeRemote(auth),
          c = controller(remote, store, () => now);
      addTearDown(c.dispose);
      await c.initialize();
      expect(c.hasAuthorizedSession, isFalse);
      expect(c.hasAccountPrivacySession, isTrue);
      expect(await c.accessToken(), isNull);
      expect(
        await c.accountPrivacyAuthSession.accessToken(),
        auth.tokens.accessToken,
      );
      expect(remote.refreshCalls, 0);
      expect(c.state.status, IdentitySessionStatus.roleDenied);
      final invalid = credential(now, roles: const {}, originalRoles: const []);
      expect(
        () => IdentityAuthentication.fromJson(invalid.toJson()),
        throwsFormatException,
      );
    },
  );
  test(
    'default legacy wrong-app-role denial still revokes and never persists',
    () async {
      final remote = fixture.FakeRemote(credential(now)),
          store = MemorySecureSessionStore();
      final actual = controller(remote, store, () => now, enabled: false);
      addTearDown(actual.dispose);
      await actual.signInWithEmail(
        provider: fixture.FakeEmailProvider(),
        email: 'synthetic@example.test',
        secret: 'synthetic-password',
      );
      expect(actual.hasAuthorizedSession, isFalse);
      expect(actual.hasAccountPrivacySession, isFalse);
      expect(store.hasSession, isFalse);
      expect(remote.revokedTokens, hasLength(1));
    },
  );
  test(
    'guest claims, guest wire roles and mismatched account scope never open privacy access',
    () async {
      final guest = credential(
        now,
        roles: const {},
        originalRoles: const ['GUEST'],
      );
      expect(guest.accountPrivacyCredentialHasBoundClaims, isFalse);
      final c = controller(
        fixture.FakeRemote(guest),
        DirectStore(guest),
        () => now,
      );
      addTearDown(c.dispose);
      await c.initialize();
      expect(c.hasAccountPrivacySession, isFalse);
      expect(await c.accountPrivacyAuthSession.accessToken(), isNull);
      expect(
        () => IdentityAuthentication.fromJson({
          ...guest.toJson(),
          'roles': ['GUEST'],
        }),
        throwsFormatException,
      );
      final normal = credential(now, roles: const {});
      final mismatched = IdentityAuthentication(
        identityId: 'other-account',
        tenantId: normal.tenantId,
        country: normal.country,
        tokens: normal.tokens,
        profile: normal.profile,
        roles: normal.roles,
        session: normal.session,
      );
      expect(mismatched.accountPrivacyCredentialHasBoundClaims, isFalse);
    },
  );
  test(
    'expired offline access is never returned and expired session cannot retain privacy eligibility',
    () async {
      var clock = now;
      final auth = credential(now, roles: const {}),
          remote = fixture.FakeRemote(credential(now));
      final store = MemorySecureSessionStore();
      await store.write(auth);
      final c = controller(remote, store, () => clock, online: false);
      addTearDown(c.dispose);
      await c.initialize();
      clock = now.add(const Duration(minutes: 11));
      expect(await c.accountPrivacyAuthSession.accessToken(), isNull);
      expect(remote.refreshCalls, 0);
      expect(c.hasAuthorizedSession, isFalse);
      clock = now.add(const Duration(days: 31));
      expect(c.hasAccountPrivacySession, isFalse);
      expect(await c.accountPrivacyAuthSession.accessToken(), isNull);
    },
  );
  test(
    'privacy refresh stays purpose-limited and normal app role behavior is unchanged',
    () async {
      var clock = now;
      final auth = credential(now), store = MemorySecureSessionStore();
      await store.write(auth);
      final remote = fixture.FakeRemote(
        credential(now.add(const Duration(minutes: 11))),
      );
      final actual = controller(remote, store, () => clock);
      addTearDown(actual.dispose);
      await actual.initialize();
      clock = now.add(const Duration(minutes: 11));
      final token = await actual.accountPrivacyAuthSession.accessToken();
      expect(token, remote.next.tokens.accessToken);
      expect(actual.hasAuthorizedSession, isFalse);
      expect(await actual.accessToken(), isNull);
      expect(actual.state.status, IdentitySessionStatus.roleDenied);
      expect(remote.refreshCalls, 1);
      final normal = credential(
            now,
            roles: const {AppRole.customer},
            originalRoles: const ['CUSTOMER'],
          ),
          normalStore = MemorySecureSessionStore();
      await normalStore.write(normal);
      final full = controller(
        fixture.FakeRemote(normal),
        normalStore,
        () => now,
      );
      addTearDown(full.dispose);
      await full.initialize();
      expect(full.hasAuthorizedSession, isTrue);
      expect(await full.accessToken(), normal.tokens.accessToken);
      expect(full.state.status, IdentitySessionStatus.authenticated);
    },
  );
  test(
    'logout during privacy refresh cannot publish or persist a late credential',
    () async {
      var clock = now;
      final auth = credential(now), store = MemorySecureSessionStore();
      await store.write(auth);
      final remote = fixture.BlockingRemote(
        credential(now.add(const Duration(minutes: 11))),
      );
      final c = controller(remote, store, () => clock);
      addTearDown(c.dispose);
      await c.initialize();
      clock = now.add(const Duration(minutes: 11));
      final token = c.accountPrivacyAuthSession.accessToken();
      final done = expectLater(
        token,
        throwsA(
          isA<ApiAuthenticationFailure>().having(
            (e) => e.code,
            'code',
            'SESSION_CHANGED',
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      await c.signOut();
      remote.complete();
      await done;
      expect(c.hasAccountPrivacySession, isFalse);
      expect(c.hasAuthorizedSession, isFalse);
      expect(store.hasSession, isFalse);
    },
  );
}

final class DirectStore implements SecureSessionStore {
  DirectStore(this.value);
  IdentityAuthentication? value;
  @override
  Future<IdentityAuthentication?> read() async => value;
  @override
  Future<void> write(IdentityAuthentication value) async {
    this.value = value;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}
