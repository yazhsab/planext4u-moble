import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const assetId = '11111111-1111-4111-8111-111111111111';
final photo = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jS1kAAAAASUVORK5CYII=',
  ),
);
Map<String, Object?> presentation({String id = assetId, int ttl = 45}) => {
  'asset_id': id,
  'url': 'https://private.example.test/opaque?signature=temporary',
  'content_type': 'image/png',
  'expires_at': DateTime.now()
      .toUtc()
      .add(Duration(seconds: ttl))
      .toIso8601String(),
  'width': 1,
  'height': 1,
};

void main() {
  test(
    'avatar read binds profile/current asset and rejects expired or oversized grants',
    () async {
      final api = _Media();
      api.readPresentation = true;
      final reader = SocialAvatarApi(_client(api));
      final value = await reader.resolve('profile-1', assetId);
      expect(value.assetId, assetId);
      expect(
        api.requests.single.url.path,
        '/v1/social/profiles/profile-1/avatar:resolve',
      );
      expect(jsonDecode(utf8.decode(api.requests.single.body!)), {
        'asset_id': assetId,
      });
      for (final body in [
        presentation(ttl: -1),
        presentation(ttl: 61),
        presentation(id: 'other'),
        {...presentation(), 'url': 'http://unsafe.example.test/a'},
        {...presentation(), 'width': 0},
      ]) {
        expect(
          () =>
              SocialAvatarPresentation.fromJson(body, expectedAssetId: assetId),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'actual uploaded reference persists alone until authoritative profile save acknowledgement',
    () async {
      final api = _Media(), objects = _Objects();
      final store = MemoryOnboardingDocumentStore();
      final uploads = PrivateMediaUploads(
        client: _client(api),
        objectTransport: objects,
      );
      final source = _Capture();
      final uploader = ApiSocialAvatarUploader(
        uploads: uploads,
        captureSource: source,
        pendingAvatars: store,
      );
      final selected = await uploader.captureAndUpload();
      expect(selected!.assetId, assetId);
      expect(selected.preview, photo);
      expect(await store.read(), {'avatar': assetId});
      expect(objects.calls, 1);
      expect(objects.authorizationSeen, isFalse);
      final requested =
          jsonDecode(utf8.decode(api.requests.first.body!))
              as Map<String, Object?>;
      expect(requested['purpose'], 'AVATAR');
      expect(requested['size_bytes'], photo.length);
      await uploader.acknowledge('other-reference');
      expect(await store.read(), {'avatar': assetId});
      await uploader.acknowledge(assetId);
      expect(await store.read(), isEmpty);
      await uploader.dispose();
      uploads.close();
    },
  );
  test(
    'processing interruption resumes using only opaque reference without recapture or bytes',
    () async {
      final api = _Media()..ready = false;
      final objects = _Objects(), store = MemoryOnboardingDocumentStore();
      final uploads = PrivateMediaUploads(
        client: _client(api),
        objectTransport: objects,
      );
      final uploader = ApiSocialAvatarUploader(
        uploads: uploads,
        captureSource: _Capture(),
        pendingAvatars: store,
      );
      await expectLater(uploader.captureAndUpload(), throwsStateError);
      expect(await store.read(), {'avatar': assetId});
      await uploader.dispose();
      uploads.close();
      api.ready = true;
      final nextUploads = PrivateMediaUploads(
        client: _client(api),
        objectTransport: objects,
      );
      final capture = _Capture();
      final resumed = ApiSocialAvatarUploader(
        uploads: nextUploads,
        captureSource: capture,
        pendingAvatars: store,
      );
      final selected = await resumed.resumePending();
      expect(selected!.assetId, assetId);
      expect(selected.preview, isNull);
      expect(capture.calls, 0);
      expect(objects.calls, 1);
      await resumed.dispose();
      nextUploads.close();
    },
  );
  test(
    'missing object bytes are never manufactured and explicit recapture abandons stale receipt',
    () async {
      final api = _Media()..ready = false;
      final objects = _Objects(), store = MemoryOnboardingDocumentStore();
      final uploads = PrivateMediaUploads(
        client: _client(api),
        objectTransport: objects,
      );
      final uploader = ApiSocialAvatarUploader(
        uploads: uploads,
        captureSource: _Capture(),
        pendingAvatars: store,
      );
      await expectLater(uploader.captureAndUpload(), throwsStateError);
      api.missing = true;
      await expectLater(uploader.resumePending(), throwsA(isA<ApiFailure>()));
      expect(objects.calls, 1);
      expect(await store.read(), {'avatar': assetId});
      api.missing = false;
      api.ready = true;
      final selected = await uploader.captureAndUpload();
      expect(selected!.assetId, isNot(assetId));
      expect(objects.calls, 2);
      expect((await store.read())['avatar'], selected.assetId);
      await uploader.dispose();
      uploads.close();
    },
  );
  test(
    'READY without actual visual receipt never becomes a selectable avatar',
    () async {
      final api = _Media()..sealed = false;
      final uploads = PrivateMediaUploads(
        client: _client(api),
        objectTransport: _Objects(),
      );
      final uploader = ApiSocialAvatarUploader(
        uploads: uploads,
        captureSource: _Capture(),
        pendingAvatars: MemoryOnboardingDocumentStore(),
      );
      await expectLater(uploader.captureAndUpload(), throwsStateError);
      await uploader.dispose();
      uploads.close();
    },
  );
  test(
    'closed session ignores a camera result before any network mutation',
    () async {
      final wait = Completer<SocialAvatarCapture?>();
      final api = _Media();
      final uploads = PrivateMediaUploads(
        client: _client(api),
        objectTransport: _Objects(),
      );
      final uploader = ApiSocialAvatarUploader(
        uploads: uploads,
        captureSource: _Capture(delayed: wait.future),
        pendingAvatars: MemoryOnboardingDocumentStore(),
      );
      final operation = uploader.captureAndUpload();
      await uploader.dispose();
      wait.complete(
        SocialAvatarCapture(
          bytes: photo,
          contentType: 'image/png',
          width: 1,
          height: 1,
        ),
      );
      await expectLater(operation, throwsA(isA<TransportCancelledException>()));
      expect(api.requests, isEmpty);
      uploads.close();
    },
  );
  testWidgets(
    'editor stages only a confirmed upload and explicitly removes pending draft',
    (tester) async {
      final uploader = _Uploader();
      final staged = <String>[];
      final pending = Completer<SocialAvatarSelection?>();
      uploader.capture = pending.future;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialAvatarEditor(
              profileId: 'profile-1',
              avatarAssetId: '',
              reader: _Reader(),
              uploader: uploader,
              onChanged: staged.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('capture-profile-avatar')));
      await tester.pump();
      expect(staged, isEmpty);
      pending.complete(const SocialAvatarSelection(assetId: assetId));
      await tester.pumpAndSettle();
      expect(staged, [assetId]);
      await tester.tap(find.byKey(const ValueKey('remove-profile-avatar')));
      await tester.pumpAndSettle();
      expect(staged, [assetId, '']);
      expect(uploader.discards, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'avatar background suspension ignores delayed private URL and reauthorizes on resume',
    (tester) async {
      final reader = _Reader();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialProfileAvatar(
              profileId: 'profile-1',
              avatarAssetId: assetId,
              reader: reader,
              label: 'Neighbour',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(reader.calls, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      reader.wait.complete(
        SocialAvatarPresentation.fromJson(
          presentation(),
          expectedAssetId: assetId,
        ),
      );
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(reader.calls, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

final class _Capture implements SocialAvatarCaptureSource {
  _Capture({this.delayed});
  final Future<SocialAvatarCapture?>? delayed;
  int calls = 0;
  @override
  Future<SocialAvatarCapture?> capture() async {
    calls++;
    return delayed == null
        ? SocialAvatarCapture(
            bytes: photo,
            contentType: 'image/png',
            width: 1,
            height: 1,
          )
        : await delayed;
  }
}

final class _Uploader implements SocialAvatarUploader {
  Future<SocialAvatarSelection?>? capture;
  int discards = 0;
  @override
  Future<SocialAvatarSelection?> captureAndUpload() async => await capture;
  @override
  Future<SocialAvatarSelection?> resumePending() async => null;
  @override
  Future<void> acknowledge(String id) async {}
  @override
  Future<void> discardPending() async {
    discards++;
  }

  @override
  Future<void> dispose() async {}
}

final class _Reader implements SocialAvatarReader {
  int calls = 0;
  final wait = Completer<SocialAvatarPresentation>();
  @override
  Future<SocialAvatarPresentation> resolve(String profile, String id) {
    calls++;
    if (calls == 1) return wait.future;
    return Completer<SocialAvatarPresentation>().future;
  }
}

ApiClient _client(ApiTransport transport) => ApiClient(
  baseUrl: Uri.parse('https://api.example.test'),
  transport: transport,
  authSession: const _Auth(),
  retryBudget: const ApiRetryBudget(maxAttempts: 1),
);

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'fixture-token';
  @override
  Future<bool> refresh() async => false;
}

final class _Objects implements ApiTransport {
  int calls = 0;
  bool authorizationSeen = false;
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    calls++;
    authorizationSeen = request.headers.keys.any(
      (key) => key.toLowerCase() == 'authorization',
    );
    return TransportResponse(
      statusCode: 200,
      headers: const {},
      body: Uint8List(0),
    );
  }
}

final class _Media implements ApiTransport {
  bool ready = true, sealed = true, missing = false, readPresentation = false;
  int created = 0;
  final requests = <TransportRequest>[];
  final assets = <String, Map<String, Object?>>{};
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    Object body;
    var status = 200;
    if (readPresentation) {
      body = presentation();
    } else if (request.url.path == '/v1/media/uploads') {
      final input =
          jsonDecode(utf8.decode(request.body!)) as Map<String, Object?>;
      created++;
      final id = created == 1
          ? assetId
          : '22222222-2222-4222-8222-${created.toString().padLeft(12, '0')}';
      assets[id] = {...input, 'id': id};
      final hex = input['sha256']! as String;
      final digest = List.generate(
        hex.length ~/ 2,
        (index) =>
            int.parse(hex.substring(index * 2, index * 2 + 2), radix: 16),
      );
      body = {
        'asset': {...assets[id]!, 'state': 'PENDING_UPLOAD'},
        'upload_url': 'https://private.example.test/upload/$id',
        'expires_at': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 10))
            .toIso8601String(),
        'headers': {
          'content-type': input['content_type'],
          'if-none-match': '*',
          'x-amz-checksum-sha256': base64Encode(digest),
          'x-amz-meta-sha256': hex,
        },
      };
    } else {
      final id = request.url.path.split('/')[3];
      final current = assets[id]!;
      if (missing && request.url.path.endsWith('/complete')) {
        status = 503;
        body = {
          'type': 'about:blank',
          'title': 'Unavailable',
          'status': 503,
          'code': 'MEDIA_DEPENDENCY_UNAVAILABLE',
          'detail': 'Object bytes are unavailable.',
        };
      } else {
        body = {
          ...current,
          'state': ready ? 'READY' : 'PENDING_SCAN',
          if (ready && sealed) ...{
            'processed_at': DateTime.now().toUtc().toIso8601String(),
            'visual_processing_version': 'visual-v1',
            'width': 1,
            'height': 1,
          },
        };
        if (!ready && request.method == 'POST') status = 202;
      }
    }
    return TransportResponse(
      statusCode: status,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(body))),
    );
  }
}
