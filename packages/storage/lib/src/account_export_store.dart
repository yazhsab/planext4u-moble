import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart' show DartSha256;
import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'encrypted_store.dart';

final class AccountExportCommand {
  AccountExportCommand({required this.key, this.jobId}) {
    if (!IdempotencyKey.isValid(key) ||
        jobId != null && !_uuid.hasMatch(jobId!)) {
      throw const FormatException('Export request is invalid.');
    }
  }
  final String key;
  final String? jobId;
  bool sameAs(AccountExportCommand other) =>
      key == other.key && jobId == other.jobId;
  Map<String, Object?> toJson() => {'key': key, 'job_id': jobId};
  factory AccountExportCommand.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value.length != 2 ||
        !value.containsKey('job_id') ||
        value['key'] is! String ||
        value['job_id'] != null && value['job_id'] is! String) {
      throw const FormatException('Export request is unreadable.');
    }
    return AccountExportCommand(
      key: value['key']! as String,
      jobId: value['job_id'] as String?,
    );
  }
}

final class AccountExportStorageUnavailable implements Exception {
  const AccountExportStorageUnavailable();
  @override
  String toString() => 'Export recovery storage is unavailable.';
}

final class AccountExportIntegrityFailure implements Exception {
  const AccountExportIntegrityFailure();
  @override
  String toString() => 'The complete export could not be verified.';
}

/// One account-owned, verified ZIP cache, separate from its durable command
/// journal. Cache chunks never contain plaintext files and are committed only
/// by a final authenticated manifest. Completed user-saved files are outside
/// this cache and are never removed by this store.
final class ScopedAccountExportStore {
  ScopedAccountExportStore({
    required this.tenantId,
    required this.country,
    required this.identityId,
    required EncryptedRecordStore journal,
    required EncryptedRecordStore cache,
    required bool Function() isScopeActive,
    DateTime Function()? clock,
  }) : _journal = journal,
       _cache = cache,
       _active = isScopeActive,
       _clock = clock ?? _now,
       _namespace = namespaceFor(tenantId, country, identityId);

  factory ScopedAccountExportStore.platform({
    required String tenantId,
    required String country,
    required String identityId,
    required bool Function() isScopeActive,
  }) {
    final ns = namespaceFor(tenantId, country, identityId);
    EncryptedRecordStore records(String purpose, int max) {
      final name = '$ns.$purpose';
      return EncryptedRecordStore(
        records: FileBinaryRecordStore(namespace: name),
        keyProvider: PlatformCacheKeyProvider(namespace: name),
        namespace: name,
        maxPlaintextBytes: max,
      );
    }

    return ScopedAccountExportStore(
      tenantId: tenantId,
      country: country,
      identityId: identityId,
      journal: records('commands', 64 << 10),
      cache: records('cache', 2 << 20),
      isScopeActive: isScopeActive,
    );
  }

  static const maxArchiveBytes = 32 << 20;
  static const chunkBytes = 1 << 20;
  static const _journalKey = 'request';
  static const _manifestKey = 'manifest';
  static final _tails = <String, Future<void>>{};
  final String tenantId, country, identityId, _namespace;
  final EncryptedRecordStore _journal, _cache;
  final bool Function() _active;
  final DateTime Function() _clock;
  bool _closed = false, _cachePrepared = false;
  Future<void>? _closing;

  static String namespaceFor(String tenant, String country, String identity) {
    final identifier = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:@-]{0,127}$');
    if (!identifier.hasMatch(tenant) ||
        !identifier.hasMatch(identity) ||
        !const {'IN', 'NG'}.contains(country)) {
      throw const FormatException('Export account scope is invalid.');
    }
    // Identity keys are opaque and case-sensitive. Hash their exact scoped
    // tuple instead of normalizing or exposing them in filesystem names.
    final bytes = const DartSha256()
        .hashSync(
          utf8.encode(
            jsonEncode(['account-export-v1', tenant, country, identity]),
          ),
        )
        .bytes;
    final hash = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'account.export.v1.$hash';
  }

  Map<String, Object?> get _scope => {
    'tenant_id': tenantId,
    'country': country,
    'identity_id': identityId,
  };
  void _check() {
    var active = false;
    try {
      active = !_closed && _active();
    } catch (_) {}
    if (!active) {
      throw const ApiAuthenticationFailure(
        code: 'SESSION_CHANGED',
        message: 'Your session changed. Sign in again to continue.',
        correlationId: 'account-export',
      );
    }
  }

  Future<T> _ordered<T>(
    Future<T> Function() operation, {
    bool cleanup = false,
  }) {
    final next = (_tails[_namespace] ?? Future<void>.value()).then((_) {
      if (!cleanup) _check();
      return operation();
    });
    final tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _tails[_namespace] = tail;
    unawaited(
      tail.whenComplete(() {
        if (identical(_tails[_namespace], tail)) _tails.remove(_namespace);
      }),
    );
    return next;
  }

  Future<Map<String, Object?>> _readJournal() async {
    final result = await _journal.get<Map<String, Object?>>(_journalKey, (
      value,
    ) {
      if (value is! Map<String, Object?> ||
          value.length != 7 ||
          !value.containsKey('pending') ||
          !value.containsKey('last_key') ||
          !value.containsKey('last_job_id') ||
          value['schema'] != 1 ||
          value['tenant_id'] != tenantId ||
          value['country'] != country ||
          value['identity_id'] != identityId ||
          value['last_key'] != null &&
              (value['last_key'] is! String ||
                  !IdempotencyKey.isValid(value['last_key']! as String)) ||
          (value['last_key'] == null) != (value['last_job_id'] == null) ||
          value['last_job_id'] != null &&
              (value['last_job_id'] is! String ||
                  !_uuid.hasMatch(value['last_job_id']! as String))) {
        throw const FormatException('Export request scope changed.');
      }
      if (value['pending'] != null) {
        AccountExportCommand.fromJson(value['pending']);
      }
      return value;
    }, retainUnreadable: true);
    _check();
    if (result.freshness == CacheFreshness.missing) {
      return {
        'schema': 1,
        ..._scope,
        'pending': null,
        'last_job_id': null,
        'last_key': null,
      };
    }
    if (result.freshness != CacheFreshness.fresh || result.value == null) {
      throw const AccountExportStorageUnavailable();
    }
    return result.value!;
  }

  Future<void> _putJournal(Map<String, Object?> value) async {
    _check();
    await _journal.put(
      _journalKey,
      value,
      expiresAt: DateTime.utc(9999),
      staleUntil: DateTime.utc(9999),
    );
    _check();
  }

  Future<AccountExportCommand?> readCommand() => _ordered(() async {
    final value = await _readJournal();
    return value['pending'] == null
        ? null
        : AccountExportCommand.fromJson(value['pending']);
  });
  Future<String?> lastJobId() =>
      _ordered(() async => (await _readJournal())['last_job_id'] as String?);
  Future<void> saveCommand(AccountExportCommand command) => _ordered(() async {
    final value = await _readJournal();
    if (value['pending'] != null &&
        !AccountExportCommand.fromJson(value['pending']).sameAs(command)) {
      throw const AccountExportStorageUnavailable();
    }
    await _putJournal({...value, 'pending': command.toJson()});
  });
  Future<void> acknowledgeCommand(AccountExportCommand command, String jobId) =>
      _ordered(() async {
        if (!_uuid.hasMatch(jobId) ||
            command.jobId != null && command.jobId != jobId) {
          throw const AccountExportStorageUnavailable();
        }
        final value = await _readJournal();
        if (value['pending'] == null) {
          if (value['last_job_id'] != jobId ||
              value['last_key'] != command.key) {
            throw const AccountExportStorageUnavailable();
          }
          return;
        }
        if (!AccountExportCommand.fromJson(value['pending']).sameAs(command)) {
          throw const AccountExportStorageUnavailable();
        }
        await _putJournal({
          ...value,
          'pending': null,
          'last_job_id': jobId,
          'last_key': command.key,
        });
      });

  Future<_Archive?> _manifest() async {
    final result = await _cache.get<_Archive>(
      _manifestKey,
      (value) => _Archive.decode(value, _scope),
    );
    _check();
    return result.freshness == CacheFreshness.fresh ? result.value : null;
  }

  Future<void> _prepareCache() async {
    if (_cachePrepared) return;
    if (await _manifest() == null) {
      // A crash before manifest commit leaves no complete archive. Remove only
      // this account's encrypted cache/chunks, never its unknown request journal.
      await _cache.purge(destroyKey: true);
      _check();
    }
    _cachePrepared = true;
  }

  Future<bool> hasArchive({
    required String jobId,
    required String sha256,
    required int byteLength,
  }) => _ordered(() async {
    await _prepareCache();
    final meta = await _manifest();
    if (meta == null) {
      await _cache.purge(destroyKey: true);
      _check();
      _cachePrepared = false;
      return false;
    }
    return meta.jobId == jobId &&
        meta.sha256 == sha256 &&
        meta.byteLength == byteLength;
  });
  Future<void> writeArchive({
    required String jobId,
    required String sha256,
    required int byteLength,
    required DateTime expiresAt,
    required Uint8List bytes,
  }) {
    _check();
    _validateArtifact(jobId, sha256, byteLength, expiresAt);
    if (bytes.length != byteLength) throw const AccountExportIntegrityFailure();
    final owned = Uint8List.fromList(bytes);
    return _ordered(() async {
      _validateArtifact(jobId, sha256, byteLength, expiresAt);
      if (await _digest(owned) != sha256) {
        throw const AccountExportIntegrityFailure();
      }
      _check();
      // At most one bounded ZIP is cached. A new explicit download replaces
      // only the app-private cache; exported user files remain untouched.
      await _cache.purge(destroyKey: true);
      _cachePrepared = true;
      _check();
      final count = (byteLength + chunkBytes - 1) ~/ chunkBytes;
      try {
        for (var i = 0; i < count; i++) {
          _check();
          _validateArtifact(jobId, sha256, byteLength, expiresAt);
          final start = i * chunkBytes,
              end = start + chunkBytes < byteLength
                  ? start + chunkBytes
                  : byteLength;
          await _cache.put(
            'chunk.$i',
            {
              'schema': 1,
              ..._scope,
              'job_id': jobId,
              'index': i,
              'sha256': sha256,
              'bytes': base64Encode(owned.sublist(start, end)),
            },
            expiresAt: expiresAt,
            staleUntil: expiresAt,
          );
          _check();
        }
        _validateArtifact(jobId, sha256, byteLength, expiresAt);
        await _cache.put(
          _manifestKey,
          {
            'schema': 1,
            ..._scope,
            'job_id': jobId,
            'sha256': sha256,
            'byte_length': byteLength,
            'chunks': count,
            'expires_at': expiresAt.toIso8601String(),
          },
          expiresAt: expiresAt,
          staleUntil: expiresAt,
        );
        _check();
      } catch (_) {
        await _cache.purge(destroyKey: true);
        _cachePrepared = false;
        rethrow;
      }
    });
  }

  Future<Uint8List?> readArchive({
    required String jobId,
    required String sha256,
    required int byteLength,
  }) => _ordered(() async {
    await _prepareCache();
    final meta = await _manifest();
    if (meta == null) {
      await _cache.purge(destroyKey: true);
      _check();
      _cachePrepared = false;
      return null;
    }
    if (meta.jobId != jobId ||
        meta.sha256 != sha256 ||
        meta.byteLength != byteLength) {
      return null;
    }
    try {
      _validateArtifact(jobId, sha256, byteLength, meta.expiresAt);
      final bytes = BytesBuilder(copy: false);
      for (var i = 0; i < meta.chunks; i++) {
        final result = await _cache.get<Uint8List>('chunk.$i', (value) {
          if (value is! Map<String, Object?> ||
              value.length != 8 ||
              value['schema'] != 1 ||
              value['tenant_id'] != tenantId ||
              value['country'] != country ||
              value['identity_id'] != identityId ||
              value['job_id'] != jobId ||
              value['sha256'] != sha256 ||
              value['index'] != i ||
              value['bytes'] is! String) {
            throw const AccountExportIntegrityFailure();
          }
          final chunk = base64Decode(value['bytes']! as String);
          if (chunk.isEmpty ||
              chunk.length > chunkBytes ||
              i < meta.chunks - 1 && chunk.length != chunkBytes) {
            throw const AccountExportIntegrityFailure();
          }
          return chunk;
        });
        _check();
        if (result.freshness != CacheFreshness.fresh || result.value == null) {
          throw const AccountExportIntegrityFailure();
        }
        bytes.add(result.value!);
        if (bytes.length > byteLength) {
          throw const AccountExportIntegrityFailure();
        }
      }
      final body = bytes.takeBytes();
      if (body.length != byteLength || await _digest(body) != sha256) {
        throw const AccountExportIntegrityFailure();
      }
      _check();
      _validateArtifact(jobId, sha256, byteLength, meta.expiresAt);
      return body;
    } catch (_) {
      await _cache.purge(destroyKey: true);
      _cachePrepared = false;
      rethrow;
    }
  });
  Future<void> removeArchive() => _ordered(() async {
    await _cache.purge(destroyKey: true);
    _check();
    _cachePrepared = false;
  });
  Future<void> closeAndPurgeDownloads() {
    _closed = true;
    return _closing ??= _ordered(() async {
      await _cache.purge(destroyKey: true);
      _cachePrepared = false;
    }, cleanup: true);
  }

  void _validateArtifact(
    String jobId,
    String sha256,
    int length,
    DateTime expiry,
  ) {
    if (!_uuid.hasMatch(jobId) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha256) ||
        length <= 0 ||
        length > maxArchiveBytes ||
        !expiry.isUtc ||
        !expiry.isAfter(_clock().toUtc())) {
      throw const AccountExportIntegrityFailure();
    }
  }
}

final class _Archive {
  const _Archive(
    this.jobId,
    this.sha256,
    this.byteLength,
    this.chunks,
    this.expiresAt,
  );
  final String jobId, sha256;
  final int byteLength, chunks;
  final DateTime expiresAt;
  static _Archive decode(Object? value, Map<String, Object?> scope) {
    if (value is! Map<String, Object?> ||
        value.length != 9 ||
        value['schema'] != 1 ||
        scope.entries.any((e) => value[e.key] != e.value) ||
        value['job_id'] is! String ||
        !_uuid.hasMatch(value['job_id']! as String) ||
        value['sha256'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(value['sha256']! as String) ||
        value['byte_length'] is! int ||
        value['chunks'] is! int ||
        value['expires_at'] is! String) {
      throw const AccountExportIntegrityFailure();
    }
    final length = value['byte_length']! as int,
        chunks = value['chunks']! as int,
        expiry = DateTime.parse(value['expires_at']! as String);
    if (length <= 0 ||
        length > ScopedAccountExportStore.maxArchiveBytes ||
        chunks !=
            (length + ScopedAccountExportStore.chunkBytes - 1) ~/
                ScopedAccountExportStore.chunkBytes ||
        !expiry.isUtc) {
      throw const AccountExportIntegrityFailure();
    }
    return _Archive(
      value['job_id']! as String,
      value['sha256']! as String,
      length,
      chunks,
      expiry,
    );
  }
}

final _uuid = RegExp(
  r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$',
);
DateTime _now() => DateTime.now().toUtc();
Future<String> _digest(List<int> bytes) async => (await Sha256().hash(
  bytes,
)).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
