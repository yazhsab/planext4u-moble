import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_rider/pod_photo_store.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

const _tenant = '12345678-1234-4234-a234-123456789012';
const _rider = '12345678-1234-4234-a234-123456789013';
const _sibling = '12345678-1234-4234-a234-123456789014';
const _task = 'aaaaaaaa-aaaa-4aaa-aaaa-aaaaaaaaaaaa';
const _otherTask = 'bbbbbbbb-bbbb-4bbb-abbb-bbbbbbbbbbbb';
const _asset = 'cccccccc-cccc-4ccc-accc-cccccccccccc';
const _differentAsset = 'dddddddd-dddd-4ddd-addd-dddddddddddd';

void main() {
  test('reopens encrypted proof only for the original account and task', () async {
    final dir = await Directory.systemTemp.createTemp('rider-pod-photo-');
    addTearDown(() => dir.delete(recursive: true));
    final keyProvider = MemoryCacheKeyProvider();
    String namespace(String tenant, String market, String rider) =>
        'rider-pod-photo-v1.$tenant.${market.toLowerCase()}.$rider';
    EncryptedRiderPodPhotoJournal store({
      String tenant = _tenant,
      String market = 'IN',
      String rider = _rider,
    }) => EncryptedRiderPodPhotoJournal(
      tenantId: tenant,
      country: market,
      identityId: rider,
      open: (scope) => EncryptedRecordStore(
        records: FileBinaryRecordStore(
          namespace: scope,
          directory: () async => dir,
        ),
        keyProvider: keyProvider,
        namespace: scope,
      ),
    );

    final owner = store();
    await owner.remember(_task, _asset);
    final sameAccount = store();
    expect(await sameAccount.read(_task), _asset);
    expect(await sameAccount.read(_otherTask), isNull);
    expect(await store(rider: _sibling).read(_task), isNull);
    expect(await store(tenant: _sibling).read(_task), isNull);
    expect(await store(market: 'NG').read(_task), isNull);
    await sameAccount.discard(_task, _differentAsset);
    expect(await owner.read(_task), _asset);
    await expectLater(
      sameAccount.remember(_task, _differentAsset),
      throwsStateError,
    );

    final source = File(
      '${dir.path}/planext4u/${namespace(_tenant, 'IN', _rider)}/task.$_task.p4u',
    );
    final ciphertext = await source.readAsString();
    expect(ciphertext, isNot(contains(_asset)));
    final moved = File(
      '${dir.path}/planext4u/${namespace(_tenant, 'IN', _rider)}/task.$_otherTask.p4u',
    );
    await moved.writeAsString(ciphertext);
    await expectLater(owner.read(_otherTask), throwsStateError);
    expect(await moved.exists(), isTrue);
    await sameAccount.discard(_task, _asset);
    expect(await owner.read(_task), isNull);
    expect(await source.exists(), isFalse);
  });
}
