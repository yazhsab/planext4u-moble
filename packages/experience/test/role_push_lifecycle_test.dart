import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  RolePushRegistration registration(
    Messaging messaging,
    Remote remote, {
    void Function(Uri)? onDeepLink,
    void Function(RolePushRegistrationStatus)? onStatus,
  }) => RolePushRegistration(
    messaging: messaging,
    remote: remote,
    role: AppRole.rider,
    platform: 'ANDROID',
    onDeepLink: onDeepLink,
    onStatusChanged: onStatus,
  );

  test(
    'late initial notification cannot open a route after disposal',
    () async {
      final initial = Completer<Map<String, String>?>();
      final messaging = Messaging()..initial = () => initial.future;
      final remote = Remote();
      final opened = <Uri>[];
      final push = registration(messaging, remote, onDeepLink: opened.add);
      final starting = push.start();
      await push.dispose();
      initial.complete({
        'deep_link': 'https://planext4u.net/rider/tasks/task-a',
      });
      await starting;
      expect(opened, isEmpty);
      expect(messaging.authorizations, 0);
      expect(messaging.tokens.hasListener, isFalse);
      expect(remote.registered, isEmpty);
      await messaging.close();
    },
  );

  test(
    'late provider permission cannot subscribe or register after logout',
    () async {
      final entered = Completer<void>();
      final allowed = Completer<bool>();
      final messaging = Messaging()
        ..permission = () {
          entered.complete();
          return allowed.future;
        };
      final remote = Remote();
      final push = registration(messaging, remote);
      final starting = push.start();
      await entered.future;
      await push.dispose();
      allowed.complete(true);
      await starting;
      expect(messaging.tokens.hasListener, isFalse);
      expect(messaging.tokenReads, 0);
      expect(remote.registered, isEmpty);
      await messaging.close();
    },
  );

  test('late provider token is never sent after disposal', () async {
    final entered = Completer<void>();
    final token = Completer<String?>();
    final messaging = Messaging()
      ..readToken = () {
        entered.complete();
        return token.future;
      };
    final remote = Remote();
    final push = registration(messaging, remote);
    final starting = push.start();
    await entered.future;
    await push.dispose();
    token.complete('old-account-token');
    await starting;
    messaging.tokens.add('later-old-token');
    expect(remote.registered, isEmpty);
    expect(messaging.tokens.hasListener, isFalse);
    await messaging.close();
  });

  test(
    'late registration acknowledgement has no disposed status callback',
    () async {
      final entered = Completer<void>();
      final acknowledgement = Completer<void>();
      final messaging = Messaging();
      final remote = Remote()
        ..onRegister = () {
          entered.complete();
          return acknowledgement.future;
        };
      final statuses = <RolePushRegistrationStatus>[];
      final push = registration(messaging, remote, onStatus: statuses.add);
      final starting = push.start();
      await entered.future;
      await push.dispose();
      final afterDisposal = statuses.length;
      acknowledgement.complete();
      await starting;
      expect(statuses, hasLength(afterDisposal));
      expect(push.status, RolePushRegistrationStatus.idle);
      expect(messaging.tokens.hasListener, isFalse);
      await messaging.close();
    },
  );

  test(
    'concurrent retry is single flight and disposed registration stays closed',
    () async {
      final entered = Completer<void>();
      final allowed = Completer<bool>();
      final messaging = Messaging()
        ..permission = () {
          entered.complete();
          return allowed.future;
        };
      final remote = Remote();
      final push = registration(messaging, remote);
      final starting = push.start();
      await entered.future;
      final retry = push.retry();
      allowed.complete(true);
      await Future.wait([starting, retry]);
      expect(messaging.authorizations, 1);
      expect(remote.registered, ['synthetic-token']);
      await push.dispose();
      await push.start();
      await push.retry();
      expect(messaging.authorizations, 1);
      expect(remote.registered, hasLength(1));
      await messaging.close();
    },
  );

  test(
    'old asynchronous lifecycle end cannot detach new registration',
    () async {
      final cancellation = Completer<void>();
      final cancelling = Completer<void>();
      var firstCancelled = 0, secondCancelled = 0, subscriptions = 0;
      final firstTokens = StreamController<String>(
        onCancel: () {
          firstCancelled++;
          cancelling.complete();
          return cancellation.future;
        },
      );
      final secondTokens = StreamController<String>(
        onCancel: () {
          secondCancelled++;
        },
      );
      final messaging = Messaging()
        ..tokenStream = () =>
            subscriptions++ == 0 ? firstTokens.stream : secondTokens.stream;
      final transport = PushTransport();
      final client = ApiClient(
        baseUrl: Uri.parse('https://api.example.test'),
        transport: transport,
        authSession: PushAuth(),
      );
      final lifecycle = RolePushLifecycle(
        role: AppRole.rider,
        messaging: messaging,
      );
      await lifecycle.start(client);
      final ending = lifecycle.end(false);
      await cancelling.future;
      await lifecycle.start(client);
      expect(transport.registered, 2);
      cancellation.complete();
      await ending;
      await lifecycle.end(false);
      expect(firstCancelled, 1);
      expect(secondCancelled, 1);
      await firstTokens.close();
      await secondTokens.close();
      await messaging.close();
    },
  );
}

final class Messaging implements RolePushMessaging {
  final tokens = StreamController<String>.broadcast(sync: true);
  final opened = StreamController<Map<String, String>>.broadcast(sync: true);
  Future<Map<String, String>?> Function() initial = () async => null;
  Future<bool> Function() permission = () async => true;
  Future<String?> Function() readToken = () async => 'synthetic-token';
  Stream<String> Function()? tokenStream;
  int authorizations = 0, tokenReads = 0;
  @override
  Future<bool> authorize() {
    authorizations++;
    return permission();
  }

  @override
  Future<String?> token() {
    tokenReads++;
    return readToken();
  }

  @override
  Stream<String> get tokenRefreshes => tokenStream?.call() ?? tokens.stream;
  @override
  Future<Map<String, String>?> initialInteraction() => initial();
  @override
  Stream<Map<String, String>> get interactions => opened.stream;
  Future<void> close() async {
    await tokens.close();
    await opened.close();
  }
}

final class Remote implements RolePushDeviceRemote {
  final registered = <String>[];
  Future<void> Function()? onRegister;
  @override
  Future<void> register({
    required String token,
    required String platform,
    required String locale,
  }) async {
    registered.add(token);
    await onRegister?.call();
  }

  @override
  Future<void> unregister() async {}
}

final class PushAuth implements ApiAuthSession {
  @override
  Future<String?> accessToken() async => 'synthetic-access-token';
  @override
  Future<bool> refresh() async => false;
}

final class PushTransport implements ApiTransport {
  int registered = 0;
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    registered++;
    return TransportResponse(
      statusCode: 204,
      headers: const {},
      body: Uint8List(0),
    );
  }
}
