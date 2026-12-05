import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  test(
    'cash receipt is required only for the exact assigned COD amount',
    () async {
      final remote = _PodRemote();
      final controller = RiderOperationsController(remote);
      final cash = _task(
        codAmount: const CatalogMoney(amountMinor: 950, currency: 'INR'),
      );
      expect(
        () => controller.complete(
          cash,
          otp: '123456',
          blurredPhotoAssetId: 'asset-private-cod-photo',
        ),
        throwsFormatException,
      );
      expect(
        () => controller.complete(
          _task(),
          otp: '123456',
          blurredPhotoAssetId: 'asset-private-cod-photo',
          cashCollected: true,
        ),
        throwsFormatException,
      );
      expect(remote.cashReceipts, isEmpty);
      await controller.complete(
        cash,
        otp: '123456',
        blurredPhotoAssetId: 'asset-private-cod-photo',
        cashCollected: true,
      );
      expect(remote.cashReceipts, [true]);
      expect(controller.state.tasks.single.status, 'DELIVERED');
      controller.dispose();
    },
  );

  test(
    'canonical pickup response allows interactive delivery completion',
    () async {
      final task = _canonicalTask();
      final remote = _PodRemote(tasksValue: [task]);
      final controller = RiderOperationsController(remote);
      addTearDown(controller.dispose);
      await controller.refreshTasks();
      await controller.complete(
        controller.state.tasks.single,
        otp: '123456',
        blurredPhotoAssetId: 'asset-private-delivery-photo',
      );
      expect(remote.completions.single.task, task);
      expect(controller.state.tasks.single.status, 'DELIVERED');
      expect(controller.state.tasks.single.canCompleteDelivery, isFalse);
      expect(_task().canCompleteDelivery, isTrue);
    },
  );

  test(
    'uncertain completion refreshes tasks without persisting cash or POD evidence',
    () async {
      final task = _canonicalTask(cash: true);
      final remote = _PodRemote(tasksValue: [task])..cashOffline = true;
      final store = MemoryRiderPickupIntentStore();
      final controller = RiderOperationsController(
        remote,
        pickupIntents: store,
      );
      await controller.complete(
        task,
        otp: '123456',
        blurredPhotoAssetId: 'asset-private-cod-photo',
        cashCollected: true,
      );
      expect(await store.pending(), isEmpty);
      expect(controller.state.tasks, [task]);
      expect(controller.state.status, OperationsStatus.failure);
      expect(
        controller.state.message,
        contains('Re-enter the required evidence'),
      );
      controller.dispose();
    },
  );

  test(
    'a committed completion survives restart using only its command identity',
    () async {
      final task = _canonicalTask(cash: true);
      final store = MemoryRiderPickupIntentStore();
      final remote = _RecoveryPodRemote(task);
      const offline = ApiTransportFailure(
        correlationId: 'lost-completion-response',
      );
      RiderTask? delivered;
      remote.onSubmit = (intent, cancellation) async {
        expect((await store.pending()).single.matches(intent), isTrue);
        expect(intent.toJson().keys, {
          'task_id',
          'revision',
          'idempotency_key',
          'created_at',
        });
        delivered = await remote.complete(
          task,
          otp: '123456',
          blurredPhotoAssetId: 'asset-private-synthetic-photo',
        );
        throw offline;
      };
      remote.onRecover = (_) async => throw offline;
      final first = RiderOperationsController(remote, completionIntents: store);
      await first.load();
      await first.complete(
        task,
        otp: '123456',
        blurredPhotoAssetId: 'asset-private-synthetic-photo',
        cashCollected: true,
      );
      final original = (await store.pending()).single;
      expect(first.state.pendingCompletionTaskIds, {task.id});
      expect(first.state.retryableCompletionTaskIds, isEmpty);
      first.dispose();

      remote.onRecover = (intent) async {
        expect(intent.matches(original), isTrue);
        return RiderCompletionRecovery(
          RiderCompletionState.confirmed,
          delivered,
        );
      };
      final restarted = RiderOperationsController(
        remote,
        completionIntents: store,
      );
      addTearDown(restarted.dispose);
      await restarted.load();
      expect(remote.submissions, hasLength(1));
      expect(remote.fullHistoryReads, 0);
      expect(restarted.state.tasks.single.status, 'DELIVERED');
      expect(restarted.state.message, 'Delivery completion confirmed.');
      expect(await store.pending(), isEmpty);
    },
  );

  testWidgets(
    're-entering evidence after an open COD result reuses the command and cash',
    (tester) async {
      final task = _canonicalTask(cash: true);
      final store = MemoryRiderPickupIntentStore();
      final remote = _RecoveryPodRemote(task);
      final controller = RiderOperationsController(
        remote,
        completionIntents: store,
      );
      addTearDown(controller.dispose);
      await controller.load();
      remote.onSubmit = (_, _) async =>
          throw const ApiTransportFailure(correlationId: 'not-yet-submitted');
      remote.onRecover = (_) async =>
          RiderCompletionRecovery(RiderCompletionState.open, task);
      await controller.complete(
        task,
        otp: '123456',
        blurredPhotoAssetId: 'asset-private-first-photo',
        cashCollected: true,
      );
      final original = (await store.pending()).single;
      expect(controller.state.retryableCompletionTaskIds, {task.id});
      await _pumpAssignments(tester, controller);
      expect(find.text('Cash to collect: ₹9.50'), findsNothing);
      await tester.tap(find.text('Re-enter evidence'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('without collecting it again'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      remote.onSubmit = (intent, _) async {
        expect(intent.matches(original), isTrue);
        return remote.complete(
          task,
          otp: '123456',
          blurredPhotoAssetId: 'asset-private-second-photo',
        );
      };
      await controller.complete(
        task,
        otp: '123456',
        blurredPhotoAssetId: 'asset-private-second-photo',
        cashCollected: true,
      );
      expect(remote.submissions, hasLength(2));
      expect(await store.pending(), isEmpty);
    },
  );

  test(
    'cash API sends explicit receipt without a client-supplied amount',
    () async {
      final transport = _PodTransport();
      final api = RiderOperationsApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.planext4u.test'),
          transport: transport,
          authSession: const _StaticAuthSession(),
          retryBudget: const ApiRetryBudget(maxAttempts: 1),
        ),
      );
      await api.completeWithCash(
        _task(codAmount: const CatalogMoney(amountMinor: 950, currency: 'INR')),
        otp: '123456',
        blurredPhotoAssetId: 'asset-private-cod-photo',
        cashCollected: true,
      );
      final body =
          jsonDecode(utf8.decode(transport.requests.single.body!)) as Map;
      expect(body['cash_collected'], isTrue);
      expect(body.containsKey('amount'), isFalse);
      expect(body.containsKey('cod_amount'), isFalse);
    },
  );

  testWidgets(
    'COD proof waits for resumed photo processing and a cash receipt',
    (tester) async {
      final task = _task(
        id: 'pod-cash-ui',
        codAmount: const CatalogMoney(amountMinor: 950, currency: 'INR'),
      );
      final remote = _PodRemote(tasksValue: [task]);
      final controller = RiderOperationsController(remote);
      await controller.load();
      await controller.refreshTasks();
      var attempts = 0;
      await _pumpAssignments(
        tester,
        controller,
        onCapturePhoto: (_) async {
          if (++attempts == 1) throw PrivateMediaProcessingPending();
          return 'asset-private-cod-photo';
        },
      );
      expect(find.text('Cash to collect: ₹9.50'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('complete-pod-cash-ui')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('delivery-otp')),
        '123456',
      );
      await tester.tap(find.byKey(const ValueKey('capture-pod-photo')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('submit-pod')))
            .onPressed,
        isNull,
      );
      expect(find.text('Check photo status'), findsOneWidget);
      await tester.tap(find.text('Check photo status'));
      await tester.pumpAndSettle();
      expect(find.text('Photo captured'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('delivery-cash-collected')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('submit-pod')));
      await tester.pumpAndSettle();
      expect(remote.cashReceipts, [true]);
      expect(remote.completions, hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  test('POD camera cancellation does not upload evidence', () async {
    final source = _PhotoSource();
    final uploader = _EvidenceUploader();
    final coordinator = RiderPodCaptureCoordinator(
      photoSource: source,
      uploader: uploader,
    );

    expect(await coordinator.capturePhoto(_task()), isNull);
    expect(uploader.uploads, isEmpty);

    source.evidence = RiderPodBinaryEvidence(
      bytes: Uint8List.fromList([1, 2, 3]),
      contentType: 'image/jpeg',
    );
    expect(
      await coordinator.capturePhoto(_task()),
      'asset-private-blurred-photo-001',
    );
    expect(uploader.uploads.single.kind, RiderPodEvidenceKind.blurredPhoto);
  });

  test(
    'POD coordinator retries processing without reopening the camera',
    () async {
      final source = _PhotoSource(
        evidence: RiderPodBinaryEvidence(
          bytes: Uint8List.fromList([1, 2, 3]),
          contentType: 'image/jpeg',
        ),
      );
      final uploader = _ResumableUploader();
      final coordinator = RiderPodCaptureCoordinator(
        photoSource: source,
        uploader: uploader,
      );
      final task = _task(id: 'recover-photo');
      await expectLater(
        coordinator.capturePhoto(task),
        throwsA(isA<PrivateMediaProcessingPending>()),
      );
      expect(
        await coordinator.capturePhoto(task),
        'asset-private-blurred-photo-001',
      );
      expect(source.captures, 1);
      expect(uploader.uploadedTasks, ['recover-photo']);
      expect(uploader.resumedTasks, ['recover-photo', 'recover-photo']);
    },
  );

  test('POD coordinator rejects unsafe binary evidence and references', () {
    final source = _PhotoSource(
      evidence: RiderPodBinaryEvidence(
        bytes: Uint8List.fromList([1]),
        contentType: 'image/gif',
      ),
    );
    final uploader = _EvidenceUploader();
    final coordinator = RiderPodCaptureCoordinator(
      photoSource: source,
      uploader: uploader,
    );

    expect(coordinator.capturePhoto(_task()), throwsFormatException);
    expect(
      coordinator.uploadSignature(_task(), Uint8List(0)),
      throwsFormatException,
    );

    source.evidence = RiderPodBinaryEvidence(
      bytes: Uint8List.fromList([1, 2, 3]),
      contentType: 'image/png',
    );
    uploader.reference = 'https://public.example/proof.png';
    expect(coordinator.capturePhoto(_task()), throwsFormatException);
  });

  test(
    'rider completion supports every backend evidence combination',
    () async {
      final remote = _PodRemote();
      final controller = RiderOperationsController(remote);

      await controller.complete(
        _task(id: 'pod-otp', requiredEvidence: const {'PHOTO', 'OTP'}),
        otp: '123456',
        blurredPhotoAssetId: 'asset-private-photo-otp',
      );
      await controller.complete(
        _task(
          id: 'pod-signature',
          requiredEvidence: const {'PHOTO', 'SIGNATURE'},
        ),
        otp: '',
        blurredPhotoAssetId: 'asset-private-photo-signature',
        signatureAssetId: 'asset-private-signature',
      );
      await controller.complete(
        _task(
          id: 'pod-all',
          requiredEvidence: const {'PHOTO', 'OTP', 'SIGNATURE'},
        ),
        otp: '654321',
        blurredPhotoAssetId: 'asset-private-photo-all',
        signatureAssetId: 'asset-private-signature-all',
      );

      expect(remote.completions, hasLength(3));
      expect(remote.completions[1].otp, isEmpty);
      expect(remote.completions[1].signatureAssetId, isNotEmpty);
      expect(
        () => controller.complete(
          _task(id: 'pod-extra', requiredEvidence: const {'PHOTO', 'OTP'}),
          otp: '123456',
          blurredPhotoAssetId: 'asset-private-photo-extra',
          signatureAssetId: 'asset-private-signature-extra',
        ),
        throwsFormatException,
      );
      expect(
        () => controller.complete(
          _task(id: 'pod-unsupported', requiredEvidence: const {'PHOTO'}),
          otp: '',
          blurredPhotoAssetId: 'asset-private-photo-only',
        ),
        throwsFormatException,
      );
      expect(
        () => controller.complete(
          _task(
            id: 'pod-unknown',
            requiredEvidence: const {'PHOTO', 'OTP', 'VIDEO'},
          ),
          otp: '123456',
          blurredPhotoAssetId: 'asset-private-photo-unknown',
        ),
        throwsFormatException,
      );
      controller.dispose();
    },
  );

  test(
    'duplicate completion for one task revision is submitted once',
    () async {
      final task = _task(id: 'pod-duplicate');
      final remote = _PodRemote(tasksValue: [task])
        ..completionGate = Completer();
      final controller = RiderOperationsController(remote);
      await controller.load();
      await controller.refreshTasks();

      final first = controller.complete(
        task,
        otp: '123456',
        blurredPhotoAssetId: 'asset-private-photo-duplicate',
      );
      final duplicate = controller.complete(
        task,
        otp: '123456',
        blurredPhotoAssetId: 'asset-private-photo-duplicate',
      );
      await duplicate;
      expect(remote.completions, hasLength(1));

      remote.completionGate!.complete();
      await first;
      expect(remote.completions, hasLength(1));
      expect(controller.state.tasks.single.status, 'DELIVERED');
      expect(
        () => controller.complete(
          task,
          otp: '123456',
          blurredPhotoAssetId: 'asset-private-photo-duplicate',
        ),
        throwsStateError,
      );
      controller.dispose();
    },
  );

  test('rider completion API sends the exact signature contract', () async {
    final transport = _PodTransport();
    final api = RiderOperationsApi(
      ApiClient(
        baseUrl: Uri.parse('https://api.planext4u.test'),
        transport: transport,
        authSession: const _StaticAuthSession(),
        retryBudget: const ApiRetryBudget(maxAttempts: 1),
        correlationIdFactory: () => 'corr-rider-pod-test',
      ),
    );
    final task = _task(
      id: 'pod-contract',
      requiredEvidence: const {'PHOTO', 'SIGNATURE'},
    );

    await api.complete(
      task,
      otp: '',
      blurredPhotoAssetId: 'asset-private-blurred-contract',
      signatureAssetId: 'asset-private-signature-contract',
    );

    final request = transport.requests.single;
    expect(request.url.path, '/v1/rider/tasks/pod-contract/completion');
    expect(request.headers['If-Match'], '"4"');
    expect(request.headers['Idempotency-Key'], isNotEmpty);
    expect(jsonDecode(utf8.decode(request.body!)), {
      'blurred_photo_asset_id': 'asset-private-blurred-contract',
      'signature_asset_id': 'asset-private-signature-contract',
    });
  });

  test(
    'completion check sends the original identity without any evidence',
    () async {
      final transport = _PodTransport();
      final api = RiderOperationsApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.planext4u.test'),
          transport: transport,
          authSession: const _StaticAuthSession(),
        ),
      );
      final intent = RiderTaskIntent(
        taskId: 'pod-contract',
        revision: 4,
        idempotencyKey: 'synthetic-completion-key',
        createdAt: DateTime.utc(2026, 11, 6),
      );
      await api.submitCompletion(
        intent,
        otp: '123456',
        blurredPhotoAssetId: 'asset-private-blurred-contract',
        signatureAssetId: '',
        cashCollected: true,
        cancellation: ApiCancellationToken(),
      );
      final recovered = await api.recoverCompletion(intent);
      final [submission, lookup] = transport.requests;
      expect(recovered.state, RiderCompletionState.confirmed);
      expect(lookup.method, 'GET');
      expect(lookup.url, submission.url);
      expect(lookup.headers['If-Match'], submission.headers['If-Match']);
      expect(
        lookup.headers['Completion-Command-Key'],
        submission.headers['Idempotency-Key'],
      );
      expect(lookup.body, isNull);
    },
  );

  testWidgets('cancelled photo keeps POD submission disabled', (tester) async {
    final task = _task(id: 'pod-cancelled');
    final remote = _PodRemote(tasksValue: [task]);
    final controller = RiderOperationsController(remote);
    await controller.load();
    await controller.refreshTasks();
    await _pumpAssignments(
      tester,
      controller,
      onCapturePhoto: (_) async => null,
    );

    await tester.tap(find.byKey(const ValueKey('complete-pod-cancelled')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('delivery-otp')),
      '123456',
    );
    await tester.tap(find.byKey(const ValueKey('capture-pod-photo')));
    await tester.pumpAndSettle();

    expect(find.text('Photo capture cancelled.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('submit-pod')))
          .onPressed,
      isNull,
    );
    expect(remote.completions, isEmpty);
    controller.dispose();
  });

  testWidgets('drawn signature and photo complete POD exactly once', (
    tester,
  ) async {
    final task = _task(
      id: 'pod-signature-ui',
      requiredEvidence: const {'PHOTO', 'SIGNATURE'},
    );
    final remote = _PodRemote(tasksValue: [task]);
    final controller = RiderOperationsController(remote);
    await controller.load();
    await controller.refreshTasks();
    Uint8List? signaturePng;
    await _pumpAssignments(
      tester,
      controller,
      onCapturePhoto: (_) async => 'asset-private-blurred-ui',
      onCaptureSignature: (_, bytes) async {
        signaturePng = bytes;
        return 'asset-private-signature-ui';
      },
    );

    await tester.tap(find.byKey(const ValueKey('complete-pod-signature-ui')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('capture-pod-photo')));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('pod-signature-pad')),
      const Offset(100, 40),
    );
    await tester.pump();
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('capture-pod-signature')),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const ValueKey('capture-pod-signature')));
    await tester.pump();
    await tester.runAsync(() async {
      for (var attempt = 0; attempt < 50 && signaturePng == null; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();

    expect(signaturePng, isNotNull);
    expect(signaturePng, hasLength(greaterThan(8)));
    expect(signaturePng!.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    await tester.tap(find.byKey(const ValueKey('submit-pod')));
    await tester.pumpAndSettle();

    expect(remote.completions, hasLength(1));
    expect(remote.completions.single.otp, isEmpty);
    expect(
      remote.completions.single.signatureAssetId,
      'asset-private-signature-ui',
    );
    expect(controller.state.tasks.single.status, 'DELIVERED');
    controller.dispose();
  });
}

Future<void> _pumpAssignments(
  WidgetTester tester,
  RiderOperationsController controller, {
  RiderEvidenceCapture? onCapturePhoto,
  RiderSignatureEvidenceUpload? onCaptureSignature,
}) async {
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
          onCapturePhoto: onCapturePhoto,
          onCaptureSignature: onCaptureSignature,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

RiderTask _task({
  String id = 'pod-task',
  Set<String> requiredEvidence = const {'PHOTO', 'OTP'},
  CatalogMoney? codAmount,
}) => RiderTask(
  id: id,
  codAmount: codAmount,
  revision: 4,
  orderId: 'order-$id',
  orderType: 'PRODUCT',
  status: 'PICKED_UP',
  pickupLabel: 'Verified merchant',
  dropoffLabel: 'Protected recipient',
  distanceMeters: 2200,
  earning: const CatalogMoney(amountMinor: 7000, currency: 'INR'),
  offerExpiresAt: null,
  allowedActions: const {'COMPLETE'},
  podAssetId: '',
  requiredEvidence: requiredEvidence,
);

RiderTask _canonicalTask({bool cash = false}) => RiderTask.fromJson({
  'id': 'pod-contract',
  'revision': 4,
  'order_id': 'order-pod-contract',
  'order_type': 'PRODUCT',
  'status': 'PICKED_UP',
  'pickup': {'label': 'Verified merchant'},
  'dropoff': {'label': 'Protected recipient'},
  'distance_meters': 2200,
  'earning': {'amount_minor': 7000, 'currency': 'INR'},
  if (cash) 'cod_amount': {'amount_minor': 950, 'currency': 'INR'},
  'allowed_actions': ['NAVIGATE_DROPOFF', 'COMPLETE_DELIVERY'],
  'required_evidence': ['PHOTO', 'OTP'],
});

final class _PhotoSource implements RiderPodPhotoSource {
  _PhotoSource({this.evidence});

  RiderPodBinaryEvidence? evidence;
  int captures = 0;

  @override
  Future<RiderPodBinaryEvidence?> capture(RiderTask task) async {
    captures++;
    return evidence;
  }
}

final class _EvidenceUploader implements RiderPodEvidenceUploader {
  String reference = 'asset-private-blurred-photo-001';
  final uploads =
      <
        ({
          RiderTask task,
          RiderPodEvidenceKind kind,
          RiderPodBinaryEvidence evidence,
        })
      >[];

  @override
  Future<String> upload({
    required RiderTask task,
    required RiderPodEvidenceKind kind,
    required RiderPodBinaryEvidence evidence,
  }) async {
    uploads.add((task: task, kind: kind, evidence: evidence));
    return reference;
  }
}

final class _ResumableUploader implements ResumableRiderPodPhotoUploader {
  final uploadedTasks = <String>[];
  final resumedTasks = <String>[];

  @override
  Future<String?> resumePhoto(RiderTask task) async {
    resumedTasks.add(task.id);
    return uploadedTasks.contains(task.id)
        ? 'asset-private-blurred-photo-001'
        : null;
  }

  @override
  Future<String> upload({
    required RiderTask task,
    required RiderPodEvidenceKind kind,
    required RiderPodBinaryEvidence evidence,
  }) async {
    uploadedTasks.add(task.id);
    throw PrivateMediaProcessingPending();
  }
}

final class _PodCompletion {
  const _PodCompletion({
    required this.task,
    required this.otp,
    required this.blurredPhotoAssetId,
    required this.signatureAssetId,
  });

  final RiderTask task;
  final String otp;
  final String blurredPhotoAssetId;
  final String signatureAssetId;
}

final class _PodRemote
    implements RiderOperationsRemote, RiderCashCollectionRemote {
  _PodRemote({this.tasksValue = const []});

  final List<RiderTask> tasksValue;
  final completions = <_PodCompletion>[];
  Completer<void>? completionGate;
  bool cashOffline = false;
  final cashReceipts = <bool>[];

  @override
  Future<RiderProfile> profile() async => const RiderProfile(
    id: 'rider-pod-001',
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
  Future<RiderDuty> duty() async => throw StateError('off duty');
  @override
  Future<List<RiderTask>> offers() async => const [];
  @override
  Future<List<RiderTask>> tasks() async => tasksValue;

  @override
  Future<RiderTask> completeWithCash(
    RiderTask task, {
    required String otp,
    required String blurredPhotoAssetId,
    required bool cashCollected,
    String signatureAssetId = '',
  }) async {
    cashReceipts.add(cashCollected);
    if (cashOffline) {
      throw const ApiTransportFailure(correlationId: 'cod-offline');
    }
    return complete(
      task,
      otp: otp,
      blurredPhotoAssetId: blurredPhotoAssetId,
      signatureAssetId: signatureAssetId,
    );
  }

  @override
  Future<RiderTask> complete(
    RiderTask task, {
    required String otp,
    required String blurredPhotoAssetId,
    String signatureAssetId = '',
  }) async {
    completions.add(
      _PodCompletion(
        task: task,
        otp: otp,
        blurredPhotoAssetId: blurredPhotoAssetId,
        signatureAssetId: signatureAssetId,
      ),
    );
    await completionGate?.future;
    return RiderTask(
      id: task.id,
      revision: task.revision + 1,
      orderId: task.orderId,
      orderType: task.orderType,
      status: 'DELIVERED',
      pickupLabel: task.pickupLabel,
      dropoffLabel: task.dropoffLabel,
      distanceMeters: task.distanceMeters,
      earning: task.earning,
      offerExpiresAt: null,
      allowedActions: const {},
      podAssetId: blurredPhotoAssetId,
      requiredEvidence: task.requiredEvidence,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _RecoveryPodRemote extends _PodRemote
    implements RiderCompletionRecoveryRemote {
  _RecoveryPodRemote(RiderTask task) : super(tasksValue: [task]);

  final submissions = <RiderTaskIntent>[];
  late Future<RiderTask> Function(RiderTaskIntent, ApiCancellationToken)
  onSubmit;
  late Future<RiderCompletionRecovery> Function(RiderTaskIntent) onRecover;
  int fullHistoryReads = 0;

  @override
  Future<List<RiderTask>> tasks() async {
    fullHistoryReads++;
    throw const ApiTransportFailure(correlationId: 'full-history-unavailable');
  }

  @override
  Future<RiderCompletionRecovery> recoverCompletion(RiderTaskIntent intent) =>
      onRecover(intent);

  @override
  Future<RiderTask> submitCompletion(
    RiderTaskIntent intent, {
    required String otp,
    required String blurredPhotoAssetId,
    required String signatureAssetId,
    required bool cashCollected,
    required ApiCancellationToken cancellation,
  }) {
    submissions.add(intent);
    return onSubmit(intent, cancellation);
  }
}

final class _StaticAuthSession implements ApiAuthSession {
  const _StaticAuthSession();

  @override
  Future<String?> accessToken() async => 'rider-access-token';
  @override
  Future<bool> refresh() async => false;
}

final class _PodTransport implements ApiTransport {
  final requests = <TransportRequest>[];

  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    final task = {
      'id': 'pod-contract',
      'revision': 5,
      'order_id': 'order-pod-contract',
      'order_type': 'PRODUCT',
      'status': 'DELIVERED',
      'pickup': {'label': 'Verified merchant'},
      'dropoff': {'label': 'Protected recipient'},
      'distance_meters': 2200,
      'earning': {'amount_minor': 7000, 'currency': 'INR'},
      'allowed_actions': request.method == 'GET' ? null : <String>[],
      'pod_blurred_asset_id': 'asset-private-blurred-contract',
      'required_evidence': ['PHOTO', 'SIGNATURE'],
    };
    return TransportResponse(
      statusCode: 200,
      headers: const {'X-Correlation-ID': 'corr-rider-pod-server'},
      body: Uint8List.fromList(
        utf8.encode(
          jsonEncode(
            request.method == 'GET'
                ? {'state': 'CONFIRMED', 'task': task}
                : task,
          ),
        ),
      ),
    );
  }
}
