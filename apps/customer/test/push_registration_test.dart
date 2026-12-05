import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_customer/push_registration.dart';

void main() {
  test('token refresh wins over an older initial token read', () async {
    final messaging = _PushMessaging()..tokenRead = Completer<String?>();
    final remote = _PushRemote();
    final registration = CustomerPushRegistration(
      messaging: messaging,
      remote: remote,
      platform: 'IOS',
      locale: 'en',
      onDeepLink: (_) {},
    );
    final starting = registration.start();
    await Future<void>.delayed(Duration.zero);
    messaging.tokenController.add('new-token');
    await Future<void>.delayed(Duration.zero);
    messaging.tokenRead!.complete('old-token');
    await starting;
    expect(remote.tokens, ['new-token']);
    await registration.dispose();
    await messaging.dispose();
  });
  test(
    'token registration serializes replacements and coalesces newest queued value',
    () async {
      final messaging = _PushMessaging();
      final remote = _PushRemote()
        ..registerResult = Completer<PushDeviceEndpoint>();
      final registration = CustomerPushRegistration(
        messaging: messaging,
        remote: remote,
        platform: 'IOS',
        locale: 'en',
        onDeepLink: (_) {},
      );
      final starting = registration.start();
      await Future<void>.delayed(Duration.zero);
      messaging.tokenController.add('intermediate-token');
      messaging.tokenController.add('newest-token');
      await Future<void>.delayed(Duration.zero);
      expect(remote.tokens, ['fcm_token_initial_00000000000001']);
      final completion = remote.registerResult!;
      remote.registerResult = null;
      completion.complete(
        const PushDeviceEndpoint(
          id: 'old',
          deviceReference: 'old',
          enabled: true,
        ),
      );
      await starting;
      expect(remote.tokens, [
        'fcm_token_initial_00000000000001',
        'newest-token',
      ]);
      await registration.dispose();
      await messaging.dispose();
    },
  );
  for (final boundary in ['initial', 'permission', 'token']) {
    test(
      'disposal fences a delayed $boundary without push or navigation effects',
      () async {
        final messaging = _PushMessaging();
        if (boundary == 'initial') {
          messaging.initialRead = Completer<Map<String, String>?>();
        }
        if (boundary == 'permission') {
          messaging.authorization = Completer<bool>();
        }
        if (boundary == 'token') messaging.tokenRead = Completer<String?>();
        final remote = _PushRemote(),
            links = <Uri>[],
            statuses = <PushRegistrationStatus>[];
        final registration = CustomerPushRegistration(
          messaging: messaging,
          remote: remote,
          platform: 'IOS',
          locale: 'en',
          onDeepLink: links.add,
          onStatusChanged: statuses.add,
        );
        final starting = registration.start();
        await Future<void>.delayed(Duration.zero);
        await registration.dispose();
        final linksBefore = links.length, statusesBefore = statuses.length;
        if (boundary == 'initial') {
          messaging.initialRead!.complete({
            'deep_link': 'https://planext4u.net/app/orders/old',
          });
        }
        if (boundary == 'permission') messaging.authorization!.complete(true);
        if (boundary == 'token') {
          messaging.tokenRead!.complete('old-account-token');
        }
        await starting;
        messaging.tokenController.add('late-old-token');
        messaging.interactionController.add({
          'deep_link': 'https://planext4u.net/app/orders/late',
        });
        await Future<void>.delayed(Duration.zero);
        await registration.retry();
        await registration.start();
        expect(remote.tokens, isEmpty);
        expect(links.length, linksBefore);
        expect(statuses.length, statusesBefore);
        expect(messaging.tokenController.hasListener, isFalse);
        expect(messaging.interactionController.hasListener, isFalse);
        await messaging.dispose();
      },
    );
  }
  test(
    'late registration acknowledgment cannot notify after disposal',
    () async {
      final messaging = _PushMessaging();
      final remote = _PushRemote()
        ..registerResult = Completer<PushDeviceEndpoint>();
      final statuses = <PushRegistrationStatus>[];
      final registration = CustomerPushRegistration(
        messaging: messaging,
        remote: remote,
        platform: 'IOS',
        locale: 'en',
        onDeepLink: (_) {},
        onStatusChanged: statuses.add,
      );
      final starting = registration.start();
      await Future<void>.delayed(Duration.zero);
      expect(remote.tokens, hasLength(1));
      await registration.dispose();
      final count = statuses.length;
      remote.registerResult!.complete(
        const PushDeviceEndpoint(
          id: 'old',
          deviceReference: 'old',
          enabled: true,
        ),
      );
      await starting;
      expect(statuses.length, count);
      expect(statuses, isNot(contains(PushRegistrationStatus.registered)));
      await messaging.dispose();
    },
  );
  test(
    'concurrent explicit retries share one permission and token request',
    () async {
      final messaging = _PushMessaging()..authorization = Completer<bool>();
      final remote = _PushRemote();
      final registration = CustomerPushRegistration(
        messaging: messaging,
        remote: remote,
        platform: 'IOS',
        locale: 'en',
        onDeepLink: (_) {},
      );
      final first = registration.start();
      await Future<void>.delayed(Duration.zero);
      final retries = [registration.retry(), registration.retry()];
      expect(messaging.authorizationReads, 1);
      messaging.authorization!.complete(true);
      await Future.wait([first, ...retries]);
      expect(messaging.tokenReads, 1);
      expect(remote.tokens, hasLength(1));
      await registration.dispose();
      await messaging.dispose();
    },
  );
  test('registers, rotates token, deep-links safely and unregisters', () async {
    final messaging = _PushMessaging();
    final remote = _PushRemote();
    final links = <Uri>[];
    final registration = CustomerPushRegistration(
      messaging: messaging,
      remote: remote,
      platform: 'ANDROID',
      locale: 'en',
      onDeepLink: links.add,
    );

    await registration.start();
    expect(remote.tokens, ['fcm_token_initial_00000000000001']);
    expect(links.single.path, '/app/orders/order-001');
    expect(registration.status, PushRegistrationStatus.registered);

    messaging.tokenController.add('fcm_token_rotated_0000000000001');
    messaging.interactionController.add({
      'deep_link': 'https://attacker.example/app/orders/order-002',
    });
    messaging.interactionController.add({
      'deep_link': 'https://planext4u.net/app/orders/order-002',
    });
    await Future<void>.delayed(Duration.zero);
    expect(remote.tokens, [
      'fcm_token_initial_00000000000001',
      'fcm_token_rotated_0000000000001',
    ]);
    expect(links.map((value) => value.path), [
      '/app/orders/order-001',
      '/app/orders/order-002',
    ]);

    await registration.dispose(unregister: true);
    expect(remote.unregistered, isTrue);
    await messaging.dispose();
  });

  test('denied permission does not upload a provider token', () async {
    final messaging = _PushMessaging()..authorized = false;
    final remote = _PushRemote();
    final registration = CustomerPushRegistration(
      messaging: messaging,
      remote: remote,
      platform: 'IOS',
      locale: 'en',
      onDeepLink: (_) {},
    );
    await registration.start();
    expect(remote.tokens, isEmpty);
    expect(registration.status, PushRegistrationStatus.denied);
    await registration.dispose();
    await messaging.dispose();
  });

  test('provider and API failures never break customer startup', () async {
    final messaging = _PushMessaging();
    final remote = _PushRemote()..fail = true;
    final registration = CustomerPushRegistration(
      messaging: messaging,
      remote: remote,
      platform: 'ANDROID',
      locale: 'en',
      onDeepLink: (_) {},
    );

    await expectLater(registration.start(), completes);
    expect(registration.status, PushRegistrationStatus.unavailable);
    remote.fail = false;
    await registration.retry();
    expect(registration.status, PushRegistrationStatus.registered);
    expect(remote.tokens, ['fcm_token_initial_00000000000001']);
    messaging.tokenController.add('fcm_token_rotated_0000000000001');
    await Future<void>.delayed(Duration.zero);
    await expectLater(registration.dispose(unregister: true), completes);
    await messaging.dispose();
  });

  test('uses exact staging host and custom-scheme allowlists', () async {
    final messaging = _PushMessaging()..initial = null;
    final remote = _PushRemote();
    final links = <Uri>[];
    final registration = CustomerPushRegistration(
      messaging: messaging,
      remote: remote,
      platform: 'ANDROID',
      locale: 'en',
      allowedHost: 'staging.planext4u.net',
      allowedScheme: 'planext4u-customer-staging',
      onDeepLink: links.add,
    );
    await registration.start();
    messaging.interactionController.add({
      'deep_link': 'https://evilplanext4u.net/app/orders/order-001',
    });
    messaging.interactionController.add({
      'deep_link':
          'planext4u-customer-staging-evil://open/app/orders/order-001',
    });
    messaging.interactionController.add({
      'deep_link': 'https://staging.planext4u.net/app/orders/order-001',
    });
    messaging.interactionController.add({
      'deep_link': 'planext4u-customer-staging://open/app/orders/order-002',
    });
    await Future<void>.delayed(Duration.zero);
    expect(links, hasLength(2));
    expect(links.first.host, 'staging.planext4u.net');
    expect(links.last.scheme, 'planext4u-customer-staging');
    await registration.dispose();
    await messaging.dispose();
  });
}

final class _PushMessaging implements PushMessaging {
  final tokenController = StreamController<String>.broadcast();
  final interactionController =
      StreamController<Map<String, String>>.broadcast();
  bool authorized = true;
  Completer<bool>? authorization;
  Completer<String?>? tokenRead;
  Completer<Map<String, String>?>? initialRead;
  int authorizationReads = 0, tokenReads = 0;
  Map<String, String>? initial = const {
    'deep_link': 'https://planext4u.net/app/orders/order-001',
  };

  @override
  Future<bool> authorize() async {
    authorizationReads++;
    return authorization == null ? authorized : await authorization!.future;
  }

  @override
  Future<String?> token() async {
    tokenReads++;
    return tokenRead == null
        ? 'fcm_token_initial_00000000000001'
        : await tokenRead!.future;
  }

  @override
  Stream<String> get tokenRefreshes => tokenController.stream;
  @override
  Future<Map<String, String>?> initialInteraction() async =>
      initialRead == null ? initial : await initialRead!.future;
  @override
  Stream<Map<String, String>> get interactions => interactionController.stream;

  Future<void> dispose() async {
    await tokenController.close();
    await interactionController.close();
  }
}

final class _PushRemote implements PushDeviceRemote {
  final tokens = <String>[];
  bool unregistered = false;
  Completer<PushDeviceEndpoint>? registerResult;
  bool fail = false;

  @override
  Future<PushDeviceEndpoint> register({
    required String token,
    required String platform,
    required String locale,
  }) async {
    if (fail) throw StateError('notification dependency unavailable');
    tokens.add(token);
    if (registerResult != null) return registerResult!.future;
    return const PushDeviceEndpoint(
      id: 'device-endpoint-001',
      deviceReference: 'device-reference-001',
      enabled: true,
    );
  }

  @override
  Future<void> unregister() async {
    if (fail) throw StateError('notification dependency unavailable');
    unregistered = true;
  }
}
