import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

const tenant = '11111111-1111-4111-8111-111111111111',
    ownerA = '22222222-2222-4222-8222-222222222222',
    ownerB = '33333333-3333-4333-8333-333333333333';
String ns({
  String owner = ownerA,
  String country = 'IN',
  String organization = tenant,
}) => ScopedCustomerLocationStore.namespaceFor(
  tenantId: organization,
  country: country,
  identityId: owner,
);
ServiceLocation location([String label = 'Private home']) => ServiceLocation(
  latitude: 13.075,
  longitude: 80.275,
  accuracyMetres: 10,
  capturedAt: DateTime.now().toUtc(),
  label: label,
  postalCode: '600001',
);
ScopedCustomerLocationStore store(
  String namespace,
  BinaryRecordStore records,
  MemoryCacheKeyProvider keys, {
  Future<void> Function()? prepare,
}) => ScopedCustomerLocationStore(
  namespace: namespace,
  records: EncryptedRecordStore(
    records: records,
    keyProvider: keys,
    namespace: namespace,
  ),
  prepare: prepare,
);
void main() {
  test(
    'account skip survives a fresh store without retaining precise coordinates',
    () async {
      final records = MemoryBinaryRecordStore(),
          keys = MemoryCacheKeyProvider();
      final first = store(ns(), records, keys);
      await first.write(location());
      await first.writeSkipChoice(true);
      first.close();
      final restarted = store(ns(), records, keys);
      expect(await restarted.readSkipChoice(), isTrue);
      expect(await restarted.read(), isNull);
      expect(records.contains('serviceability.location'), isFalse);
      expect(records.contains('serviceability.onboarding'), isTrue);
    },
  );
  test(
    'another account country or tenant cannot adopt or destroy a skip choice',
    () async {
      final records = MemoryBinaryRecordStore(),
          keys = MemoryCacheKeyProvider();
      final first = store(ns(), records, keys);
      await first.writeSkipChoice(true);
      for (final namespace in [
        ns(owner: ownerB),
        ns(country: 'NG'),
        ns(organization: ownerB),
      ]) {
        await expectLater(
          store(namespace, records, keys).readSkipChoice(),
          throwsFormatException,
        );
      }
      expect(await first.readSkipChoice(), isTrue);
    },
  );
  test('explicitly saved location replaces the skip preference', () async {
    final records = MemoryBinaryRecordStore(), keys = MemoryCacheKeyProvider();
    final first = store(ns(), records, keys);
    expect(await first.readSkipChoice(), isFalse);
    await first.writeSkipChoice(true);
    await first.write(location('Chosen after skipping'));
    first.close();
    final restarted = store(ns(), records, keys);
    expect(await restarted.readSkipChoice(), isFalse);
    expect((await restarted.read())?.label, 'Chosen after skipping');
  });
  test('resetting a preference never erases a remembered location', () async {
    final records = MemoryBinaryRecordStore(), keys = MemoryCacheKeyProvider();
    final first = store(ns(), records, keys);
    await first.write(location());
    await first.writeSkipChoice(false);
    expect(await first.readSkipChoice(), isFalse);
    expect((await first.read())?.label, 'Private home');
  });
  test(
    'closing during a delayed skip read suppresses the old decision',
    () async {
      final records = _ControlledRecords(), keys = MemoryCacheKeyProvider();
      final first = store(ns(), records, keys);
      await first.writeSkipChoice(true);
      records.readGate = Completer<void>();
      final pending = first.readSkipChoice();
      await records.readStarted.future;
      first.close();
      records.readGate!.complete();
      expect(await pending, isFalse);
    },
  );
  test(
    'logout purges an in-flight preference before a new lifetime choice',
    () async {
      final records = _ControlledRecords()..writeGate = Completer<void>();
      final keys = MemoryCacheKeyProvider();
      final first = store(ns(), records, keys);
      final writing = first.writeSkipChoice(true);
      await records.writeStarted.future;
      final purge = first.purge();
      final next = store(ns(), records, keys);
      final fresh = next.write(location('New lifetime'));
      records.writeGate!.complete();
      await Future.wait([writing, purge, fresh]);
      expect(await next.readSkipChoice(), isFalse);
      expect((await next.read())?.label, 'New lifetime');
      expect(await first.readSkipChoice(), isFalse);
    },
  );
  test(
    'a queued old skip cannot overwrite the new lifetime after close',
    () async {
      final records = _ControlledRecords()..writeGate = Completer<void>();
      final keys = MemoryCacheKeyProvider();
      final first = store(ns(), records, keys);
      final initial = first.write(location('First accepted'));
      await records.writeStarted.future;
      final stale = first.writeSkipChoice(true);
      first.close();
      records.writeGate!.complete();
      await Future.wait([initial, stale]);
      final next = store(ns(), records, keys);
      expect(await next.readSkipChoice(), isFalse);
      expect((await next.read())?.label, 'First accepted');
    },
  );
  test(
    'corrupt or future preference metadata requires a fresh choice',
    () async {
      for (final value in <Object?>[
        {'version': 2, 'skip': true},
        {'version': 1.0, 'skip': true},
        {'version': 1, 'skip': 'true'},
        {'version': 1, 'skip': true, 'granted': true},
      ]) {
        final records = MemoryBinaryRecordStore(),
            keys = MemoryCacheKeyProvider();
        final encrypted = EncryptedRecordStore(
          records: records,
          keyProvider: keys,
          namespace: ns(),
        );
        await encrypted.put(
          'serviceability.onboarding',
          value,
          expiresAt: DateTime.utc(9999),
          staleUntil: DateTime.utc(9999),
        );
        await expectLater(
          store(ns(), records, keys).readSkipChoice(),
          throwsFormatException,
        );
        expect(records.contains('serviceability.onboarding'), isTrue);
      }
    },
  );
  test('expired choice blocks fallback to an older precise cache', () async {
    final records = MemoryBinaryRecordStore(), keys = MemoryCacheKeyProvider();
    final first = store(ns(), records, keys);
    await first.write(location());
    final encrypted = EncryptedRecordStore(
      records: records,
      keyProvider: keys,
      namespace: ns(),
      clock: () => DateTime.utc(1999),
    );
    await encrypted.put(
      'serviceability.onboarding',
      {'version': 1, 'skip': true},
      expiresAt: DateTime.utc(2000),
      staleUntil: DateTime.utc(2000),
    );
    await expectLater(first.readSkipChoice(), throwsFormatException);
    expect(records.contains('serviceability.onboarding'), isTrue);
    // The old record remains available for explicit cleanup, never a fallback
    // authorization when the separate startup preference cannot be established.
    expect(records.contains('serviceability.location'), isTrue);
  });
  test('purging a skip destroys only that account storage', () async {
    final first = store(
      ns(),
      MemoryBinaryRecordStore(),
      MemoryCacheKeyProvider(),
    );
    final next = store(
      ns(owner: ownerB),
      MemoryBinaryRecordStore(),
      MemoryCacheKeyProvider(),
    );
    await first.writeSkipChoice(true);
    await next.writeSkipChoice(true);
    await first.purge();
    expect(await first.readSkipChoice(), isFalse);
    expect(await next.readSkipChoice(), isTrue);
  });
  test(
    'closed preference stores perform no read write or preparation',
    () async {
      final records = _ControlledRecords();
      var preparations = 0;
      final first = store(
        ns(),
        records,
        MemoryCacheKeyProvider(),
        prepare: () async {
          preparations++;
        },
      );
      first.close();
      expect(await first.readSkipChoice(), isFalse);
      await first.writeSkipChoice(true);
      expect(records.reads, 0);
      expect(records.writes, 0);
      expect(preparations, 0);
    },
  );
  test(
    'location namespaces distinguish tenant, country and identity and reject unsafe scope',
    () {
      expect({
        ns(),
        ns(owner: ownerB),
        ns(country: 'NG'),
        ns(organization: ownerB),
      }, hasLength(4));
      expect(
        () => ScopedCustomerLocationStore.namespaceFor(
          tenantId: '../tenant',
          country: 'IN',
          identityId: ownerA,
        ),
        throwsFormatException,
      );
      expect(
        () => ScopedCustomerLocationStore.namespaceFor(
          tenantId: tenant,
          country: 'in',
          identityId: ownerA,
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'same account restores encrypted location across a new instance',
    () async {
      final records = MemoryBinaryRecordStore(),
          keys = MemoryCacheKeyProvider();
      final first = store(ns(), records, keys);
      await first.write(location());
      first.close();
      expect((await store(ns(), records, keys).read())?.label, 'Private home');
    },
  );
  test(
    'another identity or country cannot decrypt or destroy the first account record',
    () async {
      final records = MemoryBinaryRecordStore(),
          keys = MemoryCacheKeyProvider();
      final first = store(ns(), records, keys);
      await first.write(location());
      expect(await store(ns(owner: ownerB), records, keys).read(), isNull);
      expect(await store(ns(country: 'NG'), records, keys).read(), isNull);
      expect((await first.read())?.postalCode, '600001');
      expect(records.contains('serviceability.location'), isTrue);
    },
  );
  test(
    'a close during delayed read suppresses the old precise location',
    () async {
      final records = _ControlledRecords(), keys = MemoryCacheKeyProvider();
      final first = store(ns(), records, keys);
      await first.write(location());
      records.readGate = Completer<void>();
      final pending = first.read();
      await records.readStarted.future;
      first.close();
      records.readGate!.complete();
      expect(await pending, isNull);
    },
  );
  test(
    'queued old writes stop after close and cannot replace a remembered choice',
    () async {
      final records = _ControlledRecords()..writeGate = Completer<void>();
      final keys = MemoryCacheKeyProvider();
      final first = store(ns(), records, keys);
      final writing = first.write(location('Accepted earlier'));
      await records.writeStarted.future;
      final late = first.write(location('Stale queued choice'));
      first.close();
      records.writeGate!.complete();
      await Future.wait([writing, late]);
      expect(
        (await store(ns(), records, keys).read())?.label,
        'Accepted earlier',
      );
      expect(records.writes, 1);
    },
  );
  test(
    'logout purge orders an in-flight old write before a new same-account choice',
    () async {
      final records = _ControlledRecords()..writeGate = Completer<void>();
      final keys = MemoryCacheKeyProvider();
      final first = store(ns(), records, keys);
      final writing = first.write(location('Old lifetime'));
      await records.writeStarted.future;
      final purge = first.purge();
      final next = store(ns(), records, keys);
      final fresh = next.write(location('New lifetime'));
      records.writeGate!.complete();
      await Future.wait([writing, purge, fresh]);
      expect(await first.read(), isNull);
      expect((await next.read())?.label, 'New lifetime');
    },
  );
  test(
    'purging one account leaves another account file namespace intact',
    () async {
      final first = store(
            ns(),
            MemoryBinaryRecordStore(),
            MemoryCacheKeyProvider(),
          ),
          next = store(
            ns(owner: ownerB),
            MemoryBinaryRecordStore(),
            MemoryCacheKeyProvider(),
          );
      await first.write(location('A'));
      await next.write(location('B'));
      await first.purge();
      expect((await next.read())?.label, 'B');
    },
  );
  test(
    'new lifetime key creation and concurrent writes are serialized',
    () async {
      final records = MemoryBinaryRecordStore(),
          keys = MemoryCacheKeyProvider();
      final first = store(ns(), records, keys),
          next = store(ns(), records, keys);
      await Future.wait([
        first.write(location('First')),
        next.write(location('Last')),
      ]);
      expect((await next.read())?.label, 'Last');
    },
  );
  test('closed stores perform no storage operation or preparation', () async {
    final records = _ControlledRecords();
    var preparations = 0;
    final first = store(
      ns(),
      records,
      MemoryCacheKeyProvider(),
      prepare: () async {
        preparations++;
      },
    );
    first.close();
    await first.write(location());
    expect(await first.read(), isNull);
    expect(records.writes, 0);
    expect(records.reads, 0);
    expect(preparations, 0);
  });
  test(
    'corrupt location fails closed without adopting or deleting unowned bytes',
    () async {
      final records = MemoryBinaryRecordStore()
        ..corrupt('serviceability.location');
      expect(
        await store(ns(), records, MemoryCacheKeyProvider()).read(),
        isNull,
      );
      expect(records.contains('serviceability.location'), isTrue);
    },
  );
  test(
    'legacy cleanup clears without reading or adopting precise location bytes',
    () async {
      final records = _ControlledRecords();
      final keys = MemoryCacheKeyProvider();
      final legacy = EncryptedRecordStore(
        records: records,
        keyProvider: keys,
        namespace: 'customer-selected-location',
      );
      await legacy.put(
        'serviceability.location',
        {
          'latitude': 13.0,
          'longitude': 80.0,
          'label': 'Unattributed old location',
        },
        expiresAt: DateTime.now().toUtc().add(const Duration(days: 1)),
        staleUntil: DateTime.now().toUtc().add(const Duration(days: 2)),
      );
      await LegacyLocationCacheEraser(legacy).erase();
      expect(records.reads, 0);
      expect(records.clears, 1);
      expect(records.data.contains('serviceability.location'), isFalse);
    },
  );
  test(
    'failed legacy cleanup cannot read or persist coordinates and can be retried',
    () async {
      final records = _ControlledRecords();
      var blocked = true;
      final first = store(
        ns(),
        records,
        MemoryCacheKeyProvider(),
        prepare: () async {
          if (blocked) throw StateError('Protected storage unavailable');
        },
      );
      await expectLater(first.read(), throwsStateError);
      await expectLater(first.write(location()), throwsStateError);
      expect(records.reads, 0);
      expect(records.writes, 0);
      blocked = false;
      await first.write(location('Current account'));
      expect((await first.read())?.label, 'Current account');
    },
  );
}

final class _ControlledRecords implements BinaryRecordStore {
  final data = MemoryBinaryRecordStore();
  Completer<void>? readGate, writeGate;
  final readStarted = Completer<void>(), writeStarted = Completer<void>();
  int reads = 0, writes = 0, clears = 0;
  @override
  Future<Uint8List?> read(String key) async {
    reads++;
    if (!readStarted.isCompleted) readStarted.complete();
    await readGate?.future;
    return data.read(key);
  }

  @override
  Future<void> writeAtomic(String key, Uint8List bytes) async {
    writes++;
    if (!writeStarted.isCompleted) writeStarted.complete();
    await writeGate?.future;
    await data.writeAtomic(key, bytes);
  }

  @override
  Future<void> clear() async {
    clears++;
    await data.clear();
  }

  @override
  Future<void> delete(String key) => data.delete(key);
}
