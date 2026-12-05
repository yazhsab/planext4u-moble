import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

const tenant = '10000000-0000-4000-8000-000000000001';
const account = '20000000-0000-4000-8000-000000000001';
const jobId = '30000000-0000-4000-8000-000000000001';
const jobTwo = '30000000-0000-4000-8000-000000000002';
final zip = Uint8List.fromList([80, 75, 3, 4, 1, 2, 3, 4, 5, 6]);
final expiry = DateTime.utc(2030, 1, 2);
Map<String, Object?> jobJson({
  String id = jobId,
  String status = 'READY',
  bool partial = false,
}) => {
  'id': id,
  'status': status,
  'created_at': '2030-01-01T00:00:00Z',
  'updated_at': '2030-01-01T00:00:00Z',
  'cutoff_at': '2030-01-01T00:00:00Z',
  'expires_at': expiry.toIso8601String(),
  'consistency': accountExportConsistency,
  'datasets': [
    {
      'id': 'identity.profile',
      'schema_version': 'v1',
      'status': status == 'READY' && !partial ? 'COMPLETE' : 'PENDING',
      'record_count': status == 'READY' ? 2 : 0,
      'page_count': status == 'READY' ? 1 : 0,
    },
  ],
  'can_resume': status == 'AUTH_REQUIRED',
  'can_download': status == 'READY',
  if (status == 'READY')
    'artifact': {
      'sha256': crypto.sha256.convert(zip).toString(),
      'byte_length': zip.length,
      'content_type': 'application/zip',
      'file_name': 'P4U-account-data.zip',
      'expires_at': expiry.toIso8601String(),
      'manifest_sha256': 'a' * 64,
    },
};
AccountExportJob job({String id = jobId, String status = 'READY'}) =>
    AccountExportJob.fromJson(jobJson(id: id, status: status));

void main() {
  test(
    'READY cannot expose partial datasets, unsafe filenames or oversized artifacts',
    () {
      expect(
        () => AccountExportJob.fromJson(jobJson(partial: true)),
        throwsFormatException,
      );
      for (final replacement in <Map<String, Object?>>[
        {'file_name': '../../outside.zip'},
        {'sha256': 'not-a-digest'},
        {'byte_length': (32 << 20) + 1},
        {'content_type': 'text/html'},
      ]) {
        final json = jobJson(),
            artifact = Map<String, Object?>.from(jobJson()['artifact']! as Map);
        artifact.addAll(replacement);
        json['artifact'] = artifact;
        expect(() => AccountExportJob.fromJson(json), throwsFormatException);
      }
      expect(
        () => AccountExportJob.fromJson({
          ...jobJson(),
          'consistency': 'atomic-snapshot',
        }),
        throwsFormatException,
      );
    },
  );
  test(
    'API requests are fixed-purpose, scoped and bounded without bearer URLs',
    () async {
      final t = Transport();
      final api = AccountExportApi(
        ApiClient(
          baseUrl: Uri.parse('https://example.test'),
          transport: t,
          authSession: Auth(),
        ),
      );
      await api.create('export-command-stable-001');
      await api.resume(jobId, 'export-resume-stable-001');
      await api.list(after: 'opaque-original-cursor');
      await api.detail(jobId);
      expect(await api.download(job(), ApiCancellationToken()), zip);
      for (final r in t.requests) {
        expect(r.headers['Authorization'], 'Bearer synthetic-current-token');
        expect(r.url.query, isNot(contains('synthetic-current-token')));
      }
      expect(jsonDecode(utf8.decode(t.requests[0].body!)), {
        'purpose': accountExportPurpose,
      });
      expect(
        t.requests[0].headers['Idempotency-Key'],
        'export-command-stable-001',
      );
      expect(t.requests[1].url.path, '/v1/me/data-export-jobs/$jobId/resume');
      expect(t.requests[2].url.queryParameters, {
        'limit': '50',
        'after': 'opaque-original-cursor',
      });
      expect(
        t.requests.last.url.path,
        '/v1/me/data-export-jobs/$jobId/download',
      );
      expect(t.requests.last.maxResponseBytes, zip.length);
      expect(t.timeouts.last, const Duration(seconds: 60));
    },
  );
  test(
    'download rejects wrong MIME, missing length, accepted and partial responses',
    () async {
      for (final mode in ['mime', 'length', 'accepted', 'partial']) {
        final t = Transport()..downloadMode = mode;
        final api = AccountExportApi(
          ApiClient(
            baseUrl: Uri.parse('https://example.test'),
            transport: t,
            authSession: Auth(),
          ),
        );
        await expectLater(
          api.download(job(), ApiCancellationToken()),
          throwsA(anyOf(isA<FormatException>(), isA<ApiContractFailure>())),
        );
        expect(t.requests, hasLength(1));
      }
    },
  );
  test(
    'request key is durable before POST and rapid double tap cannot create twice',
    () async {
      final gate = GateRecords(), f = Fixture(journalBytes: gate);
      final c = f.controller();
      addTearDown(c.dispose);
      await c.loadJobs();
      final requesting = c.create();
      await gate.entered.future;
      expect(f.remote.createKeys, isEmpty);
      expect(await c.create(), isNull);
      gate.release.complete();
      expect((await requesting)!.id, jobId);
      expect(f.remote.createKeys, hasLength(1));
      expect(await f.store().readCommand(), isNull);
    },
  );
  test(
    'lost ACK and empty listing preserve original same-key request across restart',
    () async {
      final f = Fixture();
      f.remote.loseCreate = true;
      final a = f.controller();
      await a.loadJobs();
      expect(await a.create(), isNull);
      final key = f.remote.createKeys.single;
      final pending = await f.store().readCommand();
      expect(pending!.key, key);
      await a.close();
      f.remote.loseCreate = false;
      final b = f.controller();
      addTearDown(b.dispose);
      await b.loadJobs();
      expect(b.jobs, isEmpty);
      expect(b.hasPendingRequest, isTrue);
      expect(b.canCreate, isFalse);
      expect(await b.create(), isNull);
      expect((await b.recoverRequest())!.id, jobId);
      expect(f.remote.createKeys, [key, key]);
      expect(await f.store().readCommand(), isNull);
    },
  );
  test(
    'generic conflicts and disabled service never discard an original create key',
    () async {
      final f = Fixture();
      f.remote.createError = const ApiConflictFailure(
        code: 'IDEMPOTENCY_KEY_REUSED',
        message: 'Changed.',
        correlationId: 'test',
        retryable: false,
      );
      final c = f.controller();
      addTearDown(c.dispose);
      await c.loadJobs();
      expect(await c.create(), isNull);
      final key = (await f.store().readCommand())!.key;
      f.remote.listError = const ApiDependencyFailure(
        code: 'EXPORT_DISABLED',
        message: 'Unavailable.',
        correlationId: 'test',
        retryable: true,
        statusCode: 503,
      );
      await c.loadJobs();
      expect(c.hasPendingRequest, isTrue);
      expect(await c.recoverRequest(), isNull);
      expect((await f.store().readCommand())!.key, key);
      expect(f.remote.createKeys, [key, key]);
    },
  );
  test(
    'AUTH_REQUIRED resume keeps original job and key after a lost acknowledgement',
    () async {
      final f = Fixture();
      f.remote.current = job(status: 'AUTH_REQUIRED');
      f.remote.loseResume = true;
      final a = f.controller();
      await a.loadJobs();
      expect(await a.resume(jobId), isNull);
      final command = (await f.store().readCommand())!;
      expect(command.jobId, jobId);
      await a.close();
      f.remote.loseResume = false;
      final b = f.controller();
      addTearDown(b.dispose);
      await b.loadJobs();
      expect((await b.recoverRequest())!.id, jobId);
      expect(f.remote.resumeKeys, [command.key, command.key]);
      expect(f.remote.createKeys, isEmpty);
    },
  );
  test(
    'durable terminal or READY resume observations release only their correlated key without false resumed message',
    () async {
      for (final status in ['EXPIRED', 'FAILED', 'READY']) {
        final f = Fixture();
        f.remote.current = job(status: 'AUTH_REQUIRED');
        f.remote.resumeResponse = job(status: status);
        final c = f.controller();
        await c.loadJobs();
        expect((await c.resume(jobId))!.status.wire, status);
        expect(await f.store().readCommand(), isNull);
        expect(c.hasPendingRequest, isFalse);
        expect(c.notice, switch (status) {
          'EXPIRED' => AccountExportNotice.expired,
          'FAILED' => AccountExportNotice.failed,
          _ => AccountExportNotice.ready,
        });
        expect(f.remote.downloads, 0);
        expect(f.saver.writes, 0);
        await c.close();
      }
    },
  );
  test(
    'privacy owner disposes its optional export child and native saver exactly once',
    () async {
      final f = Fixture();
      final child = f.controller();
      final privacy = AccountPrivacyController(SummaryRemote(), exports: child);
      await child.close();
      privacy.dispose();
      privacy.dispose();
      expect(f.saver.closes, 1);
      final withoutExports = AccountPrivacyController(SummaryRemote());
      withoutExports.dispose();
    },
  );
  test(
    'metadata alone never downloads and explicit save verifies cache and fresh post-picker authority',
    () async {
      final f = Fixture();
      final c = f.controller();
      addTearDown(c.dispose);
      await c.loadJobs();
      await c.loadJob(jobId);
      expect(f.remote.downloads, 0);
      expect(f.saver.calls, 0);
      expect(await c.saveZip(jobId, isInteractionCurrent: () => true), isTrue);
      expect(f.remote.downloads, 1);
      expect(f.saver.writes, 1);
      expect(f.remote.details, greaterThanOrEqualTo(3));
      expect(await c.saveZip(jobId, isInteractionCurrent: () => true), isTrue);
      expect(f.remote.downloads, 1);
      expect(f.saver.writes, 2);
    },
  );
  test('tampered ZIP never commits cache or reaches native saver', () async {
    final f = Fixture();
    f.remote.bytes = Uint8List.fromList([9, 9, 9, 9, 9, 9, 9, 9, 9, 9]);
    final c = f.controller();
    addTearDown(c.dispose);
    await c.loadJobs();
    expect(await c.saveZip(jobId, isInteractionCurrent: () => true), isFalse);
    expect(f.saver.calls, 0);
    expect(c.notice, AccountExportNotice.integrityFailed);
    expect(f.cacheBytes.contains('manifest'), isFalse);
  });
  test(
    'dispose during download cancels it and cannot cache or save a late body',
    () async {
      final f = Fixture();
      f.remote.downloadWait = Completer<Uint8List>();
      final c = f.controller();
      await c.loadJobs();
      final saved = c.saveZip(jobId, isInteractionCurrent: () => true);
      await f.remote.downloadEntered.future;
      await c.close();
      expect(f.remote.cancelToken!.isCancelled, isTrue);
      f.remote.downloadWait!.complete(zip);
      expect(await saved, isFalse);
      expect(f.saver.calls, 0);
      expect(f.cacheBytes.contains('manifest'), isFalse);
    },
  );
  test(
    'originating route or scope lost after picker cannot write a ZIP',
    () async {
      final f = Fixture();
      final c = f.controller();
      addTearDown(c.dispose);
      await c.loadJobs();
      f.saver.beforeAuthorize = Completer<void>();
      var current = true;
      final saved = c.saveZip(jobId, isInteractionCurrent: () => current);
      await f.saver.entered.future;
      current = false;
      f.saver.beforeAuthorize!.complete();
      expect(await saved, isFalse);
      expect(f.saver.writes, 0);
    },
  );
  for (final (scenario, fresh) in [
    ('permission withdrawal', job(status: 'AUTH_REQUIRED')),
    (
      'shortened deadline',
      AccountExportJob.fromJson({
        ...jobJson(),
        'expires_at': expiry
            .subtract(const Duration(hours: 1))
            .toIso8601String(),
      }),
    ),
  ]) {
    test(
      'picker $scenario refreshes metadata and reports unavailable',
      () async {
        final f = Fixture();
        final c = f.controller();
        addTearDown(c.dispose);
        f.saver.beforeAuthorize = Completer<void>();
        final save = c.saveZip(jobId, isInteractionCurrent: () => true);
        await f.saver.entered.future;
        f.remote.current = fresh;
        f.saver.beforeAuthorize!.complete();

        expect(await save, isFalse);
        expect(c.jobFor(jobId), same(fresh));
        expect(c.saveNotice, AccountExportSaveNotice.unavailable);
        expect(c.hasError, isTrue);
        expect(f.saver.writes, 0);
      },
    );
  }

  test(
    'post-picker refresh failure is distinct from picker cancellation',
    () async {
      final f = Fixture();
      final c = f.controller();
      addTearDown(c.dispose);
      f.saver.beforeAuthorize = Completer<void>();
      final save = c.saveZip(jobId, isInteractionCurrent: () => true);
      await f.saver.entered.future;
      f.remote.detailError = StateError('offline');
      f.saver.beforeAuthorize!.complete();
      expect(await save, isFalse);
      expect(c.saveNotice, AccountExportSaveNotice.verificationFailed);
      expect(c.hasError, isTrue);
      expect(f.saver.writes, 0);

      f.remote.detailError = null;
      f.saver.cancelPicker = true;
      expect(await c.saveZip(jobId, isInteractionCurrent: () => true), isFalse);
      expect(c.saveNotice, AccountExportSaveNotice.cancelled);
      expect(c.hasError, isFalse);
    },
  );

  test(
    'the earlier of the export and artifact deadlines controls saving',
    () async {
      final f = Fixture();
      final c = f.controller();
      addTearDown(c.dispose);
      final earlier = expiry.subtract(const Duration(hours: 1));
      f.remote.current = AccountExportJob.fromJson({
        ...jobJson(),
        'expires_at': earlier.toIso8601String(),
      });
      f.now = earlier;
      expect(c.expiryOf(f.remote.current), earlier);
      expect(c.canSave(f.remote.current), isFalse);
      expect(await c.saveZip(jobId, isInteractionCurrent: () => true), isFalse);
      expect(c.saveNotice, AccountExportSaveNotice.unavailable);
      expect(f.remote.downloads, 0);
      expect(f.saver.calls, 0);
    },
  );
  test(
    'repeated pagination cursors fail visibly without clearing an unfinished request',
    () async {
      final f = Fixture();
      f.remote.pages = [
        AccountExportJobPage(items: [job()], nextCursor: 'cursor-one'),
        AccountExportJobPage(
          items: [job(id: jobTwo)],
          nextCursor: 'cursor-one',
        ),
      ];
      final c = f.controller();
      addTearDown(c.dispose);
      await c.loadJobs();
      await c.loadJobs(more: true);
      expect(c.hasError, isTrue);
      expect(c.jobs.single.id, jobId);
    },
  );
  testWidgets(
    'shared privacy entry preserves summary and makes exports read-only until a user requests one',
    (tester) async {
      final f = Fixture();
      final exports = f.controller();
      final privacy = AccountPrivacyController(
        SummaryRemote(),
        exports: exports,
      );
      addTearDown(privacy.dispose);
      await tester.pumpWidget(
        MaterialApp(home: AccountPrivacyScreen(controller: privacy)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Account summary'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('open-data-export-jobs')),
      );
      await tester.tap(find.byKey(const ValueKey('open-data-export-jobs')));
      await tester.pumpAndSettle();
      expect(find.text('Download your data'), findsOneWidget);
      expect(find.textContaining('India (IN)'), findsOneWidget);
      expect(find.textContaining('shared account'), findsWidgets);
      expect(f.remote.createKeys, isEmpty);
      expect(f.remote.downloads, 0);
      expect(f.saver.calls, 0);
    },
  );
  testWidgets(
    'Tamil detail fits 320 px and 200% text and removes Save at expiry',
    (tester) async {
      final f = Fixture();
      final c = f.controller();
      addTearDown(c.dispose);
      tester.view.physicalSize = const Size(320, 780);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ta'),
          localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
          supportedLocales: Planext4uLocalizations.supportedLocales,
          home: AccountExportJobScreen(controller: c, jobId: jobId),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('தரவு ஏற்றுமதி'), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'\d{2}:\d{2}:\d{2} UTC[+−]\d{2}:\d{2}')),
        findsOneWidget,
      );
      final save = find.byKey(const ValueKey('save-data-export'));
      await tester.scrollUntilVisible(save, 260);
      await tester.ensureVisible(save);
      expect(tester.takeException(), isNull);
      expect(
        find.descendant(of: save, matching: find.textContaining('ZIP சேமி')),
        findsOneWidget,
      );

      f.now = expiry;
      await c.loadJob(jobId);
      await tester.pumpAndSettle();
      expect(save, findsNothing);
      expect(tester.takeException(), isNull);
      expect(f.remote.downloads, 0);
      expect(f.saver.calls, 0);
    },
  );
  testWidgets(
    'detail fits phone text scale and has one explicit save without typed confirmation',
    (tester) async {
      final f = Fixture();
      final c = f.controller();
      addTearDown(c.dispose);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          home: AccountExportJobScreen(controller: c, jobId: jobId),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('save-data-export')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.byKey(const ValueKey('save-data-export')));
      await tester.pumpAndSettle();
      expect(f.saver.writes, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'A-to-B detail rebind rejects delayed old save before native picker',
    (tester) async {
      final a = Fixture(), b = Fixture();
      final ca = a.controller(), cb = b.controller();
      addTearDown(ca.dispose);
      addTearDown(cb.dispose);
      Widget host(AccountExportController c) => MaterialApp(
        home: AccountExportJobScreen(controller: c, jobId: jobId),
      );
      await tester.pumpWidget(host(ca));
      await tester.pumpAndSettle();
      a.remote.detailWait = Completer<AccountExportJob>();
      await tester.ensureVisible(
        find.byKey(const ValueKey('save-data-export')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-data-export')));
      await tester.pump();
      expect(a.remote.details, 2);
      await tester.pumpWidget(host(cb));
      await tester.pumpAndSettle();
      a.remote.detailWait!.complete(job());
      await tester.pumpAndSettle();
      expect(a.saver.calls, 0);
      expect(b.saver.calls, 0);
      expect(a.remote.downloads, 0);
      expect(b.remote.downloads, 0);
      expect(tester.takeException(), isNull);
    },
  );
}

final class Fixture {
  Fixture({BinaryRecordStore? journalBytes})
    : journalBytes = journalBytes ?? MemoryBinaryRecordStore();
  final BinaryRecordStore journalBytes;
  final cacheBytes = MemoryBinaryRecordStore();
  final journalKey = MemoryCacheKeyProvider(),
      cacheKey = MemoryCacheKeyProvider();
  final remote = Remote(), saver = Saver();
  bool active = true;
  DateTime now = DateTime.utc(2030);
  ScopedAccountExportStore store() => ScopedAccountExportStore(
    tenantId: tenant,
    country: 'IN',
    identityId: account,
    journal: EncryptedRecordStore(
      records: journalBytes,
      keyProvider: journalKey,
      namespace: 'exports-journal',
      clock: () => now,
    ),
    cache: EncryptedRecordStore(
      records: cacheBytes,
      keyProvider: cacheKey,
      namespace: 'exports-cache',
      clock: () => now,
    ),
    isScopeActive: () => active,
    clock: () => now,
  );
  AccountExportController controller() => AccountExportController(
    remote: remote,
    store: store(),
    saver: saver,
    isScopeActive: () => active,
    clock: () => now,
  );
}

final class Remote implements AccountExportRemote {
  AccountExportJob current = job();
  AccountExportJob? resumeResponse;
  final createKeys = <String>[], resumeKeys = <String>[];
  int downloads = 0, details = 0;
  bool loseCreate = false, loseResume = false;
  Object? createError, listError, detailError;
  Uint8List bytes = zip;
  Completer<AccountExportJob>? detailWait;
  Completer<Uint8List>? downloadWait;
  final downloadEntered = Completer<void>();
  ApiCancellationToken? cancelToken;
  List<AccountExportJobPage> pages = [];
  @override
  Future<AccountExportJob> create(String key) async {
    createKeys.add(key);
    if (createError != null) throw createError!;
    if (loseCreate) throw StateError('Lost ACK');
    return job(status: 'QUEUED');
  }

  @override
  Future<AccountExportJob> resume(String id, String key) async {
    resumeKeys.add(key);
    if (loseResume) throw StateError('Lost ACK');
    return resumeResponse ?? job(id: id, status: 'QUEUED');
  }

  @override
  Future<AccountExportJobPage> list({String after = ''}) async {
    if (listError != null) throw listError!;
    if (pages.isNotEmpty) return pages.removeAt(0);
    return const AccountExportJobPage(items: []);
  }

  @override
  Future<AccountExportJob> detail(String id) async {
    details++;
    if (detailError != null) throw detailError!;
    return detailWait?.future ?? current;
  }

  @override
  Future<Uint8List> download(
    AccountExportJob job,
    ApiCancellationToken cancellation,
  ) async {
    downloads++;
    cancelToken = cancellation;
    if (!downloadEntered.isCompleted) downloadEntered.complete();
    return downloadWait?.future ?? bytes;
  }
}

final class Saver implements AccountExportSaver {
  int calls = 0, writes = 0, closes = 0;
  bool closed = false;
  bool cancelPicker = false;
  Completer<void>? beforeAuthorize;
  final entered = Completer<void>();
  @override
  Future<bool> save({
    required Uint8List bytes,
    required String fileName,
    required String sha256,
    required DateTime expiresAt,
    required Future<bool> Function() authorize,
  }) async {
    calls++;
    if (!entered.isCompleted) entered.complete();
    await beforeAuthorize?.future;
    if (closed || cancelPicker || !await authorize() || closed) return false;
    writes++;
    return true;
  }

  @override
  Future<void> close() async {
    closed = true;
    closes++;
  }
}

final class SummaryRemote implements AccountPrivacyRemote {
  @override
  Future<AccountDataExport> exportAccountData() async => AccountDataExport(
    generatedAt: DateTime.utc(2030),
    identityId: account,
    sessionCount: 1,
    consentCount: 2,
  );
  @override
  Future<AccountDeletionRequest> requestAccountDeletion(String reason) =>
      throw UnsupportedError('Not part of export tests');
}

final class Auth implements ApiAuthSession {
  @override
  Future<String?> accessToken() async => 'synthetic-current-token';
  @override
  Future<bool> refresh() async => false;
}

final class Transport implements ApiTransport {
  final requests = <TransportRequest>[], timeouts = <Duration>[];
  String downloadMode = '';
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    timeouts.add(timeout);
    if (request.url.path.endsWith('/download')) {
      return TransportResponse(
        statusCode: downloadMode == 'accepted'
            ? 202
            : downloadMode == 'partial'
            ? 206
            : 200,
        headers: {
          'Content-Type': downloadMode == 'mime'
              ? 'text/html'
              : 'application/zip',
          if (downloadMode != 'length') 'Content-Length': zip.length.toString(),
        },
        body: zip,
      );
    }
    final body = request.method == 'POST'
        ? jobJson(status: 'QUEUED')
        : request.url.path.endsWith(jobId)
        ? jobJson()
        : {'items': <Object?>[]};
    return TransportResponse(
      statusCode: request.method == 'POST' ? 202 : 200,
      headers: const {},
      body: Uint8List.fromList(utf8.encode(jsonEncode(body))),
    );
  }
}

final class GateRecords implements BinaryRecordStore {
  final records = MemoryBinaryRecordStore();
  final entered = Completer<void>(), release = Completer<void>();
  bool waited = false;
  @override
  Future<Uint8List?> read(String key) => records.read(key);
  @override
  Future<void> clear() => records.clear();
  @override
  Future<void> delete(String key) => records.delete(key);
  @override
  Future<void> writeAtomic(String key, Uint8List bytes) async {
    if (!waited) {
      waited = true;
      entered.complete();
      await release.future;
    }
    await records.writeAtomic(key, bytes);
  }
}
