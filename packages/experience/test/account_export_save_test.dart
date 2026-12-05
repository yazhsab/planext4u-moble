import 'dart:async';

import 'package:flutter/services.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const channel = MethodChannel(PlatformAccountExportSaver.channelName);
const codec = StandardMethodCodec();
Future<bool> authorize(String id) {
  final done = Completer<bool>();
  ServicesBinding.instance.channelBuffers.push(
    PlatformAccountExportSaver.channelName,
    codec.encodeMethodCall(MethodCall('authorize', {'request_id': id})),
    (data) {
      if (data == null) {
        done.complete(false);
        return;
      }
      done.complete(codec.decodeEnvelope(data) == true);
    },
  );
  return done.future;
}

final bytes = Uint8List.fromList([80, 75, 3, 4, 1, 2, 3]);
final expiry = DateTime.utc(2100);
final hash = crypto.sha256.convert(bytes).toString();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final sessionChanged = throwsA(
    isA<ApiAuthenticationFailure>().having(
      (e) => e.code,
      'code',
      'SESSION_CHANGED',
    ),
  );
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  Future<bool> save(
    PlatformAccountExportSaver saver,
    Future<bool> Function() approval,
  ) => saver.save(
    bytes: bytes,
    fileName: 'P4U-account-data.zip',
    sha256: hash,
    expiresAt: expiry,
    authorize: approval,
  );

  test(
    'constructor and closing an unused saver make zero native calls',
    () async {
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls++;
        return null;
      });
      final saver = PlatformAccountExportSaver(isScopeActive: () => true);
      await saver.close();
      expect(calls, 0);
    },
  );
  test(
    'one explicit save exposes no account/token/URL and requires post-picker authorization',
    () async {
      final calls = <String>[];
      var approved = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        final args = Map<Object?, Object?>.from(call.arguments as Map);
        expect(args.keys.toSet(), {
          'request_id',
          'bytes',
          'byte_length',
          'sha256',
          'file_name',
          'expires_at_ms',
        });
        expect(args['byte_length'], bytes.length);
        expect(args['bytes'], bytes);
        expect(await authorize(args['request_id']! as String), isTrue);
        return true;
      });
      final saver = PlatformAccountExportSaver(isScopeActive: () => true);
      expect(
        await save(saver, () async {
          approved++;
          return true;
        }),
        isTrue,
      );
      expect(calls, ['save']);
      expect(approved, 1);
      await saver.close();
      expect(calls, ['save']);
    },
  );
  test(
    'native picker cancellation returns false and never asks to open or share',
    () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return false;
      });
      final saver = PlatformAccountExportSaver(isScopeActive: () => true);
      expect(await save(saver, () async => true), isFalse);
      await saver.close();
      expect(calls, ['save']);
    },
  );
  test(
    'scope invalidated during post-picker authority await never approves write',
    () async {
      var active = true;
      final entered = Completer<void>(), approval = Completer<bool>();
      var writes = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'cancel') return null;
        final id = (call.arguments as Map)['request_id']! as String;
        final allowed = await authorize(id);
        if (allowed) writes++;
        return allowed;
      });
      final saver = PlatformAccountExportSaver(isScopeActive: () => active);
      final saving = save(saver, () {
        entered.complete();
        return approval.future;
      });
      final done = expectLater(saving, sessionChanged);
      await entered.future;
      active = false;
      approval.complete(true);
      await done;
      expect(writes, 0);
      await saver.close();
    },
  );
  test(
    'dispose cancels exact pending native request and late acknowledgement cannot reach new scope',
    () async {
      final entered = Completer<String>(), native = Completer<bool>();
      final cancels = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        final id = (call.arguments as Map)['request_id']! as String;
        if (call.method == 'cancel') {
          cancels.add(id);
          return null;
        }
        entered.complete(id);
        return native.future;
      });
      final saver = PlatformAccountExportSaver(isScopeActive: () => true);
      final saving = save(saver, () async => true);
      final done = expectLater(saving, sessionChanged);
      final id = await entered.future;
      await saver.close();
      await done;
      expect(await authorize(id), isFalse);
      native.complete(true);
      await Future<void>.delayed(Duration.zero);
      await saver.close();
      expect(cancels, [id]);
    },
  );
  test(
    'new account instance never adopts an old request callback or receives its cancellation',
    () async {
      final oldEntered = Completer<String>(), oldResult = Completer<bool>();
      final cancels = <String>[];
      String? newId;
      messenger.setMockMethodCallHandler(channel, (call) async {
        final id = (call.arguments as Map)['request_id']! as String;
        if (call.method == 'cancel') {
          cancels.add(id);
          return null;
        }
        if (!oldEntered.isCompleted) {
          oldEntered.complete(id);
          return oldResult.future;
        }
        newId = id;
        return authorize(id);
      });
      final a = PlatformAccountExportSaver(isScopeActive: () => true),
          b = PlatformAccountExportSaver(isScopeActive: () => true);
      final savingA = save(a, () async => false);
      final done = expectLater(savingA, sessionChanged);
      final oldId = await oldEntered.future;
      await a.close();
      await done;
      expect(await save(b, () async => true), isTrue);
      expect(newId, isNot(oldId));
      expect(await authorize(oldId), isFalse);
      expect(cancels, [oldId]);
      oldResult.complete(false);
      await b.close();
    },
  );
  test(
    'invalid basename and oversized payload are rejected before any platform request',
    () async {
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls++;
        return null;
      });
      final saver = PlatformAccountExportSaver(isScopeActive: () => true);
      await expectLater(
        saver.save(
          bytes: bytes,
          fileName: '../private.zip',
          sha256: hash,
          expiresAt: expiry,
          authorize: () async => true,
        ),
        throwsFormatException,
      );
      await expectLater(
        saver.save(
          bytes: Uint8List((32 << 20) + 1),
          fileName: 'safe.zip',
          sha256: hash,
          expiresAt: expiry,
          authorize: () async => true,
        ),
        throwsFormatException,
      );
      expect(calls, 0);
      await saver.close();
    },
  );
}
