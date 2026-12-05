import 'dart:async';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'social_creator.dart';

/// Samples actual displayed media state. Durations and qualification are never
/// synthesized locally; only the server can report a qualified interaction.
final class SocialViewEvidence {
  const SocialViewEvidence({
    required this.visible,
    required this.video,
    required this.playing,
    required this.positionMs,
  });
  final bool visible, video, playing;
  final int? positionMs;
  bool get usable =>
      visible && (!video || playing && positionMs != null && positionMs! >= 0);
}

final class SocialQualifiedViewTracker {
  SocialQualifiedViewTracker({
    required this.remote,
    required this.sourceKind,
    required this.sourceId,
    required this.evidence,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;
  final SocialQualifiedViewRemote remote;
  final String sourceKind, sourceId;
  final SocialViewEvidence? Function() evidence;
  final DateTime Function() clock;
  SocialQualifiedViewSession? _session;
  Timer? _timer;
  bool _busy = false, _disposed = false, _failed = false, _qualified = false;
  int _generation = 0;
  bool get qualified => _qualified;
  void activate() {
    if (_disposed || _failed || _qualified || evidence()?.usable != true) {
      return;
    }
    _timer ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(sample()),
    );
    unawaited(sample());
  }

  void suspend() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _session = null;
    _busy = false;
  }

  Future<void> sample() async {
    if (_disposed || _busy || _failed || _qualified) return;
    var current = evidence();
    if (current?.usable != true) {
      suspend();
      return;
    }
    final generation = _generation;
    _busy = true;
    try {
      var session = _session;
      if (session == null) {
        session = await remote.startView(
          sourceKind,
          sourceId,
          IdempotencyKey.generate(),
        );
        if (_disposed || generation != _generation) return;
        if (session.sourceKind != sourceKind ||
            session.sourceId != sourceId ||
            session.sequence != 0 ||
            !session.expiresAt.isAfter(clock().toUtc())) {
          throw const FormatException('View source is unavailable.');
        }
      }
      current = evidence();
      if (current?.usable != true) {
        suspend();
        return;
      }
      if (!session.expiresAt.isAfter(clock().toUtc())) {
        suspend();
        return;
      }
      final result = await remote.pulseView(
        session,
        key: IdempotencyKey.generate(),
        foreground: true,
        playing: current!.video && current.playing,
        positionMs: current.positionMs ?? 0,
      );
      if (_disposed || generation != _generation) return;
      if (result.session.id != session.id ||
          result.session.sourceId != sourceId ||
          result.session.sourceKind != sourceKind ||
          result.session.sequence != session.sequence + 1 ||
          result.session.expiresAt != session.expiresAt) {
        throw const FormatException('View authority changed.');
      }
      _session = result.session;
      _qualified = result.qualified;
      if (_qualified) {
        _timer?.cancel();
        _timer = null;
      }
    } catch (_) {
      if (!_disposed && generation == _generation) {
        _failed = true;
        _timer?.cancel();
        _timer = null;
        _session = null;
      }
      // Telemetry must never block media, retry a new unknown command, or show
      // a success/reward message based on an unconfirmed network outcome.
    } finally {
      if (!_disposed && generation == _generation) _busy = false;
    }
  }

  void dispose() {
    if (_disposed) return;
    suspend();
    _disposed = true;
  }
}
