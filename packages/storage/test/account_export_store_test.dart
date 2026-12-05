import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

const tenant = '10000000-0000-4000-8000-000000000001';
const identity = '20000000-0000-4000-8000-000000000001';
const job = '30000000-0000-4000-8000-000000000001';
const otherJob = '30000000-0000-4000-8000-000000000002';
Future<String> digest(List<int> bytes) async => (await Sha256().hash(
  bytes,
)).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

final class Fixture {
  Fixture({BinaryRecordStore? cache})
    : cacheBytes = cache ?? MemoryBinaryRecordStore();
  final journalBytes = MemoryBinaryRecordStore();
  final BinaryRecordStore cacheBytes;
  final journalKey = MemoryCacheKeyProvider(),
      cacheKey = MemoryCacheKeyProvider();
  DateTime now = DateTime.utc(2026, 11, 5);
  bool active = true;
  EncryptedRecordStore journal() => EncryptedRecordStore(
    records: journalBytes,
    keyProvider: journalKey,
    namespace: 'export-journal',
    clock: () => now,
  );
  EncryptedRecordStore cache() => EncryptedRecordStore(
    records: cacheBytes,
    keyProvider: cacheKey,
    namespace: 'export-cache',
    clock: () => now,
  );
  ScopedAccountExportStore store() => ScopedAccountExportStore(
    tenantId: tenant,
    country: 'IN',
    identityId: identity,
    journal: journal(),
    cache: cache(),
    isScopeActive: () => active,
    clock: () => now,
  );
  DateTime get expiry => now.add(const Duration(hours: 1));
}

void main() {
  test(
    'opaque identity scope is case-sensitive and absent from filesystem namespace',
    () {
      final upper = ScopedAccountExportStore.namespaceFor(
        'legacy-tenant',
        'IN',
        'Owner:One',
      );
      final lower = ScopedAccountExportStore.namespaceFor(
        'legacy-tenant',
        'IN',
        'owner:one',
      );
      expect(upper, isNot(lower));
      expect(upper, isNot(contains('Owner')));
      expect(
        upper,
        isNot(
          ScopedAccountExportStore.namespaceFor(
            'legacy-tenant',
            'NG',
            'Owner:One',
          ),
        ),
      );
      expect(
        () => AccountExportCommand.fromJson({
          'key': 'original-command-key',
          'unrelated': null,
        }),
        throwsFormatException,
      );
    },
  );
  test(
    'unknown create and resume keys survive restart and require exact correlated acknowledgement',
    () async {
      final f = Fixture(), first = Fixture();
      final store = f.store();
      final command = AccountExportCommand(key: 'export-create-command-001');
      await store.saveCommand(command);
      final restarted = f.store();
      expect((await restarted.readCommand())!.sameAs(command), isTrue);
      expect(
        () => first.store().writeArchive(
          jobId: job,
          sha256: 'bad',
          byteLength: 1,
          expiresAt: f.expiry,
          bytes: Uint8List(1),
        ),
        throwsA(isA<AccountExportIntegrityFailure>()),
      );
      await expectLater(
        restarted.saveCommand(
          AccountExportCommand(key: 'different-export-command'),
        ),
        throwsA(isA<AccountExportStorageUnavailable>()),
      );
      await restarted.acknowledgeCommand(command, job);
      expect(await restarted.readCommand(), isNull);
      expect(await restarted.lastJobId(), job);
      await expectLater(
        restarted.acknowledgeCommand(
          AccountExportCommand(key: 'another-acknowledgement-key'),
          job,
        ),
        throwsA(isA<AccountExportStorageUnavailable>()),
      );
      final resume = AccountExportCommand(
        key: 'export-resume-command-001',
        jobId: job,
      );
      await restarted.saveCommand(resume);
      await expectLater(
        restarted.acknowledgeCommand(resume, otherJob),
        throwsA(isA<AccountExportStorageUnavailable>()),
      );
      expect((await restarted.readCommand())!.sameAs(resume), isTrue);
    },
  );
  test(
    'verified multi-chunk archive survives restart without plaintext files',
    () async {
      final f = Fixture(), store = Fixture();
      final bytes = Uint8List.fromList(
        List.generate((2 << 20) + 17, (i) => i % 251),
      );
      final hash = await digest(bytes);
      await f.store().writeArchive(
        jobId: job,
        sha256: hash,
        byteLength: bytes.length,
        expiresAt: f.expiry,
        bytes: bytes,
      );
      expect(
        await f.store().hasArchive(
          jobId: job,
          sha256: hash,
          byteLength: bytes.length,
        ),
        isTrue,
      );
      expect(
        await f.store().readArchive(
          jobId: job,
          sha256: hash,
          byteLength: bytes.length,
        ),
        bytes,
      );
      expect(
        await f.store().readArchive(
          jobId: otherJob,
          sha256: hash,
          byteLength: bytes.length,
        ),
        isNull,
      );
      final record = await f.cacheBytes.read('chunk.0');
      expect(utf8.decode(record!), isNot(contains('"bytes"')));
      expect(
        await store.store().hasArchive(
          jobId: job,
          sha256: hash,
          byteLength: bytes.length,
        ),
        isFalse,
      );
    },
  );
  test(
    'wrong hash or length never commits a manifest or removes the original request',
    () async {
      final f = Fixture(), bytes = Uint8List.fromList([1, 2, 3]);
      final s = f.store(),
          pending = AccountExportCommand(key: 'export-original-command');
      await s.saveCommand(pending);
      await expectLater(
        s.writeArchive(
          jobId: job,
          sha256: 'a' * 64,
          byteLength: 3,
          expiresAt: f.expiry,
          bytes: bytes,
        ),
        throwsA(isA<AccountExportIntegrityFailure>()),
      );
      expect(
        (f.cacheBytes as MemoryBinaryRecordStore).contains('manifest'),
        isFalse,
      );
      expect((await s.readCommand())!.sameAs(pending), isTrue);
      expect(
        () => s.writeArchive(
          jobId: job,
          sha256: 'a' * 64,
          byteLength: 4,
          expiresAt: f.expiry,
          bytes: bytes,
        ),
        throwsA(isA<AccountExportIntegrityFailure>()),
      );
    },
  );
  test(
    'tampered or swapped encrypted chunks fail before returning any archive',
    () async {
      final f = Fixture(),
          bytes = Uint8List.fromList(
            List.generate((1 << 20) + 1, (i) => i % 251),
          );
      final hash = await digest(bytes), s = f.store();
      await s.writeArchive(
        jobId: job,
        sha256: hash,
        byteLength: bytes.length,
        expiresAt: f.expiry,
        bytes: bytes,
      );
      final records = f.cacheBytes as MemoryBinaryRecordStore;
      final wrongChunk = await records.read('chunk.0');
      await records.writeAtomic('chunk.1', wrongChunk!);
      await expectLater(
        s.readArchive(jobId: job, sha256: hash, byteLength: bytes.length),
        throwsA(isA<AccountExportIntegrityFailure>()),
      );
      expect(records.contains('manifest'), isFalse);
      expect(records.contains('chunk.0'), isFalse);
    },
  );
  test(
    'uncommitted crash chunks are purged and backend expiry removes cached bytes',
    () async {
      final f = Fixture(), bytes = Uint8List.fromList([4, 5, 6]);
      await f.cache().put(
        'chunk.0',
        {'partial': 'never-complete'},
        expiresAt: f.expiry,
        staleUntil: f.expiry,
      );
      final hash = await digest(bytes), s = f.store();
      expect(
        await s.hasArchive(jobId: job, sha256: hash, byteLength: 3),
        isFalse,
      );
      expect(
        (f.cacheBytes as MemoryBinaryRecordStore).contains('chunk.0'),
        isFalse,
      );
      await s.writeArchive(
        jobId: job,
        sha256: hash,
        byteLength: 3,
        expiresAt: f.expiry,
        bytes: bytes,
      );
      f.now = f.now.add(const Duration(hours: 2));
      expect(
        await s.readArchive(jobId: job, sha256: hash, byteLength: 3),
        isNull,
      );
      expect(
        (f.cacheBytes as MemoryBinaryRecordStore).contains('chunk.0'),
        isFalse,
      );
    },
  );
  test(
    'logout purges all downloads but retains unknown command, and old acknowledgement cannot clear newer request',
    () async {
      final f = Fixture(), bytes = Uint8List.fromList([7, 8, 9]);
      final old = f.store(),
          pending = AccountExportCommand(key: 'export-create-old-key');
      await old.saveCommand(pending);
      final hash = await digest(bytes);
      await old.writeArchive(
        jobId: job,
        sha256: hash,
        byteLength: 3,
        expiresAt: f.expiry,
        bytes: bytes,
      );
      await old.closeAndPurgeDownloads();
      expect(
        (f.cacheBytes as MemoryBinaryRecordStore).contains('manifest'),
        isFalse,
      );
      final current = f.store();
      expect((await current.readCommand())!.sameAs(pending), isTrue);
      await current.acknowledgeCommand(pending, job);
      final newer = AccountExportCommand(key: 'export-create-new-key');
      await current.saveCommand(newer);
      await expectLater(
        old.acknowledgeCommand(pending, job),
        throwsA(isA<ApiAuthenticationFailure>()),
      );
      expect((await current.readCommand())!.sameAs(newer), isTrue);
      await current.writeArchive(
        jobId: job,
        sha256: hash,
        byteLength: 3,
        expiresAt: f.expiry,
        bytes: bytes,
      );
      await old.closeAndPurgeDownloads();
      expect(
        await current.hasArchive(jobId: job, sha256: hash, byteLength: 3),
        isTrue,
      );
    },
  );
  test(
    'logout during chunk write removes partials before new same-account cache can be written',
    () async {
      final gate = GateRecords(), f = Fixture(cache: GateRecords());
      final owned = Fixture(cache: gate), bytes = Uint8List.fromList([1, 3, 5]);
      final s = owned.store(), hash = await digest(bytes);
      final writing = s.writeArchive(
        jobId: job,
        sha256: hash,
        byteLength: 3,
        expiresAt: owned.expiry,
        bytes: bytes,
      );
      final done = expectLater(
        writing,
        throwsA(isA<ApiAuthenticationFailure>()),
      );
      await gate.entered.future;
      final closing = s.closeAndPurgeDownloads();
      gate.release.complete();
      await done;
      await closing;
      expect(gate.records.contains('manifest'), isFalse);
      expect(gate.records.contains('chunk.0'), isFalse);
      expect(await f.store().readCommand(), isNull);
    },
  );
  test(
    'scope injection and unreadable journals never become an empty recoverable request',
    () async {
      final f = Fixture(), s = f.store();
      await f.journal().put(
        'request',
        {
          'schema': 1,
          'tenant_id': tenant,
          'country': 'NG',
          'identity_id': identity,
          'pending': null,
          'last_job_id': null,
        },
        expiresAt: DateTime.utc(9999),
        staleUntil: DateTime.utc(9999),
      );
      await expectLater(
        s.readCommand(),
        throwsA(isA<AccountExportStorageUnavailable>()),
      );
      expect(f.journalBytes.contains('request'), isTrue);
      f.journalBytes.corrupt('request');
      await expectLater(
        f.store().readCommand(),
        throwsA(isA<AccountExportStorageUnavailable>()),
      );
      expect(f.journalBytes.contains('request'), isTrue);
    },
  );
}

final class GateRecords implements BinaryRecordStore {
  final records = MemoryBinaryRecordStore();
  final entered = Completer<void>(), release = Completer<void>();
  bool waited = false;
  @override
  Future<Uint8List?> read(String key) => records.read(key);
  @override
  Future<void> delete(String key) => records.delete(key);
  @override
  Future<void> clear() => records.clear();
  @override
  Future<void> writeAtomic(String key, Uint8List value) async {
    if (!waited && key == 'chunk.0') {
      waited = true;
      entered.complete();
      await release.future;
    }
    await records.writeAtomic(key, value);
  }
}
