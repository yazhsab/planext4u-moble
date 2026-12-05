import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_identity/planext4u_identity.dart';

import '../../identity/test/account_privacy_session_test.dart'
    as identity_fixture;
import '../../identity/test/identity_session_test.dart' as session_fixture;

void main() {
  test('rider API sends a revisioned idempotent decline command', () async {
    final transport = _DeclineTransport();
    final api = RiderOperationsApi(
      ApiClient(
        baseUrl: Uri.parse('https://api.planext4u.test'),
        transport: transport,
        authSession: const _StaticAuthSession(),
        retryBudget: const ApiRetryBudget(maxAttempts: 1),
        correlationIdFactory: () => 'corr-rider-decline-test',
      ),
    );

    final result = await api.decline(
      _offer,
      reason: RiderOfferDeclineReason.safetyConcern,
      note: 'Unsafe road conditions',
    );

    final request = transport.requests.single;
    expect(request.url.path, '/v1/rider/offers/task-decline-001/decline');
    expect(request.headers['If-Match'], '"2"');
    expect(request.headers['Idempotency-Key'], isNotEmpty);
    expect(request.headers['Authorization'], 'Bearer rider-access-token');
    expect(jsonDecode(utf8.decode(request.body!)), {
      'reason_code': 'SAFETY_CONCERN',
      'note': 'Unsafe road conditions',
    });
    expect(result.reason, RiderOfferDeclineReason.safetyConcern);
  });

  test('decline removes only the offer and is never queued offline', () async {
    final remote = _DeclineRemote();
    final store = MemoryRiderPickupIntentStore();
    final controller = RiderOperationsController(remote, pickupIntents: store);
    await controller.load();
    await controller.refreshTasks();

    await controller.decline(_offer, reason: RiderOfferDeclineReason.tooFar);
    expect(controller.state.offers, isEmpty);
    expect(controller.state.message, 'Offer declined.');
    expect(remote.reasons, [RiderOfferDeclineReason.tooFar]);

    remote
      ..failed = true
      ..visible = true;
    await controller.refreshTasks();
    await controller.decline(
      _offer,
      reason: RiderOfferDeclineReason.endingDuty,
    );
    expect(controller.state.status, OperationsStatus.offline);
    expect(controller.state.pendingCommands, 0);
    expect(await store.pending(), isEmpty);
    expect(controller.state.message, contains('was not queued'));
    await controller.decline(_offer, reason: RiderOfferDeclineReason.tooFar);
    expect(remote.declineAttempts, [_offer.revision, _offer.revision]);
    remote.failed = false;
    await controller.refreshTasks();
    expect(controller.canRespondToOffer(_offer, 'DECLINE'), isTrue);
    controller.dispose();
  });

  testWidgets('rider offer card collects and submits a decline reason', (
    tester,
  ) async {
    final remote = _DeclineRemote();
    final controller = RiderOperationsController(remote);
    await controller.load();
    await controller.refreshTasks();
    await tester.pumpWidget(
      MaterialApp(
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

    await tester.tap(find.byKey(const ValueKey('decline-task-decline-001')));
    await tester.pumpAndSettle();
    expect(find.text('Decline delivery offer?'), findsOneWidget);
    expect(find.byKey(const ValueKey('offer-decline-reason')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm-offer-decline')));
    await tester.pumpAndSettle();

    expect(remote.reasons, [RiderOfferDeclineReason.tooFar]);
    expect(find.text('No delivery offers'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('offer countdown closes actions at expiry with no refresh', (
    tester,
  ) async {
    final started = DateTime.utc(2026, 11, 7);
    var now = started;
    final offer = _offerAt(started.add(const Duration(milliseconds: 1500)));
    final remote = _DeclineRemote()..offer = offer;
    final controller = RiderOperationsController(remote, clock: () => now);
    addTearDown(controller.dispose);
    await controller.load();
    await controller.refreshTasks();
    await tester.pumpWidget(_assignments(controller));
    await tester.pumpAndSettle();
    final accept = find.byKey(ValueKey('accept-${offer.id}'));
    final decline = find.byKey(ValueKey('decline-${offer.id}'));
    expect(find.text('2s'), findsOneWidget);

    now = started.add(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('1s'), findsOneWidget);
    final oldAccept = tester.widget<FilledButton>(accept).onPressed;
    final oldDecline = tester.widget<OutlinedButton>(decline).onPressed;
    expect(oldAccept, isNotNull);
    expect(oldDecline, isNotNull);

    now = offer.offerExpiresAt!;
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Offer expired'), findsOneWidget);
    expect(tester.widget<FilledButton>(accept).onPressed, isNull);
    expect(tester.widget<OutlinedButton>(decline).onPressed, isNull);
    oldAccept!();
    oldDecline!();
    await controller.decline(offer, reason: RiderOfferDeclineReason.tooFar);
    expect(remote.acceptAttempts, isEmpty);
    expect(remote.declineAttempts, isEmpty);
    expect(find.byKey(const ValueKey('confirm-offer-decline')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('scoped offers remain actionable while native tracking starts', (
    tester,
  ) async {
    final remote = _DeclineRemote();
    final tracker = _LocationTracker()..startGate = Completer<void>();
    final controller = RiderOperationsController(
      remote,
      locationTracker: tracker,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(_assignments(controller));
    await tester.pumpAndSettle();
    expect(tracker.callback, isNotNull);
    expect(tracker.startGate!.isCompleted, isFalse);
    final accept = find.byKey(ValueKey('accept-${_offer.id}'));
    expect(tester.widget<FilledButton>(accept).onPressed, isNotNull);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(remote.acceptAttempts, [_offer.revision]);
    expect(controller.state.tasks.single.status, 'ASSIGNED');
    tracker.startGate!.complete();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'an old decline dialog cannot act after revision or scope changes',
    (tester) async {
      final remote = _DeclineRemote();
      final controller = RiderOperationsController(remote);
      final nextRemote = _DeclineRemote();
      final next = RiderOperationsController(nextRemote);
      addTearDown(controller.dispose);
      addTearDown(next.dispose);
      await controller.load();
      await controller.refreshTasks();
      await next.load();
      await next.refreshTasks();
      await tester.pumpWidget(_assignments(controller));
      await tester.pumpAndSettle();
      final decline = find.byKey(ValueKey('decline-${_offer.id}'));
      final confirm = find.byKey(const ValueKey('confirm-offer-decline'));

      await tester.tap(decline);
      await tester.pumpAndSettle();
      remote.offer = _offerAt(_offer.offerExpiresAt!, revision: 3);
      await controller.refreshTasks();
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(remote.declineAttempts, isEmpty);

      await tester.tap(decline);
      await tester.pumpAndSettle();
      await tester.pumpWidget(_assignments(next));
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(remote.declineAttempts, isEmpty);
      expect(nextRemote.declineAttempts, isEmpty);

      await tester.tap(decline);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(nextRemote.declineAttempts, [_offer.revision]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'accept and decline allow one command in flight and ignore a late result after sign out',
    () async {
      final remote = _DeclineRemote();
      final controller = RiderOperationsController(remote);
      addTearDown(controller.dispose);
      await controller.load();
      await controller.refreshTasks();
      remote.acceptGate = Completer<void>();
      final first = controller.accept(_offer);
      await controller.accept(_offer);
      await controller.decline(_offer, reason: RiderOfferDeclineReason.tooFar);
      expect(remote.acceptAttempts, [_offer.revision]);
      expect(remote.declineAttempts, isEmpty);
      remote.acceptGate!.complete();
      await first;
      expect(controller.state.tasks.single.status, 'ASSIGNED');

      remote.offer = _offerAt(_offer.offerExpiresAt!, revision: 4);
      remote.visible = true;
      await controller.refreshTasks();
      final current = controller.state.offers.single;
      remote.declineGate = Completer<void>();
      final second = controller.decline(
        current,
        reason: RiderOfferDeclineReason.tooFar,
      );
      await controller.decline(current, reason: RiderOfferDeclineReason.tooFar);
      await controller.accept(current);
      expect(remote.acceptAttempts, [_offer.revision]);
      expect(remote.declineAttempts, [current.revision]);
      controller.suspendLocationForSignOut();
      remote.declineGate!.complete();
      await second;
      expect(controller.state.message, isNot('Offer declined.'));
      await controller.decline(current, reason: RiderOfferDeclineReason.tooFar);
      expect(remote.declineAttempts, [current.revision]);
    },
  );

  testWidgets(
    'explicit empty Offers and History stay selected with active jobs',
    (tester) async {
      final remote = _DeclineRemote()
        ..visible = false
        ..assigned = [_offerAt(null, status: 'ASSIGNED')];
      final controller = RiderOperationsController(remote);
      addTearDown(controller.dispose);
      await controller.load();
      await controller.refreshTasks();
      await tester.pumpWidget(_assignments(controller));
      await tester.pumpAndSettle();
      expect(find.text('Food · Assigned'), findsOneWidget);

      await tester.tap(find.text('Offers'));
      await tester.pumpAndSettle();
      expect(find.text('No delivery offers'), findsOneWidget);
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(find.text('No delivery history'), findsOneWidget);
      await tester.tap(find.text('Active jobs'));
      await tester.pumpAndSettle();
      expect(find.text('Food · Assigned'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('duty screen shows paused sharing when location is unavailable', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 760);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final remote = _DeclineRemote()
      ..activeDuty = RiderDuty(
        id: 'rider-active-duty',
        revision: 1,
        status: 'ACTIVE',
        zoneId: '600001',
        activeTasks: 0,
        lastSeenAt: DateTime.now().toUtc(),
      );
    final controller = RiderOperationsController(remote);
    addTearDown(controller.dispose);
    await controller.load();
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: RiderOperationsView(
            controller: controller,
            destination: const RoleDestination(
              id: 'duty',
              label: 'Duty',
              icon: Icons.toggle_on_outlined,
              capability: RoleCapability.riderDuty,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Location tracking unavailable'), findsOneWidget);
    expect(find.textContaining('Location is not being shared'), findsOneWidget);
    expect(
      find.text('Live location updates automatically while on duty'),
      findsNothing,
    );
    expect(find.text('End duty'), findsOneWidget);
    final refresh = find.widgetWithText(TextButton, 'Check status');
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(refresh.hitTestable(), findsOneWidget);
    remote.activeDuty = null;
    await tester.tap(refresh.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('You’re off duty'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign-out stops Rider sharing before waiting on push cleanup', (
    tester,
  ) async {
    final now = DateTime.now().toUtc();
    final auth = identity_fixture.credential(
      now,
      roles: const {AppRole.rider},
      originalRoles: const ['RIDER'],
    );
    final store = MemorySecureSessionStore();
    await store.write(auth);
    final session = IdentitySessionController(
      remote: session_fixture.FakeRemote(auth),
      store: store,
      applicationRole: AppRole.rider,
      deviceId: 'synthetic-rider-sign-out',
      country: 'IN',
      retainAccountPrivacySessions: true,
      clock: () => now,
    );
    final remote = _DeclineRemote()
      ..activeDuty = RiderDuty(
        id: 'rider-sign-out-duty',
        revision: 1,
        status: 'ACTIVE',
        zoneId: '600001',
        activeTasks: 0,
        lastSeenAt: now,
      );
    final tracker = _LocationTracker();
    final controller = RiderOperationsController(
      remote,
      locationTracker: tracker,
    );
    final pushCleanup = Completer<void>();
    var pushPending = false;
    await tester.pumpWidget(
      RoleApplicationRuntime<RiderOperationsController>(
        apiBaseUrl: Uri.parse('https://example.test'),
        applicationRole: AppRole.rider,
        environmentLabel: 'Test',
        development: true,
        developmentProviderToken: 'synthetic-provider',
        identitySession: session,
        appearancePreferences: AppearancePreferencesController(_Preferences()),
        controllerFactory: (_) => controller,
        onSessionEnded: (unregister) async {
          if (!unregister) return;
          pushPending = true;
          await pushCleanup.future;
        },
        authenticatedBuilder:
            (
              context,
              operations,
              roles,
              signOut,
              profile,
              sessions,
              notifications,
              support,
              appearance,
              privacy,
            ) => MaterialApp(
              home: Scaffold(
                body: TextButton(
                  onPressed: signOut,
                  child: const Text('Sign out Rider'),
                ),
              ),
            ),
      ),
    );
    await tester.pumpAndSettle();
    await controller.load();
    final latePosition = tracker.callback!;
    final position = RiderTrackedPosition(
      latitude: 13.08,
      longitude: 80.27,
      accuracyMeters: 8,
      capturedAt: now,
    );
    await latePosition(position);
    expect(remote.locationRequests, 1);
    final stopsBefore = tracker.stopCalls;

    await tester.tap(find.text('Sign out Rider'));
    await tester.pump();
    expect(pushPending, isTrue);
    expect(session.hasAuthorizedSession, isTrue);
    expect(tracker.stopCalls, greaterThan(stopsBefore));
    await latePosition(position);
    await controller.load();
    expect(remote.locationRequests, 1);
    expect(
      controller.state.locationStatus,
      isNot(RiderLocationStatus.tracking),
    );

    pushCleanup.complete();
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

final class _LocationTracker implements RiderLocationTracker {
  Future<void> Function(RiderTrackedPosition)? callback;
  Completer<void>? startGate;
  int stopCalls = 0;

  @override
  Future<void> start(
    Future<void> Function(RiderTrackedPosition) onPosition,
  ) async {
    callback = onPosition;
    await startGate?.future;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> openServiceSettings() async {}
}

final class _Preferences implements AppearancePreferencesStore {
  @override
  Future<AppearancePreferences?> read() async => null;

  @override
  Future<void> write(AppearancePreferences value) async {}
}

Widget _assignments(RiderOperationsController controller) => MaterialApp(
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
);

final _offer = _offerAt(DateTime.now().toUtc().add(const Duration(minutes: 5)));

RiderTask _offerAt(
  DateTime? expiresAt, {
  int revision = 2,
  String status = 'OFFERED',
}) => RiderTask(
  id: 'task-decline-001',
  revision: revision,
  orderId: 'order-decline-001',
  orderType: 'FOOD',
  status: status,
  pickupLabel: 'Central kitchen',
  dropoffLabel: 'Anna Nagar',
  distanceMeters: 4200,
  earning: const CatalogMoney(amountMinor: 8500, currency: 'INR'),
  offerExpiresAt: expiresAt,
  allowedActions: status == 'OFFERED' ? const {'ACCEPT', 'DECLINE'} : const {},
  podAssetId: '',
);

final class _StaticAuthSession implements ApiAuthSession {
  const _StaticAuthSession();
  @override
  Future<String?> accessToken() async => 'rider-access-token';
  @override
  Future<bool> refresh() async => false;
}

final class _DeclineTransport implements ApiTransport {
  final requests = <TransportRequest>[];

  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    return TransportResponse(
      statusCode: 201,
      headers: const {'X-Correlation-ID': 'corr-decline-server'},
      body: Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'task_id': _offer.id,
            'task_revision': _offer.revision,
            'reason_code': 'SAFETY_CONCERN',
            'note': 'Unsafe road conditions',
            'declined_at': '2026-09-01T10:00:00Z',
          }),
        ),
      ),
    );
  }
}

final class _DeclineRemote implements RiderOperationsRemote {
  bool failed = false;
  bool visible = true;
  RiderDuty? activeDuty = RiderDuty(
    id: 'rider-offer-duty',
    revision: 1,
    status: 'ACTIVE',
    zoneId: '600001',
    activeTasks: 0,
    lastSeenAt: DateTime.now().toUtc(),
  );
  RiderTask offer = _offer;
  List<RiderTask> assigned = [];
  Completer<void>? acceptGate;
  Completer<void>? declineGate;
  int locationRequests = 0;
  final reasons = <RiderOfferDeclineReason>[];
  final acceptAttempts = <int>[];
  final declineAttempts = <int>[];

  @override
  Future<RiderProfile> profile() async => const RiderProfile(
    id: 'rider-decline-001',
    revision: 2,
    status: 'APPROVED',
    fullName: 'Ravi Rider',
    vehicleNumber: 'TN01AB1234',
    bankStatus: 'VERIFIED',
    zones: ['600001'],
    maxConcurrent: 2,
    allowedActions: {'START_DUTY'},
  );

  @override
  Future<RiderDuty> duty() async =>
      activeDuty ?? (throw StateError('off duty'));
  @override
  Future<void> updateLocation(
    String dutyId,
    RiderLocationCommand command,
  ) async {
    locationRequests++;
  }

  @override
  Future<List<RiderTask>> offers() async => visible ? [offer] : const [];
  @override
  Future<List<RiderTask>> tasks() async => assigned;

  @override
  Future<RiderTask> accept(RiderTask task) async {
    acceptAttempts.add(task.revision);
    await acceptGate?.future;
    final updated = _offerAt(
      null,
      revision: task.revision + 1,
      status: 'ASSIGNED',
    );
    visible = false;
    assigned = [updated];
    return updated;
  }

  @override
  Future<RiderOfferDecline> decline(
    RiderTask task, {
    required RiderOfferDeclineReason reason,
    String note = '',
  }) async {
    declineAttempts.add(task.revision);
    await declineGate?.future;
    if (failed) throw const ApiTransportFailure(correlationId: 'offline');
    reasons.add(reason);
    visible = false;
    return RiderOfferDecline(
      taskId: task.id,
      taskRevision: task.revision,
      reason: reason,
      declinedAt: DateTime.now().toUtc(),
      note: note,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
