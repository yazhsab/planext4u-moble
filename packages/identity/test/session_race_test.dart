import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_identity/planext4u_identity.dart';

import 'identity_session_test.dart' as fixture;

void main() {
  final now = DateTime.utc(2026, 11, 5);
  final changed = throwsA(
    isA<ApiAuthenticationFailure>().having(
      (failure) => failure.code,
      'code',
      'SESSION_CHANGED',
    ),
  );
  Future<void> login(IdentitySessionController controller) async {
    await controller.signInWithEmail(
      provider: fixture.FakeEmailProvider(),
      email: 'synthetic@example.test',
      secret: 'synthetic-password',
    );
  }

  for (final deny in [false, true]) {
    test(
      'late refresh ${deny ? 'denial' : 'success'} cannot overwrite or purge next login',
      () async {
        final old = account(now, 'A');
        final next = account(now, 'B');
        final store = MemorySecureSessionStore();
        await store.write(old);
        final entered = Completer<void>();
        final reply = Completer<IdentityAuthentication>();
        final remote = ControlledRemote(old)
          ..onRefresh = (_) {
            entered.complete();
            return reply.future;
          };
        final controller = fixture.session(remote, store, now);
        await controller.initialize();
        final refreshing = controller.refresh();
        await entered.future;
        await controller.signOut();
        remote.next = next;
        await login(controller);
        if (deny) {
          reply.completeError(
            const ApiAuthenticationFailure(
              code: 'EXPIRED',
              message: 'Expired.',
              correlationId: 'test-race',
            ),
          );
        } else {
          reply.complete(account(now, 'A', accessToken: 'late-A-token'));
        }
        expect(await refreshing, isFalse);
        expect(controller.state.authentication?.identityId, 'B');
        expect((await store.read())?.tokens.accessToken, 'token-B');
        await controller.dispose();
      },
    );
  }

  test(
    'accessToken awaiting refresh never returns replacement account token',
    () async {
      final remote = ControlledRemote(account(now, 'A', nearExpiry: true));
      final store = MemorySecureSessionStore();
      final controller = fixture.session(remote, store, now);
      await login(controller);
      final entered = Completer<void>();
      final reply = Completer<IdentityAuthentication>();
      remote.onRefresh = (_) {
        entered.complete();
        return reply.future;
      };
      final token = controller.accessToken();
      final assertion = expectLater(token, changed);
      await entered.future;
      await controller.signOut();
      remote.next = account(now, 'B');
      await login(controller);
      reply.complete(account(now, 'A'));
      await assertion;
      expect(await controller.accessToken(), 'token-B');
      await controller.dispose();
    },
  );

  test(
    'same identity relogin has a new epoch while normal rotation retains epoch',
    () async {
      final remote = ControlledRemote(account(now, 'A'));
      final controller = fixture.session(
        remote,
        MemorySecureSessionStore(),
        now,
      );
      await login(controller);
      final originalEpoch = controller.lifetimeEpoch;
      remote.next = account(now, 'A', accessToken: 'rotated-token');
      expect(await controller.refresh(), isTrue);
      expect(controller.lifetimeEpoch, originalEpoch);
      expect(await controller.accessToken(), 'rotated-token');
      await controller.signOut();
      expect(controller.lifetimeEpoch, greaterThan(originalEpoch));
      final signedOutEpoch = controller.lifetimeEpoch;
      await login(controller);
      expect(controller.lifetimeEpoch, greaterThan(signedOutEpoch));
      await controller.dispose();
      expect(controller.isDisposed, isTrue);
    },
  );

  test(
    'refresh cannot switch identity even when session ID is reused',
    () async {
      final remote = ControlledRemote(account(now, 'A'));
      final store = MemorySecureSessionStore();
      final controller = fixture.session(remote, store, now);
      await login(controller);
      remote.next = account(now, 'B', sessionId: 'session-A');
      expect(await controller.refresh(), isFalse);
      expect(controller.state.status, IdentitySessionStatus.roleDenied);
      expect(store.hasSession, isFalse);
      await controller.dispose();
    },
  );

  test('startup read cannot restore A over a concurrent B login', () async {
    final read = Completer<IdentityAuthentication?>();
    final entered = Completer<void>();
    final store = ControlledStore()
      ..onRead = () {
        entered.complete();
        return read.future;
      };
    final remote = ControlledRemote(account(now, 'B'));
    final controller = fixture.session(remote, store, now);
    final initialize = controller.initialize();
    await entered.future;
    final signingIn = login(controller);
    read.complete(account(now, 'A'));
    await Future.wait([initialize, signingIn]);
    expect(controller.state.authentication?.identityId, 'B');
    expect(store.value?.identityId, 'B');
    await controller.dispose();
  });

  test(
    'delayed startup connectivity cannot republish old restored session',
    () async {
      final online = Completer<bool>();
      final entered = Completer<void>();
      final store = MemorySecureSessionStore();
      await store.write(account(now, 'A'));
      final remote = ControlledRemote(account(now, 'B'));
      final controller = IdentitySessionController(
        remote: remote,
        store: store,
        applicationRole: AppRole.customer,
        deviceId: 'synthetic-device',
        country: 'IN',
        clock: () => now,
        connectivity: ControlledConnectivity(() {
          entered.complete();
          return online.future;
        }),
      );
      final initialize = controller.initialize();
      await entered.future;
      await login(controller);
      online.complete(true);
      await initialize;
      expect(controller.state.authentication?.identityId, 'B');
      expect((await store.read())?.identityId, 'B');
      await controller.dispose();
    },
  );

  test(
    'in-flight write then logout purge is ordered before next login write',
    () async {
      final entered = Completer<void>();
      final release = Completer<void>();
      final store = ControlledStore()
        ..onWrite = (value) async {
          if (value.identityId == 'A') {
            entered.complete();
            await release.future;
          }
        };
      final remote = ControlledRemote(account(now, 'A'));
      final controller = fixture.session(remote, store, now);
      final first = login(controller);
      final assertion = expectLater(first, changed);
      await entered.future;
      final logout = controller.signOut();
      expect(controller.state.status, IdentitySessionStatus.signedOut);
      remote.next = account(now, 'B');
      final second = login(controller);
      release.complete();
      await Future.wait([assertion, logout, second]);
      expect(store.operations, [
        'clear',
        'write:A',
        'clear',
        'clear',
        'write:B',
      ]);
      expect(store.value?.identityId, 'B');
      expect(controller.state.authentication?.identityId, 'B');
      await controller.dispose();
    },
  );

  test(
    'slow logout clear cannot delete subsequent login credentials',
    () async {
      final store = ControlledStore();
      final remote = ControlledRemote(account(now, 'A'));
      final controller = fixture.session(remote, store, now);
      await login(controller);
      final entered = Completer<void>();
      final release = Completer<void>();
      store.onClear = () {
        store.onClear = null;
        entered.complete();
        return release.future;
      };
      final logout = controller.signOut();
      await entered.future;
      remote.next = account(now, 'B');
      final second = login(controller);
      release.complete();
      await Future.wait([logout, second]);
      expect(store.value?.identityId, 'B');
      expect(controller.state.authentication?.identityId, 'B');
      await controller.dispose();
    },
  );

  test(
    'dispose fences a delayed exchange without persisting or publishing it',
    () async {
      final remote = ControlledRemote(account(now, 'A'));
      final entered = Completer<void>();
      final reply = Completer<IdentityAuthentication>();
      remote.onExchange = () {
        entered.complete();
        return reply.future;
      };
      final store = MemorySecureSessionStore();
      final controller = fixture.session(remote, store, now);
      final first = login(controller);
      final assertion = expectLater(first, changed);
      await entered.future;
      await controller.dispose();
      reply.complete(account(now, 'A'));
      await assertion;
      expect(store.hasSession, isFalse);
      expect(controller.hasAuthorizedSession, isFalse);
      expect(await controller.refresh(), isFalse);
      await expectLater(controller.accessToken(), changed);
    },
  );

  test(
    'failed replacement login cannot restore the old account on restart',
    () async {
      final store = MemorySecureSessionStore();
      final remote = ControlledRemote(account(now, 'A'));
      final controller = fixture.session(remote, store, now);
      await login(controller);
      final failed = Completer<ProviderAssertion>();
      final attempt = controller.signInWithEmail(
        provider: ControlledEmail(failed.future),
        email: 'synthetic@example.test',
        secret: 'synthetic-password',
      );
      final assertion = expectLater(attempt, throwsStateError);
      failed.completeError(StateError('provider denied'));
      await assertion;
      expect(store.hasSession, isFalse);
      expect(controller.hasAuthorizedSession, isFalse);
      await controller.dispose();
      final restarted = fixture.session(remote, store, now);
      await restarted.initialize();
      expect(restarted.state.status, IdentitySessionStatus.signedOut);
      await restarted.dispose();
    },
  );

  test(
    'logout while provider acquisition is pending prevents token exchange',
    () async {
      final assertion = Completer<ProviderAssertion>();
      final remote = ControlledRemote(account(now, 'A'));
      final store = MemorySecureSessionStore();
      final controller = fixture.session(remote, store, now);
      final first = controller.signInWithEmail(
        provider: ControlledEmail(assertion.future),
        email: 'synthetic@example.test',
        secret: 'synthetic-password',
      );
      final expectation = expectLater(first, changed);
      await controller.signOut();
      assertion.complete(
        ProviderAssertion(
          provider: IdentityProviderKind.local,
          token: 'synthetic-assertion',
        ),
      );
      await expectation;
      expect(remote.exchanges, isEmpty);
      expect(store.hasSession, isFalse);
      await controller.dispose();
    },
  );
}

IdentityAuthentication account(
  DateTime now,
  String id, {
  String? accessToken,
  String? sessionId,
  bool nearExpiry = false,
}) {
  final original = fixture.authentication(now);
  return IdentityAuthentication(
    identityId: id,
    tenantId: original.tenantId,
    country: original.country,
    profile: original.profile,
    roles: original.roles,
    tokens: IdentityTokens(
      accessToken: accessToken ?? 'token-$id',
      accessExpiresAt: now.add(Duration(seconds: nearExpiry ? 30 : 600)),
      refreshToken: 'synthetic-refresh-token-$id',
      refreshExpiresAt: original.tokens.refreshExpiresAt,
    ),
    session: IdentityDeviceSession(
      id: sessionId ?? 'session-$id',
      deviceReference: original.session.deviceReference,
      country: original.country,
      authenticatedAt: now,
      lastSeenAt: now,
      expiresAt: original.session.expiresAt,
      current: true,
    ),
  );
}

class ControlledRemote extends fixture.FakeRemote {
  ControlledRemote(super.next);
  Future<IdentityAuthentication> Function(String)? onRefresh;
  Future<IdentityAuthentication> Function()? onExchange;
  @override
  Future<IdentityAuthentication> refresh(String token) async =>
      onRefresh == null ? super.refresh(token) : onRefresh!(token);
  @override
  Future<IdentityAuthentication> exchange({
    required ProviderAssertion assertion,
    required String deviceId,
    required String country,
  }) async => onExchange == null
      ? super.exchange(
          assertion: assertion,
          deviceId: deviceId,
          country: country,
        )
      : onExchange!();
}

final class ControlledStore implements SecureSessionStore {
  IdentityAuthentication? value;
  final operations = <String>[];
  Future<IdentityAuthentication?> Function()? onRead;
  Future<void> Function(IdentityAuthentication)? onWrite;
  Future<void> Function()? onClear;
  @override
  Future<IdentityAuthentication?> read() async =>
      onRead == null ? value : onRead!();
  @override
  Future<void> write(IdentityAuthentication authentication) async {
    await onWrite?.call(authentication);
    operations.add('write:${authentication.identityId}');
    value = authentication;
  }

  @override
  Future<void> clear() async {
    await onClear?.call();
    operations.add('clear');
    value = null;
  }
}

final class ControlledConnectivity implements ConnectivityProbe {
  ControlledConnectivity(this.probe);
  final Future<bool> Function() probe;
  @override
  Future<bool> isOnline() => probe();
}

final class ControlledEmail implements EmailIdentityProvider {
  ControlledEmail(this.assertion);
  final Future<ProviderAssertion> assertion;
  @override
  Future<ProviderAssertion> authenticate({
    required String email,
    required String secret,
  }) => assertion;
}
