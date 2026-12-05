import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

Map<String, Object?> _profile({int revision = 1, bool private = true}) => {
  'id': 'owner-001',
  'revision': revision,
  'handle': 'owned_profile',
  'display_name': 'Private owner',
  'bio': 'My bio',
  'private': private,
  'verified': false,
  'follower_count': 0,
  'following_count': 0,
  'relationship': 'SELF',
  'allowed_actions': ['EDIT', 'PRIVACY'],
};
void main() {
  testWidgets(
    'owner Save waits for actual avatar readiness and binds only the staged opaque ID',
    (tester) async {
      final remote = _AvatarRemote(), uploader = _AvatarUploader();
      await tester.pumpWidget(
        MaterialApp(
          home: SocialAvatarUploadScope(
            uploader: uploader,
            child: SocialOwnerProfileScreen(remote: remote),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final capture = find.byKey(const ValueKey('capture-profile-avatar'));
      await tester.ensureVisible(capture);
      await tester.tap(capture);
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('social-owner-save')),
            )
            .onPressed,
        isNull,
      );
      uploader.pending.complete(
        const SocialAvatarSelection(assetId: 'avatar-ready-001'),
      );
      await tester.pumpAndSettle();
      final save = find.byKey(const ValueKey('social-owner-save'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(remote.savedAvatar, 'avatar-ready-001');
      expect(uploader.acknowledged, ['avatar-ready-001']);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'owner API uses numeric revision, explicit privacy and only owner-editable facts',
    () async {
      final transport = _Transport([_profile(revision: 2)]);
      final api = SocialOwnerProfileApi(
        ApiClient(
          baseUrl: Uri.parse('https://api.example.test'),
          transport: transport,
          authSession: const _Auth(),
          retryBudget: const ApiRetryBudget(maxAttempts: 1),
        ),
      );
      await api.save(
        SocialOwnerProfile.fromJson(_profile()),
        displayName: 'Edited owner',
        bio: 'Edited bio',
        isPrivate: true,
        key: 'owner-profile-wire-key01',
      );
      final request = transport.requests.single;
      expect(request.url.path, '/v1/social/me/profile');
      expect(request.headers['If-Match'], '"1"');
      expect(request.headers['Idempotency-Key'], 'owner-profile-wire-key01');
      expect(jsonDecode(utf8.decode(request.body!)), {
        'display_name': 'Edited owner',
        'bio': 'Edited bio',
        'private': true,
      });
    },
  );
  testWidgets(
    'editor loads actual private state and retries an ambiguous save with the same key',
    (tester) async {
      final remote = _Remote()..fail = true;
      await tester.pumpWidget(
        MaterialApp(home: SocialOwnerProfileScreen(remote: remote)),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('social-owner-private')),
            )
            .value,
        isTrue,
      );
      await tester.enterText(
        find.byKey(const ValueKey('social-owner-name')),
        'Edited private owner',
      );
      final save = find.byKey(const ValueKey('social-owner-save'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(remote.privacyWrites, [true]);
      expect(remote.keys, hasLength(1));
      remote.fail = false;
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(remote.keys[0], remote.keys[1]);
      expect(remote.privacyWrites, [true, true]);
      expect(
        find.text('Profile saved. Your posts remain private.'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'making a profile public requires a separate explicit confirmation',
    (tester) async {
      final remote = _Remote();
      await tester.pumpWidget(
        MaterialApp(home: SocialOwnerProfileScreen(remote: remote)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('social-owner-private')));
      await tester.pumpAndSettle();
      final save = find.byKey(const ValueKey('social-owner-save'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(remote.keys, isEmpty);
      await tester.tap(find.text('Keep private'));
      await tester.pumpAndSettle();
      expect(remote.keys, isEmpty);
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-public-profile')));
      await tester.pumpAndSettle();
      expect(remote.privacyWrites, [false]);
      expect(
        find.text('Profile saved. Your published posts are public.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

final class _Remote implements SocialOwnerProfileRemote {
  bool fail = false;
  String? savedAvatar;
  final keys = <String>[];
  final privacyWrites = <bool>[];
  @override
  Future<SocialOwnerProfile> current() async =>
      SocialOwnerProfile.fromJson(_profile());
  @override
  Future<SocialOwnerProfile> save(
    SocialOwnerProfile current, {
    required String displayName,
    required String bio,
    required bool isPrivate,
    required String key,
    String? avatarAssetId,
  }) async {
    savedAvatar = avatarAssetId;
    keys.add(key);
    privacyWrites.add(isPrivate);
    if (fail) {
      throw const ApiTransportFailure(correlationId: 'owner-profile-ack-lost');
    }
    return SocialOwnerProfile.fromJson({
      ..._profile(revision: current.revision + 1, private: isPrivate),
      'display_name': displayName,
      'bio': bio,
      'avatar_asset_id': ?avatarAssetId,
    });
  }
}

final class _Transport implements ApiTransport {
  _Transport(this.responses);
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

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'synthetic-owner-token';
  @override
  Future<bool> refresh() async => false;
}

final class _AvatarRemote extends _Remote
    implements SocialAvatarReaderProvider {
  final reader = _AvatarReader();
  @override
  SocialAvatarReader get socialAvatars => reader;
}

final class _AvatarReader implements SocialAvatarReader {
  @override
  Future<SocialAvatarPresentation> resolve(
    String profileId,
    String assetId,
  ) async => throw StateError('Synthetic photo presentation unavailable');
}

final class _AvatarUploader implements SocialAvatarUploader {
  final pending = Completer<SocialAvatarSelection?>();
  final acknowledged = <String>[];
  @override
  Future<SocialAvatarSelection?> captureAndUpload() => pending.future;
  @override
  Future<SocialAvatarSelection?> resumePending() async => null;
  @override
  Future<void> acknowledge(String id) async {
    acknowledged.add(id);
  }

  @override
  Future<void> discardPending() async {}
  @override
  Future<void> dispose() async {}
}
