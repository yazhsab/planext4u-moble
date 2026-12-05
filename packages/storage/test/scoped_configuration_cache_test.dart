import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

void main() {
  test('namespace binds exact tenant country origin and requested locale', () {
    final values = <String>{};
    for (final s in [
      ('https://a.test', 'Tenant', 'IN', 'en'),
      ('https://a.test', 'Tenant', 'IN', 'ta'),
      ('https://a.test', 'tenant', 'IN', 'en'),
      ('https://a.test', 'Tenant', 'NG', 'en'),
      ('https://b.test', 'Tenant', 'IN', 'en'),
      ('https://a.test', null, 'IN', 'en'),
    ]) {
      values.add(
        ScopedConfigurationCache.namespaceFor(
          s.$1,
          s.$2,
          s.$3,
          s.$4,
          'IOS',
          '1.0.0',
        ),
      );
    }
    values.add(
      ScopedConfigurationCache.namespaceFor(
        'https://a.test',
        'Tenant',
        'IN',
        'en',
        'ANDROID',
        '1.0.0',
      ),
    );
    values.add(
      ScopedConfigurationCache.namespaceFor(
        'https://a.test',
        'Tenant',
        'IN',
        'en',
        'IOS',
        '2.0.0',
      ),
    );
    expect(values, hasLength(8));
    expect(values.any((s) => s.contains('Tenant')), isFalse);
  });
  test('encrypted cache survives restart only within embedded scope', () async {
    final records = MemoryBinaryRecordStore(), keys = MemoryCacheKeyProvider();
    EncryptedRecordStore store() => EncryptedRecordStore(
      records: records,
      keyProvider: keys,
      namespace: 'test-bootstrap',
    );
    ScopedConfigurationCache cache(String locale) => ScopedConfigurationCache(
      backendOrigin: 'https://a.test',
      tenantId: 'Tenant',
      country: 'IN',
      locale: locale,
      platform: 'IOS',
      appVersion: '1.0.0',
      records: store(),
    );
    await cache(
      'en',
    ).write({'revision': 1, 'authored_title': 'Original title'});
    expect(
      utf8.decode((await records.read('configuration'))!),
      isNot(contains('Original title')),
    );
    expect((await cache('en').read())?['revision'], 1);
    expect(await cache('ta').read(), isNull);
  });
  test(
    'parallel scoped adapters serialize writes across key creation and atomic replace',
    () async {
      final records = _DelayedRecords(), keys = MemoryCacheKeyProvider();
      ScopedConfigurationCache cache() => ScopedConfigurationCache(
        backendOrigin: 'https://a.test',
        tenantId: 'Tenant',
        country: 'IN',
        locale: 'en',
        platform: 'IOS',
        appVersion: '1.0.0',
        records: EncryptedRecordStore(
          records: records,
          keyProvider: keys,
          namespace: 'concurrent-bootstrap',
        ),
      );
      final first = cache().write({'revision': 1});
      await records.started.future;
      final second = cache().write({'revision': 2});
      await Future<void>.delayed(Duration.zero);
      expect(records.writes, 1);
      records.release.complete();
      await Future.wait([first, second]);
      expect((await cache().read())?['revision'], 2);
    },
  );
  test('malformed scope cannot create an alias or include token URLs', () {
    for (final origin in [
      'https://user:secret@a.test',
      'https://a.test?token=x',
      'https://a.test/path',
    ]) {
      expect(
        () => ScopedConfigurationCache.namespaceFor(
          origin,
          'Tenant',
          'IN',
          'en',
          'IOS',
          '1.0.0',
        ),
        throwsFormatException,
      );
    }
  });
}

class _DelayedRecords implements BinaryRecordStore {
  final inner = MemoryBinaryRecordStore(),
      started = Completer<void>(),
      release = Completer<void>();
  int writes = 0;
  @override
  Future<Uint8List?> read(String key) => inner.read(key);
  @override
  Future<void> writeAtomic(String key, Uint8List value) async {
    writes++;
    if (writes == 1) {
      started.complete();
      await release.future;
    }
    await inner.writeAtomic(key, value);
  }

  @override
  Future<void> delete(String key) => inner.delete(key);
  @override
  Future<void> clear() => inner.clear();
}
