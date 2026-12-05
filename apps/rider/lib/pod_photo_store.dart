import 'dart:async';

import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

/// Stores only the opaque asset ID, with the account and task authenticated
/// by the storage namespace and record key.
final class EncryptedRiderPodPhotoJournal implements RiderPodPhotoJournal {
  factory EncryptedRiderPodPhotoJournal({
    required String tenantId,
    required String country,
    required String identityId,
    required EncryptedRecordStore Function(String namespace) open,
  }) {
    _checkId(tenantId);
    _checkId(identityId);
    if (!const {'IN', 'NG'}.contains(country)) {
      throw const FormatException('Rider photo account scope is invalid.');
    }
    final namespace =
        'rider-pod-photo-v1.$tenantId.${country.toLowerCase()}.$identityId';
    return EncryptedRiderPodPhotoJournal._(namespace, open(namespace));
  }

  factory EncryptedRiderPodPhotoJournal.platform({
    required String tenantId,
    required String country,
    required String identityId,
  }) => EncryptedRiderPodPhotoJournal(
    tenantId: tenantId,
    country: country,
    identityId: identityId,
    open: (namespace) => EncryptedRecordStore(
      records: FileBinaryRecordStore(namespace: namespace),
      keyProvider: PlatformCacheKeyProvider(namespace: namespace),
      namespace: namespace,
      maxPlaintextBytes: 1024,
    ),
  );

  EncryptedRiderPodPhotoJournal._(this._namespace, this._records);

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  static final _tails = <String, Future<void>>{};
  final String _namespace;
  final EncryptedRecordStore _records;

  static String _checkId(String value) {
    if (!_uuid.hasMatch(value)) {
      throw const FormatException('Rider photo reference is invalid.');
    }
    return value;
  }

  Future<T> _serial<T>(String taskId, Future<T> Function() operation) {
    final scope = '$_namespace.${_checkId(taskId)}';
    final next = (_tails[scope] ?? Future<void>.value()).then(
      (_) => operation(),
    );
    final tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _tails[scope] = tail;
    unawaited(
      tail.whenComplete(() {
        if (identical(_tails[scope], tail)) _tails.remove(scope);
      }),
    );
    return next;
  }

  String _recordKey(String taskId) => 'task.$taskId';

  Future<String?> _read(String taskId) async {
    final cached = await _records.get<String>(_recordKey(taskId), (value) {
      if (value is! String) {
        throw const FormatException('Rider photo recovery record is invalid.');
      }
      return _checkId(value);
    }, retainUnreadable: true);
    return switch (cached.freshness) {
      CacheFreshness.missing => null,
      CacheFreshness.fresh => cached.value!,
      _ => throw StateError('Rider photo recovery storage is unavailable.'),
    };
  }

  @override
  Future<String?> read(String taskId) => _serial(taskId, () => _read(taskId));

  @override
  Future<void> remember(String taskId, String assetId) =>
      _serial(taskId, () async {
        _checkId(assetId);
        final existing = await _read(taskId);
        if (existing == assetId) return;
        if (existing != null) {
          throw StateError('A photo is already saved for this delivery.');
        }
        final horizon = DateTime.utc(9999);
        await _records.put(
          _recordKey(taskId),
          assetId,
          expiresAt: horizon,
          staleUntil: horizon,
        );
      });

  @override
  Future<void> discard(String taskId, String assetId) =>
      _serial(taskId, () async {
        _checkId(assetId);
        if (await _read(taskId) == assetId) {
          await _records.delete(_recordKey(taskId));
        }
      });
}
