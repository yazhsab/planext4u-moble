import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

SocialCall _call({String status = 'RINGING'}) => SocialCall(
  id: 'call-001',
  conversationId: 'conversation-001',
  initiatorId: 'initiator',
  kind: 'AUDIO',
  status: status,
  signalCount: 0,
  expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 2)),
);

class _Peer implements SocialRtcPeer {
  final state = StreamController<SocialPeerState>.broadcast(sync: true),
      ice = StreamController<String>.broadcast(sync: true);
  bool closed = false;
  Completer<void>? closeGate;
  int offers = 0, answers = 0, remoteAnswers = 0, remoteCandidates = 0;
  @override
  Stream<SocialPeerState> get states => state.stream;
  @override
  Stream<String> get candidates => ice.stream;
  @override
  Widget? get localVideo => null;
  @override
  Widget? get remoteVideo => null;
  @override
  Future<String> createOffer(SocialCall call) async {
    offers++;
    ice.add('{"candidate":"local-candidate"}');
    return '{"type":"offer","sdp":"real-provider-offer"}';
  }

  @override
  Future<String> answer(SocialCall call, String offer) async {
    answers++;
    return '{"type":"answer","sdp":"real-provider-answer"}';
  }

  @override
  Future<void> acceptAnswer(String answer) async {
    remoteAnswers++;
  }

  @override
  Future<void> addCandidate(String value) async {
    remoteCandidates++;
  }

  @override
  Future<void> close() async {
    closed = true;
    await closeGate?.future;
  }
}

class _Relay implements SocialCallRelayRemote, Phase5Remote {
  List<SocialCall> incoming = [];
  int incomingPolls = 0;
  bool callingAvailable = true;
  Object? inboxFailure;
  ApiCancellationToken? inboxToken;
  Completer<SocialCallInbox>? inboxResponse;
  int sessionReads = 0;
  Completer<SocialCall>? sessionResponse;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  SocialCall value = _call();
  List<SocialRelayFrame> frames = [];
  final sent = <String>[], keys = <String>[];
  bool ambiguous = false;
  bool closedBeforeEnd = false;
  _Peer? peer;
  @override
  Future<SocialCallInbox> incomingCalls({
    ApiCancellationToken? cancellationToken,
  }) async {
    incomingPolls++;
    inboxToken = cancellationToken;
    if (inboxFailure case final failure?) throw failure;
    if (inboxResponse case final pending?) return pending.future;
    return SocialCallInbox(callingAvailable: callingAvailable, items: incoming);
  }

  @override
  Future<List<SocialMessage>> messages(String id) async => [];

  @override
  Future<SocialCall> callSession(String id) async {
    sessionReads++;
    return sessionResponse == null ? value : await sessionResponse!.future;
  }

  @override
  Future<SocialRelayPage> callFrames(String id, int after) async =>
      SocialRelayPage(
        frames.where((f) => f.sequence > after).toList(),
        frames.isEmpty ? after : frames.last.sequence,
      );
  @override
  Future<SocialCall> sendCallFrame(
    String id,
    String type,
    String payload,
    String key,
  ) async {
    keys.add(key);
    if (type == 'END') closedBeforeEnd = peer?.closed ?? false;
    if (ambiguous && type == 'OFFER') {
      ambiguous = false;
      throw StateError('ambiguous network outcome');
    }
    sent.add(type);
    if (type == 'ANSWER') value = _call(status: 'ANSWERED');
    if (type == 'END') value = _call(status: 'ENDED');
    return value;
  }

  @override
  Future<SocialIceConfiguration> callIce(String id) async =>
      SocialIceConfiguration(
        [],
        DateTime.now().add(const Duration(minutes: 1)),
      );
}

Future<void> _drain() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test(
    'fresh session recheck precedes capture and rejects stale create replay',
    () async {
      final peer = _Peer(), relay = _Relay();
      relay.sessionResponse = Completer<SocialCall>();
      final controller = SocialRtcCallController(
        call: _call(),
        peer: peer,
        remote: relay,
        incoming: false,
      );
      final connecting = controller.connect();
      await _drain();
      expect(relay.sessionReads, 2);
      expect(peer.offers, 0);
      expect(peer.answers, 0);
      relay.sessionResponse!.complete(_call(status: 'ENDED'));
      await connecting;
      await _drain();
      expect(controller.closed, isTrue);
      expect(peer.closed, isTrue);
      expect(peer.offers, 0);
      expect(relay.sent, isEmpty);
      controller.dispose();
      await peer.state.close();
      await peer.ice.close();
    },
  );
  test('sign-out disposal closes the active native peer', () async {
    final peer = _Peer(), relay = _Relay();
    final owner = Phase5Controller(remote: relay);
    final call = owner.createRtcCall(
      call: _call(),
      peer: peer,
      incoming: false,
    )!;
    await call.connect();
    expect(owner.hasActiveRtcCall, isTrue);
    owner.dispose();
    await _drain();
    expect(peer.closed, isTrue);
    expect(call.closed, isTrue);
    expect(relay.sent.last, 'END');
    await peer.state.close();
    await peer.ice.close();
  });
  test(
    'a second call waits until the first native peer finishes closing',
    () async {
      final peer = _Peer()..closeGate = Completer<void>(), relay = _Relay();
      final owner = Phase5Controller(remote: relay);
      final active = owner.createRtcCall(
        call: _call(),
        peer: peer,
        incoming: true,
      )!;
      final ending = active.end();
      expect(owner.hasActiveRtcCall, isTrue);
      final next = _Peer();
      expect(
        owner.createRtcCall(call: _call(), peer: next, incoming: true),
        isNull,
      );
      peer.closeGate!.complete();
      await ending;
      expect(owner.hasActiveRtcCall, isFalse);
      final second = owner.createRtcCall(
        call: _call(),
        peer: next,
        incoming: true,
      );
      expect(second, isNotNull);
      await second!.end(notifyRemote: false);
      active.dispose();
      second.dispose();
      owner.dispose();
      await peer.state.close();
      await peer.ice.close();
      await next.state.close();
      await next.ice.close();
    },
  );
  test(
    'outgoing exchanges offer/answer/ICE and only actual peer state is Connected',
    () async {
      final peer = _Peer(), relay = _Relay()..ambiguous = true;
      relay.peer = peer;
      final controller = SocialRtcCallController(
        call: _call(),
        peer: peer,
        remote: relay,
        incoming: false,
      );
      await controller.connect();
      await _drain();
      expect(relay.sent, ['OFFER', 'ICE']);
      expect(relay.keys[0], relay.keys[1]);
      relay.frames = [
        const SocialRelayFrame(sequence: 1, type: 'ANSWER', payload: 'answer'),
        const SocialRelayFrame(sequence: 2, type: 'ICE', payload: 'candidate'),
      ];
      relay.value = _call(status: 'ANSWERED');
      await controller.poll();
      expect(peer.remoteAnswers, 1);
      expect(peer.remoteCandidates, 1);
      expect(controller.mediaState, isNot(SocialPeerState.connected));
      peer.state.add(SocialPeerState.connected);
      expect(controller.mediaState, SocialPeerState.connected);
      await controller.end();
      expect(peer.closed, isTrue);
      expect(relay.closedBeforeEnd, isTrue);
      controller.dispose();
      await peer.state.close();
      await peer.ice.close();
    },
  );
  test(
    'incoming peer capture waits for explicit acceptance and exchanges answer',
    () async {
      final peer = _Peer(), relay = _Relay();
      relay.peer = peer;
      relay.frames = [
        const SocialRelayFrame(sequence: 1, type: 'OFFER', payload: 'offer'),
        const SocialRelayFrame(sequence: 2, type: 'ICE', payload: 'candidate'),
      ];
      final controller = SocialRtcCallController(
        call: _call(),
        peer: peer,
        remote: relay,
        incoming: true,
      );
      await _drain();
      expect(peer.answers, 0);
      expect(peer.offers, 0);
      await controller.connect();
      expect(peer.answers, 1);
      expect(peer.remoteCandidates, 1);
      expect(relay.sent, ['ANSWER']);
      expect(controller.mediaState, isNot(SocialPeerState.connected));
      await controller.end();
      controller.dispose();
      await peer.state.close();
      await peer.ice.close();
    },
  );
  test(
    'remote END closes capture without sending a new offer or END',
    () async {
      final peer = _Peer(), relay = _Relay();
      relay.frames = [
        const SocialRelayFrame(sequence: 1, type: 'END', payload: ''),
      ];
      final controller = SocialRtcCallController(
        call: _call(),
        peer: peer,
        remote: relay,
        incoming: true,
      );
      await _drain();
      expect(controller.closed, isTrue);
      expect(peer.closed, isTrue);
      expect(relay.sent, isEmpty);
      controller.dispose();
      await peer.state.close();
      await peer.ice.close();
    },
  );
  testWidgets(
    'incoming acceptance is explicit and backgrounding stops capture',
    (tester) async {
      final peer = _Peer(), relay = _Relay();
      relay.peer = peer;
      relay.frames = [
        const SocialRelayFrame(sequence: 1, type: 'OFFER', payload: 'offer'),
      ];
      final controller = Phase5Controller(remote: relay);
      await tester.pumpWidget(
        MaterialApp(
          home: SocialPeerCallPage(
            controller: controller,
            initialCall: _call(),
            peer: peer,
            incoming: true,
          ),
        ),
      );
      await tester.pump();
      expect(peer.answers, 0);
      expect(find.text('Accept call'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('social-peer-accept')));
      await tester.pump();
      expect(peer.answers, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(peer.closed, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(find.text('Connected'), findsNothing);
      peer.state.add(SocialPeerState.connected);
      await tester.pump();
      expect(find.text('Connected'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(peer.closed, isTrue);
      expect(relay.closedBeforeEnd, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('Call ended'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      controller.dispose();
      await peer.state.close();
      await peer.ice.close();
    },
  );
  testWidgets('incoming polling never captures and pauses outside foreground', (
    tester,
  ) async {
    final relay = _Relay()..incoming = [_call()];
    final controller = Phase5Controller(remote: relay);
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SocialIncomingCallBanner(
          controller: controller,
          onOpen: (_) async {
            opened++;
          },
          child: const Scaffold(body: Text('Home')),
        ),
      ),
    );
    await tester.pump(Duration.zero);
    expect(find.text('Incoming audio call'), findsOneWidget);
    expect(opened, 0);
    await tester.tap(find.text('View call'));
    await tester.pump(Duration.zero);
    expect(opened, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(Duration.zero);
    final polls = relay.incomingPolls;
    await tester.pump(const Duration(seconds: 10));
    expect(relay.incomingPolls, polls);
    expect(find.text('Incoming audio call'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(Duration.zero);
    expect(relay.incomingPolls, greaterThan(polls));
    await tester.tap(find.text('Decline'));
    await tester.pump(Duration.zero);
    expect(relay.sent, ['END']);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
  testWidgets('disabled calling uses slow checks and recovers when resumed', (
    tester,
  ) async {
    final relay = _Relay()..callingAvailable = false;
    final controller = Phase5Controller(remote: relay);
    await tester.pumpWidget(
      MaterialApp(
        home: SocialIncomingCallBanner(
          controller: controller,
          onOpen: (_) async {},
          child: CustomerConversationScreen(
            controller: controller,
            conversation: const SocialConversation(
              id: 'conversation-001',
              participantIds: ['customer-001', 'customer-002'],
              status: 'ACCEPTED',
              requestedBy: 'customer-001',
              allowedActions: {'MESSAGE', 'AUDIO_CALL', 'VIDEO_CALL'},
            ),
            rtcProviderFactory: () => _Peer(),
          ),
        ),
      ),
    );
    await tester.pump(Duration.zero);
    expect(
      controller.callingAvailability.value,
      SocialCallingAvailability.disabled,
    );
    expect(relay.incomingPolls, 1);
    expect(
      find.text('Secure calling is unavailable right now.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.call_outlined),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.send))
          .onPressed,
      isNotNull,
    );
    await tester.pump(const Duration(seconds: 30));
    expect(relay.incomingPolls, 1);
    for (final lifecycle in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(lifecycle);
    }
    relay.callingAvailable = true;
    relay.incoming = [_call()];
    await tester.pump(Duration.zero);
    expect(
      controller.callingAvailability.value,
      SocialCallingAvailability.available,
    );
    expect(find.text('Incoming audio call'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.call_outlined),
          )
          .onPressed,
      isNotNull,
    );
    expect(find.text('Secure calling is unavailable right now.'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    expect(relay.incomingPolls, 3);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('call polling backs off on errors and discards the old account', (
    tester,
  ) async {
    final relay = _Relay();
    final controller = Phase5Controller(remote: relay);
    final replacement = Phase5Controller(
      remote: _Relay()..callingAvailable = false,
    );
    Widget inbox(Phase5Controller owner) => MaterialApp(
      home: SocialIncomingCallBanner(
        controller: owner,
        onOpen: (_) async {},
        child: const Scaffold(body: Text('Home')),
      ),
    );
    relay.inboxFailure = const ApiTransportFailure(correlationId: 'test');
    await tester.pumpWidget(inbox(controller));
    await tester.pump(Duration.zero);
    expect(
      controller.callingAvailability.value,
      SocialCallingAvailability.unavailable,
    );
    await tester.pump(const Duration(seconds: 9));
    expect(relay.incomingPolls, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(relay.incomingPolls, 2);
    await tester.pump(const Duration(seconds: 19));
    expect(relay.incomingPolls, 2);
    final pending = relay.inboxResponse = Completer<SocialCallInbox>();
    relay.inboxFailure = null;
    await tester.pump(const Duration(seconds: 1));
    expect(relay.incomingPolls, 3);
    final cancelled = relay.inboxToken!;
    await tester.pumpWidget(inbox(replacement));
    await tester.pump(Duration.zero);
    expect(cancelled.isCancelled, isTrue);
    pending.complete(SocialCallInbox(callingAvailable: true, items: [_call()]));
    await tester.pump(Duration.zero);
    expect(find.text('Incoming audio call'), findsNothing);
    expect(
      replacement.callingAvailability.value,
      SocialCallingAvailability.disabled,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    replacement.dispose();
  });

  test('call inbox parses explicit availability and older responses', () {
    expect(
      SocialCallInbox.fromJson(const <String, Object?>{
        'items': <Object?>[],
      }).callingAvailable,
      isTrue,
    );
    expect(
      SocialCallInbox.fromJson(const <String, Object?>{
        'items': <Object?>[],
        'calling_available': false,
      }).callingAvailable,
      isFalse,
    );
    expect(
      () => SocialCallInbox.fromJson(const <String, Object?>{
        'items': <Object?>[<String, Object?>{}],
        'calling_available': false,
      }),
      throwsFormatException,
    );
    expect(
      () => SocialCallInbox.fromJson(const <String, Object?>{
        'items': <Object?>[],
        'calling_available': 'false',
      }),
      throwsFormatException,
    );
  });

  test(
    'release relay config rejects STUN-only, stale credentials and open policy',
    () {
      Map<String, Object?> config() => {
        'transport_policy': 'relay',
        'expires_at': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 1))
            .toIso8601String(),
        'ice_servers': [
          {
            'urls': ['turns:relay.example:5349?transport=tcp'],
            'username': 'short-lived',
            'credential': 'ephemeral',
          },
        ],
      };
      expect(SocialIceConfiguration.fromJson(config()).servers, hasLength(1));
      var value = config();
      value['transport_policy'] = 'all';
      expect(
        () => SocialIceConfiguration.fromJson(value),
        throwsFormatException,
      );
      value = config();
      value['ice_servers'] = [
        {
          'urls': ['stun:stun.example:3478'],
        },
      ];
      expect(
        () => SocialIceConfiguration.fromJson(value),
        throwsFormatException,
      );
      value = config();
      value['expires_at'] = DateTime.now()
          .subtract(const Duration(seconds: 1))
          .toIso8601String();
      expect(
        () => SocialIceConfiguration.fromJson(value),
        throwsFormatException,
      );
      value = config();
      value['ice_servers'] = [
        {
          'urls': ['turns:relay.example:5349'],
          'username': '',
          'credential': '',
        },
      ];
      expect(
        () => SocialIceConfiguration.fromJson(value),
        throwsFormatException,
      );
    },
  );
}
