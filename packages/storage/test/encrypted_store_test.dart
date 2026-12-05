import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

void main() {
  final start = DateTime.utc(2026, 8, 27, 10);
  test(
    'explicit cryptoerase destroys the key even when ciphertext removal fails',
    () async {
      final records = ClearFailureRecords();
      final keys = CountingKeys();
      final store = EncryptedRecordStore(
        records: records,
        keyProvider: keys,
        clock: () => start,
      );
      await store.put(
        'precise.location',
        {'latitude': 13.0827, 'longitude': 80.2707},
        expiresAt: start.add(const Duration(days: 1)),
        staleUntil: start.add(const Duration(days: 1)),
      );
      await expectLater(store.purge(destroyKey: true), throwsStateError);
      expect(keys.destroyCalls, 1);
      expect(await records.read('precise.location'), isNotNull);
      final restarted = EncryptedRecordStore(
        records: records,
        keyProvider: keys,
        clock: () => start,
      );
      final value = await restarted.get<Object?>(
        'precise.location',
        (value) => value,
        retainUnreadable: true,
      );
      expect(value.value, isNull);
      expect(value.freshness, CacheFreshness.corrupt);
    },
  );
  test(
    'ordinary purge failure preserves the key unless destruction was explicit',
    () async {
      final records = ClearFailureRecords();
      final keys = CountingKeys();
      final store = EncryptedRecordStore(
        records: records,
        keyProvider: keys,
        clock: () => start,
      );
      await store.put(
        'purchase.pending',
        {'id': 'owned-unresolved-payment'},
        expiresAt: start.add(const Duration(days: 1)),
        staleUntil: start.add(const Duration(days: 1)),
      );
      await expectLater(store.purge(), throwsStateError);
      expect(keys.destroyCalls, 0);
      final value = await store.get<Object?>(
        'purchase.pending',
        (value) => value,
        retainUnreadable: true,
      );
      expect(value.freshness, CacheFreshness.fresh);
      expect(value.value, {'id': 'owned-unresolved-payment'});
    },
  );
  test(
    'key destruction failure remains visible after ciphertext was removed',
    () async {
      final records = ClearFailureRecords()..failClear = false;
      final keys = CountingKeys()..failDestroy = true;
      final store = EncryptedRecordStore(
        records: records,
        keyProvider: keys,
        clock: () => start,
      );
      await store.put(
        'private.record',
        {'id': 'synthetic'},
        expiresAt: start.add(const Duration(days: 1)),
        staleUntil: start.add(const Duration(days: 1)),
      );
      await expectLater(store.purge(destroyKey: true), throwsStateError);
      expect(keys.destroyCalls, 1);
      expect(await records.read('private.record'), isNull);
    },
  );

  test(
    'cache ciphertext does not expose plaintext and authenticates its key',
    () async {
      final records = MemoryBinaryRecordStore();
      final store = encrypted(records, start);
      await store.put(
        'catalog.home',
        {'title': 'Synthetic private cache value'},
        expiresAt: start.add(const Duration(minutes: 5)),
        staleUntil: start.add(const Duration(minutes: 30)),
      );

      final bytes = await records.read('catalog.home');
      expect(
        utf8.decode(bytes!),
        isNot(contains('Synthetic private cache value')),
      );
      final result = await store.get<Map<String, Object?>>(
        'catalog.home',
        (value) => value! as Map<String, Object?>,
      );
      expect(result.freshness, CacheFreshness.fresh);
      expect(result.value?['title'], 'Synthetic private cache value');

      await records.writeAtomic('catalog.other', bytes);
      final tampered = await store.get<Object?>(
        'catalog.other',
        (value) => value,
      );
      expect(tampered.freshness, CacheFreshness.corrupt);
      expect(records.contains('catalog.other'), isFalse);
    },
  );

  test('fresh, stale and expired policy is deterministic', () async {
    var now = start;
    final records = MemoryBinaryRecordStore();
    final store = EncryptedRecordStore(
      records: records,
      keyProvider: MemoryCacheKeyProvider(),
      clock: () => now,
    );
    await store.put(
      'bootstrap.snapshot',
      {'revision': 7},
      expiresAt: start.add(const Duration(minutes: 5)),
      staleUntil: start.add(const Duration(minutes: 30)),
    );

    expect(
      (await store.get<Object?>(
        'bootstrap.snapshot',
        (value) => value,
      )).freshness,
      CacheFreshness.fresh,
    );
    now = start.add(const Duration(minutes: 10));
    expect(
      (await store.get<Object?>(
        'bootstrap.snapshot',
        (value) => value,
      )).freshness,
      CacheFreshness.stale,
    );
    now = start.add(const Duration(minutes: 31));
    expect(
      (await store.get<Object?>(
        'bootstrap.snapshot',
        (value) => value,
      )).freshness,
      CacheFreshness.expired,
    );
    expect(records.contains('bootstrap.snapshot'), isFalse);
  });

  test('corruption and logout purge fail closed', () async {
    final records = MemoryBinaryRecordStore();
    final keys = MemoryCacheKeyProvider();
    final store = EncryptedRecordStore(
      records: records,
      keyProvider: keys,
      clock: () => start,
    );
    await store.put(
      'profile.cache',
      {'name': 'Synthetic'},
      expiresAt: start.add(const Duration(hours: 1)),
      staleUntil: start.add(const Duration(hours: 2)),
    );
    records.corrupt('profile.cache');
    expect(
      (await store.get<Object?>('profile.cache', (value) => value)).freshness,
      CacheFreshness.corrupt,
    );

    await store.put(
      'catalog.home',
      const {'value': true},
      expiresAt: start.add(const Duration(hours: 1)),
      staleUntil: start.add(const Duration(hours: 2)),
    );
    await store.purge(destroyKey: true);
    expect(records.contains('catalog.home'), isFalse);
  });

  test('file record store atomically persists and clears records', () async {
    final temporary = await Directory.systemTemp.createTemp(
      'planext4u-storage-test-',
    );
    addTearDown(() => temporary.delete(recursive: true));
    final records = FileBinaryRecordStore(
      namespace: 'test',
      directory: () async => temporary,
    );

    await records.writeAtomic('record.one', utf8.encode('first'));
    await records.writeAtomic('record.one', utf8.encode('second'));
    expect(utf8.decode((await records.read('record.one'))!), 'second');
    await records.clear();
    expect(await records.read('record.one'), isNull);
  });

  test(
    'unreadable journals survive repeated reads and store restart',
    () async {
      final records = MemoryBinaryRecordStore();
      final first = encrypted(records, start);
      await first.put(
        'purchase.pending',
        const {'command': 'original-command'},
        expiresAt: start.add(const Duration(hours: 1)),
        staleUntil: start.add(const Duration(hours: 2)),
      );
      records.corrupt('purchase.pending');
      for (final store in [first, encrypted(records, start)]) {
        final result = await store.get<Object?>(
          'purchase.pending',
          (value) => value,
          retainUnreadable: true,
        );
        expect(result.freshness, CacheFreshness.corrupt);
        expect(result.value, isNull);
        expect(records.contains('purchase.pending'), isTrue);
      }
      await first.purge(destroyKey: true);
      expect(records.contains('purchase.pending'), isFalse);
    },
  );

  test(
    'expired journal remains a durable review marker until purged',
    () async {
      final records = MemoryBinaryRecordStore();
      final store = encrypted(records, start);
      await store.put(
        'purchase.pending',
        const {'command': 'original-command'},
        expiresAt: start.add(const Duration(minutes: 1)),
        staleUntil: start.add(const Duration(minutes: 2)),
      );
      final restarted = encrypted(
        records,
        start.add(const Duration(minutes: 3)),
      );
      for (var attempt = 0; attempt < 2; attempt++) {
        final result = await restarted.get<Object?>(
          'purchase.pending',
          (value) => value,
          retainUnreadable: true,
        );
        expect(result.freshness, CacheFreshness.expired);
        expect(result.value, isNull);
        expect(records.contains('purchase.pending'), isTrue);
      }
    },
  );
}

EncryptedRecordStore encrypted(MemoryBinaryRecordStore records, DateTime now) =>
    EncryptedRecordStore(
      records: records,
      keyProvider: MemoryCacheKeyProvider(),
      clock: () => now,
    );

final class ClearFailureRecords implements BinaryRecordStore {
  final delegate = MemoryBinaryRecordStore();
  bool failClear = true;
  @override
  Future<Uint8List?> read(String key) => delegate.read(key);
  @override
  Future<void> writeAtomic(String key, Uint8List value) =>
      delegate.writeAtomic(key, value);
  @override
  Future<void> delete(String key) => delegate.delete(key);
  @override
  Future<void> clear() async {
    if (failClear) throw StateError('synthetic unlink outage');
    await delegate.clear();
  }
}

final class CountingKeys implements CacheKeyProvider {
  final delegate = MemoryCacheKeyProvider();
  int destroyCalls = 0;
  bool failDestroy = false;
  @override
  Future<SecretKey> getOrCreate() => delegate.getOrCreate();
  @override
  Future<void> destroy() async {
    destroyCalls++;
    if (failDestroy) throw StateError('synthetic protected key outage');
    await delegate.destroy();
  }
}
