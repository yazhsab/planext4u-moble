import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const savedCollection = SocialCollection(
  id: 'collection-1',
  name: 'Neighbourhood',
);
const pendingRequest = SocialFollowRequest(
  id: 'request-1',
  followerId: 'follower-1',
  handle: 'neighbour',
  displayName: 'Local Neighbour',
  verified: true,
);

void main() {
  test(
    'profile unblock and unmute use backend NONE relationship command',
    () async {
      for (final action in ['UNBLOCK', 'UNMUTE']) {
        final transport = _Transport([
          {
            'id': 'profile-1',
            'handle': 'local_profile',
            'display_name': 'Local profile',
            'bio': '',
            'private': false,
            'verified': false,
            'relationship': 'NONE',
            'allowed_actions': ['FOLLOW', 'MUTE', 'BLOCK'],
            'follower_count': 0,
            'following_count': 0,
          },
        ]);
        final profile = await SocialApi(
          _client(transport),
        ).setRelationship('profile-1', action);
        expect(profile.relationship, 'NONE');
        expect(jsonDecode(utf8.decode(transport.requests.single.body!)), {
          'action': 'NONE',
        });
      }
    },
  );
  test(
    'read API bounds page and validates returned collection identity',
    () async {
      final transport = _Transport([
        {
          'collection': {'id': 'other', 'name': 'Other'},
          'items': <Object?>[],
        },
      ]);
      await expectLater(
        SocialLibraryApi(
          _client(transport),
        ).collection(savedCollection.id, cursor: 'scoped-cursor'),
        throwsA(isA<ApiFailure>()),
      );
      expect(
        transport.requests.single.url.path,
        '/v1/social/collections/collection-1',
      );
      expect(transport.requests.single.url.queryParameters, {
        'limit': '20',
        'cursor': 'scoped-cursor',
      });
      expect(
        () => SocialFollowRequest.fromJson({
          'id': 'bad\nheader',
          'follower_id': 'x',
          'handle': 'x',
          'display_name': 'X',
          'verified': false,
        }),
        throwsFormatException,
      );
    },
  );
  test(
    'accept sends exact request precondition and stable caller key',
    () async {
      final transport = _Transport([
        {
          'id': pendingRequest.id,
          'follower_id': pendingRequest.followerId,
          'status': 'ACCEPTED',
        },
      ]);
      await SocialLibraryApi(
        _client(transport),
      ).acceptFollow(pendingRequest, 'stable-follow-accept-key-001');
      final sent = transport.requests.single;
      expect(sent.url.path, '/v1/social/follow-requests/follower-1/accept');
      expect(sent.headers['If-Match'], '"request-1"');
      expect(sent.headers['Idempotency-Key'], 'stable-follow-accept-key-001');
      expect(sent.body, isNull);
    },
  );
  test(
    'accept retry preserves key until confirmed and refreshes inbox',
    () async {
      final remote = _Remote()..failAccept = true;
      final controller = SocialLibraryController(
        remote: remote,
        kind: SocialLibraryKind.requests,
      );
      await controller.load();
      expect(await controller.accept(pendingRequest), isFalse);
      expect(controller.requests, isEmpty);
      expect(controller.message, contains('could not be confirmed'));
      await controller.load();
      expect(controller.requests, hasLength(1));
      expect(await controller.accept(pendingRequest), isTrue);
      expect(remote.acceptKeys, hasLength(2));
      expect(remote.acceptKeys.first, remote.acceptKeys.last);
      expect(controller.requests, isEmpty);
      controller.dispose();
    },
  );
  test(
    'lost response never recreates request and replacement gets a new key',
    () async {
      final remote = _Remote()..ackLost = true;
      final controller = SocialLibraryController(
        remote: remote,
        kind: SocialLibraryKind.requests,
      );
      await controller.load();
      expect(await controller.accept(pendingRequest), isFalse);
      await controller.load();
      expect(controller.requests, isEmpty);
      remote.pending = [
        const SocialFollowRequest(
          id: 'request-2',
          followerId: 'follower-1',
          handle: 'neighbour',
          displayName: 'Local Neighbour',
          verified: true,
        ),
      ];
      await controller.load();
      await controller.accept(controller.requests.single);
      expect(remote.acceptKeys.last, isNot(remote.acceptKeys.first));
      controller.dispose();
    },
  );
  test(
    'pagination deduplicates and read failure clears cached private posts',
    () async {
      final remote = _Remote()..next = 'next-page';
      final controller = SocialLibraryController(
        remote: remote,
        kind: SocialLibraryKind.collection,
        collectionId: savedCollection.id,
      );
      await controller.load();
      await controller.load(refresh: false);
      expect(remote.contentCursors, ['', 'next-page']);
      expect(controller.posts, hasLength(1));
      remote.failContent = true;
      await controller.load();
      expect(controller.posts, isEmpty);
      expect(controller.collection, isNull);
      expect(controller.nextCursor, isEmpty);
      controller.dispose();
    },
  );
  test('suspension and disposal ignore late private reads', () async {
    final delayed = Completer<SocialLibraryPage<SocialCollection>>();
    final remote = _Remote()..delayed = delayed.future;
    final controller = SocialLibraryController(
      remote: remote,
      kind: SocialLibraryKind.collections,
    );
    final pending = controller.load();
    controller.suspend();
    delayed.complete(const SocialLibraryPage(items: [savedCollection]));
    await pending;
    expect(controller.collections, isEmpty);
    await controller.resume();
    expect(controller.collections, hasLength(1));
    controller.dispose();
    await controller.load();
  });
  testWidgets('create collection, read posts and remove membership', (
    tester,
  ) async {
    final remote = _Remote();
    await tester.pumpWidget(
      MaterialApp(home: SocialLibraryScreen(remote: remote)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-create-collection')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'My favourites');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(remote.createdName, 'My favourites');
    await tester.tap(find.byKey(const ValueKey('collection-collection-1')));
    await tester.pumpAndSettle();
    expect(find.text(_post().body), findsOneWidget);
    await tester.tap(
      find.byKey(ValueKey('remove-collection-post-${_post().id}')),
    );
    await tester.pumpAndSettle();
    expect(remote.membership.single, 'collection-1:${_post().id}:false');
    expect(find.textContaining('No available posts'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('inbox acceptance refreshes actual pending list', (tester) async {
    final remote = _Remote();
    await tester.pumpWidget(
      MaterialApp(
        home: SocialLibraryScreen(
          remote: remote,
          kind: SocialLibraryKind.requests,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Local Neighbour'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('accept-follow-request-1')));
    await tester.pumpAndSettle();
    expect(remote.acceptKeys, hasLength(1));
    expect(find.text('No pending follow requests.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'background clears collection posts and resume reads revocation',
    (tester) async {
      final remote = _Remote();
      await tester.pumpWidget(
        MaterialApp(
          home: SocialLibraryScreen(
            remote: remote,
            kind: SocialLibraryKind.collection,
            collectionId: savedCollection.id,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_post().body), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.text(_post().body), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(find.text(_post().body), findsNothing);
      remote.visible = [];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(_post().body), findsNothing);
      expect(find.textContaining('No available posts'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('post collection chooser stores actual membership and returns', (
    tester,
  ) async {
    final remote = _Remote();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SocialLibraryScreen(
                    remote: remote,
                    postToAddId: _post().id,
                  ),
                ),
              ),
              child: const Text('Choose collection'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choose collection'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('collection-collection-1')));
    await tester.pumpAndSettle();
    expect(remote.membership.single, 'collection-1:${_post().id}:true');
    expect(find.text('Choose collection'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

final class _Remote implements SocialLibraryRemote {
  List<SocialFollowRequest> pending = [pendingRequest];
  List<SocialPost> visible = [_post()];
  Future<SocialLibraryPage<SocialCollection>>? delayed;
  bool failAccept = false, ackLost = false, failContent = false;
  String next = '';
  String? createdName;
  final acceptKeys = <String>[],
      contentCursors = <String>[],
      membership = <String>[];
  @override
  Future<SocialLibraryPage<SocialCollection>> collections({
    String cursor = '',
  }) async {
    final wait = delayed;
    delayed = null;
    return wait == null
        ? const SocialLibraryPage(items: [savedCollection])
        : await wait;
  }

  @override
  Future<SocialLibraryPage<SocialPost>> collection(
    String id, {
    String cursor = '',
  }) async {
    contentCursors.add(cursor);
    if (failContent) {
      throw StateError('revoked');
    }
    return SocialLibraryPage(
      items: visible,
      collection: savedCollection,
      nextCursor: next,
    );
  }

  @override
  Future<SocialLibraryPage<SocialFollowRequest>> followRequests({
    String cursor = '',
  }) async => SocialLibraryPage(items: pending);
  @override
  Future<void> acceptFollow(SocialFollowRequest item, String key) async {
    acceptKeys.add(key);
    if (failAccept) {
      failAccept = false;
      throw StateError('offline');
    }
    pending = [];
    if (ackLost) {
      ackLost = false;
      throw StateError('lost acknowledgement');
    }
  }

  @override
  Future<SocialCollection> createCollection(String name, String key) async {
    createdName = name;
    return savedCollection;
  }

  @override
  Future<void> setCollectionPost(
    String id,
    String postId,
    bool active,
    String key,
  ) async {
    membership.add('$id:$postId:$active');
    if (!active) {
      visible = [];
    }
  }
}

SocialPost _post() {
  var root = Directory.current;
  while (!File(
    '${root.path}/packages/api_client/contracts/social_feed.fixture.json',
  ).existsSync()) {
    if (root.parent.path == root.path) {
      throw StateError('Fixture unavailable');
    }
    root = root.parent;
  }
  return SocialFeedPage.fromJson(
    jsonDecode(
      File(
        '${root.path}/packages/api_client/contracts/social_feed.fixture.json',
      ).readAsStringSync(),
    ),
  ).items.single;
}

ApiClient _client(_Transport transport) => ApiClient(
  baseUrl: Uri.parse('https://api.example.test'),
  transport: transport,
  authSession: const _Auth(),
  retryBudget: const ApiRetryBudget(maxAttempts: 1),
);

final class _Auth implements ApiAuthSession {
  const _Auth();
  @override
  Future<String?> accessToken() async => 'synthetic-token';
  @override
  Future<bool> refresh() async => false;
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
