import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

final class RegistrationRewardOutcome {
  const RegistrationRewardOutcome({
    required this.kind,
    required this.state,
    this.welcomePoints = 0,
    this.referralPoints = 0,
    this.welcomeExpiresAt,
    this.referralExpiresAt,
  });
  factory RegistrationRewardOutcome.fromJson(Object? value) {
    final j = _object(value);
    final kind = j['event_kind'], state = j['state'];
    if (!const {'REGISTRATION', 'ONBOARDING'}.contains(kind) ||
        !const {
          'NOT_STARTED',
          'NOT_CONFIGURED',
          'PENDING',
          'SETTLED',
        }.contains(state)) {
      throw const FormatException('Invalid reward outcome.');
    }
    final welcome = _points(j['welcome_points']),
        referral = _points(j['referral_points']);
    if (state != 'SETTLED' && (welcome != 0 || referral != 0)) {
      throw const FormatException('Unsettled points are not awarded.');
    }
    final welcomeExpiry = _expiry(j['welcome_expires_at']);
    final referralExpiry = _expiry(j['referral_expires_at']);
    if ((welcome > 0 && welcomeExpiry == null) ||
        (referral > 0 && referralExpiry == null)) {
      throw const FormatException(
        'Awarded points require their original expiry.',
      );
    }
    return RegistrationRewardOutcome(
      kind: kind! as String,
      state: state! as String,
      welcomePoints: welcome,
      referralPoints: referral,
      welcomeExpiresAt: welcomeExpiry,
      referralExpiresAt: referralExpiry,
    );
  }
  final String kind, state;
  final int welcomePoints, referralPoints;
  final DateTime? welcomeExpiresAt, referralExpiresAt;
}

final class RegistrationRewardStatus {
  const RegistrationRewardStatus({
    required this.configured,
    required this.country,
    required this.registration,
    required this.onboarding,
    this.program,
    this.snapshotAt,
  });
  factory RegistrationRewardStatus.fromJson(Object? value) {
    final j = _object(value),
        registration = RegistrationRewardOutcome.fromJson(j['registration']),
        onboarding = RegistrationRewardOutcome.fromJson(j['onboarding']);
    if (j['configured'] is! bool ||
        j['country'] != 'IN' ||
        registration.kind != 'REGISTRATION' ||
        onboarding.kind != 'ONBOARDING') {
      throw const FormatException('Invalid reward scope.');
    }
    final program = j['program'] == null
        ? null
        : RegistrationRewardProgram.fromJson(j['program']);
    final snapshot = _expiry(j['snapshot_at']);
    if (program != null &&
        (j['configured'] != true ||
            snapshot == null ||
            program.publishedAt.isAfter(snapshot))) {
      throw const FormatException('Invalid reward program observation.');
    }
    return RegistrationRewardStatus(
      configured: j['configured']! as bool,
      country: j['country']! as String,
      registration: registration,
      onboarding: onboarding,
      program: program,
      snapshotAt: snapshot,
    );
  }
  final bool configured;
  final String country;
  final RegistrationRewardOutcome registration, onboarding;
  final RegistrationRewardProgram? program;
  final DateTime? snapshotAt;
}

final class RegistrationRewardProgram {
  const RegistrationRewardProgram({
    required this.version,
    required this.revision,
    required this.publishedAt,
    required this.eligibleFrom,
    required this.welcomePoints,
    required this.senderPoints,
    required this.recipientPoints,
    required this.welcomeExpirySeconds,
    required this.referralExpirySeconds,
    required this.deviceAccountLimit,
    required this.distinctReferralDevice,
  });
  factory RegistrationRewardProgram.fromJson(Object? value) {
    final j = _object(value), version = j['version'];
    final revision = _points(j['revision']);
    final welcome = _points(j['welcome_points']);
    final sender = _points(j['referral_sender_points']);
    final recipient = _points(j['referral_recipient_points']);
    final welcomeExpiry = _points(j['welcome_expiry_seconds']);
    final referralExpiry = _points(j['referral_expiry_seconds']);
    final deviceLimit = _points(j['welcome_device_account_limit']);
    final published = _expiry(j['published_at']);
    final cutoff = _expiry(j['eligible_created_from']);
    bool validExpiry(int points, int seconds) =>
        points == 0 ? seconds == 0 : seconds >= 1 && seconds <= 94608000;
    if (version is! String ||
        !RegExp(r'^[A-Za-z0-9._:-]{1,128}$').hasMatch(version) ||
        revision < 1 ||
        published == null ||
        cutoff == null ||
        (sender == 0) != (recipient == 0) ||
        welcome == 0 && sender == 0 ||
        welcome > 9007199254740991 - recipient ||
        !validExpiry(welcome, welcomeExpiry) ||
        !validExpiry(recipient, referralExpiry) ||
        (welcome == 0
            ? deviceLimit != 0
            : deviceLimit < 1 || deviceLimit > 100) ||
        j['require_distinct_referral_device'] is! bool) {
      throw const FormatException('Invalid reward program terms.');
    }
    return RegistrationRewardProgram(
      version: version,
      revision: revision,
      publishedAt: published,
      eligibleFrom: cutoff,
      welcomePoints: welcome,
      senderPoints: sender,
      recipientPoints: recipient,
      welcomeExpirySeconds: welcomeExpiry,
      referralExpirySeconds: referralExpiry,
      deviceAccountLimit: deviceLimit,
      distinctReferralDevice: j['require_distinct_referral_device']! as bool,
    );
  }
  final String version;
  final int revision, welcomePoints, senderPoints, recipientPoints;
  final int welcomeExpirySeconds, referralExpirySeconds, deviceAccountLimit;
  final bool distinctReferralDevice;
  final DateTime publishedAt, eligibleFrom;
}

abstract interface class RegistrationRewardRemote {
  Future<RegistrationRewardStatus> status();
  Future<RegistrationRewardOutcome> recoverRegistration();
  Future<RegistrationRewardOutcome> completeOnboarding();
}

abstract interface class RegistrationRewardProvider {
  RegistrationRewardRemote get registrationRewards;
}

final class RegistrationRewardApi implements RegistrationRewardRemote {
  RegistrationRewardApi(this.client);
  final ApiClient client;
  final _registrationKey = IdempotencyKey.generate(),
      _onboardingKey = IdempotencyKey.generate();
  @override
  Future<RegistrationRewardStatus> status() async => (await client.send(
    ApiRequest.get(
      operation: 'identity.onboarding_reward_status',
      path: '/v1/me/onboarding-rewards',
    ),
    RegistrationRewardStatus.fromJson,
  )).value;
  @override
  Future<RegistrationRewardOutcome> recoverRegistration() => _complete(
    '/v1/me/registration-rewards',
    'REGISTRATION',
    _registrationKey,
  );
  @override
  Future<RegistrationRewardOutcome> completeOnboarding() =>
      _complete('/v1/me/onboarding-rewards', 'ONBOARDING', _onboardingKey);
  Future<RegistrationRewardOutcome> _complete(
    String path,
    String kind,
    String key,
  ) async {
    final value = (await client.send(
      ApiRequest.command(
        operation: 'identity.complete_onboarding_reward',
        method: 'POST',
        path: path,
        body: const <String, Object?>{},
        idempotencyKey: key,
      ),
      RegistrationRewardOutcome.fromJson,
    )).value;
    if (value.kind != kind) {
      throw const FormatException('Reward context changed.');
    }
    return value;
  }
}

RegistrationRewardRemote scopedRegistrationRewards(
  RegistrationRewardRemote remote,
  bool Function() active,
) => _ScopedRegistrationRewards(remote, active);

final class _ScopedRegistrationRewards implements RegistrationRewardRemote {
  const _ScopedRegistrationRewards(this.remote, this.active);
  final RegistrationRewardRemote remote;
  final bool Function() active;
  void _check() {
    if (!active()) {
      throw const ApiAuthenticationFailure(
        code: 'REWARD_SESSION_CHANGED',
        message: 'Sign in again to check your rewards.',
        correlationId: 'reward-session',
      );
    }
  }

  @override
  Future<RegistrationRewardStatus> status() async {
    _check();
    final result = await remote.status();
    _check();
    return result;
  }

  @override
  Future<RegistrationRewardOutcome> recoverRegistration() async {
    _check();
    final result = await remote.recoverRegistration();
    _check();
    return result;
  }

  @override
  Future<RegistrationRewardOutcome> completeOnboarding() async {
    _check();
    final result = await remote.completeOnboarding();
    _check();
    return result;
  }
}

enum RegistrationRewardNotice {
  unavailable,
  signInRequired,
  ineligible,
  changed,
}

final class RegistrationRewardsController extends ChangeNotifier {
  RegistrationRewardsController(this.remote);
  final RegistrationRewardRemote remote;
  RegistrationRewardStatus? _status;
  RegistrationRewardStatus? get status => _status;
  bool _busy = false, _disposed = false;
  bool get busy => _busy;
  String? _message;
  String? get message => _message;
  RegistrationRewardNotice? _notice;
  RegistrationRewardNotice? get notice => _notice;
  Future<void> load() => _run(false);
  Future<void> checkEligibility() => _run(true);
  Future<void> _run(bool recover) async {
    if (_busy || _disposed) return;
    _busy = true;
    _message = null;
    _notice = null;
    notifyListeners();
    try {
      if (recover) {
        await remote.recoverRegistration();
        if (_disposed) return;
        await remote.completeOnboarding();
      }
      if (_disposed) return;
      final result = await remote.status();
      if (!_disposed) _status = result;
    } catch (error) {
      if (!_disposed) {
        final auth =
            error is ApiAuthenticationFailure ||
            error is ApiFailure && error.statusCode == 401;
        if (auth ||
            error is ApiAuthorizationFailure ||
            error is ApiFailure && error.statusCode == 403) {
          _status = null;
        }
        _notice = auth
            ? RegistrationRewardNotice.signInRequired
            : error is ApiFailure &&
                  error.code == 'ONBOARDING_REWARD_NOT_ELIGIBLE'
            ? RegistrationRewardNotice.ineligible
            : error is ApiFailure && error.statusCode == 409
            ? RegistrationRewardNotice.changed
            : RegistrationRewardNotice.unavailable;
        _message = switch (_notice!) {
          RegistrationRewardNotice.signInRequired =>
            'Sign in again to check your rewards.',
          RegistrationRewardNotice.ineligible =>
            'Your account does not currently meet the reward conditions.',
          RegistrationRewardNotice.changed =>
            'Reward details changed. Refresh your reward status.',
          RegistrationRewardNotice.unavailable =>
            'Your reward outcome could not be confirmed. Try again.',
        };
      }
    } finally {
      if (!_disposed) {
        _busy = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

Map<String, Object?> _object(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const FormatException('Invalid reward response.');
  }
  return value;
}

int _points(Object? value) {
  if (value is! int || value < 0 || value > 9007199254740991) {
    throw const FormatException('Invalid reward points.');
  }
  return value;
}

DateTime? _expiry(Object? value) {
  if (value == null) return null;
  final parsed = value is String ? DateTime.tryParse(value) : null;
  if (parsed == null ||
      !RegExp(r'(Z|[+-]\d\d:\d\d)$').hasMatch(value as String)) {
    throw const FormatException('Invalid reward expiry.');
  }
  return parsed.toUtc();
}
