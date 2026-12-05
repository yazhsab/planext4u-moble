import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

void main() {
  test(
    'a queued sign-out purge wins over a pending encrypted document write',
    () async {
      final records = _BlockedRecords(), keys = MemoryCacheKeyProvider();
      final original = await (await keys.getOrCreate()).extractBytes();
      final store = EncryptedOnboardingDocumentStore(
        EncryptedRecordStore(
          records: records,
          keyProvider: keys,
          namespace: 'pending-clear',
        ),
      );
      final writing = store.write({
        'IDENTITY': '11111111-1111-4111-8111-111111111111',
      });
      await records.started.future;
      final clearing = store.clear();
      records.proceed.complete();
      await writing;
      await clearing;
      expect(records.inner.contains('documents'), isFalse);
      expect(await (await keys.getOrCreate()).extractBytes(), isNot(original));
      expect(await store.read(), isEmpty);
    },
  );
  test(
    'review reset is durable and does not erase uploads on the next restart',
    () async {
      final encrypted = EncryptedRecordStore(
        records: MemoryBinaryRecordStore(),
        keyProvider: MemoryCacheKeyProvider(),
        namespace: 'review-resume',
        maxPlaintextBytes: 4096,
      );
      final first = EncryptedOnboardingDocumentStore(encrypted);
      expect(await first.beginReview('rider:profile:2'), isTrue);
      const id = '11111111-1111-4111-8111-111111111111';
      await first.write({'IDENTITY': id});
      final restarted = EncryptedOnboardingDocumentStore(encrypted);
      expect(await restarted.beginReview('rider:profile:2'), isFalse);
      expect(await restarted.read(), {'IDENTITY': id});
      expect(await restarted.beginReview('rider:profile:3'), isTrue);
      expect(await restarted.read(), isEmpty);
    },
  );
  test(
    'private document references restore encrypted and sign-out purges them',
    () async {
      final records = MemoryBinaryRecordStore();
      final keys = MemoryCacheKeyProvider();
      EncryptedOnboardingDocumentStore store(String namespace) =>
          EncryptedOnboardingDocumentStore(
            EncryptedRecordStore(
              records: records,
              keyProvider: keys,
              namespace: namespace,
              maxPlaintextBytes: 4096,
            ),
          );
      const id = '11111111-1111-4111-8111-111111111111';
      final first = store('vendor-owner');
      await first.write({'OWNER_IDENTITY': id});
      expect(
        utf8.decode((await records.read('documents'))!),
        isNot(contains(id)),
      );
      expect(await store('vendor-owner').read(), {'OWNER_IDENTITY': id});
      expect(await store('rider-other').read(), isEmpty);
      // Restore before clearing: authentication failure in another namespace can evict the shared test slot.
      await first.write({'OWNER_IDENTITY': id});
      await first.clear();
      expect(await store('vendor-owner').read(), isEmpty);
    },
  );
}

final class _BlockedRecords implements BinaryRecordStore {
  final inner = MemoryBinaryRecordStore();
  final started = Completer<void>(), proceed = Completer<void>();
  @override
  Future<void> writeAtomic(String key, Uint8List value) async {
    if (!started.isCompleted) {
      started.complete();
      await proceed.future;
    }
    await inner.writeAtomic(key, value);
  }

  @override
  Future<Uint8List?> read(String key) => inner.read(key);
  @override
  Future<void> delete(String key) => inner.delete(key);
  @override
  Future<void> clear() => inner.clear();
}
