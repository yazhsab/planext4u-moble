import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  test(
    'grants reject insecure URLs and unsupported audio without exposing raw URL',
    () {
      for (final url in [
        'http://private.example/object',
        'https://user:secret@private.example/object',
        'https://private.example/object#fragment',
      ]) {
        expect(
          () => SocialVoiceGrant.fromJson({
            'asset_id': '11111111-1111-4111-8111-111111111111',
            'url': url,
            'content_type': 'audio/mp4',
            'expires_at': DateTime.now()
                .add(const Duration(seconds: 60))
                .toIso8601String(),
          }),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'each explicit Play reauthorizes and no expired grant reaches the player',
    () async {
      final remote = _Remote();
      final players = <_Player>[];
      final controller = SocialVoicePlaybackController(remote, () {
        final p = _Player();
        players.add(p);
        return p;
      });
      await controller.play('conversation', 'message');
      expect(controller.playing, isTrue);
      expect(remote.calls, 1);
      await controller.stop();
      expect(players.first.disposed, isTrue);
      await controller.play('conversation', 'message');
      expect(remote.calls, 2);
      await controller.stop();
      remote.expired = true;
      await controller.play('conversation', 'message');
      expect(players, hasLength(2));
      expect(controller.message, contains('could not be played'));
      expect(controller.message, isNot(contains('signature')));
      controller.dispose();
    },
  );
  test(
    'stop during authorization cancels playback and native end releases resources',
    () async {
      final remote = _Remote()..pending = Completer<SocialVoiceGrant>();
      final players = <_Player>[];
      final controller = SocialVoicePlaybackController(remote, () {
        final p = _Player();
        players.add(p);
        return p;
      });
      final playing = controller.play('conversation', 'message');
      await Future<void>.delayed(Duration.zero);
      await controller.stop();
      remote.pending!.complete(remote.grant());
      await playing;
      expect(players, isEmpty);
      remote.pending = null;
      await controller.play('conversation', 'message');
      players.single.eventsController.add(SocialVoicePlayerEvent.ended);
      await Future<void>.delayed(Duration.zero);
      expect(controller.playing, isFalse);
      expect(players.single.disposed, isTrue);
      controller.dispose();
    },
  );
  test('a stale stop cannot dispose a newer playback session', () async {
    final remote = _Remote(), first = _DeferredPlayer(), current = _Player();
    var calls = 0;
    final controller = SocialVoicePlaybackController(
      remote,
      () => calls++ == 0 ? first : current,
    );
    await controller.play('conversation', 'first');
    final pending = controller.play('conversation', 'second');
    await Future<void>.delayed(Duration.zero);
    await controller.play('conversation', 'third');
    expect(current.disposed, isFalse);
    first.cancelled.complete();
    await pending;
    expect(current.disposed, isFalse);
    expect(controller.messageId, 'third');
    controller.dispose();
  });
  test(
    'grant expiry stops active playback without a persisted download',
    () async {
      final remote = _Remote()..ttl = const Duration(milliseconds: 15);
      final player = _Player();
      final controller = SocialVoicePlaybackController(remote, () => player);
      await controller.play('conversation', 'message');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(controller.playing, isFalse);
      expect(player.disposed, isTrue);
      controller.dispose();
    },
  );
}

final class _Remote implements SocialVoicePlaybackRemote {
  int calls = 0;
  bool expired = false;
  Duration ttl = const Duration(seconds: 60);
  Completer<SocialVoiceGrant>? pending;
  SocialVoiceGrant grant() => SocialVoiceGrant(
    assetId: '11111111-1111-4111-8111-111111111111',
    url: Uri.parse('https://private.example/object?signature=ephemeral-secret'),
    contentType: 'audio/mp4',
    expiresAt: DateTime.now().toUtc().add(
      expired ? const Duration(seconds: -1) : ttl,
    ),
  );
  @override
  Future<SocialVoiceGrant> resolveVoice(String cid, String mid) async {
    calls++;
    return pending == null ? grant() : await pending!.future;
  }
}

final class _Player implements SocialVoicePlayer {
  final eventsController = StreamController<SocialVoicePlayerEvent>.broadcast();
  bool disposed = false;
  @override
  Stream<SocialVoicePlayerEvent> get events => eventsController.stream;
  @override
  Future<void> play(Uri url) async {}
  @override
  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    await eventsController.close();
  }
}

final class _DeferredPlayer implements SocialVoicePlayer {
  final cancelled = Completer<void>();
  late final stream = StreamController<SocialVoicePlayerEvent>(
    onCancel: () => cancelled.future,
  );
  @override
  Stream<SocialVoicePlayerEvent> get events => stream.stream;
  @override
  Future<void> play(Uri url) async {}
  @override
  Future<void> dispose() async {
    await stream.close();
  }
}
