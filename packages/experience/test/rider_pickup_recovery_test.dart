import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const _taskId = '12345678-1234-4234-a234-123456789012';
const _timeout = ApiTimeoutFailure(correlationId: 'pickup-ack-lost');

void main() {
  testWidgets(
    'Rider identifies the exact saved pickup and can retry at 200% text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      const locale = Locale('hi');
      const strings = Planext4uLocalizations(locale);
      const otherId = '22345678-1234-4234-a234-123456789012';
      final pending = _task(pickupLabel: 'Saved pickup fixture');
      final other = _task(id: otherId, pickupLabel: 'Other pickup fixture');
      final store = MemoryRiderPickupIntentStore();
      final remote = _Remote()
        ..scoped = [pending, other]
        ..onPickup = (_, _) async => throw _timeout;
      final controller = RiderOperationsController(
        remote,
        pickupIntents: store,
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.refreshTasks();
      await controller.pickup(pending);
      final original = (await store.pending()).single;

      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: Planext4uLocalizations.supportedLocales,
          localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
          home: Scaffold(
            body: RiderOperationsView(
              controller: controller,
              destination: const RoleDestination(
                id: 'assignments',
                label: 'Tasks',
                icon: Icons.route_outlined,
                capability: RoleCapability.riderAssignments,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final title = strings.riderPickupRecoveryTitle(1);
      expect(find.text(title), findsOneWidget);
      expect(find.text(strings.riderPickupRecoveryHint), findsOneWidget);
      final status = find.text(strings.riderPickupPending);
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpAndSettle();
        expect(
          tester
              .getSemantics(find.bySemanticsLabel(title))
              .getSemanticsData()
              .flagsCollection
              .isLiveRegion,
          isTrue,
        );
        await tester.scrollUntilVisible(status, 100);
        await tester.pumpAndSettle();
        expect(status, findsOneWidget);
        expect(tester.widget<Text>(status).maxLines, isNull);
        expect(
          find.bySemanticsLabel(strings.riderPickupPending),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
      }
      final pendingCard = find.ancestor(
        of: status,
        matching: find.byType(Card),
      );
      expect(
        find.descendant(
          of: pendingCard,
          matching: find.textContaining('Saved pickup fixture'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('pickup-$_taskId')), findsNothing);
      final otherPickup = find.byKey(const ValueKey('pickup-$otherId'));
      await tester.scrollUntilVisible(otherPickup, 100);
      await tester.pumpAndSettle();
      expect(otherPickup.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);

      remote.onPickup = (intent, _) async {
        expect(intent.matches(original), isTrue);
        final confirmed = _task(
          revision: 6,
          status: 'PICKED_UP',
          pickupLabel: pending.pickupLabel,
        );
        remote.scoped = [confirmed, other];
        return confirmed;
      };
      final retry = find.byKey(const ValueKey('retry-rider-pickup'));
      await tester.scrollUntilVisible(retry, -100);
      await tester.pumpAndSettle();
      expect(find.text(strings.retryRiderPickup(1)), findsOneWidget);
      expect(retry.hitTestable(), findsOneWidget);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(remote.attempts, hasLength(2));
      expect(await store.pending(), isEmpty);
      expect(find.text(strings.riderPickupRecoveryTitle(1)), findsNothing);
      expect(status, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'pickup API uses the stored exact key and a bodyless scoped request',
    () async {
      final transport = _PickupTransport();
      final api = RiderOperationsApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.planext4u.test'),
          transport: transport,
          authSession: const _RiderAuth(),
        ),
      );
      final intent = _intent();
      await api.pickupWithIntent(intent, ApiCancellationToken());
      await api.pickupWithIntent(
        RiderPickupIntent.fromJson(intent.toJson()),
        ApiCancellationToken(),
      );
      for (final request in transport.requests) {
        expect(request.method, 'POST');
        expect(request.url.path, '/v1/rider/tasks/$_taskId/pickup');
        expect(request.headers['If-Match'], '"5"');
        expect(request.headers['Idempotency-Key'], intent.idempotencyKey);
        expect(request.headers['Authorization'], 'Bearer synthetic-rider');
        expect(request.body, isNull);
      }
      expect(transport.requests, hasLength(2));
      expect(intent.toJson().keys, {
        'task_id',
        'revision',
        'idempotency_key',
        'created_at',
      });
    },
  );

  test(
    'a committed pickup with a lost response replays its original receipt on startup',
    () async {
      final store = MemoryRiderPickupIntentStore();
      final remote = _Remote();
      final first = RiderOperationsController(remote, pickupIntents: store);
      await first.refreshTasks();
      remote.onPickup = (intent, _) async {
        remote.scoped = [_task(revision: 7, status: 'PICKED_UP')];
        throw _timeout;
      };
      await first.pickup(first.state.tasks.single);
      final original = (await store.pending()).single;
      expect(first.state.pendingPickupTaskIds, {_taskId});
      expect(first.state.status, OperationsStatus.offline);
      first.dispose();

      remote.onPickup = (intent, _) async =>
          _task(revision: 6, status: 'PICKED_UP');
      final next = RiderOperationsController(remote, pickupIntents: store);
      addTearDown(next.dispose);
      await next.load();
      expect(remote.attempts, hasLength(2));
      expect(
        remote.attempts.every((intent) => intent.matches(original)),
        isTrue,
      );
      expect(next.state.tasks.single.revision, 7);
      expect(next.state.tasks.single.status, 'PICKED_UP');
      expect(next.state.pendingPickupTaskIds, isEmpty);
      expect(await store.pending(), isEmpty);
    },
  );

  test(
    'startup pickup recovery does not wait for native location permission',
    () async {
      final store = MemoryRiderPickupIntentStore();
      final intent = _intent();
      await store.save(intent);
      final tracker = _PermissionPendingTracker();
      final attempted = Completer<void>();
      final remote = _Remote();
      remote.activeDuty = RiderDuty(
        id: 'startup-duty',
        revision: 1,
        status: 'ACTIVE',
        zoneId: '600001',
        activeTasks: 1,
        lastSeenAt: DateTime.utc(2026, 11, 6, 10),
      );
      remote.scoped = [_task(revision: 6, status: 'PICKED_UP')];
      remote.onPickup = (received, _) async {
        expect(received.matches(intent), isTrue);
        attempted.complete();
        return remote.scoped.single;
      };
      final controller = RiderOperationsController(
        remote,
        pickupIntents: store,
        locationTracker: tracker,
      );
      addTearDown(controller.dispose);
      final startup = controller.load();
      await tracker.permissionRequested.future;
      await attempted.future.timeout(const Duration(seconds: 2));
      await Future<void>.delayed(Duration.zero);
      expect(tracker.permission.isCompleted, isFalse);
      expect(await store.pending(), isEmpty);
      expect(controller.state.status, OperationsStatus.ready);
      expect(controller.state.message, 'Pickup confirmed.');

      tracker.permission.completeError(
        const RiderLocationException(
          RiderLocationIssue.permissionDenied,
          'Location permission was denied.',
        ),
      );
      await startup;
      expect(
        controller.state.locationStatus,
        RiderLocationStatus.permissionDenied,
      );
      expect(controller.state.message, 'Pickup confirmed.');
      expect(controller.state.status, OperationsStatus.ready);
    },
  );

  test(
    'startup recovers the exact pickup when the full task history is unavailable',
    () async {
      final store = MemoryRiderPickupIntentStore();
      final intent = _intent();
      await store.save(intent);
      final receipt = _task(revision: 6, status: 'PICKED_UP');
      final remote = _ExactPickupRemote(receipt)
        ..onPickup = (replayed, _) async {
          expect(replayed.matches(intent), isTrue);
          return receipt;
        };
      final controller = RiderOperationsController(
        remote,
        pickupIntents: store,
      );
      addTearDown(controller.dispose);

      await controller.load();

      expect(remote.lookups, [intent.taskId]);
      expect(remote.attempts, hasLength(1));
      expect(remote.historyReads, 0);
      expect(controller.state.tasks.single, receipt);
      expect(await store.pending(), isEmpty);
    },
  );

  test(
    'pickup commits storage and publishes pending state before the first POST',
    () async {
      final store = _DelayedStore();
      final remote = _Remote();
      final controller = RiderOperationsController(
        remote,
        pickupIntents: store,
      );
      addTearDown(controller.dispose);
      await controller.refreshTasks();
      var pendingWasVisible = false;
      controller.addListener(() {
        pendingWasVisible |= controller.state.pendingPickupTaskIds.contains(
          _taskId,
        );
      });
      final pending = controller.pickup(controller.state.tasks.single);
      await store.entered.future;
      expect(remote.attempts, isEmpty);
      await controller.pickup(controller.state.tasks.single);
      expect(store.saves, 1);
      remote.onPickup = (intent, _) async {
        expect(pendingWasVisible, isTrue);
        expect((await store.pending()).single.matches(intent), isTrue);
        return _task(revision: 6, status: 'PICKED_UP');
      };
      store.release.complete();
      await pending;
      expect(remote.attempts, hasLength(1));
      expect(await store.pending(), isEmpty);
    },
  );

  test(
    'signed-out late pickup receipt cannot clear the original account intent',
    () async {
      final store = MemoryRiderPickupIntentStore();
      final entered = Completer<ApiCancellationToken>();
      final reply = Completer<RiderTask>();
      final remote = _Remote()
        ..onPickup = (_, cancellation) {
          entered.complete(cancellation);
          return reply.future;
        };
      final controller = RiderOperationsController(
        remote,
        pickupIntents: store,
      );
      addTearDown(controller.dispose);
      await controller.refreshTasks();
      final action = controller.pickup(controller.state.tasks.single);
      final cancellation = await entered.future;
      controller.suspendLocationForSignOut();
      final signedOutState = controller.state;
      reply.complete(_task(revision: 6, status: 'PICKED_UP'));
      await action;
      expect(cancellation.isCancelled, isTrue);
      expect(controller.state, same(signedOutState));
      expect(
        (await store.pending()).single.matches(remote.attempts.single),
        isTrue,
      );
    },
  );

  for (final scenario in ['foreign', 'stale', 'terminal']) {
    test(
      'startup retires a $scenario pickup without sending a mutation',
      () async {
        final store = MemoryRiderPickupIntentStore();
        await store.save(_intent());
        final remote = _Remote()
          ..scoped = switch (scenario) {
            'foreign' => [_task(id: 'another-rider-task')],
            'stale' => [_task(revision: 6)],
            _ => [_task(revision: 6, status: 'REASSIGNED')],
          };
        final controller = RiderOperationsController(
          remote,
          pickupIntents: store,
        );
        addTearDown(controller.dispose);
        await controller.load();
        expect(remote.attempts, isEmpty);
        expect(await store.pending(), isEmpty);
        expect(controller.state.pendingPickupTaskIds, isEmpty);
        expect(controller.state.tasks, remote.scoped);
      },
    );
  }

  test(
    'retry uses the same original key if pickup has not reached the server',
    () async {
      final store = MemoryRiderPickupIntentStore();
      final remote = _Remote()..onPickup = (_, _) async => throw _timeout;
      final controller = RiderOperationsController(
        remote,
        pickupIntents: store,
      );
      addTearDown(controller.dispose);
      await controller.refreshTasks();
      await controller.pickup(controller.state.tasks.single);
      final saved = (await store.pending()).single;
      remote.onPickup = (_, _) async => _task(revision: 6, status: 'PICKED_UP');
      await controller.recoverOffline();
      expect(remote.attempts.map((intent) => intent.idempotencyKey), [
        saved.idempotencyKey,
        saved.idempotencyKey,
      ]);
      expect(controller.state.tasks.single.status, 'PICKED_UP');
      expect(await store.pending(), isEmpty);
    },
  );

  test(
    'conflicting pickup rereads reassignment before retiring the intent',
    () async {
      final store = MemoryRiderPickupIntentStore();
      final remote = _Remote();
      remote.onPickup = (_, _) async {
        remote.scoped = [];
        throw const ApiConflictFailure(
          code: 'FULFILLMENT_TRANSITION_INVALID',
          message: 'Assignment changed.',
          correlationId: 'pickup-reassigned',
          statusCode: 409,
          retryable: false,
        );
      };
      final controller = RiderOperationsController(
        remote,
        pickupIntents: store,
      );
      addTearDown(controller.dispose);
      await controller.refreshTasks();
      await controller.pickup(controller.state.tasks.single);
      expect(remote.attempts, hasLength(1));
      expect(controller.state.tasks, isEmpty);
      expect(await store.pending(), isEmpty);
      expect(controller.state.message, contains('assignment changed'));
    },
  );

  test(
    'uncertain accept is resolved from refreshed offers and tasks without a journal',
    () async {
      final store = MemoryRiderPickupIntentStore();
      final offer = _task(revision: 4, status: 'OFFERED');
      final remote = _Remote()
        ..scoped = []
        ..available = [offer]
        ..activeDuty = RiderDuty(
          id: 'synthetic-offer-duty',
          revision: 1,
          status: 'ACTIVE',
          zoneId: '600001',
          activeTasks: 0,
          lastSeenAt: DateTime.now().toUtc(),
        );
      remote.onAccept = (_) async {
        remote.scoped = [_task()];
        remote.available = [];
        throw _timeout;
      };
      final controller = RiderOperationsController(
        remote,
        pickupIntents: store,
      );
      addTearDown(controller.dispose);
      await controller.load();
      await controller.refreshTasks();
      await controller.accept(offer);
      expect(controller.state.tasks.single.status, 'ASSIGNED');
      expect(controller.state.offers, isEmpty);
      expect(controller.state.message, 'Offer acceptance confirmed.');
      expect(await store.pending(), isEmpty);
    },
  );
}

RiderPickupIntent _intent() => RiderPickupIntent(
  taskId: _taskId,
  revision: 5,
  idempotencyKey: 'rider-pickup-synthetic-key',
  createdAt: DateTime.utc(2026, 11, 6, 10),
);

RiderTask _task({
  String id = _taskId,
  int revision = 5,
  String status = 'ASSIGNED',
  String pickupLabel = 'Synthetic pickup',
}) => RiderTask(
  id: id,
  revision: revision,
  orderId: 'synthetic-order',
  orderType: 'FOOD',
  status: status,
  pickupLabel: pickupLabel,
  dropoffLabel: 'Synthetic drop-off',
  distanceMeters: 50,
  earning: const CatalogMoney(amountMinor: 100, currency: 'INR'),
  offerExpiresAt: status == 'OFFERED'
      ? DateTime.now().toUtc().add(const Duration(minutes: 1))
      : null,
  allowedActions: switch (status) {
    'ASSIGNED' => {'MARK_PICKED_UP'},
    'PICKED_UP' => {'COMPLETE'},
    'OFFERED' => {'ACCEPT'},
    _ => {},
  },
  podAssetId: '',
);

final class _Remote implements RiderOperationsRemote {
  List<RiderTask> scoped = [_task()];
  List<RiderTask> available = [];
  RiderDuty? activeDuty;
  final attempts = <RiderPickupIntent>[];
  Future<RiderTask> Function(RiderPickupIntent, ApiCancellationToken)? onPickup;
  Future<RiderTask> Function(RiderTask)? onAccept;

  @override
  Future<RiderProfile> profile() async => const RiderProfile(
    id: 'synthetic-profile',
    revision: 1,
    status: 'APPROVED',
    fullName: 'Synthetic Rider',
    vehicleNumber: 'SYNTHETIC',
    bankStatus: 'VERIFIED',
    zones: ['600001'],
    maxConcurrent: 2,
    allowedActions: {},
  );

  @override
  Future<RiderDuty> duty() async =>
      activeDuty ?? (throw StateError('off duty'));

  @override
  Future<List<RiderTask>> tasks() async => scoped;

  @override
  Future<List<RiderTask>> offers() async => available;

  @override
  Future<RiderTask> pickupWithIntent(
    RiderPickupIntent intent,
    ApiCancellationToken cancellation,
  ) {
    attempts.add(intent);
    return onPickup!(intent, cancellation);
  }

  @override
  Future<RiderTask> accept(RiderTask task) => onAccept!(task);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _ExactPickupRemote extends _Remote
    implements RiderPickupTaskRemote {
  _ExactPickupRemote(this.receipt);

  final RiderTask receipt;
  final lookups = <String>[];
  int historyReads = 0;

  @override
  Future<RiderTask?> pickupTask(String taskId) async {
    lookups.add(taskId);
    return receipt;
  }

  @override
  Future<List<RiderTask>> tasks() async {
    historyReads++;
    throw _timeout;
  }
}

final class _PermissionPendingTracker implements RiderLocationFailureTracker {
  final permissionRequested = Completer<void>();
  final permission = Completer<void>();

  @override
  Future<void> start(Future<void> Function(RiderTrackedPosition) onPosition) {
    permissionRequested.complete();
    return permission.future;
  }

  @override
  Future<void> startWithFailureReporting(
    Future<void> Function(RiderTrackedPosition) onPosition,
    void Function(RiderLocationException) onFailure,
  ) => start(onPosition);

  @override
  Future<void> stop() async {}
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> openServiceSettings() async {}
}

final class _DelayedStore implements RiderPickupIntentStore {
  final _store = MemoryRiderPickupIntentStore();
  final entered = Completer<void>();
  final release = Completer<void>();
  var saves = 0;

  @override
  Future<List<RiderPickupIntent>> pending() => _store.pending();
  @override
  Future<bool> remove(RiderPickupIntent intent) => _store.remove(intent);
  @override
  Future<RiderPickupIntent> save(RiderPickupIntent intent) async {
    saves++;
    entered.complete();
    await release.future;
    return _store.save(intent);
  }
}

final class _RiderAuth implements ApiAuthSession {
  const _RiderAuth();
  @override
  Future<String?> accessToken() async => 'synthetic-rider';
  @override
  Future<bool> refresh() async => false;
}

final class _PickupTransport implements ApiTransport {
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
      headers: const {'Content-Type': 'application/json'},
      body: Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'id': _taskId,
            'revision': 6,
            'order_id': 'synthetic-order',
            'order_type': 'FOOD',
            'status': 'PICKED_UP',
            'pickup': {'label': 'Synthetic pickup'},
            'dropoff': {'label': 'Synthetic drop-off'},
            'distance_meters': 50,
            'earning': {'amount_minor': 100, 'currency': 'INR'},
            'allowed_actions': ['COMPLETE'],
          }),
        ),
      ),
    );
  }
}
