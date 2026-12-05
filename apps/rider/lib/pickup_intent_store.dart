import 'dart:async';

import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

/// A durable journal for Rider task requests whose outcome may be unknown. A
/// refreshed login can recover its own intents without sharing them with other
/// accounts. Pickup and completion have independent namespaces.
final class EncryptedRiderTaskIntentStore implements RiderTaskIntentStore {
  factory EncryptedRiderTaskIntentStore({
    required String tenantId,
    required String country,
    required String identityId,
    required EncryptedRecordStore Function(String namespace) open,
  }) => _forAction('pickup', tenantId, country, identityId, open);

  static EncryptedRiderTaskIntentStore _forAction(
    String action,
    String tenantId,
    String country,
    String identityId,
    EncryptedRecordStore Function(String namespace) open,
  ) {
    if (!_uuid.hasMatch(tenantId) ||
        !_uuid.hasMatch(identityId) ||
        !const {'IN', 'NG'}.contains(country)) {
      throw const FormatException('Rider task account scope is invalid.');
    }
    final namespace =
        'rider-$action-v1.$tenantId.${country.toLowerCase()}.$identityId';
    return EncryptedRiderTaskIntentStore._(
      namespace,
      '$action-intents',
      open(namespace),
    );
  }

  EncryptedRiderTaskIntentStore._(this._namespace, this._key, this._records);

  factory EncryptedRiderTaskIntentStore.platform({
    required String tenantId,
    required String country,
    required String identityId,
  }) => _forAction('pickup', tenantId, country, identityId, _openPlatform);

  factory EncryptedRiderTaskIntentStore.completionPlatform({
    required String tenantId,
    required String country,
    required String identityId,
  }) => _forAction('completion', tenantId, country, identityId, _openPlatform);

  static EncryptedRecordStore _openPlatform(String namespace) =>
      EncryptedRecordStore(
        records: FileBinaryRecordStore(namespace: namespace),
        keyProvider: PlatformCacheKeyProvider(namespace: namespace),
        namespace: namespace,
        maxPlaintextBytes: 4096,
      );

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  static final _tails = <String, Future<void>>{};
  final String _namespace;
  final String _key;
  final EncryptedRecordStore _records;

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

  Future<List<RiderTaskIntent>> _read() async {
    final result = await _records.get(_key, _decode, retainUnreadable: true);
    return switch (result.freshness) {
      CacheFreshness.missing => const [],
      CacheFreshness.fresh => result.value!,
      _ => throw StateError('Rider task recovery storage is unavailable.'),
    };
  }

  static List<RiderTaskIntent> _decode(Object? value) {
    if (value is! List<Object?> || value.length > RiderTaskIntent.maxPending) {
      throw const FormatException('Rider task recovery record is invalid.');
    }
    final intents = value.map(RiderTaskIntent.fromJson).toList();
    final taskIds = <String>{};
    for (final intent in intents) {
      if (!_uuid.hasMatch(intent.taskId) || !taskIds.add(intent.taskId)) {
        throw const FormatException('Rider task recovery record is invalid.');
      }
    }
    return List.unmodifiable(intents);
  }

  @override
  Future<List<RiderTaskIntent>> pending() => _serial(_read);

  @override
  Future<RiderTaskIntent> save(RiderTaskIntent intent) => _serial(() async {
    if (!_uuid.hasMatch(intent.taskId)) {
      throw const FormatException('Rider task ID is invalid.');
    }
    final intents = await _read();
    for (final pending in intents) {
      if (pending.taskId == intent.taskId) {
        if (pending.revision == intent.revision) return pending;
        throw StateError('A different command for this task is pending.');
      }
    }
    if (intents.length >= RiderTaskIntent.maxPending) {
      throw StateError('Rider task recovery storage is full.');
    }
    await _write([...intents, intent]);
    return intent;
  });

  @override
  Future<bool> remove(RiderTaskIntent intent) => _serial(() async {
    final intents = await _read();
    final index = intents.indexWhere(
      (pending) => pending.taskId == intent.taskId,
    );
    if (index == -1) return true;
    if (!intents[index].matches(intent)) return false;
    if (intents.length == 1) {
      await _records.delete(_key);
    } else {
      await _write(intents.toList()..removeAt(index));
    }
    return true;
  });

  Future<void> _write(Iterable<RiderTaskIntent> intents) {
    final horizon = DateTime.utc(9999);
    return _records.put(
      _key,
      intents.map((intent) => intent.toJson()).toList(),
      expiresAt: horizon,
      staleUntil: horizon,
    );
  }
}

typedef EncryptedRiderPickupIntentStore = EncryptedRiderTaskIntentStore;

/// The old device-wide record had no trustworthy account ownership. Only
/// remove its ciphertext and key, including any interrupted atomic write.
Future<void> retireLegacyRiderOfflineCommands({
  BinaryRecordStore? records,
  CacheKeyProvider? keys,
}) async {
  final legacyRecords =
      records ?? FileBinaryRecordStore(namespace: 'rider-offline-v1');
  final legacyKeys =
      keys ?? PlatformCacheKeyProvider(namespace: 'planext4u.rider.offline.v1');
  await Future.wait<void>([
    Future.sync(() => legacyRecords.delete('commands')),
    Future.sync(legacyKeys.destroy),
  ]);
}
