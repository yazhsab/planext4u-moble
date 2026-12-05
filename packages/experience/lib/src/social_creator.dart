import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

final class SocialCreatorEnrollment {
  const SocialCreatorEnrollment({
    required this.revision,
    required this.enrolled,
  });
  factory SocialCreatorEnrollment.fromJson(Object? input) {
    final v = _object(input);
    final revision = _integer(v, 'revision');
    final enrolled = _boolean(v, 'enrolled');
    if (revision < 0 || enrolled && revision == 0) {
      throw const FormatException('Invalid creator enrollment.');
    }
    return SocialCreatorEnrollment(revision: revision, enrolled: enrolled);
  }
  final int revision;
  final bool enrolled;
}

final class SocialCreatorEligibility {
  const SocialCreatorEligibility({
    required this.available,
    required this.eligible,
    required this.reason,
    required this.enrollment,
    this.program,
    this.snapshotAt,
  });
  factory SocialCreatorEligibility.fromJson(Object? input) {
    final v = _object(input);
    final available = _boolean(v, 'available'),
        eligible = _boolean(v, 'eligible');
    if (!available && eligible) {
      throw const FormatException('Invalid creator eligibility.');
    }
    final reason = _optional(v, 'reason');
    final enrollment = SocialCreatorEnrollment.fromJson(v['enrollment']);
    final program = v['program'] == null
        ? null
        : SocialCreatorProgram.fromJson(v['program']);
    final observed = v['snapshot_at'] == null
        ? null
        : _instant(v, 'snapshot_at');
    if (reason.length > 128 ||
        eligible &&
            !const {'', 'ENROLLMENT_REFRESH_REQUIRED'}.contains(reason) ||
        reason == 'ENROLLMENT_REFRESH_REQUIRED' && !enrollment.enrolled ||
        program != null &&
            (!available ||
                observed == null ||
                program.publishedAt.isAfter(observed))) {
      throw const FormatException('Invalid creator program authority.');
    }
    return SocialCreatorEligibility(
      available: available,
      eligible: eligible,
      reason: reason,
      enrollment: enrollment,
      program: program,
      snapshotAt: observed,
    );
  }
  final bool available, eligible;
  final String reason;
  final SocialCreatorEnrollment enrollment;
  final SocialCreatorProgram? program;
  final DateTime? snapshotAt;
}

final class SocialCreatorProgramRule {
  const SocialCreatorProgramRule({
    required this.id,
    required this.sourceKind,
    required this.metric,
    required this.threshold,
    required this.points,
  });
  factory SocialCreatorProgramRule.fromJson(Object? input) {
    final v = _object(input);
    final source = _string(v, 'source_kind');
    final metric = _string(v, 'metric');
    final threshold = _integer(v, 'unique_actor_threshold');
    final points = _integer(v, 'points');
    final validMetric = source == 'CREATOR'
        ? metric == 'SUBSCRIBER_CONVERSION'
        : const {'POST', 'REEL'}.contains(source) &&
              const {
                'QUALIFIED_VIEW',
                'LIKE',
                'COMMENT',
                'SHARE',
              }.contains(metric);
    if (!validMetric ||
        threshold < 1 ||
        threshold > 10000 ||
        points < 1 ||
        points > 1000000000) {
      throw const FormatException('Invalid creator program rule.');
    }
    return SocialCreatorProgramRule(
      id: _id(v, 'id'),
      sourceKind: source,
      metric: metric,
      threshold: threshold,
      points: points,
    );
  }
  final String id, sourceKind, metric;
  final int threshold, points;
}

final class SocialCreatorProgram {
  const SocialCreatorProgram({
    required this.id,
    required this.revision,
    required this.publishedAt,
    required this.minimumViewSeconds,
    required this.expirySeconds,
    required this.dailyPointsCap,
    required this.subscriberConversion,
    required this.rules,
  });
  factory SocialCreatorProgram.fromJson(Object? input) {
    final v = _object(input);
    final revision = _integer(v, 'revision');
    final minimum = _integer(v, 'minimum_view_seconds');
    final expiry = _integer(v, 'reward_expiry_seconds');
    final cap = _integer(v, 'creator_daily_points_cap');
    final conversion = _optional(v, 'subscriber_conversion');
    final rawRules = v['rules'];
    if (revision < 1 ||
        minimum < 1 ||
        minimum > 300 ||
        expiry < 86400 ||
        expiry > 94608000 ||
        cap < 1 ||
        cap > 1000000000 ||
        v['daily_limit_timezone'] != 'UTC' ||
        !const {'', 'ACCEPTED_FOLLOW'}.contains(conversion) ||
        rawRules is! List ||
        rawRules.isEmpty ||
        rawRules.length > 16) {
      throw const FormatException('Invalid creator program.');
    }
    final rules = rawRules
        .map(SocialCreatorProgramRule.fromJson)
        .toList(growable: false);
    if (rules.map((r) => r.id).toSet().length != rules.length ||
        rules.any(
          (r) =>
              r.points > cap ||
              r.metric == 'SUBSCRIBER_CONVERSION' &&
                  conversion != 'ACCEPTED_FOLLOW',
        )) {
      throw const FormatException('Invalid creator program rules.');
    }
    return SocialCreatorProgram(
      id: _id(v, 'id'),
      revision: revision,
      publishedAt: _instant(v, 'published_at'),
      minimumViewSeconds: minimum,
      expirySeconds: expiry,
      dailyPointsCap: cap,
      subscriberConversion: conversion,
      rules: List.unmodifiable(rules),
    );
  }
  final String id, subscriberConversion;
  final int revision, minimumViewSeconds, expirySeconds, dailyPointsCap;
  final DateTime publishedAt;
  final List<SocialCreatorProgramRule> rules;
}

final class SocialCreatorReward {
  const SocialCreatorReward({
    required this.id,
    required this.sourceKind,
    required this.sourceId,
    required this.metric,
    required this.threshold,
    required this.actorCount,
    required this.points,
    required this.state,
    required this.earnedAt,
    required this.expiresAt,
  });
  factory SocialCreatorReward.fromJson(Object? input) {
    final v = _object(input);
    final source = _string(v, 'source_kind'),
        metric = _string(v, 'metric'),
        state = _string(v, 'state');
    final threshold = _integer(v, 'threshold'),
        count = _integer(v, 'qualified_actor_count'),
        points = _integer(v, 'points');
    final earned = _instant(v, 'earned_at'), expiry = _instant(v, 'expires_at');
    if (!const {'POST', 'REEL', 'CREATOR'}.contains(source) ||
        !const {
          'QUALIFIED_VIEW',
          'LIKE',
          'COMMENT',
          'SHARE',
          'SUBSCRIBER_CONVERSION',
        }.contains(metric) ||
        !const {
          'WAITING_BUDGET',
          'PENDING',
          'APPLIED',
          'REJECTED',
          'EXPIRED',
          'REQUIRES_REVIEW',
        }.contains(state) ||
        threshold < 1 ||
        threshold > 10000 ||
        count < threshold ||
        points < 1 ||
        points > 1000000000 ||
        !expiry.isAfter(earned)) {
      throw const FormatException('Invalid creator reward.');
    }
    return SocialCreatorReward(
      id: _id(v, 'id'),
      sourceKind: source,
      sourceId: _id(v, 'source_id'),
      metric: metric,
      threshold: threshold,
      actorCount: count,
      points: points,
      state: state,
      earnedAt: earned,
      expiresAt: expiry,
    );
  }
  final String id, sourceKind, sourceId, metric, state;
  final int threshold, actorCount, points;
  final DateTime earnedAt, expiresAt;
  bool get applied => state == 'APPLIED';
}

final class SocialCreatorRewardPage {
  const SocialCreatorRewardPage({
    required this.available,
    required this.enrollment,
    required this.items,
    required this.cursor,
    required this.hasMore,
  });
  factory SocialCreatorRewardPage.fromJson(Object? input) {
    final v = _object(input), raw = _object(input)['items'];
    if (raw is! List || raw.length > 50) {
      throw const FormatException('Invalid creator reward history.');
    }
    final items = raw.map(SocialCreatorReward.fromJson).toList(growable: false);
    final cursor = _optional(v, 'next_cursor'), more = _boolean(v, 'has_more');
    if (items.map((e) => e.id).toSet().length != items.length ||
        more && (cursor.isEmpty || items.isEmpty) ||
        cursor.length > 256) {
      throw const FormatException('Invalid creator reward cursor.');
    }
    return SocialCreatorRewardPage(
      available: _boolean(v, 'program_available'),
      enrollment: SocialCreatorEnrollment.fromJson(v['enrollment']),
      items: List.unmodifiable(items),
      cursor: cursor,
      hasMore: more,
    );
  }
  final bool available, hasMore;
  final SocialCreatorEnrollment enrollment;
  final List<SocialCreatorReward> items;
  final String cursor;
}

final class SocialQualifiedViewSession {
  const SocialQualifiedViewSession({
    required this.id,
    required this.token,
    required this.sequence,
    required this.sourceKind,
    required this.sourceId,
    required this.qualifyAfter,
    required this.expiresAt,
  });
  factory SocialQualifiedViewSession.fromJson(Object? input) {
    final v = _object(input), token = _string(_object(input), 'token');
    final kind = _string(v, 'source_kind'), sequence = _integer(v, 'sequence');
    if (token.length > 4096 ||
        sequence < 0 ||
        !const {'POST', 'REEL', 'STORY'}.contains(kind)) {
      throw const FormatException('Invalid qualified view session.');
    }
    return SocialQualifiedViewSession(
      id: _id(v, 'id'),
      token: token,
      sequence: sequence,
      sourceKind: kind,
      sourceId: _id(v, 'source_id'),
      qualifyAfter: _instant(v, 'qualify_after'),
      expiresAt: _instant(v, 'expires_at'),
    );
  }
  final String id, token, sourceKind, sourceId;
  final int sequence;
  final DateTime qualifyAfter, expiresAt;
}

final class SocialViewPulseResult {
  const SocialViewPulseResult({required this.qualified, required this.session});
  factory SocialViewPulseResult.fromJson(Object? input) {
    final v = _object(input);
    return SocialViewPulseResult(
      qualified: _boolean(v, 'qualified'),
      session: SocialQualifiedViewSession.fromJson(v['session']),
    );
  }
  final bool qualified;
  final SocialQualifiedViewSession session;
}

abstract interface class SocialQualifiedViewRemote {
  Future<SocialQualifiedViewSession> startView(
    String kind,
    String id,
    String key,
  );
  Future<SocialViewPulseResult> pulseView(
    SocialQualifiedViewSession session, {
    required String key,
    required bool foreground,
    required bool playing,
    required int positionMs,
  });
}

abstract interface class SocialCreatorRemote
    implements SocialQualifiedViewRemote {
  Future<SocialCreatorEligibility> eligibility();
  Future<SocialCreatorRewardPage> history({String cursor = ''});
  Future<SocialCreatorEnrollment> enroll(
    SocialCreatorEnrollment current,
    bool enrolled,
    String key,
  );
}

abstract interface class SocialCreatorProvider {
  SocialCreatorRemote get socialCreatorRewards;
}

abstract interface class SocialTelemetryProvider {
  SocialQualifiedViewRemote get socialTelemetry;
}

final class SocialCreatorApi implements SocialCreatorRemote {
  const SocialCreatorApi(this.client);
  final ApiClient client;
  @override
  Future<SocialCreatorEligibility> eligibility() async => (await client.send(
    ApiRequest.get(
      operation: 'social.creator_eligibility',
      path: '/v1/social/creator-rewards/eligibility',
    ),
    SocialCreatorEligibility.fromJson,
  )).value;
  @override
  Future<SocialCreatorRewardPage> history({String cursor = ''}) async =>
      (await client.send(
        ApiRequest.get(
          operation: 'social.creator_history',
          path: '/v1/social/creator-rewards',
          query: {
            'limit': ['20'],
            if (cursor.isNotEmpty) 'cursor': [cursor],
          },
        ),
        SocialCreatorRewardPage.fromJson,
      )).value;
  @override
  Future<SocialCreatorEnrollment> enroll(
    SocialCreatorEnrollment current,
    bool enrolled,
    String key,
  ) async {
    final result = (await client.send(
      ApiRequest.command(
        operation: 'social.creator_enrollment',
        method: 'PUT',
        path: '/v1/social/creator-rewards/enrollment',
        idempotencyKey: key,
        body: {'expected_revision': current.revision, 'enrolled': enrolled},
      ),
      SocialCreatorEnrollment.fromJson,
    )).value;
    if (result.revision != current.revision + 1 ||
        result.enrolled != enrolled) {
      throw const FormatException('Creator enrollment changed.');
    }
    return result;
  }

  @override
  Future<SocialQualifiedViewSession> startView(
    String kind,
    String id,
    String key,
  ) async {
    if (!_uuid.hasMatch(id) ||
        !const {'POST', 'REEL', 'STORY'}.contains(kind)) {
      throw const FormatException('Invalid view source.');
    }
    final result = (await client.send(
      ApiRequest.command(
        operation: 'social.start_qualified_view',
        method: 'POST',
        path: '/v1/social/telemetry/views',
        idempotencyKey: key,
        body: {'source_kind': kind, 'source_id': id},
      ),
      SocialQualifiedViewSession.fromJson,
    )).value;
    if (result.sourceKind != kind ||
        result.sourceId != id ||
        result.sequence != 0) {
      throw const FormatException('View source changed.');
    }
    return result;
  }

  @override
  Future<SocialViewPulseResult> pulseView(
    SocialQualifiedViewSession session, {
    required String key,
    required bool foreground,
    required bool playing,
    required int positionMs,
  }) async {
    if (positionMs < 0) {
      throw const FormatException('Invalid playback position.');
    }
    final result = (await client.send(
      ApiRequest.command(
        operation: 'social.pulse_qualified_view',
        method: 'POST',
        path:
            '/v1/social/telemetry/views/${Uri.encodeComponent(session.id)}/pulses',
        idempotencyKey: key,
        body: {
          'token': session.token,
          'sequence': session.sequence + 1,
          'foreground': foreground,
          'playing': playing,
          'position_ms': positionMs,
        },
      ),
      SocialViewPulseResult.fromJson,
    )).value;
    if (result.session.id != session.id ||
        result.session.sourceKind != session.sourceKind ||
        result.session.sourceId != session.sourceId ||
        result.session.sequence != session.sequence + 1 ||
        result.session.expiresAt != session.expiresAt) {
      throw const FormatException('View authority changed.');
    }
    return result;
  }
}

SocialCreatorRemote scopedSocialCreatorRewards(
  SocialCreatorRemote remote,
  bool Function() active,
) => _ScopedCreator(remote, active);

final class _ScopedCreator implements SocialCreatorRemote {
  _ScopedCreator(this.remote, this.active);
  final SocialCreatorRemote remote;
  final bool Function() active;
  void check() {
    if (!active()) {
      throw const ApiAuthenticationFailure(
        code: 'CREATOR_SESSION_CHANGED',
        message: 'Sign in again to continue.',
        correlationId: 'creator-session',
      );
    }
  }

  Future<T> run<T>(Future<T> Function() action) async {
    check();
    final result = await action();
    check();
    return result;
  }

  @override
  Future<SocialCreatorEligibility> eligibility() => run(remote.eligibility);
  @override
  Future<SocialCreatorRewardPage> history({String cursor = ''}) =>
      run(() => remote.history(cursor: cursor));
  @override
  Future<SocialCreatorEnrollment> enroll(
    SocialCreatorEnrollment current,
    bool enrolled,
    String key,
  ) => run(() => remote.enroll(current, enrolled, key));
  @override
  Future<SocialQualifiedViewSession> startView(
    String kind,
    String id,
    String key,
  ) => run(() => remote.startView(kind, id, key));
  @override
  Future<SocialViewPulseResult> pulseView(
    SocialQualifiedViewSession session, {
    required String key,
    required bool foreground,
    required bool playing,
    required int positionMs,
  }) => run(
    () => remote.pulseView(
      session,
      key: key,
      foreground: foreground,
      playing: playing,
      positionMs: positionMs,
    ),
  );
}

enum SocialCreatorNotice {
  loadFailed,
  sessionRequired,
  detailsChanged,
  enrollmentUnknown,
}

final class SocialCreatorRewardsController extends ChangeNotifier {
  SocialCreatorRewardsController(this.remote);
  final SocialCreatorRemote remote;
  SocialCreatorEligibility? eligibility;
  List<SocialCreatorReward> items = [];
  bool loading = false, submitting = false, hasMore = false;
  String cursor = '';
  SocialCreatorNotice? notice;
  bool authorityFresh = false;
  bool get canChangeEnrollment =>
      !_disposed &&
      authorityFresh &&
      !loading &&
      !submitting &&
      eligibility != null;
  bool get canJoin =>
      canChangeEnrollment &&
      eligibility!.available &&
      eligibility!.eligible &&
      eligibility!.program != null;
  int _generation = 0;
  bool _disposed = false;
  Future<void> load({bool more = false}) => _load(more: more);

  Future<void> _load({bool more = false, bool reconcile = false}) async {
    if (_disposed || loading || submitting && !reconcile || more && !hasMore) {
      return;
    }
    final generation = ++_generation;
    loading = true;
    authorityFresh = false;
    notice = null;
    notifyListeners();
    try {
      final result = await Future.wait<Object>([
        remote.eligibility(),
        remote.history(cursor: more ? cursor : ''),
      ]);
      if (_disposed || generation != _generation) return;
      final current = result[0] as SocialCreatorEligibility;
      final page = result[1] as SocialCreatorRewardPage;
      if (current.enrollment.revision != page.enrollment.revision ||
          current.enrollment.enrolled != page.enrollment.enrolled ||
          current.available != page.available ||
          more && page.hasMore && page.cursor == cursor) {
        throw const FormatException('Creator details changed.');
      }
      if (more) {
        final known = items.map((v) => v.id).toSet();
        if (page.items.any((v) => known.contains(v.id))) {
          throw const FormatException('Reward history changed.');
        }
      }
      final combined = List<SocialCreatorReward>.unmodifiable([
        if (more) ...items,
        ...page.items,
      ]);
      eligibility = current;
      items = combined;
      cursor = page.cursor;
      hasMore = page.hasMore;
      authorityFresh = true;
    } catch (error) {
      if (!_disposed && generation == _generation) {
        if (error is ApiAuthenticationFailure ||
            error is ApiAuthorizationFailure ||
            error is ApiFailure &&
                (error.statusCode == 401 || error.statusCode == 403)) {
          eligibility = null;
          items = [];
          cursor = '';
          hasMore = false;
          notice = SocialCreatorNotice.sessionRequired;
        } else {
          notice = error is FormatException
              ? SocialCreatorNotice.detailsChanged
              : SocialCreatorNotice.loadFailed;
        }
      }
    } finally {
      if (!_disposed && generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> setEnrolled(bool enrolled) async {
    final current = eligibility;
    if (_disposed ||
        submitting ||
        loading ||
        !authorityFresh ||
        current == null ||
        enrolled &&
            (!current.available ||
                !current.eligible ||
                current.program == null)) {
      return;
    }
    submitting = true;
    notice = null;
    notifyListeners();
    try {
      await remote.enroll(
        current.enrollment,
        enrolled,
        IdempotencyKey.generate(),
      );
      if (_disposed) return;
      await _load(reconcile: true);
    } catch (_) {
      if (_disposed) return;
      await _load(reconcile: true);
      if (!_disposed) {
        if (notice != SocialCreatorNotice.sessionRequired) {
          notice = SocialCreatorNotice.enrollmentUnknown;
        }
      }
    } finally {
      if (!_disposed) {
        submitting = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

Map<String, Object?> _object(Object? v) {
  if (v is! Map<String, Object?>) {
    throw const FormatException('Invalid creator response.');
  }
  return v;
}

String _string(Map<String, Object?> v, String key) {
  final raw = v[key];
  if (raw is! String || raw.isEmpty) {
    throw const FormatException('Invalid creator field.');
  }
  return raw;
}

String _optional(Map<String, Object?> v, String key) {
  final raw = v[key];
  if (raw == null) return '';
  if (raw is! String) throw const FormatException('Invalid creator field.');
  return raw;
}

int _integer(Map<String, Object?> v, String key) {
  final raw = v[key];
  if (raw is! int) throw const FormatException('Invalid creator integer.');
  return raw;
}

bool _boolean(Map<String, Object?> v, String key) {
  final raw = v[key];
  if (raw is! bool) throw const FormatException('Invalid creator flag.');
  return raw;
}

DateTime _instant(Map<String, Object?> v, String key) {
  final raw = _string(v, key);
  final date = DateTime.tryParse(raw);
  if (date == null ||
      !raw.endsWith('Z') && !RegExp(r'[+-]\d\d:\d\d$').hasMatch(raw)) {
    throw const FormatException('Invalid creator timestamp.');
  }
  return date.toUtc();
}

String _id(Map<String, Object?> v, String key) {
  final id = _string(v, key);
  if (!_uuid.hasMatch(id)) {
    throw const FormatException('Invalid creator identifier.');
  }
  return id;
}

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);
