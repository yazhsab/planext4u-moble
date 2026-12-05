import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

void main() {
  test(
    'Rider preserves a verified task photo across relaunch until its receipt',
    () async {
      final remote = _MediaBackend()..state = 'PENDING_SCAN';
      final objects = _Objects();
      final journal = _PodJournal();
      final task = RiderTask.fromJson({
        'id': 'task-rider-proof',
        'revision': 3,
        'order_id': 'order-proof',
        'order_type': 'PRODUCT',
        'status': 'PICKED_UP',
        'pickup': {'label': 'Merchant'},
        'dropoff': {'label': 'Recipient'},
        'distance_meters': 300,
        'earning': {'amount_minor': 1000, 'currency': 'INR'},
        'allowed_actions': ['COMPLETE_DELIVERY'],
      });
      final first = _uploads(remote, objects: objects);
      await expectLater(
        ApiRiderPodUploader(first, photos: journal).upload(
          task: task,
          kind: RiderPodEvidenceKind.blurredPhoto,
          evidence: RiderPodBinaryEvidence(
            bytes: _bytes,
            contentType: 'image/jpeg',
          ),
        ),
        throwsA(isA<PrivateMediaProcessingPending>()),
      );
      final reference = await journal.read(task.id);
      expect(reference, isNotNull);
      first.close();
      final second = _uploads(remote, objects: objects);
      addTearDown(second.close);
      final restarted = ApiRiderPodUploader(second, photos: journal);
      remote.state = 'READY';
      expect(await restarted.resumePhoto(task), reference);
      expect(await journal.read(task.id), reference);
      expect(objects.requests, 1);
      expect(remote.purposes, ['DELIVERY_PHOTO']);
      remote.assets[reference]!['state'] = 'DELETED';
      await expectLater(
        restarted.resumePhoto(task),
        throwsA(isA<PrivateMediaUnavailable>()),
      );
      expect(await journal.read(task.id), isNull);
    },
  );

  test(
    'encrypted pending Home photo resumes after restart without new capture or PUT',
    () async {
      final remote = _MediaBackend()..state = 'PENDING_SCAN';
      final objects = _Objects();
      final records = MemoryBinaryRecordStore(),
          keys = MemoryCacheKeyProvider();
      final store = EncryptedOnboardingDocumentStore(
        EncryptedRecordStore(
          records: records,
          keyProvider: keys,
          namespace: 'community-owner',
          maxPlaintextBytes: 4096,
        ),
        allowedKinds: const {'homeImage', 'classifiedImage'},
      );
      final firstUploads = _uploads(remote, objects: objects);
      final first = ApiCommunityMediaUploader(
        firstUploads,
        pendingDocuments: store,
      );
      await expectLater(
        first.upload(
          kind: CommunityMediaKind.homeImage,
          media: CommunityBinaryMedia(bytes: _bytes, contentType: 'image/jpeg'),
        ),
        throwsStateError,
      );
      final pending = (await store.read())['homeImage'];
      expect(pending, isNotNull);
      firstUploads.close();
      remote.state = 'READY';
      final restartedUploads = _uploads(remote, objects: objects);
      final restarted = ApiCommunityMediaUploader(
        restartedUploads,
        pendingDocuments: store,
      );
      expect(
        await restarted.resumePending(CommunityMediaKind.homeImage),
        pending,
      );
      expect(objects.requests, 1);
      expect(remote.purposes, ['HOME_LISTING']);
      expect(await store.read(), isEmpty);
      restartedUploads.close();
    },
  );
  test(
    'sign-out purges a pending encrypted listing-reference write before it can survive',
    () async {
      final remote = _MediaBackend(),
          objects = _Objects(),
          records = _SlowRecords(),
          keys = MemoryCacheKeyProvider();
      final store = EncryptedOnboardingDocumentStore(
        EncryptedRecordStore(
          records: records,
          keyProvider: keys,
          namespace: 'community-owner',
          maxPlaintextBytes: 4096,
        ),
        allowedKinds: const {'homeImage', 'classifiedImage'},
      );
      final uploads = _uploads(remote, objects: objects);
      final uploader = ApiCommunityMediaUploader(
        uploads,
        pendingDocuments: store,
      );
      final uploading = expectLater(
        uploader.upload(
          kind: CommunityMediaKind.homeImage,
          media: CommunityBinaryMedia(bytes: _bytes, contentType: 'image/jpeg'),
        ),
        throwsA(isA<TransportCancelledException>()),
      );
      await records.entered.future;
      uploads.close();
      final clearing = store.clear();
      records.release.complete();
      await uploading;
      await clearing;
      expect(await store.read(), isEmpty);
      expect(records.inner.contains('documents'), isFalse);
    },
  );

  test(
    'home and classified processing resumes the same asset without another PUT',
    () async {
      for (final kind in [
        CommunityMediaKind.homeImage,
        CommunityMediaKind.classifiedImage,
      ]) {
        final remote = _MediaBackend()..state = 'PENDING_SCAN';
        final objects = _Objects();
        final uploads = _uploads(remote, objects: objects);
        final uploader = ApiCommunityMediaUploader(uploads);
        await expectLater(
          uploader.upload(
            kind: kind,
            media: CommunityBinaryMedia(
              bytes: _bytes,
              contentType: 'image/jpeg',
            ),
          ),
          throwsStateError,
        );
        expect(objects.requests, 1);
        expect(
          await uploader.resumePending(
            kind == CommunityMediaKind.homeImage
                ? CommunityMediaKind.classifiedImage
                : CommunityMediaKind.homeImage,
          ),
          isNull,
        );
        remote.state = 'READY';
        final id = await uploader.resumePending(kind);
        expect(id, isNotNull);
        expect(objects.requests, 1);
        expect(remote.purposes, hasLength(1));
        uploads.close();
      }
    },
  );

  test(
    'sign-out cancels document completion and clears a pending encrypted save',
    () async {
      final remote = _MediaBackend(), source = _Documents();
      final records = _SlowRecords(), keys = MemoryCacheKeyProvider();
      final originalKey = await (await keys.getOrCreate()).extractBytes();
      final store = EncryptedOnboardingDocumentStore(
        EncryptedRecordStore(
          records: records,
          keyProvider: keys,
          namespace: 'vendor-owner',
          maxPlaintextBytes: 4096,
        ),
      );
      final uploads = _uploads(remote);
      final provider = PrivateVendorOnboardingProvider(
        uploads,
        source,
        documents: store,
      );
      final result = expectLater(
        provider.collectDocuments(),
        throwsA(isA<TransportCancelledException>()),
      );
      await records.entered.future;
      uploads.close();
      final clearing = store.clear();
      records.release.complete();
      await result;
      await clearing;
      expect(records.inner.contains('documents'), isFalse);
      expect(await store.read(), isEmpty);
      expect(
        await (await keys.getOrCreate()).extractBytes(),
        isNot(originalKey),
      );
      expect(remote.purposes, hasLength(1));
    },
  );
  test(
    'vendor pending scans resume after restart without recapture or repeated PUT',
    () async {
      final remote = _MediaBackend()..state = 'PENDING_SCAN';
      final objects = _Objects(), source = _Documents();
      final store = MemoryOnboardingDocumentStore();
      final uploads = _uploads(remote, objects: objects);
      final first = PrivateVendorOnboardingProvider(
        uploads,
        source,
        documents: store,
      );
      await expectLater(first.collectDocuments(), throwsStateError);
      expect((await store.read()).keys, ['BUSINESS_REGISTRATION']);
      expect(source.kinds, ['BUSINESS_REGISTRATION']);
      expect(objects.requests, 1);
      uploads.close();
      remote.state = 'READY';
      final restartedUploads = _uploads(remote, objects: objects);
      final restarted = PrivateVendorOnboardingProvider(
        restartedUploads,
        source,
        documents: store,
      );
      final approved = await restarted.collectDocuments();
      expect(approved, hasLength(2));
      expect(source.kinds, ['BUSINESS_REGISTRATION', 'OWNER_IDENTITY']);
      expect(objects.requests, 2);
      expect(remote.purposes, ['IDENTITY_DOCUMENT', 'IDENTITY_DOCUMENT']);
      restartedUploads.close();
    },
  );
  test(
    'rider bank verification waits for the same pending document to become READY',
    () async {
      final remote = _MediaBackend()..state = 'PENDING_SCAN';
      final objects = _Objects(), source = _Documents();
      final store = MemoryOnboardingDocumentStore();
      final uploads = _uploads(remote, objects: objects);
      var bankCalls = 0;
      final provider = PrivateRiderOnboardingProvider(
        uploads,
        source,
        documents: store,
        bankProvider: (_) async {
          bankCalls++;
          return 'bankref_verified';
        },
      );
      await expectLater(
        provider.collectEvidenceForPerson(
          vehicleType: 'BICYCLE',
          holderName: 'Local Rider',
        ),
        throwsStateError,
      );
      expect(bankCalls, 0);
      remote.state = 'READY';
      final evidence = await provider.collectEvidenceForPerson(
        vehicleType: 'BICYCLE',
        holderName: 'Local Rider',
      );
      expect(evidence.documents, hasLength(1));
      expect(bankCalls, 1);
      expect(source.kinds, ['IDENTITY']);
      expect(objects.requests, 1);
      uploads.close();
    },
  );
  test(
    'a rejected pending document is evicted before replacement capture',
    () async {
      final remote = _MediaBackend()..state = 'PENDING_SCAN';
      final store = MemoryOnboardingDocumentStore(), source = _Documents();
      final uploads = _uploads(remote);
      final provider = PrivateRiderOnboardingProvider(
        uploads,
        source,
        documents: store,
      );
      await expectLater(
        provider.collectDocuments(vehicleType: 'BICYCLE'),
        throwsStateError,
      );
      remote.state = 'REJECTED';
      await expectLater(
        provider.collectDocuments(vehicleType: 'BICYCLE'),
        throwsA(isA<PrivateMediaUnavailable>()),
      );
      expect(await store.read(), isEmpty);
      expect(source.kinds, ['IDENTITY']);
      remote.state = 'READY';
      await provider.collectDocuments(vehicleType: 'BICYCLE');
      expect(source.kinds, ['IDENTITY', 'IDENTITY']);
      expect(remote.purposes, hasLength(2));
      uploads.close();
    },
  );
  test(
    'vendor resumes document collection without reuploading completed files',
    () async {
      final remote = _MediaBackend();
      final uploads = _uploads(remote);
      final source = _Documents()..cancelSecond = true;
      final documentStore = MemoryOnboardingDocumentStore();
      final provider = PrivateVendorOnboardingProvider(
        uploads,
        source,
        documents: documentStore,
      );
      await expectLater(provider.collectDocuments(), throwsStateError);
      expect(remote.purposes, ['IDENTITY_DOCUMENT']);
      final restored = PrivateVendorOnboardingProvider(
        uploads,
        source,
        documents: documentStore,
      );
      final documents = await restored.collectDocuments();
      expect(documents.map((document) => document.kind), [
        'BUSINESS_REGISTRATION',
        'OWNER_IDENTITY',
      ]);
      expect(remote.purposes, ['IDENTITY_DOCUMENT', 'IDENTITY_DOCUMENT']);
      expect(source.kinds, [
        'BUSINESS_REGISTRATION',
        'OWNER_IDENTITY',
        'OWNER_IDENTITY',
      ]);
      expect(provider.bankProviderAvailable, isFalse);
      await expectLater(provider.tokenizeBankAccount(), throwsStateError);
      uploads.close();
    },
  );

  test(
    'rider uploads all required private motor vehicle documents independently of bank setup',
    () async {
      final remote = _MediaBackend();
      final uploads = _uploads(remote);
      final provider = PrivateRiderOnboardingProvider(uploads, _Documents());
      final documents = await provider.collectDocuments(
        vehicleType: 'MOTORBIKE',
      );
      expect(documents.map((document) => document.kind), [
        'IDENTITY',
        'DRIVER_LICENSE',
        'VEHICLE_REGISTRATION',
        'INSURANCE',
      ]);
      expect(remote.purposes, everyElement('IDENTITY_DOCUMENT'));
      expect(provider.bankProviderAvailable, isFalse);
      await expectLater(
        provider.collectEvidence(vehicleType: 'MOTORBIKE'),
        throwsStateError,
      );
      uploads.close();
    },
  );

  test(
    'community capture maps each payload to its private backend purpose',
    () async {
      final remote = _MediaBackend();
      final uploads = _uploads(remote);
      final adapter = ApiCommunityMediaUploader(uploads);
      for (final kind in CommunityMediaKind.values) {
        await adapter.upload(
          kind: kind,
          media: CommunityBinaryMedia(
            bytes: _bytes,
            contentType: kind == CommunityMediaKind.reelVideo
                ? 'video/mp4'
                : kind == CommunityMediaKind.voiceNote
                ? 'audio/mp4'
                : 'image/jpeg',
          ),
        );
      }
      expect(remote.purposes, [
        'SOCIAL_IMAGE',
        'SOCIAL_VIDEO',
        'CLASSIFIED_IMAGE',
        'HOME_LISTING',
        'SOCIAL_VOICE',
      ]);
      uploads.close();
    },
  );
}

final class _PodJournal implements RiderPodPhotoJournal {
  final _refs = <String, String>{};

  @override
  Future<String?> read(String taskId) async => _refs[taskId];

  @override
  Future<void> remember(String taskId, String assetId) async {
    _refs[taskId] = assetId;
  }

  @override
  Future<void> discard(String taskId, String assetId) async {
    if (_refs[taskId] == assetId) _refs.remove(taskId);
  }
}

final _bytes = Uint8List.fromList([1, 2, 3]);
PrivateMediaUploads _uploads(_MediaBackend remote, {_Objects? objects}) =>
    PrivateMediaUploads(
      client: ApiClient(
        baseUrl: Uri.parse('https://api.example.test'),
        transport: remote,
        authSession: _Auth(),
      ),
      objectTransport: objects ?? _Objects(),
    );

final class _Documents implements PrivateDocumentSource {
  final kinds = <String>[];
  bool cancelSecond = false;
  @override
  Future<CommunityBinaryMedia?> capture(String kind) async {
    kinds.add(kind);
    if (cancelSecond && kinds.length == 2) return null;
    return CommunityBinaryMedia(bytes: _bytes, contentType: 'image/jpeg');
  }
}

final class _Auth implements ApiAuthSession {
  @override
  Future<String?> accessToken() async => 'test-token';
  @override
  Future<bool> refresh() async => false;
}

final class _Objects implements ApiTransport {
  int requests = 0;
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests++;
    return TransportResponse(
      statusCode: 200,
      headers: const {},
      body: Uint8List(0),
    );
  }
}

final class _SlowRecords implements BinaryRecordStore {
  final inner = MemoryBinaryRecordStore();
  final entered = Completer<void>(), release = Completer<void>();
  @override
  Future<void> writeAtomic(String key, Uint8List value) async {
    if (!entered.isCompleted) {
      entered.complete();
      await release.future;
    }
    await inner.writeAtomic(key, value);
  }

  @override
  Future<Uint8List?> read(String key) => inner.read(key);
  @override
  Future<void> delete(String key) => inner.delete(key);
  @override
  Future<void> clear() => inner.clear();
}

final class _MediaBackend implements ApiTransport {
  final purposes = <String>[];
  final assets = <String, Map<String, Object?>>{};
  String state = 'READY';
  Map<String, Object?>? asset;
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    Object response;
    if (request.url.path.endsWith('/uploads')) {
      final input =
          jsonDecode(utf8.decode(request.body!)) as Map<String, Object?>;
      purposes.add(input['purpose']! as String);
      final id =
          '11111111-1111-4111-8111-${purposes.length.toString().padLeft(12, '0')}';
      asset = {...input, 'id': id};
      assets[id] = {...asset!, 'state': 'PENDING_UPLOAD'};
      final digest = sha256.convert(_bytes);
      response = {
        'asset': {...asset!, 'state': 'PENDING_UPLOAD'},
        'upload_url': 'https://objects.example.test/$id',
        'expires_at': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 10))
            .toIso8601String(),
        'headers': {
          'content-type': input['content_type'],
          'x-amz-checksum-sha256': base64Encode(digest.bytes),
          'x-amz-meta-sha256': digest.toString(),
          'if-none-match': '*',
        },
      };
    } else {
      final id = request.url.pathSegments[2];
      if (request.method == 'GET') {
        response = assets[id]!;
      } else {
        final purpose = assets[id]!['purpose'];
        final visual = const {
          'AVATAR',
          'SOCIAL_IMAGE',
          'SOCIAL_VIDEO',
          'CLASSIFIED_IMAGE',
          'HOME_LISTING',
        }.contains(purpose);
        response = assets[id] = {
          ...assets[id]!,
          'state': state,
          if (state == 'READY' && visual) ...{
            'processed_at': DateTime.now().toUtc().toIso8601String(),
            'visual_processing_version': 'visual-v1',
            'width': 640,
            'height': 360,
            'content_type': purpose == 'SOCIAL_VIDEO'
                ? 'video/mp4'
                : 'image/png',
            if (purpose == 'SOCIAL_VIDEO') 'duration_ms': 2000,
          },
          if (state == 'READY' &&
              const {'SOCIAL_VOICE', 'DELIVERY_PHOTO'}.contains(purpose)) ...{
            'processed_at': DateTime.now().toUtc().toIso8601String(),
            'private_processing_version': 'private-v1',
          },
        };
      }
    }
    return TransportResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(response))),
    );
  }
}
