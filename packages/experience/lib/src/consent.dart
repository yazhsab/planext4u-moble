import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

enum ConsentPurpose {
  termsOfService('TERMS_OF_SERVICE'),
  privacyPolicy('PRIVACY_POLICY'),
  analytics('ANALYTICS'),
  advertising('ADVERTISING'),
  marketing('MARKETING'),
  locationServiceability('LOCATION_SERVICEABILITY'),
  locationDelivery('LOCATION_DELIVERY');

  const ConsentPurpose(this.wireValue);
  final String wireValue;
}

final class ConsentEvidence {
  const ConsentEvidence({
    required this.evidenceId,
    required this.purpose,
    required this.granted,
    required this.policyVersion,
    required this.recordedAt,
    required this.version,
  });

  factory ConsentEvidence.fromJson(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('Consent evidence must be an object.');
    }
    final purpose = ConsentPurpose.values.where(
      (item) => item.wireValue == value['purpose'],
    );
    final recordedAt = DateTime.tryParse(value['recorded_at'] as String? ?? '');
    if (purpose.length != 1 ||
        value['evidence_id'] is! String ||
        value['granted'] is! bool ||
        value['policy_version'] is! String ||
        recordedAt == null ||
        !recordedAt.isUtc ||
        value['version'] is! int) {
      throw const FormatException('Consent evidence contract is invalid.');
    }
    return ConsentEvidence(
      evidenceId: value['evidence_id']! as String,
      purpose: purpose.single,
      granted: value['granted']! as bool,
      policyVersion: value['policy_version']! as String,
      recordedAt: recordedAt,
      version: value['version']! as int,
    );
  }

  final String evidenceId;
  final ConsentPurpose purpose;
  final bool granted;
  final String policyVersion;
  final DateTime recordedAt;
  final int version;
}

abstract interface class ConsentRemote {
  Future<List<ConsentEvidence>> list();
  Future<ConsentEvidence> record({
    required ConsentPurpose purpose,
    required bool granted,
    required String policyVersion,
  });
}

final class ConsentApi implements ConsentRemote {
  const ConsentApi(this._client);
  final ApiClient _client;

  @override
  Future<List<ConsentEvidence>> list() async {
    final response = await _client.send(
      ApiRequest.get(
        operation: 'identity.list_current_consents',
        path: '/v1/me/consents',
      ),
      (json) {
        if (json is! Map<String, Object?> ||
            json['consents'] is! List<Object?>) {
          throw const FormatException('Consent list contract is invalid.');
        }
        return List<ConsentEvidence>.unmodifiable(
          (json['consents']! as List<Object?>).map(ConsentEvidence.fromJson),
        );
      },
    );
    return response.value;
  }

  @override
  Future<ConsentEvidence> record({
    required ConsentPurpose purpose,
    required bool granted,
    required String policyVersion,
  }) async {
    final response = await _client.send(
      ApiRequest.command(
        operation: 'identity.record_consent_evidence',
        method: 'PUT',
        path: '/v1/me/consents/${purpose.wireValue}',
        body: {'granted': granted, 'policy_version': policyVersion},
      ),
      ConsentEvidence.fromJson,
    );
    return response.value;
  }
}

final class ConsentController extends ChangeNotifier {
  ConsentController(this._remote);
  final ConsentRemote _remote;
  Map<ConsentPurpose, ConsentEvidence> _evidence = const {};
  bool _loading = false;
  bool _disposed = false;
  int _loadEpoch = 0, _mutationRevision = 0;
  final Set<ConsentPurpose> _writing = {};

  Map<ConsentPurpose, ConsentEvidence> get evidence => _evidence;
  bool get loading => _loading;
  bool updating(ConsentPurpose purpose) => _writing.contains(purpose);
  bool granted(ConsentPurpose purpose, String policyVersion) {
    if (_disposed) return false;
    final value = _evidence[purpose];
    return value?.granted == true && value?.policyVersion == policyVersion;
  }

  Future<void> load() async {
    _checkActive();
    final epoch = ++_loadEpoch, revision = _mutationRevision;
    _loading = true;
    notifyListeners();
    try {
      final values = await _remote.list();
      _checkActive();
      if (epoch != _loadEpoch || revision != _mutationRevision) return;
      if (values.map((v) => v.purpose).toSet().length != values.length) {
        throw const FormatException('Duplicate consent purpose.');
      }
      _evidence = Map.unmodifiable({
        for (final value in values) value.purpose: value,
      });
    } finally {
      if (!_disposed && epoch == _loadEpoch) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> setConsent({
    required ConsentPurpose purpose,
    required bool granted,
    required String policyVersion,
  }) async {
    _checkActive();
    if (_writing.contains(purpose)) {
      throw StateError('This consent update is already pending.');
    }
    _writing.add(purpose);
    _mutationRevision++;
    notifyListeners();
    try {
      final recorded = await _remote.record(
        purpose: purpose,
        granted: granted,
        policyVersion: policyVersion,
      );
      _checkActive();
      if (recorded.purpose != purpose ||
          recorded.granted != granted ||
          recorded.policyVersion != policyVersion) {
        throw const FormatException(
          'Consent receipt does not match the requested choice.',
        );
      }
      _evidence = Map.unmodifiable({..._evidence, purpose: recorded});
    } finally {
      _writing.remove(purpose);
      _mutationRevision++;
      if (!_disposed) notifyListeners();
    }
  }

  void _checkActive() {
    if (_disposed) {
      throw const ApiAuthenticationFailure(
        code: 'CONSENT_SESSION_CHANGED',
        message: 'Sign in again to manage privacy choices.',
        correlationId: 'consent-session',
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _loadEpoch++;
    _evidence = const {};
    super.dispose();
  }
}
