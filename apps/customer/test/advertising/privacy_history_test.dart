import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_customer/advertising/admission.dart';
import 'package:planext4u_customer/advertising/privacy_history.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

import 'admission_test.dart' show FakeSdk, placement;
import 'runtime_test.dart' show Fixture, close, settle;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  CustomerAdsController controller(
    FakeSdk sdk,
    AdPrivacyHistory history, {
    bool advertising = false,
    bool Function()? active,
  }) => CustomerAdsController(
    sdk: sdk,
    privacyHistory: history,
    hasAdvertisingConsent: (_) => advertising,
    hasAnalyticsConsent: () => false,
    isPrivacyActionAllowed: active,
  );
  EncryptedAdPrivacyHistoryStore encrypted(
    BinaryRecordStore records,
    CacheKeyProvider key,
  ) => EncryptedAdPrivacyHistoryStore(
    EncryptedRecordStore(
      records: records,
      keyProvider: key,
      namespace: EncryptedAdPrivacyHistoryStore.namespace,
    ),
  );

  test(
    'encrypted two-boolean marker restores explicit privacy after restart and withdrawal',
    () async {
      final bytes = MemoryBinaryRecordStore(), key = MemoryCacheKeyProvider();
      final first = AdPrivacyHistory(encrypted(bytes, key));
      final sdk = FakeSdk()..privacyRequired = true;
      final original = controller(sdk, first, advertising: true);
      await original.update(placement(), width: 320);
      expect(first.participated, isTrue);
      expect(first.lastRequired, isTrue);
      final raw = utf8.decode(
        (await bytes.read(EncryptedAdPrivacyHistoryStore.recordKey))!,
      );
      expect(raw, isNot(contains('participated')));
      expect(raw, isNot(contains('required')));
      original.dispose();
      first.dispose();
      final restarted = AdPrivacyHistory(encrypted(bytes, key));
      final nextSdk = FakeSdk()..privacyRequired = true;
      final next = controller(nextSdk, restarted);
      expect(await restarted.load(), isTrue);
      await next.update(null, width: 320);
      expect(nextSdk.calls, isEmpty);
      await next.showPrivacyOptions();
      expect(nextSdk.calls, ['privacyRefresh', 'privacyForm']);
      expect(next.banner, isNull);
      next.dispose();
      restarted.dispose();
    },
  );

  test(
    'fresh installation and never-participated records cause zero SDK calls',
    () async {
      final history = AdPrivacyHistory(Store());
      final sdk = FakeSdk();
      final c = controller(sdk, history);
      await history.load();
      await c.showPrivacyOptions();
      await c.update(null, width: 320);
      expect(history.participated, isFalse);
      expect(sdk.calls, isEmpty);
      c.dispose();
      history.dispose();
    },
  );

  test(
    'unreadable history is preserved and cannot authorize any SDK interaction',
    () async {
      final bytes = MemoryBinaryRecordStore()
        ..corrupt(EncryptedAdPrivacyHistoryStore.recordKey);
      final key = MemoryCacheKeyProvider();
      final history = AdPrivacyHistory(encrypted(bytes, key));
      final sdk = FakeSdk();
      final c = controller(sdk, history, advertising: true);
      await c.update(placement(), width: 320);
      await c.showPrivacyOptions();
      expect(history.failed, isTrue);
      expect(sdk.calls, isEmpty);
      expect(bytes.contains(EncryptedAdPrivacyHistoryStore.recordKey), isTrue);
      c.dispose();
      history.dispose();
      final restarted = AdPrivacyHistory(encrypted(bytes, key));
      expect(await restarted.load(), isFalse);
      expect(restarted.participated, isFalse);
      restarted.dispose();
    },
  );

  test(
    'failed durable attempt marker prevents UMP and all ad initialization',
    () async {
      final store = Store()..failWrite = true;
      final history = AdPrivacyHistory(store), sdk = FakeSdk();
      final c = controller(sdk, history, advertising: true);
      await c.update(placement(), width: 320);
      expect(sdk.calls, ['native']);
      expect(history.failed, isTrue);
      expect(store.value, isNull);
      expect(c.banner, isNull);
      c.dispose();
      history.dispose();
    },
  );

  test(
    'attempt marker commits before UMP; disposal cannot start a late provider action',
    () async {
      final entered = Completer<void>(), release = Completer<void>();
      final store = Store();
      store.onWrite = () {
        store.onWrite = null;
        entered.complete();
        return release.future;
      };
      final history = AdPrivacyHistory(store), sdk = FakeSdk();
      final c = controller(sdk, history, advertising: true);
      final update = c.update(placement(), width: 320);
      await entered.future;
      expect(sdk.calls, ['native']);
      c.dispose();
      history.dispose();
      release.complete();
      await update;
      expect(sdk.calls, ['native']);
      expect(store.value?.participated, isTrue);
      // This conservative marker covers an uncertain provider attempt only. It
      // grants no ad authority, but lets the user explicitly inspect privacy.
      final next = AdPrivacyHistory(store),
          nextSdk = FakeSdk()..privacyRequired = true;
      final nextController = controller(nextSdk, next);
      await next.load();
      expect(nextSdk.calls, isEmpty);
      await nextController.showPrivacyOptions();
      expect(nextSdk.calls, ['privacyRefresh', 'privacyForm']);
      nextController.dispose();
      next.dispose();
    },
  );

  test(
    'fresh provider status overrides a stale required marker without showing a form',
    () async {
      final history = AdPrivacyHistory(
        Store()
          ..value = const AdPrivacyRecord(participated: true, required: true),
      );
      final sdk = FakeSdk()..privacyRequired = false;
      final c = controller(sdk, history);
      await c.showPrivacyOptions();
      expect(sdk.calls, ['privacyRefresh']);
      expect(history.lastRequired, isFalse);
      expect(history.participated, isTrue);
      c.dispose();
      history.dispose();
    },
  );

  test(
    'failed fresh provider lookup never falls back to historical required state',
    () async {
      final history = AdPrivacyHistory(
        Store()
          ..value = const AdPrivacyRecord(participated: true, required: true),
      );
      final sdk = FakeSdk()..privacyUpdate = Completer<bool>();
      final c = controller(sdk, history);
      final showing = c.showPrivacyOptions();
      await Future<void>.delayed(Duration.zero);
      sdk.privacyUpdate!.completeError(StateError('provider unavailable'));
      await showing;
      expect(sdk.calls, ['privacyRefresh']);
      expect(c.privacyOptionsBusy, isFalse);
      c.dispose();
      history.dispose();
    },
  );

  test(
    'privacy refresh after scope disposal cannot present a form to the next account',
    () async {
      final history = AdPrivacyHistory(
        Store()
          ..value = const AdPrivacyRecord(participated: true, required: true),
      );
      final sdk = FakeSdk()..privacyUpdate = Completer<bool>();
      var active = true;
      final c = controller(sdk, history, active: () => active);
      final showing = c.showPrivacyOptions();
      await Future<void>.delayed(Duration.zero);
      active = false;
      c.dispose();
      sdk.privacyUpdate!.complete(true);
      await showing;
      expect(sdk.calls, ['privacyRefresh']);
      history.dispose();
    },
  );

  test(
    'privacy action is single flight even while local history read is pending',
    () async {
      final read = Completer<AdPrivacyRecord?>();
      final history = AdPrivacyHistory(Store()..onRead = () => read.future);
      final sdk = FakeSdk()..privacyRequired = true;
      final c = controller(sdk, history);
      final first = c.showPrivacyOptions(), second = c.showPrivacyOptions();
      read.complete(const AdPrivacyRecord(participated: true, required: true));
      await Future.wait([first, second]);
      expect(sdk.calls, ['privacyRefresh', 'privacyForm']);
      c.dispose();
      history.dispose();
    },
  );

  test(
    'new scoped history waits for an old encrypted atomic write before reading',
    () async {
      final bytes = DelayedBytes(), key = MemoryCacheKeyProvider();
      final first = AdPrivacyHistory(encrypted(bytes, key));
      await first.load();
      final writing = first.noteAttempt();
      await bytes.entered.future;
      first.dispose();
      final next = AdPrivacyHistory(encrypted(bytes, key));
      var loaded = false;
      final loading = next.load().then((value) {
        loaded = true;
        return value;
      });
      await Future<void>.delayed(Duration.zero);
      expect(loaded, isFalse);
      bytes.release.complete();
      await writing;
      expect(await loading, isTrue);
      expect(next.participated, isTrue);
      next.dispose();
    },
  );

  test(
    'late local restore cannot notify a disposed history or enable SDK calls',
    () async {
      final read = Completer<AdPrivacyRecord?>();
      final history = AdPrivacyHistory(Store()..onRead = () => read.future);
      var notified = 0;
      history.addListener(() => notified++);
      final restoring = history.load();
      history.dispose();
      read.complete(const AdPrivacyRecord(participated: true, required: true));
      expect(await restoring, isFalse);
      expect(notified, 0);
    },
  );

  test(
    'record decoder rejects saved grants and impossible historical state',
    () {
      for (final value in [
        {'participated': true, 'required': true, 'consent': 'GRANTED'},
        {'participated': false, 'required': true},
        {'participated': 'yes', 'required': false},
      ]) {
        expect(() => AdPrivacyRecord.fromJson(value), throwsFormatException);
      }
    },
  );

  testWidgets(
    'cold withdrawn session restores explicit account entry with zero automatic SDK or remote calls',
    (tester) async {
      final store = Store()
        ..value = const AdPrivacyRecord(participated: true, required: true);
      final f = Fixture(privacyHistory: AdPrivacyHistory(store));
      f.choices.granted = false;
      f.remote.off = true;
      f.sdk.privacyRequired = true;
      await f.initialize();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => f.coordinator.buildPrivacyOptions(context),
            ),
          ),
        ),
      );
      await settle(tester);
      expect(find.text('Advertising privacy choices'), findsOneWidget);
      expect(f.sdk.calls, isEmpty);
      expect(f.remote.calls, 0);
      await tester.tap(find.text('Advertising privacy choices'));
      await settle(tester);
      expect(f.sdk.calls, ['privacyRefresh', 'privacyForm']);
      expect(f.remote.calls, 0);
      await close(tester, f);
      final next = Fixture(privacyHistory: AdPrivacyHistory(store));
      next.choices.granted = false;
      await next.initialize();
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) =>
                Scaffold(body: next.coordinator.buildPrivacyOptions(context)),
          ),
        ),
      );
      await settle(tester);
      expect(find.text('Advertising privacy choices'), findsOneWidget);
      expect(next.sdk.calls, isEmpty);
      await close(tester, next);
    },
  );

  testWidgets(
    'local read failure offers a local-only retry before explicit provider access',
    (tester) async {
      final store = Store()..failRead = true;
      final f = Fixture(privacyHistory: AdPrivacyHistory(store));
      f.choices.granted = false;
      await f.initialize();
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) =>
                Scaffold(body: f.coordinator.buildPrivacyOptions(context)),
          ),
        ),
      );
      await settle(tester);
      expect(find.text('Retry advertising privacy settings'), findsOneWidget);
      store.failRead = false;
      store.value = const AdPrivacyRecord(participated: true, required: true);
      await tester.tap(find.text('Retry advertising privacy settings'));
      await settle(tester);
      expect(find.text('Advertising privacy choices'), findsOneWidget);
      expect(f.sdk.calls, isEmpty);
      await close(tester, f);
    },
  );

  testWidgets(
    'backgrounding during explicit UMP refresh prevents later form presentation',
    (tester) async {
      final store = Store()
        ..value = const AdPrivacyRecord(participated: true, required: true);
      final f = Fixture(privacyHistory: AdPrivacyHistory(store));
      await f.initialize();
      f.sdk.privacyUpdate = Completer<bool>();
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) =>
                Scaffold(body: f.coordinator.buildPrivacyOptions(context)),
          ),
        ),
      );
      await settle(tester);
      final showing = f.coordinator.showPrivacyOptions();
      await settle(tester);
      f.coordinator.didChangeAppLifecycleState(AppLifecycleState.paused);
      f.sdk.privacyUpdate!.complete(true);
      await showing;
      await settle(tester);
      expect(f.sdk.calls, ['privacyRefresh']);
      f.coordinator.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await close(tester, f);
    },
  );
}

final class Store implements AdPrivacyHistoryStore {
  AdPrivacyRecord? value;
  bool failRead = false, failWrite = false;
  Future<AdPrivacyRecord?> Function()? onRead;
  Future<void> Function()? onWrite;
  @override
  Future<AdPrivacyRecord?> read() async {
    if (failRead) throw StateError('local read failed');
    return onRead == null ? value : onRead!();
  }

  @override
  Future<void> write(AdPrivacyRecord record) async {
    if (failWrite) throw StateError('local write failed');
    await onWrite?.call();
    value = record;
  }
}

final class DelayedBytes implements BinaryRecordStore {
  final inner = MemoryBinaryRecordStore();
  final entered = Completer<void>(), release = Completer<void>();
  @override
  Future<Uint8List?> read(String key) => inner.read(key);
  @override
  Future<void> writeAtomic(String key, Uint8List value) async {
    entered.complete();
    await release.future;
    await inner.writeAtomic(key, value);
  }

  @override
  Future<void> clear() => inner.clear();
  @override
  Future<void> delete(String key) => inner.delete(key);
}
