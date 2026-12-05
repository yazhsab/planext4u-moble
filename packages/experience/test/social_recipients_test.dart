import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

const recipient = SocialRecipientEntry(
  profileId: 'profile-one',
  handle: 'neighbour_one',
  displayName: 'Neighbour One',
  verified: true,
  relationship: 'NONE',
  action: 'REQUEST_MESSAGE',
);
const dialog = SocialConversation(
  id: 'dialog-one',
  participantIds: ['viewer-one', 'profile-one'],
  status: 'REQUESTED',
  requestedBy: 'viewer-one',
  allowedActions: {'VIEW'},
);
Map<String, Object?> entryJson({
  String id = 'profile-one',
  String action = 'REQUEST_MESSAGE',
  String? conversation,
}) => {
  'profile_id': id,
  'handle': 'neighbour_one',
  'display_name': 'Neighbour One',
  'verified': true,
  'relationship': 'NONE',
  'messaging_action': action,
  'conversation_id': ?conversation,
};
Map<String, Object?> conversationJson({String target = 'profile-one'}) => {
  'id': 'dialog-one',
  'participant_ids': ['viewer-one', target],
  'status': 'REQUESTED',
  'requested_by': 'viewer-one',
  'allowed_actions': ['VIEW'],
};
void main() {
  test('recipient decoder bounds identity action consent and page shape', () {
    expect(
      SocialRecipientEntry.fromJson(entryJson()).actionLabel,
      'Request to message',
    );
    for (final patch in <Map<String, Object?>>[
      {'profile_id': 'bad\nheader'},
      {'handle': 'email@example.test'},
      {'verified': 'true'},
      {'messaging_action': 'AUTO_ACCEPT'},
      {'messaging_action': 'ACCEPT_REQUEST'},
      {'relationship': 'BLOCKED'},
    ]) {
      expect(
        () => SocialRecipientEntry.fromJson({...entryJson(), ...patch}),
        throwsFormatException,
      );
    }
    expect(
      () => SocialRecipientPage.fromJson({
        'items': [entryJson(), entryJson()],
      }),
      throwsFormatException,
    );
    expect(
      () => SocialRecipientPage.fromJson({
        'items': List.generate(31, (i) => entryJson(id: 'p$i')),
      }),
      throwsFormatException,
    );
    expect(
      () => SocialRecipientPage.fromJson({
        'items': <Object?>[],
        'next_cursor': 'bad cursor',
      }),
      throwsFormatException,
    );
  });
  test('literal name and handle API uses bounded scoped cursor only', () async {
    final t = _Transport([
      {
        'items': [entryJson()],
        'next_cursor': 'scoped-cursor',
      },
    ]);
    final page = await SocialRecipientApi(
      _client(t),
    ).search('Neighbour_%', cursor: 'previous', limit: 20);
    expect(page.items.single.profileId, recipient.profileId);
    expect(t.requests.single.url.path, '/v1/social/message-recipients');
    expect(t.requests.single.url.queryParameters, {
      'q': 'Neighbour_%',
      'cursor': 'previous',
      'limit': '20',
    });
    for (final q in [
      'ab',
      'buyer@example.test',
      '+91 9999999999',
      'ab\nquery',
    ]) {
      await expectLater(
        SocialRecipientApi(_client(_Transport([]))).search(q),
        throwsFormatException,
      );
    }
  });
  test(
    'selection refreshes entry then uses original key; never accepts or sends',
    () async {
      final t = _Transport([
        entryJson(action: 'ACCEPT_REQUEST', conversation: 'dialog-one'),
        conversationJson(),
      ]);
      await SocialRecipientApi(
        _client(t),
      ).open(recipient, 'stable-recipient-request-key');
      expect(t.requests.map((r) => r.method), ['GET', 'POST']);
      expect(t.requests.map((r) => r.url.path), [
        '/v1/social/profiles/profile-one/messaging-entry',
        '/v1/social/conversations',
      ]);
      expect(jsonDecode(utf8.decode(t.requests.last.body!)), {
        'profile_id': 'profile-one',
      });
      expect(
        t.requests.last.headers['Idempotency-Key'],
        'stable-recipient-request-key',
      );
    },
  );
  test(
    'revoked entry cannot issue command and response context must match',
    () async {
      final denied = _Transport([
        const _Response(404, {
          'type': 'about:blank',
          'title': 'Not found',
          'status': 404,
          'detail': 'Unavailable',
          'code': 'SOCIAL_NOT_FOUND',
          'correlation_id': 'test',
        }),
      ]);
      await expectLater(
        SocialRecipientApi(_client(denied)).open(recipient, 'stable-key'),
        throwsA(isA<ApiFailure>()),
      );
      expect(denied.requests.length, 1);
      final mismatch = _Transport([entryJson(id: 'other-profile')]);
      await expectLater(
        SocialRecipientApi(_client(mismatch)).entry('profile-one'),
        throwsA(isA<FormatException>()),
      );
      final dialogMismatch = _Transport([
        entryJson(),
        conversationJson(target: 'other-profile'),
      ]);
      await expectLater(
        SocialRecipientApi(
          _client(dialogMismatch),
        ).open(recipient, 'stable-key'),
        throwsA(isA<FormatException>()),
      );
    },
  );
  test(
    'account switch after entry read blocks POST and old scoped search',
    () async {
      final transport = _Transport([entryJson()]);
      bool active = true;
      transport.onSend = (_) => active = false;
      await expectLater(
        SocialRecipientApi(
          _client(transport),
          isScopeActive: () => active,
        ).open(recipient, 'original-key'),
        throwsA(isA<ApiAuthenticationFailure>()),
      );
      expect(transport.requests.length, 1);
      final remote = _Remote();
      final scoped = scopedSocialRecipients(remote, () => active);
      await expectLater(
        scoped.search('neighbour'),
        throwsA(isA<ApiAuthenticationFailure>()),
      );
      expect(remote.cursors, isEmpty);
    },
  );
  test(
    'older query completion and failure cannot repopulate new query',
    () async {
      final r = _Remote();
      final controller = SocialRecipientController(r);
      final first = Completer<SocialRecipientPage>();
      r.delayed = first.future;
      controller.changeQuery('older');
      final a = controller.search();
      controller.changeQuery('newer');
      await controller.search();
      expect(controller.items.single.profileId, recipient.profileId);
      first.complete(const SocialRecipientPage(items: []));
      await a;
      expect(controller.query, 'newer');
      expect(controller.items.single.profileId, recipient.profileId);
      final stale = Completer<SocialRecipientPage>();
      r.delayed = stale.future;
      controller.changeQuery('stale');
      final b = controller.search();
      controller.changeQuery('current');
      await controller.search();
      stale.completeError(StateError('old outage'));
      await b;
      expect(controller.message, isNull);
      expect(controller.items, isNotEmpty);
      controller.dispose();
    },
  );
  test(
    'pagination deduplicates and rejects repeated cursor or outage cache',
    () async {
      final r = _Remote()..next = 'cursor-a';
      final c = SocialRecipientController(r)..changeQuery('neighbour');
      await c.search();
      r.next = 'cursor-b';
      await c.search(more: true);
      expect(c.items.length, 1);
      expect(r.cursors, ['', 'cursor-a']);
      r.next = 'cursor-a';
      await c.search(more: true);
      expect(c.items, isEmpty);
      expect(c.message, isNotNull);
      expect(c.nextCursor, isEmpty);
      r.next = 'cursor-a';
      await c.search();
      r.fail = true;
      await c.search(more: true);
      expect(c.items, isEmpty);
      expect(c.message, isNotNull);
      c.dispose();
    },
  );
  test('suspend and disposed controller ignore late private results', () async {
    final r = _Remote();
    final controller = SocialRecipientController(r)..changeQuery('neighbour');
    final late = Completer<SocialRecipientPage>();
    r.delayed = late.future;
    final future = controller.search();
    controller.suspend();
    late.complete(const SocialRecipientPage(items: [recipient]));
    await future;
    expect(controller.items, isEmpty);
    await controller.resume();
    expect(controller.items, isNotEmpty);
    final disposed = Completer<SocialRecipientPage>();
    r.delayed = disposed.future;
    final pending = controller.search();
    controller.dispose();
    disposed.complete(const SocialRecipientPage(items: [recipient]));
    await pending;
    expect(controller.items, isEmpty);
  });
  test(
    'lost request acknowledgement retains same key; double tap has no second command',
    () async {
      final remote = _Remote()..loseAck = true;
      final p = Phase5Controller(remote: _PhaseRemote(remote));
      expect(await p.openRecipient(recipient), isNull);
      expect(await p.openRecipient(recipient), isNotNull);
      expect(remote.keys.length, 2);
      expect(remote.keys[0], remote.keys[1]);
      final held = Completer<SocialConversation>();
      remote.delayedOpen = held.future;
      final first = p.openRecipient(recipient);
      expect(await p.openRecipient(recipient), isNull);
      held.complete(dialog);
      expect(await first, isNotNull);
      expect(remote.keys.length, 3);
      p.dispose();
    },
  );
  test(
    'disposed account controller cannot navigate a late acknowledged request',
    () async {
      final remote = _Remote(), held = Completer<SocialConversation>();
      remote.delayedOpen = held.future;
      final p = Phase5Controller(remote: _PhaseRemote(remote));
      final pending = p.openRecipient(recipient);
      p.dispose();
      held.complete(dialog);
      expect(await pending, isNull);
    },
  );
  testWidgets(
    'picker searches by name, shows no raw ID field, selects without command at 200 percent text',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final remote = _Remote();
      SocialRecipientEntry? selected;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected = await Navigator.of(context)
                      .push<SocialRecipientEntry>(
                        MaterialPageRoute(
                          builder: (_) =>
                              SocialRecipientPickerScreen(remote: remote),
                        ),
                      );
                },
                child: const Text('Choose person'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Choose person'));
      await tester.pumpAndSettle();
      expect(remote.cursors, isEmpty);
      expect(find.text('Profile identifier'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('recipient-search')),
        'neighbour',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Neighbour One'), findsOneWidget);
      expect(find.byIcon(Icons.verified), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('recipient-profile-one')));
      await tester.pumpAndSettle();
      expect(selected?.profileId, recipient.profileId);
      expect(remote.keys, isEmpty);
    },
  );
  testWidgets(
    'picker retry and empty states preserve current query and hide stale results',
    (tester) async {
      final r = _Remote()..fail = true;
      await tester.pumpWidget(
        MaterialApp(home: SocialRecipientPickerScreen(remote: r)),
      );
      await tester.enterText(
        find.byKey(const ValueKey('recipient-search')),
        'neighbour',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Retry search'), findsOneWidget);
      r.fail = false;
      r.empty = true;
      await tester.tap(find.text('Retry search'));
      await tester.pumpAndSettle();
      expect(
        find.text('No matching people. Try another name or handle.'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('profile switch ignores late previous entry', (tester) async {
    final remote = _Remote(), late = Completer<SocialRecipientEntry>();
    remote.delayedEntry = late.future;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SocialProfileMessageButton(
            remote: remote,
            profileId: 'profile-one',
            onSelected: (_) async {},
          ),
        ),
      ),
    );
    remote.current = const SocialRecipientEntry(
      profileId: 'profile-two',
      handle: 'neighbour_two',
      displayName: 'Neighbour Two',
      verified: false,
      relationship: 'ACCEPTED',
      action: 'MESSAGE',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SocialProfileMessageButton(
            remote: remote,
            profileId: 'profile-two',
            onSelected: (_) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    late.complete(recipient);
    await tester.pumpAndSettle();
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Request to message'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Community New opens recipient picker and selection creates only request',
    (tester) async {
      final remote = _Remote();
      final controller = Phase5Controller(remote: _PhaseRemote(remote));
      await tester.pumpWidget(
        MaterialApp(home: CustomerCommunityHubScreen(controller: controller)),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('new-message-request')),
      );
      await tester.tap(find.byKey(const ValueKey('new-message-request')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('recipient-search')), findsOneWidget);
      expect(find.text('Profile identifier'), findsNothing);
      expect(remote.keys, isEmpty);
      await tester.enterText(
        find.byKey(const ValueKey('recipient-search')),
        'neighbour',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('recipient-profile-one')));
      await tester.pumpAndSettle();
      expect(remote.keys.length, 1);
      expect(
        find.byKey(const ValueKey('accept-message-request')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
  testWidgets(
    'profile entry private denial is hidden and incoming request only reviews',
    (tester) async {
      final r = _Remote()
        ..entryError = const ApiAuthorizationFailure(
          code: 'SOCIAL_NOT_FOUND',
          message: 'Unavailable',
          correlationId: 'test',
          statusCode: 404,
        );
      int selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialProfileMessageButton(
              remote: r,
              profileId: 'profile-one',
              onSelected: (_) async {
                selected++;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('message-profile')), findsNothing);
      r.entryError = null;
      r.current = SocialRecipientEntry.fromJson(
        entryJson(action: 'ACCEPT_REQUEST', conversation: 'dialog-one'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialProfileMessageButton(
              key: const ValueKey('fresh-profile'),
              remote: r,
              profileId: 'profile-one',
              onSelected: (_) async {
                selected++;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Review request'), findsOneWidget);
      await tester.tap(find.text('Review request'));
      await tester.pumpAndSettle();
      expect(selected, 1);
      expect(r.keys, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

final class _Remote implements SocialRecipientRemote {
  final cursors = <String>[], keys = <String>[];
  String next = '';
  bool fail = false, empty = false, loseAck = false;
  Object? entryError;
  SocialRecipientEntry current = recipient;
  Future<SocialRecipientPage>? delayed;
  Future<SocialConversation>? delayedOpen;
  Future<SocialRecipientEntry>? delayedEntry;
  @override
  Future<SocialRecipientPage> search(
    String query, {
    String cursor = '',
    int limit = 20,
  }) async {
    cursors.add(cursor);
    final wait = delayed;
    delayed = null;
    if (wait != null) return await wait;
    if (fail) throw StateError('unavailable');
    return SocialRecipientPage(
      items: empty ? [] : [recipient],
      nextCursor: next,
    );
  }

  @override
  Future<SocialRecipientEntry> entry(String id) async {
    final wait = delayedEntry;
    delayedEntry = null;
    if (wait != null) return await wait;
    if (entryError != null) throw entryError!;
    return current;
  }

  @override
  Future<SocialConversation> open(
    SocialRecipientEntry entry,
    String key,
  ) async {
    keys.add(key);
    final wait = delayedOpen;
    delayedOpen = null;
    if (wait != null) return await wait;
    if (loseAck) {
      loseAck = false;
      throw StateError('acknowledgment lost');
    }
    return dialog;
  }
}

final class _PhaseRemote extends Fake
    implements Phase5Remote, SocialRecipientProvider {
  _PhaseRemote(this.socialRecipients);
  @override
  final SocialRecipientRemote socialRecipients;
  @override
  Future<List<SocialEphemeral>> ephemeral() async => [];
  @override
  Future<List<SocialConversation>> conversations() async => [];
  @override
  Future<List<HomeListing>> homes({
    String query = '',
    String locality = '',
    String propertyType = '',
    String purpose = '',
  }) async => [];
  @override
  Future<List<ClassifiedListing>> classifieds({
    String query = '',
    String category = '',
    String locality = '',
    int minPriceMinor = 0,
    int maxPriceMinor = 0,
  }) async => [];
  @override
  Future<List<EmergencyAssistance>> emergencies() async => [];
  @override
  Future<void> setPresence(String state) async {}
}

ApiClient _client(_Transport t) => ApiClient(
  baseUrl: Uri.parse('https://api.example.test'),
  transport: t,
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

final class _Response {
  const _Response(this.status, this.body);
  final int status;
  final Object body;
}

final class _Transport implements ApiTransport {
  _Transport(this.responses);
  final List<Object> responses;
  final requests = <TransportRequest>[];
  void Function(TransportRequest)? onSend;
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) async {
    requests.add(request);
    onSend?.call(request);
    final next = responses.removeAt(0);
    final response = next is _Response ? next : _Response(200, next);
    return TransportResponse(
      statusCode: response.status,
      headers: const {'content-type': 'application/json'},
      body: Uint8List.fromList(utf8.encode(jsonEncode(response.body))),
    );
  }
}
