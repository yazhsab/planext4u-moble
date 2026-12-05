import 'dart:async';

import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

/// Keeps one pending command for the exact authenticated account. The
/// account scope deliberately excludes the login session and survives logout
/// and app restart. Coordinates and credentials are never part of the record.
final class EncryptedRiderEndDutyIntentStore
    implements RiderEndDutyIntentStore {
  factory EncryptedRiderEndDutyIntentStore({
    required String tenantId,
    required String country,
    required String identityId,
    required EncryptedRecordStore Function(String namespace) open,
  }) {
    final namespace = _scope(tenantId, country, identityId);
    return EncryptedRiderEndDutyIntentStore._(namespace, open(namespace));
  }

  EncryptedRiderEndDutyIntentStore._(this._namespace, this._records);

  factory EncryptedRiderEndDutyIntentStore.platform({
    required String tenantId,
    required String country,
    required String identityId,
  }) => EncryptedRiderEndDutyIntentStore(
    tenantId: tenantId,
    country: country,
    identityId: identityId,
    open: (namespace) => EncryptedRecordStore(
      records: FileBinaryRecordStore(namespace: namespace),
      keyProvider: PlatformCacheKeyProvider(namespace: namespace),
      namespace: namespace,
      maxPlaintextBytes: 256,
    ),
  );

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  static const _key = 'end-intent';
  static final _tails = <String, Future<void>>{};
  final String _namespace;
  final EncryptedRecordStore _records;

  static String _scope(String tenantId, String country, String identityId) {
    if (!_uuid.hasMatch(tenantId) ||
        !_uuid.hasMatch(identityId) ||
        !const {'IN', 'NG'}.contains(country)) {
      throw const FormatException('Rider end-duty account scope is invalid.');
    }
    return 'rider-duty-end-v1.$tenantId.${country.toLowerCase()}.$identityId';
  }

  Future<T> _serial<T>(Future<T> Function() operation) {
    final next = (_tails[_namespace] ?? Future<void>.value()).then(
      (_) => operation(),
    );
    final tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _tails[_namespace] = tail;
    unawaited(
      tail.whenComplete(() {
        if (identical(_tails[_namespace], tail)) _tails.remove(_namespace);
      }),
    );
    return next;
  }

  Future<RiderEndDutyIntent?> _read() async {
    final result = await _records.get(
      _key,
      RiderEndDutyIntent.fromJson,
      retainUnreadable: true,
    );
    return switch (result.freshness) {
      CacheFreshness.missing => null,
      CacheFreshness.fresh when _uuid.hasMatch(result.value!.dutyId) =>
        result.value,
      _ => throw StateError('End-duty recovery storage is unavailable.'),
    };
  }

  @override
  Future<RiderEndDutyIntent?> read() => _serial(_read);

  @override
  Future<void> save(RiderEndDutyIntent intent) => _serial(() async {
    if (!_uuid.hasMatch(intent.dutyId)) {
      throw const FormatException('Duty ID is invalid.');
    }
    final pending = await _read();
    if (pending?.matches(intent) == true) return;
    if (pending != null &&
        (pending.dutyId != intent.dutyId ||
            pending.revision > intent.revision)) {
      throw StateError('A different end-duty command is pending.');
    }
    // This is a journal, so only confirmed server authority may remove it.
    final horizon = DateTime.utc(9999);
    await _records.put(
      _key,
      intent.toJson(),
      expiresAt: horizon,
      staleUntil: horizon,
    );
  });

  @override
  Future<bool> remove(RiderEndDutyIntent intent) => _serial(() async {
    final pending = await _read();
    if (pending == null) return true;
    if (!pending.matches(intent)) return false;
    await _records.delete(_key);
    return true;
  });
}
