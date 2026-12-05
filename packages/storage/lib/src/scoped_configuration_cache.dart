import 'dart:convert';

import 'package:cryptography/dart.dart' show DartSha256;

import 'encrypted_store.dart';

/// A presentation-configuration cache. It is never authority for a command,
/// payment or consent. Tenant/country/origin/requested-language boundaries are
/// part of both the namespace and the authenticated record payload.
final class ScopedConfigurationCache {
  ScopedConfigurationCache({
    required String backendOrigin,
    required String? tenantId,
    required String country,
    required String locale,
    required String platform,
    required String appVersion,
    required EncryptedRecordStore records,
    DateTime Function()? clock,
  }) : _scope = _validatedScope(
         backendOrigin,
         tenantId,
         country,
         locale,
         platform,
         appVersion,
       ),
       _records = records,
       _namespace = namespaceFor(
         backendOrigin,
         tenantId,
         country,
         locale,
         platform,
         appVersion,
       ),
       _clock = clock ?? _now;

  factory ScopedConfigurationCache.platform({
    required String backendOrigin,
    required String? tenantId,
    required String country,
    required String locale,
    required String platform,
    required String appVersion,
  }) {
    final namespace = namespaceFor(
      backendOrigin,
      tenantId,
      country,
      locale,
      platform,
      appVersion,
    );
    return ScopedConfigurationCache(
      backendOrigin: backendOrigin,
      tenantId: tenantId,
      country: country,
      locale: locale,
      platform: platform,
      appVersion: appVersion,
      records: EncryptedRecordStore(
        records: FileBinaryRecordStore(namespace: namespace),
        keyProvider: PlatformCacheKeyProvider(namespace: namespace),
        namespace: namespace,
      ),
    );
  }

  static final _tails = <String, Future<void>>{};
  final String _namespace;
  Future<T> _ordered<T>(Future<T> Function() action) {
    final previous = _tails[_namespace] ?? Future<void>.value();
    final result = previous.then((_) => action());
    _tails[_namespace] = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  final Map<String, Object?> _scope;
  final EncryptedRecordStore _records;
  final DateTime Function() _clock;

  static String namespaceFor(
    String backendOrigin,
    String? tenantId,
    String country,
    String locale,
    String platform,
    String appVersion,
  ) {
    final bytes = utf8.encode(
      jsonEncode(
        _validatedScope(
          backendOrigin,
          tenantId,
          country,
          locale,
          platform,
          appVersion,
        ),
      ),
    );
    final hash = const DartSha256()
        .hashSync(bytes)
        .bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return 'bootstrap.v2.$hash';
  }

  Future<Map<String, Object?>?> read() => _ordered(
    () async =>
        (await _records.get<Map<String, Object?>>('configuration', (value) {
          if (value is! Map<String, Object?> ||
              value.length != 3 ||
              value['schema'] != 1 ||
              jsonEncode(value['scope']) != jsonEncode(_scope) ||
              value['configuration'] is! Map<String, Object?>) {
            throw const FormatException('Configuration cache scope changed.');
          }
          return value['configuration']! as Map<String, Object?>;
        })).value,
  );

  Future<void> write(Map<String, Object?> configuration) => _ordered(() async {
    final now = _clock().toUtc();
    return _records.put(
      'configuration',
      {'schema': 1, 'scope': _scope, 'configuration': configuration},
      expiresAt: now.add(const Duration(hours: 24)),
      staleUntil: now.add(const Duration(days: 7)),
    );
  });
}

Map<String, Object?> _validatedScope(
  String origin,
  String? tenant,
  String country,
  String locale,
  String platform,
  String appVersion,
) {
  final uri = Uri.tryParse(origin);
  if (uri == null ||
      !const {'https', 'http'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      tenant != null &&
          !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:@-]{0,127}$').hasMatch(tenant) ||
      !const {'IN', 'NG'}.contains(country) ||
      !RegExp(r'^[a-z]{2}$').hasMatch(locale) ||
      !const {'ANDROID', 'IOS'}.contains(platform) ||
      !RegExp(r'^[A-Za-z0-9][A-Za-z0-9.+_-]{0,63}$').hasMatch(appVersion)) {
    throw const FormatException('Configuration cache scope is invalid.');
  }
  return {
    'backend_origin': uri.origin,
    'tenant_id': tenant,
    'country': country,
    'requested_locale': locale,
    'platform': platform,
    'app_version': appVersion,
  };
}

DateTime _now() => DateTime.now().toUtc();
