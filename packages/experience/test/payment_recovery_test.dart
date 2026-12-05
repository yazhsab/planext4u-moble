import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

const tenant = '11111111-1111-4111-8111-111111111111';
const customerA = '22222222-2222-4222-8222-222222222222';
const customerB = '33333333-3333-4333-8333-333333333333';
const paymentA = '44444444-4444-4444-8444-444444444444';
const paymentB = '55555555-5555-4555-8555-555555555555';
const paymentC = '66666666-6666-4666-8666-666666666666';
void main() {
  final changed = throwsA(
    isA<ApiAuthenticationFailure>().having(
      (e) => e.code,
      'code',
      'SESSION_CHANGED',
    ),
  );
  final unavailable = throwsA(isA<PaymentRecoveryUnavailable>());
  test(
    'command journal persists immutable original terms/key across restart and empty owned discovery',
    () async {
      final f = Fixture();
      final a = f.store(customerA);
      final command = PaymentCommandAttempt(
        kind: 'POINTS_REFILL',
        key: paymentA,
        terms: {
          'offer_id': 'offer-1',
          'method': 'RAZORPAY',
          'price_minor': 100,
        },
      );
      await a.saveCommand(command);
      a.close();
      final restarted = f.store(customerA);
      await restarted.acknowledgeOwnedDiscovery();
      expect(await restarted.read(), isNull);
      expect((await restarted.readCommand())!.sameAs(command), isTrue);
      expect(await f.store(customerB).readCommand(), isNull);
      await restarted.saveCommand(
        PaymentCommandAttempt(
          kind: command.kind,
          key: command.key,
          terms: {
            'price_minor': 100,
            'method': 'RAZORPAY',
            'offer_id': 'offer-1',
          },
        ),
      );
      await expectLater(
        restarted.saveCommand(
          PaymentCommandAttempt(
            kind: command.kind,
            key: paymentB,
            terms: command.terms,
          ),
        ),
        throwsA(isA<PaymentCommandConflict>()),
      );
      await expectLater(
        restarted.clearCommand(paymentB),
        throwsA(isA<PaymentCommandConflict>()),
      );
      expect((await restarted.readCommand())!.key, paymentA);
      await restarted.clearCommand(paymentA);
      expect(await restarted.readCommand(), isNull);
    },
  );
  test(
    'closed command write completes before replacement account lifetime saves; no overwrite or purge',
    () async {
      final f = Fixture();
      final old = f.store(customerA);
      final entered = Completer<void>(), release = Completer<void>();
      f.bytes(customerA).onWrite = () async {
        if (!entered.isCompleted) entered.complete();
        await release.future;
      };
      final first = PaymentCommandAttempt(
        kind: 'CATALOG_ORDER',
        key: paymentA,
        terms: {'quote_id': 'quote-1', 'method': 'RAZORPAY'},
      );
      final writing = old.saveCommand(first);
      final rejected = expectLater(writing, changed);
      await entered.future;
      old.close();
      final fresh = f.store(customerA);
      final reading = fresh.readCommand();
      release.complete();
      await rejected;
      expect((await reading)!.sameAs(first), isTrue);
    },
  );
  test(
    'late exact command clear cannot delete a replacement journal in the same owner namespace',
    () async {
      final f = Fixture();
      final old = f.store(customerA);
      final first = PaymentCommandAttempt(
        kind: 'CASH_TOPUP',
        key: paymentA,
        terms: {'amount_minor': 100},
      );
      final second = PaymentCommandAttempt(
        kind: 'BOOKING_BALANCE',
        key: paymentB,
        terms: {'booking_id': 'booking-1'},
      );
      await old.saveCommand(first);
      final entered = Completer<void>(), release = Completer<void>();
      f.bytes(customerA).onDelete = () async {
        entered.complete();
        await release.future;
      };
      final clearing = old.clearCommand(paymentA);
      final rejected = expectLater(clearing, changed);
      await entered.future;
      old.close();
      final fresh = f.store(customerA);
      final saving = fresh.saveCommand(second);
      release.complete();
      await rejected;
      await saving;
      expect((await fresh.readCommand())!.sameAs(second), isTrue);
    },
  );
  test(
    'corrupt command and failed preflight write are retained fail closed without replacement',
    () async {
      final f = Fixture();
      final a = f.store(customerA);
      f.bytes(customerA).failWrite = true;
      final command = PaymentCommandAttempt(
        kind: 'CATALOG_ORDER',
        key: paymentA,
        terms: {'quote_id': 'quote-1'},
      );
      await expectLater(a.saveCommand(command), unavailable);
      f.bytes(customerA).failWrite = false;
      await a.saveCommand(command);
      await f
          .bytes(customerA)
          .inner
          .writeAtomic(
            ScopedEncryptedPaymentRecoveryStore.commandRecordKey,
            Uint8List.fromList([1, 2, 3]),
          );
      await expectLater(a.readCommand(), unavailable);
      await expectLater(a.saveCommand(command), unavailable);
      expect(
        await f
            .bytes(customerA)
            .inner
            .read(ScopedEncryptedPaymentRecoveryStore.commandRecordKey),
        [1, 2, 3],
      );
    },
  );
  test('command snapshots reject nested/raw objects and remain immutable', () {
    final terms = <String, Object?>{'offer_id': 'offer-1'};
    final command = PaymentCommandAttempt(
      kind: 'POINTS_REFILL',
      key: paymentA,
      terms: terms,
    );
    terms['offer_id'] = 'changed';
    expect(command.terms['offer_id'], 'offer-1');
    expect(() => command.terms['offer_id'] = 'changed', throwsUnsupportedError);
    expect(
      () => PaymentCommandAttempt(kind: 'UNKNOWN', key: paymentA, terms: {}),
      throwsFormatException,
    );
    expect(
      () => PaymentCommandAttempt(
        kind: 'CASH_TOPUP',
        key: paymentA,
        terms: {'raw': {}},
      ),
      throwsFormatException,
    );
  });
  test(
    'account namespaces isolate pending IDs and retain unknown same-account state on restart',
    () async {
      final f = Fixture();
      final a = f.store(customerA), b = f.store(customerB);
      await a.save(paymentA);
      await b.save(paymentB);
      a.close();
      final restarted = f.store(customerA);
      expect(await restarted.read(), paymentA);
      expect(await b.read(), paymentB);
      await restarted.clearPayment(paymentA);
      expect(await restarted.read(), isNull);
      expect(await b.read(), paymentB);
      restarted.close();
      b.close();
    },
  );
  test('country and tenant are part of the owner namespace', () async {
    final f = Fixture();
    final a = f.store(customerA);
    final ng = f.store(customerA, country: 'NG');
    await a.save(paymentA);
    expect(await ng.read(), isNull);
    expect(
      ScopedEncryptedPaymentRecoveryStore.namespaceFor(tenant, 'IN', customerA),
      isNot(
        ScopedEncryptedPaymentRecoveryStore.namespaceFor(
          tenant,
          'NG',
          customerA,
        ),
      ),
    );
    for (final values in [
      ['bad', 'IN', customerA],
      [tenant, 'in', customerA],
      [tenant, 'US', customerA],
      [tenant, 'IN', '../customer'],
    ]) {
      expect(
        () => ScopedEncryptedPaymentRecoveryStore.namespaceFor(
          values[0],
          values[1],
          values[2],
        ),
        throwsFormatException,
      );
    }
    a.close();
    ng.close();
  });
  test(
    'separate active instances append and acknowledge exact references without clearing siblings',
    () async {
      final f = Fixture();
      final a = f.store(customerA), second = f.store(customerA);
      await Future.wait([a.save(paymentA), second.save(paymentB)]);
      await a.save(paymentA);
      expect(await a.read(), paymentA);
      await a.clearPayment(paymentA);
      expect(await second.read(), paymentB);
      await expectLater(a.clear(), unavailable);
      expect(await second.read(), paymentB);
      await second.clearPayment(paymentB);
      expect(await a.read(), isNull);
      a.close();
      second.close();
    },
  );
  test(
    'late old write completes before new instance append and cannot replace its journal',
    () async {
      final f = Fixture();
      final a = f.store(customerA);
      await a.save(paymentA);
      final entered = Completer<void>(), release = Completer<void>();
      f.bytes(customerA).onWrite = () {
        f.bytes(customerA).onWrite = null;
        entered.complete();
        return release.future;
      };
      final oldWrite = a.save(paymentB);
      final assertion = expectLater(oldWrite, changed);
      await entered.future;
      a.close();
      final next = f.store(customerA);
      var newWriteDone = false;
      final newWrite = next.save(paymentC).then((_) => newWriteDone = true);
      await Future<void>.delayed(Duration.zero);
      expect(newWriteDone, isFalse);
      release.complete();
      await Future.wait([assertion, newWrite]);
      await expectLater(a.clearPayment(paymentC), changed);
      expect(await next.read(), paymentA);
      await next.clearPayment(paymentA);
      expect(await next.read(), paymentB);
      await next.clearPayment(paymentB);
      expect(await next.read(), paymentC);
      next.close();
    },
  );
  test(
    'late old read cannot deliver an ID after logout or delete a new login record',
    () async {
      final f = Fixture();
      final a = f.store(customerA);
      await a.save(paymentA);
      final entered = Completer<void>(), release = Completer<void>();
      f.bytes(customerA).onRead = () {
        f.bytes(customerA).onRead = null;
        entered.complete();
        return release.future;
      };
      final reading = a.read();
      final assertion = expectLater(reading, changed);
      await entered.future;
      a.close();
      final next = f.store(customerA);
      final saving = next.save(paymentB);
      release.complete();
      await Future.wait([assertion, saving]);
      await expectLater(a.clearPayment(paymentB), changed);
      expect(await next.read(), paymentA);
      await next.clearPayment(paymentA);
      expect(await next.read(), paymentB);
      next.close();
    },
  );
  test(
    'live scope predicate is rechecked after storage waits even before close is called',
    () async {
      final f = Fixture();
      var active = true;
      final a = f.store(customerA, active: () => active);
      await a.save(paymentA);
      final entered = Completer<void>(), release = Completer<void>();
      f.bytes(customerA).onRead = () {
        f.bytes(customerA).onRead = null;
        entered.complete();
        return release.future;
      };
      final reading = a.read();
      final assertion = expectLater(reading, changed);
      await entered.future;
      active = false;
      release.complete();
      await assertion;
      await expectLater(a.save(paymentB), changed);
      a.close();
    },
  );
  test(
    'legacy unattributable pointer remains quarantined encrypted and is never adopted into either account',
    () async {
      final legacyBytes = MemoryBinaryRecordStore(),
          legacyKey = MemoryCacheKeyProvider();
      final legacy = EncryptedRecordStore(
        records: legacyBytes,
        keyProvider: legacyKey,
        namespace: 'customer-payment-recovery',
      );
      final retention = DateTime.utc(9999);
      await legacy.put(
        'pending.payment',
        paymentA,
        expiresAt: retention,
        staleUntil: retention,
      );
      final before = base64Encode((await legacyBytes.read('pending.payment'))!);
      final f = Fixture();
      Future<bool> exists() async =>
          await legacyBytes.read('pending.payment') != null;
      final a = f.store(customerA, legacy: exists),
          b = f.store(customerB, legacy: exists);
      await expectLater(a.read(), throwsA(isA<PaymentRecoveryQuarantined>()));
      await expectLater(b.read(), throwsA(isA<PaymentRecoveryQuarantined>()));
      await b.save(paymentB);
      expect(await b.read(), paymentB);
      await b.clearPayment(paymentB);
      await expectLater(b.read(), throwsA(isA<PaymentRecoveryQuarantined>()));
      a.close();
      b.close();
      expect(
        base64Encode((await legacyBytes.read('pending.payment'))!),
        before,
      );
      expect((await legacy.get('pending.payment', (v) => v)).value, paymentA);
    },
  );
  test(
    'wrong owner metadata is rejected and retained, never replaced by a new pending payment',
    () async {
      final f = Fixture();
      final records = f.records(customerA);
      final retention = DateTime.utc(9999);
      await records.put(
        ScopedEncryptedPaymentRecoveryStore.recordKey,
        {
          'schema': 1,
          'tenant_id': tenant,
          'country': 'IN',
          'customer_id': customerB,
          'payment_ids': [paymentB],
        },
        expiresAt: retention,
        staleUntil: retention,
      );
      final before = base64Encode(
        (await f
            .bytes(customerA)
            .read(ScopedEncryptedPaymentRecoveryStore.recordKey))!,
      );
      final a = f.store(customerA);
      await expectLater(a.read(), unavailable);
      await expectLater(a.save(paymentA), unavailable);
      expect(
        base64Encode(
          (await f
              .bytes(customerA)
              .read(ScopedEncryptedPaymentRecoveryStore.recordKey))!,
        ),
        before,
      );
      a.close();
    },
  );
  test(
    'corrupt pending evidence survives read/save/clear failures and restart',
    () async {
      final f = Fixture();
      f
          .bytes(customerA)
          .inner
          .corrupt(ScopedEncryptedPaymentRecoveryStore.recordKey);
      final a = f.store(customerA);
      await expectLater(a.read(), unavailable);
      await expectLater(a.save(paymentA), unavailable);
      await expectLater(a.clearPayment(paymentA), unavailable);
      a.close();
      final next = f.store(customerA);
      await expectLater(next.read(), unavailable);
      expect(
        f
            .bytes(customerA)
            .inner
            .contains(ScopedEncryptedPaymentRecoveryStore.recordKey),
        isTrue,
      );
      next.close();
    },
  );
  test(
    'storage write failure retains prior pending ID and does not poison the shared queue',
    () async {
      final f = Fixture();
      final a = f.store(customerA);
      await a.save(paymentA);
      f.bytes(customerA).failWrite = true;
      await expectLater(a.save(paymentB), throwsA(anything));
      f.bytes(customerA).failWrite = false;
      final next = f.store(customerA);
      await next.save(paymentB);
      expect(await next.read(), paymentA);
      await next.clearPayment(paymentA);
      expect(await next.read(), paymentB);
      a.close();
      next.close();
    },
  );
  test(
    'bounded index fails explicitly without evicting earlier financial hints',
    () async {
      final f = Fixture();
      final retention = DateTime.utc(9999);
      final ids = List.generate(
        ScopedEncryptedPaymentRecoveryStore.maxPending,
        (i) =>
            '77777777-7777-4777-8777-${i.toRadixString(16).padLeft(12, '0')}',
      );
      await f
          .records(customerA)
          .put(
            ScopedEncryptedPaymentRecoveryStore.recordKey,
            {
              'schema': 1,
              'tenant_id': tenant,
              'country': 'IN',
              'customer_id': customerA,
              'payment_ids': ids,
            },
            expiresAt: retention,
            staleUntil: retention,
          );
      final before = base64Encode(
        (await f
            .bytes(customerA)
            .read(ScopedEncryptedPaymentRecoveryStore.recordKey))!,
      );
      final a = f.store(customerA);
      await expectLater(a.save(paymentA), unavailable);
      expect(await a.read(), ids.first);
      expect(
        base64Encode(
          (await f
              .bytes(customerA)
              .read(ScopedEncryptedPaymentRecoveryStore.recordKey))!,
        ),
        before,
      );
      a.close();
    },
  );
}

final class Fixture {
  final _bytes = <String, Bytes>{};
  final _keys = <String, MemoryCacheKeyProvider>{};
  String namespace(String id, String country) =>
      ScopedEncryptedPaymentRecoveryStore.namespaceFor(tenant, country, id);
  Bytes bytes(String id, {String country = 'IN'}) =>
      _bytes.putIfAbsent(namespace(id, country), Bytes.new);
  EncryptedRecordStore records(String id, {String country = 'IN'}) =>
      EncryptedRecordStore(
        records: bytes(id, country: country),
        keyProvider: _keys.putIfAbsent(
          namespace(id, country),
          MemoryCacheKeyProvider.new,
        ),
        namespace: namespace(id, country),
        maxPlaintextBytes: 128 << 10,
      );
  ScopedEncryptedPaymentRecoveryStore store(
    String id, {
    String country = 'IN',
    bool Function()? active,
    Future<bool> Function()? legacy,
  }) => ScopedEncryptedPaymentRecoveryStore(
    records(id, country: country),
    tenantId: tenant,
    country: country,
    customerId: id,
    isScopeActive: active ?? () => true,
    hasLegacyUnscopedRecovery: legacy,
  );
}

final class Bytes implements BinaryRecordStore {
  final inner = MemoryBinaryRecordStore();
  Future<void> Function()? onRead, onWrite, onDelete;
  bool failWrite = false;
  @override
  Future<Uint8List?> read(String key) async {
    await onRead?.call();
    return inner.read(key);
  }

  @override
  Future<void> writeAtomic(String key, Uint8List value) async {
    if (failWrite) throw StateError('storage unavailable');
    await onWrite?.call();
    await inner.writeAtomic(key, value);
  }

  @override
  Future<void> delete(String key) async {
    await onDelete?.call();
    await inner.delete(key);
  }

  @override
  Future<void> clear() => inner.clear();
}
