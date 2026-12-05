import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_rider/pickup_intent_store.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

const _tenant = '12345678-1234-4234-a234-123456789012';
const _identity = '12345678-1234-4234-a234-123456789013';
const _other = '12345678-1234-4234-a234-123456789014';

RiderPickupIntent _intent(
  int index, {
  int revision = 7,
  int attempt = 1,
}) => RiderPickupIntent(
  taskId: '12345678-1234-4234-a234-12345678${index.toString().padLeft(4, '0')}',
  revision: revision,
  idempotencyKey:
      'rider-pickup-87654321-1234-4234-a234-123456${index.toString().padLeft(4, '0')}${attempt.toString().padLeft(2, '0')}',
  createdAt: DateTime.utc(2026, 11, 6, 12, attempt),
);

void main() {
  late Directory directory;
  late String namespace;
  late EncryptedRecordStore openedRecords;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('rider-pickup-intent-');
  });
  tearDown(() => directory.delete(recursive: true));

  EncryptedRiderPickupIntentStore store({
    String tenantId = _tenant,
    String country = 'IN',
    String identityId = _identity,
  }) => EncryptedRiderPickupIntentStore(
    tenantId: tenantId,
    country: country,
    identityId: identityId,
    open: (scope) {
      namespace = scope;
      return openedRecords = EncryptedRecordStore(
        records: FileBinaryRecordStore(
          namespace: scope,
          directory: () async => directory,
        ),
        keyProvider: MemoryCacheKeyProvider(),
        namespace: scope,
        maxPlaintextBytes: 4096,
      );
    },
  );

  File journal() =>
      File('${directory.path}/planext4u/$namespace/pickup-intents.p4u');

  test(
    'encrypted intents reopen only within the exact account scope',
    () async {
      final owner = store();
      final intent = _intent(1);
      await owner.save(intent);
      final ciphertext = await journal().readAsString();
      expect(ciphertext, isNot(contains(intent.taskId)));
      expect(ciphertext, isNot(contains(intent.idempotencyKey)));
      expect(ciphertext, isNot(contains('task_id')));
      final plaintext = await openedRecords.get(
        'pickup-intents',
        (value) => value,
      );
      expect(plaintext.value, [
        {
          'task_id': intent.taskId,
          'revision': intent.revision,
          'idempotency_key': intent.idempotencyKey,
          'created_at': intent.createdAt.toIso8601String(),
        },
      ]);
      expect((await store().pending()).single.matches(intent), isTrue);
      expect(await store(country: 'NG').pending(), isEmpty);
      expect(await store(tenantId: _other).pending(), isEmpty);
      final other = store(identityId: _other);
      expect(await other.pending(), isEmpty);
      // Even the same test encryption key cannot authenticate another scope.
      await journal().writeAsString(ciphertext);
      await expectLater(other.pending(), throwsStateError);
      expect((await owner.pending()).single.matches(intent), isTrue);
      expect(() => store(identityId: '../other'), throwsFormatException);
    },
  );

  test(
    'same-scope instances preserve the first exact request across races',
    () async {
      final first = store();
      final reopened = store();
      final intent = _intent(1);
      final competitor = _intent(1, attempt: 2);
      final saved = await Future.wait([
        first.save(intent),
        reopened.save(competitor),
      ]);
      expect(saved.every((value) => value.matches(intent)), isTrue);
      expect(saved.last.createdAt, intent.createdAt);
      await expectLater(
        reopened.save(_intent(1, revision: 8)),
        throwsStateError,
      );
      expect(await reopened.remove(competitor), isFalse);
      final other = _intent(2);
      await first.save(other);
      expect(await reopened.remove(intent), isTrue);
      expect((await first.pending()).single.matches(other), isTrue);
      expect(await first.remove(other), isTrue);
      expect(await first.remove(other), isTrue);
      expect(await journal().exists(), isFalse);
    },
  );

  test(
    'capacity and unreadable storage fail without replacing intent data',
    () async {
      final first = store();
      final max = RiderPickupIntent.maxPending;
      for (var index = 1; index <= max; index++) {
        await first.save(_intent(index));
      }
      await expectLater(first.save(_intent(max + 1)), throwsStateError);
      expect(await store().pending(), hasLength(max));
      final file = journal();
      await file.writeAsString('unreadable fixture');
      final reopened = store();
      await expectLater(reopened.pending(), throwsStateError);
      await expectLater(reopened.save(_intent(1)), throwsStateError);
      await expectLater(reopened.remove(_intent(1)), throwsStateError);
      expect(await file.readAsString(), 'unreadable fixture');
    },
  );

  test(
    'legacy retirement deletes both files and the key without reading it',
    () async {
      final records = FileBinaryRecordStore(
        namespace: 'rider-offline-v1',
        directory: () async => directory,
      );
      final legacy = Directory('${directory.path}/planext4u/rider-offline-v1');
      await legacy.create(recursive: true);
      final committed = File('${legacy.path}/commands.p4u');
      final pending = File('${legacy.path}/commands.p4u.pending');
      await committed.writeAsString('unreadable old record');
      await pending.writeAsString('interrupted old write');
      final keys = _RetiredKeys();
      await expectLater(
        retireLegacyRiderOfflineCommands(
          records: records,
          keys: _RetiredKeys(failDestroy: true),
        ),
        throwsStateError,
      );
      expect(await committed.exists(), isFalse);
      expect(await pending.exists(), isFalse);
      await retireLegacyRiderOfflineCommands(records: records, keys: keys);
      await retireLegacyRiderOfflineCommands(records: records, keys: keys);
      expect(keys.destroyCount, 2);
    },
  );
}

final class _RetiredKeys implements CacheKeyProvider {
  _RetiredKeys({this.failDestroy = false});
  final bool failDestroy;
  var destroyCount = 0;

  @override
  Future<Never> getOrCreate() async => throw StateError('Legacy key was read.');

  @override
  Future<void> destroy() async {
    destroyCount++;
    if (failDestroy) throw StateError('Synthetic secure storage failure.');
  }
}
