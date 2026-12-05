import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

AccountDeletionRequest request([
  String status = 'SCHEDULED',
  String id = 'owned-request',
]) => AccountDeletionRequest(
  id: id,
  status: status,
  requestedAt: DateTime.utc(2026, 11, 5),
  effectiveAt: DateTime.utc(2026, 12, 5),
);

DateTime _beforeErasureDeadline() => DateTime.utc(2026, 12, 4);

void main() {
  test(
    'typed status/cancellation HTTP uses current scope and an explicit confirmation only',
    () async {
      final body = {
        'id': 'owned-request',
        'status': 'CANCELLED',
        'requested_at': '2026-11-05T00:00:00Z',
        'effective_at': '2026-12-05T00:00:00Z',
      };
      final transport = LifecycleTransport([
        {'request': null},
        {
          'request': {...body, 'status': 'SCHEDULED'},
        },
        body,
        {},
      ]);
      final api = Phase5Api(
        ApiClient(
          baseUrl: Uri.parse('https://api.invalid'),
          transport: transport,
          authSession: LifecycleAuth(),
        ),
      );
      expect(await api.currentAccountDeletion(), isNull);
      expect((await api.currentAccountDeletion())?.id, 'owned-request');
      expect(
        (await api.cancelAccountDeletion('owned-request')).status,
        'CANCELLED',
      );
      expect(transport.requests[0].url.path, '/v1/me/deletion-requests');
      expect(transport.requests[0].url.query, isEmpty);
      expect(
        transport.requests[2].url.path,
        '/v1/me/deletion-requests/owned-request/cancel',
      );
      expect(jsonDecode(utf8.decode(transport.requests[2].body!)), {
        'confirmation': 'CANCEL ACCOUNT DELETION',
      });
      await expectLater(
        api.currentAccountDeletion(),
        throwsA(isA<ApiFailure>()),
      );
    },
  );
  test(
    'restores original schedule, requires exact current ID and confirms cancellation',
    () async {
      final remote = LifecycleRemote()..current = request();
      final c = AccountPrivacyController(remote, clock: _beforeErasureDeadline);
      expect(c.canRequestDeletion, isFalse);
      expect(remote.cancellations, isEmpty);
      await c.loadDeletionStatus();
      expect(c.state.deletionRequest?.id, 'owned-request');
      expect(c.canRequestDeletion, isFalse);
      expect(await c.cancelAccountDeletion('foreign-request'), isNull);
      expect(remote.cancellations, isEmpty);
      final result = await c.cancelAccountDeletion('owned-request');
      expect(result?.status, 'CANCELLED');
      expect(remote.cancellations, ['owned-request']);
      expect(c.canRequestDeletion, isTrue);
      c.clearMessage();
      expect(c.state.deletionRequest?.status, 'CANCELLED');
      expect(c.state.deletionStatusLoaded, isTrue);
    },
  );
  test(
    'unconfirmed cancellation preserves original schedule and requires refresh',
    () async {
      final remote = LifecycleRemote()
        ..current = request()
        ..failCancel = true;
      final c = AccountPrivacyController(remote, clock: _beforeErasureDeadline);
      await c.loadDeletionStatus();
      expect(await c.cancelAccountDeletion('owned-request'), isNull);
      expect(c.state.deletionRequest?.status, 'SCHEDULED');
      expect(c.state.deletionStatusLoaded, isFalse);
      expect(c.canRequestDeletion, isFalse);
      await c.cancelAccountDeletion('owned-request');
      expect(remote.cancellations.length, 1);
      remote.failCancel = false;
      remote.current = request('CANCELLED');
      await c.loadDeletionStatus();
      expect(c.state.deletionRequest?.status, 'CANCELLED');
      expect(c.canRequestDeletion, isTrue);
    },
  );
  test('wrong cancellation receipt and unknown status fail closed', () async {
    final remote = LifecycleRemote()
      ..current = request()
      ..wrongReceipt = true;
    final c = AccountPrivacyController(remote, clock: _beforeErasureDeadline);
    await c.loadDeletionStatus();
    expect(await c.cancelAccountDeletion('owned-request'), isNull);
    expect(c.state.deletionStatusLoaded, isFalse);
    remote.current = request('FUTURE_UNKNOWN');
    await c.loadDeletionStatus();
    expect(c.canRequestDeletion, isFalse);
    expect(await c.cancelAccountDeletion('owned-request'), isNull);
    expect(remote.cancellations.length, 1);
  });
  test(
    'status outage is not proof of absence and a fresh explicit refresh recovers',
    () async {
      final remote = LifecycleRemote()..failStatus = true;
      final c = AccountPrivacyController(remote, clock: _beforeErasureDeadline);
      await c.loadDeletionStatus();
      expect(c.state.deletionStatusLoaded, isFalse);
      expect(c.canRequestDeletion, isFalse);
      expect(await c.requestAccountDeletion(''), isNull);
      remote.failStatus = false;
      await c.loadDeletionStatus();
      expect(c.state.deletionStatusLoaded, isTrue);
      expect(c.canRequestDeletion, isTrue);
      expect(c.state.deletionRequest, isNull);
    },
  );
  test(
    'disposed controller suppresses delayed status and mutation receipts',
    () async {
      final remote = LifecycleRemote()
        ..statusGate = Completer<AccountDeletionRequest?>();
      final c = AccountPrivacyController(remote, clock: _beforeErasureDeadline);
      var notifications = 0;
      c.addListener(() => notifications++);
      final loading = c.loadDeletionStatus();
      expect(notifications, 1);
      c.dispose();
      remote.statusGate!.complete(request());
      await loading;
      expect(notifications, 1);
      expect(c.state.deletionRequest, isNull);
      final other = LifecycleRemote()
        ..exportGate = Completer<AccountDataExport>();
      final old = AccountPrivacyController(
        other,
        clock: _beforeErasureDeadline,
      );
      final pending = old.exportAccountData();
      old.dispose();
      other.exportGate!.complete(
        AccountDataExport(
          generatedAt: DateTime.utc(2026),
          identityId: 'old',
          sessionCount: 1,
          consentCount: 1,
        ),
      );
      expect(await pending, isNull);
    },
  );
  testWidgets(
    'restored schedule can only be cancelled through explicit confirmation',
    (tester) async {
      final remote = LifecycleRemote()..current = request();
      final c = AccountPrivacyController(remote, clock: _beforeErasureDeadline);
      await tester.pumpWidget(
        MaterialApp(home: AccountPrivacyScreen(controller: c)),
      );
      await tester.pumpAndSettle();
      final cancel = find.byKey(const ValueKey('cancel-account-deletion'));
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(remote.cancellations, isEmpty);
      await tester.tap(find.text('Go back'));
      await tester.pumpAndSettle();
      expect(remote.cancellations, isEmpty);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('confirm-cancel-account-deletion')),
      );
      await tester.pumpAndSettle();
      expect(remote.cancellations, ['owned-request']);
      expect(
        find.textContaining('previous request was cancelled'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'account switch dismisses authority from an already open cancellation dialog',
    (tester) async {
      final a = LifecycleRemote()..current = request();
      final b = LifecycleRemote()
        ..current = request('SCHEDULED', 'other-request');
      final ca = AccountPrivacyController(a, clock: _beforeErasureDeadline),
          cb = AccountPrivacyController(b, clock: _beforeErasureDeadline);
      await tester.pumpWidget(
        MaterialApp(home: AccountPrivacyScreen(controller: ca)),
      );
      await tester.pumpAndSettle();
      final cancel = find.byKey(const ValueKey('cancel-account-deletion'));
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(home: AccountPrivacyScreen(controller: cb)),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('confirm-cancel-account-deletion')),
      );
      await tester.pumpAndSettle();
      expect(a.cancellations, isEmpty);
      expect(b.cancellations, isEmpty);
      expect(cb.state.deletionRequest?.id, 'other-request');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'late old account export never opens over the replacement account',
    (tester) async {
      final a = LifecycleRemote()..exportGate = Completer<AccountDataExport>();
      final b = LifecycleRemote();
      final ca = AccountPrivacyController(a, clock: _beforeErasureDeadline),
          cb = AccountPrivacyController(b, clock: _beforeErasureDeadline);
      await tester.pumpWidget(
        MaterialApp(home: AccountPrivacyScreen(controller: ca)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('export-account-data')));
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(home: AccountPrivacyScreen(controller: cb)),
      );
      await tester.pumpAndSettle();
      a.exportGate!.complete(
        AccountDataExport(
          generatedAt: DateTime.utc(2026),
          identityId: 'private-old-account',
          sessionCount: 7,
          consentCount: 9,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Account data summary'), findsNothing);
      expect(find.textContaining('private-old-account'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

final class LifecycleRemote
    implements AccountPrivacyRemote, AccountDeletionLifecycleRemote {
  AccountDeletionRequest? current;
  bool failStatus = false, failCancel = false, wrongReceipt = false;
  Completer<AccountDeletionRequest?>? statusGate;
  Completer<AccountDataExport>? exportGate;
  final cancellations = <String>[];
  @override
  Future<AccountDeletionRequest?> currentAccountDeletion() async {
    if (failStatus) throw StateError('unavailable');
    return statusGate == null ? current : statusGate!.future;
  }

  @override
  Future<AccountDeletionRequest> cancelAccountDeletion(String id) async {
    cancellations.add(id);
    if (failCancel) throw StateError('lost acknowledgement');
    return request('CANCELLED', wrongReceipt ? 'foreign-receipt' : id);
  }

  @override
  Future<AccountDataExport> exportAccountData() async =>
      exportGate?.future ??
      AccountDataExport(
        generatedAt: DateTime.utc(2026),
        identityId: 'current',
        sessionCount: 1,
        consentCount: 1,
      );
  @override
  Future<AccountDeletionRequest> requestAccountDeletion(String reason) async =>
      request();
}

final class LifecycleAuth implements ApiAuthSession {
  @override
  Future<String?> accessToken() async => 'synthetic-access';
  @override
  Future<bool> refresh() async => false;
}

final class LifecycleTransport implements ApiTransport {
  LifecycleTransport(this.responses);
  final List<Object> responses;
  final requests = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    return TransportResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(responses.removeAt(0)))),
    );
  }
}
