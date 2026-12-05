import 'dart:async';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

abstract interface class PushMessaging {
  Future<bool> authorize();
  Future<String?> token();
  Stream<String> get tokenRefreshes;
  Future<Map<String, String>?> initialInteraction();
  Stream<Map<String, String>> get interactions;
}

final class FirebasePushMessaging implements PushMessaging {
  FirebasePushMessaging(this._messaging);
  final FirebaseMessaging _messaging;

  @override
  Future<bool> authorize() async {
    final settings = await _messaging.requestPermission(provisional: true);
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> token() async {
    if (Platform.isIOS && await _messaging.getAPNSToken() == null) return null;
    return _messaging.getToken();
  }

  @override
  Stream<String> get tokenRefreshes => _messaging.onTokenRefresh;

  @override
  Future<Map<String, String>?> initialInteraction() async =>
      _stringData((await _messaging.getInitialMessage())?.data);

  @override
  Stream<Map<String, String>> get interactions => FirebaseMessaging
      .onMessageOpenedApp
      .map((message) => _stringData(message.data) ?? const <String, String>{});
}

final class PushDeviceEndpoint {
  const PushDeviceEndpoint({
    required this.id,
    required this.deviceReference,
    required this.enabled,
  });
  factory PushDeviceEndpoint.fromJson(Object? value) {
    if (value is! Map<String, Object?> || value.containsKey('token')) {
      throw const FormatException('Push device response is invalid.');
    }
    final id = value['id'];
    final reference = value['device_reference'];
    final enabled = value['enabled'];
    if (id is! String ||
        id.isEmpty ||
        reference is! String ||
        reference.isEmpty ||
        enabled is! bool) {
      throw const FormatException('Push device response is invalid.');
    }
    return PushDeviceEndpoint(
      id: id,
      deviceReference: reference,
      enabled: enabled,
    );
  }
  final String id;
  final String deviceReference;
  final bool enabled;
}

abstract interface class PushDeviceRemote {
  Future<PushDeviceEndpoint> register({
    required String token,
    required String platform,
    required String locale,
  });
  Future<void> unregister();
}

final class PushDeviceApi implements PushDeviceRemote {
  const PushDeviceApi(this._client);
  final ApiClient _client;

  @override
  Future<PushDeviceEndpoint> register({
    required String token,
    required String platform,
    required String locale,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'notification.register_current_device',
      method: 'PUT',
      path: '/v1/notifications/devices/current',
      body: {'platform': platform, 'locale': locale, 'token': token},
    ),
    PushDeviceEndpoint.fromJson,
  )).value;

  @override
  Future<void> unregister() async {
    await _client.send(
      ApiRequest.command(
        operation: 'notification.unregister_current_device',
        method: 'DELETE',
        path: '/v1/notifications/devices/current',
        body: null,
      ),
      (_) {},
    );
  }
}

enum PushRegistrationStatus {
  idle,
  requestingPermission,
  denied,
  registering,
  registered,
  unavailable,
}

final class CustomerPushRegistration {
  CustomerPushRegistration({
    required PushMessaging messaging,
    required PushDeviceRemote remote,
    required String platform,
    required String locale,
    required void Function(Uri) onDeepLink,
    this.allowedHost = 'planext4u.net',
    this.allowedScheme = 'planext4u-customer',
    this.onStatusChanged,
  }) : _messaging = messaging,
       _remote = remote,
       _platform = platform,
       _locale = locale,
       _onDeepLink = onDeepLink;

  final PushMessaging _messaging;
  final PushDeviceRemote _remote;
  final String _platform;
  final String _locale;
  final void Function(Uri) _onDeepLink;
  final String allowedHost;
  final String allowedScheme;
  final void Function(PushRegistrationStatus status)? onStatusChanged;
  StreamSubscription<String>? _tokens;
  StreamSubscription<Map<String, String>>? _interactions;
  bool _started = false;
  bool _disposed = false, _unregisterRequested = false;
  int _generation = 0;
  Future<void>? _retryInFlight, _disposeInFlight;
  bool _authorized = false;
  bool _initialInteractionHandled = false;
  String? _lastToken, _queuedToken, _sendingToken, _registeredToken;
  int _tokenRevision = 0;
  Future<void>? _registrationInFlight;
  PushRegistrationStatus _status = PushRegistrationStatus.idle;

  PushRegistrationStatus get status => _status;

  bool _current(int generation) =>
      !_disposed && _started && generation == _generation;

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    ++_generation;
    _interactions = _messaging.interactions.listen(
      _handleInteraction,
      onError: (_) {},
    );
    await retry();
  }

  Future<void> retry() async {
    if (_disposed) return;
    if (!_started) return start();
    final pending = _retryInFlight;
    if (pending != null) return pending;
    final operation = _retry(_generation);
    _retryInFlight = operation;
    try {
      await operation;
    } finally {
      if (identical(_retryInFlight, operation)) _retryInFlight = null;
    }
  }

  Future<void> _retry(int generation) async {
    try {
      if (!_initialInteractionHandled) {
        _initialInteractionHandled = true;
        final interaction = await _messaging.initialInteraction();
        if (!_current(generation)) return;
        _handleInteraction(interaction);
      }
      if (!_current(generation)) return;
      if (!_authorized) {
        _setStatus(PushRegistrationStatus.requestingPermission);
        final authorized = await _messaging.authorize();
        if (!_current(generation)) return;
        _authorized = authorized;
      }
      if (!_authorized) {
        _setStatus(PushRegistrationStatus.denied);
        return;
      }
      _tokens ??= _messaging.tokenRefreshes.listen(
        (value) {
          if (!_current(generation)) return;
          ++_tokenRevision;
          _lastToken = value;
          unawaited(_registerSafely(value, generation));
        },
        onError: (_) {
          if (_current(generation)) {
            _setStatus(PushRegistrationStatus.unavailable);
          }
        },
      );
      final tokenRevision = _tokenRevision;
      final read = _lastToken ?? await _messaging.token();
      if (!_current(generation)) return;
      final current = tokenRevision == _tokenRevision ? read : _lastToken;
      if (current == null || current.isEmpty) {
        _setStatus(PushRegistrationStatus.unavailable);
        return;
      }
      _lastToken = current;
      await _registerSafely(current, generation);
    } catch (_) {
      if (_current(generation)) _setStatus(PushRegistrationStatus.unavailable);
    }
  }

  Future<void> _registerSafely(String token, int generation) async {
    if (!_current(generation)) return;
    if (_sendingToken == token) return _registrationInFlight;
    if (_registeredToken == token && _registrationInFlight == null) return;
    _queuedToken = token;
    final pending = _registrationInFlight;
    if (pending != null) return pending;
    final operation = _drainRegistrations(generation);
    _registrationInFlight = operation;
    try {
      await operation;
    } finally {
      if (identical(_registrationInFlight, operation)) {
        _registrationInFlight = null;
      }
    }
  }

  Future<void> _drainRegistrations(int generation) async {
    // Serialize device replacement: a late response for an older token cannot
    // commit after the latest token's request and restore the older endpoint.
    while (_current(generation) && _queuedToken != null) {
      final token = _queuedToken!;
      _queuedToken = null;
      _sendingToken = token;
      _setStatus(PushRegistrationStatus.registering);
      try {
        await _remote.register(
          token: token,
          platform: _platform,
          locale: _locale,
        );
        if (_current(generation)) {
          _registeredToken = token;
          _setStatus(PushRegistrationStatus.registered);
        }
      } catch (_) {
        if (_current(generation)) {
          _setStatus(PushRegistrationStatus.unavailable);
        }
      } finally {
        _sendingToken = null;
      }
    }
  }

  void _setStatus(PushRegistrationStatus value) {
    if (_disposed || _status == value) return;
    _status = value;
    onStatusChanged?.call(value);
  }

  void _handleInteraction(Map<String, String>? data) {
    if (_disposed || !_started) return;
    final raw = data?['deep_link'];
    if (raw == null) return;
    final uri = Uri.tryParse(raw);
    if (uri == null || CustomerDeepLink.parse(uri) == null) return;
    if (uri.isAbsolute &&
        !((uri.scheme == 'https' &&
                uri.host.toLowerCase() == allowedHost.toLowerCase()) ||
            uri.scheme == allowedScheme)) {
      return;
    }
    _onDeepLink(uri);
  }

  Future<void> _close() async {
    // Invalidate before the first cancellation await: old permission, token and
    // initial-message callbacks can never attach another subscription or navigate.
    _disposed = true;
    _started = false;
    ++_generation;
    final tokens = _tokens, interactions = _interactions;
    _tokens = null;
    _interactions = null;
    _authorized = false;
    _lastToken = null;
    _queuedToken = null;
    _registeredToken = null;
    await Future.wait([
      if (tokens != null) tokens.cancel(),
      if (interactions != null) interactions.cancel(),
    ]);
  }

  Future<void> dispose({bool unregister = false}) async {
    await (_disposeInFlight ??= _close());
    if (unregister && !_unregisterRequested) {
      _unregisterRequested = true;
      try {
        await _remote.unregister();
      } catch (_) {
        /* Server session revocation remains authoritative. */
      }
    }
  }
}

Map<String, String>? _stringData(Map<String, dynamic>? value) {
  if (value == null) return null;
  return {
    for (final entry in value.entries)
      if (entry.value is String) entry.key: entry.value! as String,
  };
}
