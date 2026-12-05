import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_rider/duty_end_store.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

const _tenant = '12345678-1234-4234-a234-123456789012';
const _identity = '12345678-1234-4234-a234-123456789013';
const _other = '12345678-1234-4234-a234-123456789014';
const _duty = '12345678-1234-4234-a234-123456789015';

void main() {
  late Directory directory;
  late String namespace;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('rider-duty-intent-');
  });
  tearDown(() => directory.delete(recursive: true));

  EncryptedRiderEndDutyIntentStore store({
    String tenantId = _tenant,
    String country = 'IN',
    String identityId = _identity,
  }) => EncryptedRiderEndDutyIntentStore(
    tenantId: tenantId,
    country: country,
    identityId: identityId,
    open: (scope) {
      namespace = scope;
      return EncryptedRecordStore(
        records: FileBinaryRecordStore(
          namespace: scope,
          directory: () async => directory,
        ),
        keyProvider: MemoryCacheKeyProvider(),
        namespace: scope,
        maxPlaintextBytes: 256,
      );
    },
  );

  test(
    'encrypted end intent survives reopen and is isolated by all scope parts',
    () async {
      final first = store();
      final intent = RiderEndDutyIntent(dutyId: _duty, revision: 21);
      await first.save(intent);
      final raw = await File(
        '${directory.path}/planext4u/$namespace/end-intent.p4u',
      ).readAsString();
      expect(raw, isNot(contains(_duty)));
      expect(raw, isNot(contains('duty_id')));

      final restored = store();
      expect((await restored.read())?.matches(intent), isTrue);
      expect((await restored.read())?.idempotencyKey, intent.idempotencyKey);
      expect(await store(country: 'NG').read(), isNull);
      expect(await store(tenantId: _other).read(), isNull);
      expect(await store(identityId: _other).read(), isNull);

      final next = RiderEndDutyIntent(dutyId: _duty, revision: 22);
      await restored.save(next);
      expect(await first.remove(intent), isFalse);
      await expectLater(first.save(intent), throwsStateError);
      expect((await first.read())?.matches(next), isTrue);
      expect(await first.remove(next), isTrue);
      expect(await store().read(), isNull);
    },
  );

  test(
    'an unreadable encrypted end intent cannot silently permit sharing',
    () async {
      final first = store();
      final intent = RiderEndDutyIntent(dutyId: _duty, revision: 21);
      await first.save(intent);
      final file = File(
        '${directory.path}/planext4u/$namespace/end-intent.p4u',
      );
      await file.writeAsString('unreadable fixture');

      final restored = store();
      await expectLater(restored.read(), throwsStateError);
      await expectLater(restored.save(intent), throwsStateError);
      await expectLater(restored.remove(intent), throwsStateError);
      expect(await file.readAsString(), 'unreadable fixture');
    },
  );
}
