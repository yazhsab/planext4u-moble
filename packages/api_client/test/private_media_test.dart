import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

void main() {
  test(
    'pending identity references persist before processing and resume without bytes after restart',
    () async {
      final api = _MediaAPI()..state = 'PENDING_SCAN';
      final objects = _Objects(), uploads = _uploads(api, objects);
      String? saved;
      await expectLater(
        uploads.upload(
          purpose: PrivateMediaPurpose.identityDocument,
          bytes: _bytes,
          contentType: 'image/jpeg',
          onUploaded: (id) async {
            saved = id;
          },
        ),
        throwsStateError,
      );
      expect(saved, _id);
      uploads.close();
      api.state = 'READY';
      final restarted = _uploads(api, objects);
      expect(await restarted.resumeIdentityDocument(saved!), _id);
      expect(objects.requests, hasLength(1));
      expect(
        api.requests.where(
          (request) => request.url.path == '/v1/media/uploads',
        ),
        hasLength(1),
      );
      expect(api.requests.last.url.path, '/v1/media/$_id');
      expect(api.requests.last.method, 'GET');
      expect(
        api.requests.last.headers['Authorization'],
        'Bearer private-test-token',
      );
      expect(
        api.requests.last.headers.keys.map((value) => value.toLowerCase()),
        isNot(contains('x-planext4u-owner')),
      );
      restarted.close();
      final count = api.requests.length;
      await expectLater(
        restarted.resumeIdentityDocument(_id),
        throwsStateError,
      );
      expect(api.requests, hasLength(count));
    },
  );
  test(
    'identity resume refuses an asset with a different private purpose',
    () async {
      final api = _MediaAPI();
      final objects = _Objects(), uploads = _uploads(api, objects);
      await uploads.upload(
        purpose: PrivateMediaPurpose.socialImage,
        bytes: _bytes,
        contentType: 'image/jpeg',
      );
      await expectLater(
        uploads.resumeIdentityDocument(_id),
        throwsFormatException,
      );
      uploads.close();
    },
  );
  test(
    'presign PUT complete separates API credentials from object storage',
    () async {
      final api = _MediaAPI();
      final objects = _Objects();
      final uploads = _uploads(api, objects);
      expect(
        await uploads.upload(
          purpose: PrivateMediaPurpose.identityDocument,
          bytes: _bytes,
          contentType: 'image/jpeg',
        ),
        _id,
      );
      expect(api.requests.map((request) => request.url.path), [
        '/v1/media/uploads',
        '/v1/media/$_id/complete',
      ]);
      expect(
        api.requests.first.headers['Authorization'],
        'Bearer private-test-token',
      );
      expect(
        objects.requests.single.headers.keys.map((key) => key.toLowerCase()),
        isNot(contains('authorization')),
      );
      expect(
        objects.requests.single.headers.keys.map((key) => key.toLowerCase()),
        isNot(contains('x-correlation-id')),
      );
      expect(
        objects.requests.single.headers['content-length'],
        '${_bytes.length}',
      );
      expect(objects.requests.single.headers['if-none-match'], '*');
      expect(objects.requests.single.body, _bytes);
      uploads.close();
    },
  );

  test(
    'completion retry reuses the uploaded object while processing is pending',
    () async {
      final api = _MediaAPI()..state = 'PENDING_SCAN';
      final objects = _Objects();
      final uploads = _uploads(api, objects);
      await expectLater(
        uploads.upload(
          purpose: PrivateMediaPurpose.socialVideo,
          bytes: _bytes,
          contentType: 'video/mp4',
        ),
        throwsStateError,
      );
      api.state = 'READY';
      expect(
        await uploads.upload(
          purpose: PrivateMediaPurpose.socialVideo,
          bytes: _bytes,
          contentType: 'video/mp4',
        ),
        _id,
      );
      expect(objects.requests, hasLength(1));
      expect(
        api.requests.where(
          (request) => request.url.path == '/v1/media/uploads',
        ),
        hasLength(1),
      );
      uploads.close();
    },
  );

  test(
    'raw READY or missing actual dimensions cannot become social publish references',
    () async {
      for (final purpose in [
        PrivateMediaPurpose.avatar,
        PrivateMediaPurpose.socialImage,
        PrivateMediaPurpose.socialVideo,
        PrivateMediaPurpose.homeListing,
      ]) {
        for (final mutation in [
          'unsealed',
          'wrong-version',
          'fake-dimensions',
        ]) {
          final api = _MediaAPI();
          if (mutation == 'unsealed') {
            api.sealed = false;
          }
          if (mutation == 'wrong-version') {
            api.processingVersion = 'claimed-only';
          }
          if (mutation == 'fake-dimensions') {
            api.width = 0;
          }
          final objects = _Objects(), uploads = _uploads(api, objects);
          await expectLater(
            uploads.upload(
              purpose: purpose,
              bytes: _bytes,
              contentType: purpose == PrivateMediaPurpose.socialVideo
                  ? 'video/mp4'
                  : 'image/png',
            ),
            throwsStateError,
          );
          expect(objects.requests, hasLength(1));
          api.sealed = true;
          api.processingVersion = null;
          api.width = 3;
          expect(await uploads.resumePendingMedia(purpose), _id);
          expect(objects.requests, hasLength(1));
          uploads.close();
        }
      }
    },
  );
  test('explicit recapture forgets only the local pending reference', () async {
    final api = _MediaAPI()..state = 'PENDING_SCAN';
    final objects = _Objects(), uploads = _uploads(api, objects);
    await expectLater(
      uploads.upload(
        purpose: PrivateMediaPurpose.avatar,
        bytes: _bytes,
        contentType: 'image/png',
      ),
      throwsStateError,
    );
    final count = api.requests.length;
    uploads.discardPendingReference(_id);
    expect(api.requests, hasLength(count));
    expect(
      await uploads.resumePendingMedia(PrivateMediaPurpose.avatar),
      isNull,
    );
    expect(
      () => uploads.discardPendingReference('invalid/reference'),
      throwsFormatException,
    );
    uploads.close();
  });

  test('unsafe grants never receive document bytes', () async {
    for (final mutation in ['http', 'authorization', 'checksum', 'expired']) {
      final api = _MediaAPI()..mutation = mutation;
      final objects = _Objects();
      final uploads = _uploads(api, objects);
      await expectLater(
        uploads.upload(
          purpose: PrivateMediaPurpose.identityDocument,
          bytes: _bytes,
          contentType: 'image/jpeg',
        ),
        throwsFormatException,
      );
      expect(objects.requests, isEmpty, reason: mutation);
      uploads.close();
    }
  });

  test(
    'delivery photo retries finish the exact task upload without another PUT',
    () async {
      final api = _MediaAPI()..state = 'PENDING_SCAN';
      final objects = _Objects();
      final uploads = _uploads(api, objects);
      addTearDown(uploads.close);
      const photo = PrivateMediaPurpose.deliveryPhoto;
      await expectLater(
        uploads.upload(
          purpose: photo,
          resourceId: 'task-001',
          bytes: _bytes,
          contentType: 'image/jpeg',
        ),
        throwsA(isA<PrivateMediaProcessingPending>()),
      );
      expect(
        await uploads.resumePendingEvidence(
          purpose: photo,
          resourceId: 'task-002',
        ),
        isNull,
      );
      api.state = 'READY';
      expect(
        await uploads.resumePendingEvidence(
          purpose: photo,
          resourceId: 'task-001',
        ),
        _id,
      );
      expect(objects.requests, hasLength(1));
      expect(api.requests.map((request) => request.url.path), [
        '/v1/media/uploads',
        '/v1/media/$_id/complete',
        '/v1/media/$_id/complete',
      ]);
      expect(
        await uploads.resumePendingEvidence(
          purpose: photo,
          resourceId: 'task-001',
        ),
        isNull,
      );
    },
  );

  test(
    'restart reauthorizes a persisted photo and refuses a different task',
    () async {
      final api = _MediaAPI()..state = 'PENDING_SCAN';
      final objects = _Objects(), first = _uploads(api, objects);
      const photo = PrivateMediaPurpose.deliveryPhoto;
      String? saved;
      await expectLater(
        first.upload(
          purpose: photo,
          resourceId: 'task-001',
          bytes: _bytes,
          contentType: 'image/jpeg',
          onUploaded: (id) async => saved = id,
        ),
        throwsA(isA<PrivateMediaProcessingPending>()),
      );
      first.close();
      final next = _uploads(api, objects);
      addTearDown(next.close);
      api.state = 'READY';
      await expectLater(
        next.resumeBoundEvidence(
          saved!,
          purpose: photo,
          resourceId: 'task-002',
        ),
        throwsFormatException,
      );
      expect(
        await next.resumeBoundEvidence(
          saved!,
          purpose: photo,
          resourceId: 'task-001',
        ),
        _id,
      );
      expect(objects.requests, hasLength(1));
      expect(api.requests.skip(2).map((request) => request.method), [
        'GET',
        'GET',
      ]);
    },
  );

  test(
    'rejected assets and cross-task completion cannot become POD references',
    () async {
      final api = _MediaAPI()..state = 'REJECTED';
      final objects = _Objects();
      final uploads = _uploads(api, objects);
      await expectLater(
        uploads.upload(
          purpose: PrivateMediaPurpose.deliverySignature,
          bytes: _bytes,
          contentType: 'image/png',
          resourceId: 'delivery-001',
        ),
        throwsStateError,
      );
      api.state = 'READY';
      api.wrongTask = true;
      await expectLater(
        uploads.upload(
          purpose: PrivateMediaPurpose.deliverySignature,
          bytes: _bytes,
          contentType: 'image/png',
          resourceId: 'delivery-001',
        ),
        throwsFormatException,
      );
      uploads.close();
    },
  );
  test(
    'service completion images require their booking and preserve binding through completion',
    () async {
      final api = _MediaAPI();
      final objects = _Objects();
      final uploads = _uploads(api, objects);
      await expectLater(
        uploads.upload(
          purpose: PrivateMediaPurpose.serviceCompletion,
          bytes: _bytes,
          contentType: 'image/jpeg',
        ),
        throwsFormatException,
      );
      await expectLater(
        uploads.upload(
          purpose: PrivateMediaPurpose.serviceCompletion,
          bytes: _bytes,
          contentType: 'image/webp',
          resourceId: _id,
        ),
        throwsFormatException,
      );
      expect(api.requests, isEmpty);
      expect(objects.requests, isEmpty);
      expect(
        await uploads.upload(
          purpose: PrivateMediaPurpose.serviceCompletion,
          bytes: _bytes,
          contentType: 'image/jpeg',
          resourceId: _id,
        ),
        _id,
      );
      expect(api.metadata!['purpose'], 'SERVICE_COMPLETION');
      expect(api.metadata!['resource_id'], _id);
      api.wrongTask = true;
      await expectLater(
        uploads.upload(
          purpose: PrivateMediaPurpose.serviceCompletion,
          bytes: _bytes,
          contentType: 'image/jpeg',
          resourceId: _id,
        ),
        throwsFormatException,
      );
      uploads.close();
    },
  );
  test(
    'pending booking evidence resumes without photo bytes or another object PUT',
    () async {
      final api = _MediaAPI()..state = 'PENDING_SCAN';
      final objects = _Objects();
      final uploads = _uploads(api, objects);
      await expectLater(
        uploads.upload(
          purpose: PrivateMediaPurpose.serviceCompletion,
          bytes: _bytes,
          contentType: 'image/jpeg',
          resourceId: _id,
        ),
        throwsStateError,
      );
      expect(
        await uploads.resumePendingEvidence(
          purpose: PrivateMediaPurpose.serviceCompletion,
          resourceId: 'other-booking',
        ),
        isNull,
      );
      expect(objects.requests, hasLength(1));
      api.wrongTask = true;
      await expectLater(
        uploads.resumePendingEvidence(
          purpose: PrivateMediaPurpose.serviceCompletion,
          resourceId: _id,
        ),
        throwsFormatException,
      );
      api.wrongTask = false;
      api.state = 'READY';
      expect(
        await uploads.resumePendingEvidence(
          purpose: PrivateMediaPurpose.serviceCompletion,
          resourceId: _id,
        ),
        _id,
      );
      expect(objects.requests, hasLength(1));
      expect(
        api.requests.where(
          (request) => request.url.path == '/v1/media/uploads',
        ),
        hasLength(1),
      );
      uploads.close();
    },
  );
}

const _id = '11111111-1111-4111-8111-111111111111';
final _bytes = Uint8List.fromList([1, 2, 3, 4]);

PrivateMediaUploads _uploads(_MediaAPI api, _Objects objects) =>
    PrivateMediaUploads(
      client: ApiClient(
        baseUrl: Uri.parse('https://api.example.test'),
        transport: api,
        authSession: _Auth(),
        retryBudget: const ApiRetryBudget(maxAttempts: 1),
      ),
      objectTransport: objects,
    );

final class _Auth implements ApiAuthSession {
  @override
  Future<String?> accessToken() async => 'private-test-token';
  @override
  Future<bool> refresh() async => false;
}

final class _Objects implements ApiTransport {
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
      headers: const {},
      body: Uint8List(0),
    );
  }
}

final class _MediaAPI implements ApiTransport {
  final requests = <TransportRequest>[];
  String state = 'READY';
  String? mutation;
  bool wrongTask = false;
  bool sealed = true;
  int width = 3, height = 2;
  String? processingVersion;
  Map<String, Object?>? metadata;
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    Object response;
    if (request.url.path == '/v1/media/uploads') {
      metadata =
          (jsonDecode(utf8.decode(request.body!)) as Map<String, Object?>);
      final digest = sha256.convert(_bytes);
      response = {
        'asset': {'id': _id, ...metadata!, 'state': 'PENDING_UPLOAD'},
        'upload_url':
            '${mutation == 'http' ? 'http' : 'https'}://private.example.test/object?signature=private',
        'expires_at': DateTime.now()
            .toUtc()
            .add(Duration(minutes: mutation == 'expired' ? -1 : 10))
            .toIso8601String(),
        'headers': {
          'content-type': metadata!['content_type'],
          'x-amz-meta-sha256': digest.toString(),
          'x-amz-checksum-sha256': mutation == 'checksum'
              ? 'bad'
              : base64Encode(digest.bytes),
          'if-none-match': '*',
          if (mutation == 'authorization') 'Authorization': 'do-not-forward',
        },
      };
    } else {
      response = {
        'id': _id,
        ...metadata!,
        'state': state,
        if (state == 'READY' && sealed) ...{
          'processed_at': DateTime.now().toUtc().toIso8601String(),
          if (const {
            'AVATAR',
            'SOCIAL_IMAGE',
            'SOCIAL_VIDEO',
            'HOME_LISTING',
            'CLASSIFIED_IMAGE',
          }.contains(metadata!['purpose'])) ...{
            'visual_processing_version': processingVersion ?? 'visual-v1',
            'width': width,
            'height': height,
            'content_type': metadata!['purpose'] == 'SOCIAL_VIDEO'
                ? 'video/mp4'
                : 'image/png',
            if (metadata!['purpose'] == 'SOCIAL_VIDEO') 'duration_ms': 2000,
          },
          if (const {
            'SOCIAL_VOICE',
            'DELIVERY_PHOTO',
            'SERVICE_COMPLETION',
          }.contains(metadata!['purpose']))
            'private_processing_version': processingVersion ?? 'private-v1',
        },
        if (wrongTask) 'resource_id': 'another-task',
      };
    }
    return TransportResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(response))),
    );
  }
}
