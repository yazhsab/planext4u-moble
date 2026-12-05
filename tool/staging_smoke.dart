import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> arguments) async {
  final baseUrl = _argument(arguments, '--base-url=');
  final allowInsecureLocal =
      _argument(arguments, '--allow-insecure-local=', fallback: 'false') ==
      'true';
  final localCa = _argument(arguments, '--local-ca=');
  final origin = baseUrl == null ? null : Uri.tryParse(baseUrl);
  final loopback = origin?.host == '127.0.0.1' || origin?.host == 'localhost';
  final localFixture = loopback && (allowInsecureLocal || localCa != null);
  final secureOrigin = origin != null && origin.scheme == 'https';
  final permittedLocalOrigin =
      allowInsecureLocal &&
      origin != null &&
      origin.scheme == 'http' &&
      loopback;
  if (origin == null ||
      origin.host.isEmpty ||
      origin.userInfo.isNotEmpty ||
      origin.hasQuery ||
      origin.hasFragment ||
      (origin.path.isNotEmpty && origin.path != '/') ||
      (!secureOrigin && !permittedLocalOrigin) ||
      (localCa != null && (!secureOrigin || !loopback)) ||
      (allowInsecureLocal && !loopback) ||
      (loopback && !localFixture)) {
    stderr.writeln(
      'Usage: dart run tool/staging_smoke.dart '
      '--base-url=https://host [--local-ca=/path/to/loopback-ca.pem]',
    );
    exitCode = 64;
    return;
  }

  final securityContext = localCa == null
      ? null
      : (SecurityContext(withTrustedRoots: true)
          ..setTrustedCertificates(localCa));
  final client = HttpClient(context: securityContext)
    ..connectionTimeout = const Duration(seconds: 8)
    ..idleTimeout = const Duration(seconds: 8)
    ..maxConnectionsPerHost = 2;
  try {
    await _request(
      client,
      origin,
      'GET',
      '/readyz',
      step: 'ready',
      assertion: (body) => body['status'] == 'ok',
    );
    final accessToken = await _authenticate(
      client,
      origin,
      role: 'customer',
      deviceId: 'device-00000000000000000000000000000001',
      localFixture: localFixture,
    );

    await _request(
      client,
      origin,
      'POST',
      '/v1/serviceability/check',
      step: 'location',
      bearerToken: accessToken,
      jsonBody: {
        'latitude': 13.08,
        'longitude': 80.27,
        'accuracy_metres': 12,
        'captured_at': DateTime.now().toUtc().toIso8601String(),
        'purpose': 'LOCATION_SERVICEABILITY',
      },
      assertion: (body) => body['serviceable'] == true,
    );
    await _request(
      client,
      origin,
      'GET',
      '/v1/bootstrap?platform=android&app_version=0.1.0&locale=en',
      step: 'bootstrap',
      bearerToken: accessToken,
      assertion: (body) {
        final flags = body['flags'];
        return flags is Map<String, Object?> &&
            flags['customer_home'] == true &&
            flags['catalog_read'] == true;
      },
    );
    await _request(
      client,
      origin,
      'GET',
      '/v1/home',
      step: 'home',
      bearerToken: accessToken,
      assertion: (body) =>
          body['categories'] is List<Object?> &&
          body['featured_items'] is List<Object?>,
    );
    await _request(
      client,
      origin,
      'GET',
      '/v1/catalog/items?country=IN&limit=20',
      step: 'catalog',
      bearerToken: accessToken,
      assertion: (body) {
        final items = body['items'];
        return items is List<Object?> &&
            items.isNotEmpty &&
            items.every((item) {
              if (item is! Map<String, Object?>) return false;
              final price = item['price'];
              return price is Map<String, Object?> &&
                  price['currency'] == 'INR';
            });
      },
    );
    final vendorToken = await _authenticate(
      client,
      origin,
      role: 'vendor',
      deviceId: 'device-00000000000000000000000000000002',
      localFixture: localFixture,
    );
    await _request(
      client,
      origin,
      'GET',
      '/v1/vendor/application',
      step: 'vendor-application',
      bearerToken: vendorToken,
      assertion: _hasIdentityAndStatus,
    );
    await _request(
      client,
      origin,
      'GET',
      '/v1/vendor/queue?view=active&limit=20',
      step: 'vendor-work',
      bearerToken: vendorToken,
      assertion: _hasItems,
    );
    final riderToken = await _authenticate(
      client,
      origin,
      role: 'rider',
      deviceId: 'device-00000000000000000000000000000003',
      localFixture: localFixture,
    );
    await _request(
      client,
      origin,
      'GET',
      '/v1/rider/profile',
      step: 'rider-profile',
      bearerToken: riderToken,
      assertion: _hasIdentityAndStatus,
    );
    await _request(
      client,
      origin,
      'GET',
      '/v1/rider/offers',
      step: 'rider-offers',
      bearerToken: riderToken,
      assertion: _hasItems,
    );
    stdout.writeln(
      'MOB-P2-XROLE-001 ${localFixture ? 'local fixture' : 'Firebase staging'} readiness passed: customer -> vendor -> rider.',
    );
  } finally {
    client.close(force: true);
  }
}

Future<String> _authenticate(
  HttpClient client,
  Uri origin, {
  required String role,
  required String deviceId,
  required bool localFixture,
}) async {
  final providerToken = localFixture
      ? 'synthetic-$role'
      : await _firebaseIdToken(client, role);
  final authentication = await _request(
    client,
    origin,
    'POST',
    '/v1/auth/exchange',
    step: '$role-login',
    expectedStatus: HttpStatus.created,
    jsonBody: {
      'provider': localFixture ? 'local' : 'firebase',
      'provider_token': providerToken,
      'device_id': deviceId,
      'country': 'IN',
    },
    assertion: (body) {
      final roles = body['roles'];
      return body['identity_id'] is String &&
          roles is List<Object?> &&
          roles.contains(role.toUpperCase());
    },
  );
  final tokens = authentication['tokens'];
  final accessToken = tokens is Map<String, Object?>
      ? tokens['access_token']
      : null;
  if (accessToken is! String ||
      !RegExp(
        r'^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$',
      ).hasMatch(accessToken)) {
    throw FormatException('$role session token contract failed.');
  }
  return accessToken;
}

Future<String> _firebaseIdToken(HttpClient client, String role) async {
  final apiKey = Platform.environment['STAGING_FIREBASE_API_KEY'] ?? '';
  final refreshToken =
      Platform
          .environment['STAGING_${role.toUpperCase()}_FIREBASE_REFRESH_TOKEN'] ??
      '';
  if (!RegExp(r'^[A-Za-z0-9_-]{20,100}$').hasMatch(apiKey) ||
      refreshToken.length < 20 ||
      refreshToken.length > 8192) {
    throw FormatException(
      'Protected Firebase smoke inputs are missing for $role.',
    );
  }
  try {
    final request = await client.postUrl(
      Uri.https('securetoken.googleapis.com', '/v1/token', {'key': apiKey}),
    );
    request
      ..followRedirects = false
      ..headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      )
      ..write(
        Uri(
          queryParameters: {
            'grant_type': 'refresh_token',
            'refresh_token': refreshToken,
          },
        ).query,
      );
    final response = await request.close().timeout(const Duration(seconds: 15));
    final bytes = await _boundedBody(response);
    if (response.statusCode == HttpStatus.ok) {
      final body = jsonDecode(utf8.decode(bytes));
      final token = body is Map<String, Object?> ? body['id_token'] : null;
      if (token is String && token.length >= 20 && token.length <= 8192) {
        return token;
      }
    }
  } catch (_) {
    // Never surface the provider URL, key, token, or response body in CI logs.
  }
  throw FormatException('Firebase could not refresh the $role smoke session.');
}

Future<Map<String, Object?>> _request(
  HttpClient client,
  Uri origin,
  String method,
  String path, {
  required String step,
  required bool Function(Map<String, Object?> body) assertion,
  int expectedStatus = HttpStatus.ok,
  String? bearerToken,
  Map<String, Object?>? jsonBody,
}) async {
  final correlation = 'mobile-staging-$step-001';
  final request = await client.openUrl(method, origin.resolve(path));
  request
    ..followRedirects = false
    ..headers.set(HttpHeaders.acceptHeader, 'application/json')
    ..headers.set('X-Correlation-ID', correlation)
    ..headers.set(
      'traceparent',
      '00-11111111111111111111111111111111-2222222222222222-01',
    );
  if (bearerToken != null) {
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearerToken');
  }
  if (jsonBody != null) {
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(jsonBody));
  }
  final response = await request.close().timeout(const Duration(seconds: 15));
  final bytes = await _boundedBody(response);
  if (response.statusCode != expectedStatus) {
    throw HttpException(
      'Smoke endpoint returned HTTP ${response.statusCode} at $step.',
      uri: origin.resolve(path).replace(query: ''),
    );
  }
  if (response.headers.value('X-Correlation-ID') != correlation) {
    throw FormatException('Correlation contract failed at $step.');
  }
  final decoded = jsonDecode(utf8.decode(bytes));
  if (decoded is! Map<String, Object?> || !assertion(decoded)) {
    throw FormatException('Smoke response contract failed at $step.');
  }
  return decoded;
}

Future<List<int>> _boundedBody(HttpClientResponse response) => response
    .timeout(const Duration(seconds: 15))
    .fold<List<int>>(<int>[], (buffer, chunk) {
      if (buffer.length + chunk.length > 1024 * 1024) {
        throw const FormatException('Smoke response exceeded one MiB.');
      }
      return buffer..addAll(chunk);
    });

bool _hasIdentityAndStatus(Map<String, Object?> body) =>
    body['id'] is String && body['revision'] is int && body['status'] is String;

bool _hasItems(Map<String, Object?> body) => body['items'] is List<Object?>;

String? _argument(List<String> arguments, String prefix, {String? fallback}) =>
    arguments
        .where((value) => value.startsWith(prefix))
        .firstOrNull
        ?.substring(prefix.length) ??
    fallback;
