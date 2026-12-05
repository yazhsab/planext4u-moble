import 'dart:typed_data';

import 'package:planext4u_api_client/planext4u_api_client.dart';

const accountExportPurpose = 'ACCOUNT_DATA_EXPORT';
const accountExportConsistency = 'source-membership-current-values';
const accountExportMaxBytes = 32 << 20;

enum AccountExportJobStatus {
  queued('QUEUED', 'Queued'),
  running('RUNNING', 'Collecting data'),
  retryWait('RETRY_WAIT', 'Waiting to retry'),
  authRequired('AUTH_REQUIRED', 'Sign-in required'),
  ready('READY', 'Ready to save'),
  expired('EXPIRED', 'Expired'),
  failed('FAILED', 'Could not complete');

  const AccountExportJobStatus(this.wire, this.label);
  final String wire, label;
  static AccountExportJobStatus parse(Object? value) => values.firstWhere(
    (e) => e.wire == value,
    orElse: () => throw const FormatException('Export status is unavailable.'),
  );
}

final class AccountExportDataset {
  const AccountExportDataset({
    required this.id,
    required this.schemaVersion,
    required this.status,
    required this.recordCount,
    required this.pageCount,
  });
  factory AccountExportDataset.fromJson(Object? value) {
    final json = _object(value);
    final status = _text(json, 'status');
    if (!const {'PENDING', 'COLLECTING', 'COMPLETE'}.contains(status)) {
      throw const FormatException('Export dataset status is unavailable.');
    }
    return AccountExportDataset(
      id: _text(json, 'id'),
      schemaVersion: _text(json, 'schema_version'),
      status: status,
      recordCount: _integer(json, 'record_count'),
      pageCount: _integer(json, 'page_count'),
    );
  }
  final String id, schemaVersion, status;
  final int recordCount, pageCount;
}

final class AccountExportArtifact {
  const AccountExportArtifact({
    required this.sha256,
    required this.byteLength,
    required this.contentType,
    required this.fileName,
    required this.expiresAt,
    required this.manifestSha256,
  });
  factory AccountExportArtifact.fromJson(Object? value) {
    final json = _object(value);
    final sha = _text(json, 'sha256'),
        manifest = _text(json, 'manifest_sha256'),
        type = _text(json, 'content_type'),
        name = _text(json, 'file_name'),
        bytes = _integer(json, 'byte_length');
    if (!_sha.hasMatch(sha) ||
        !_sha.hasMatch(manifest) ||
        bytes < 1 ||
        bytes > accountExportMaxBytes ||
        type != 'application/zip' ||
        !_fileName.hasMatch(name) ||
        name.contains('..')) {
      throw const FormatException('Export archive metadata is invalid.');
    }
    return AccountExportArtifact(
      sha256: sha,
      byteLength: bytes,
      contentType: type,
      fileName: name,
      expiresAt: _instant(json, 'expires_at'),
      manifestSha256: manifest,
    );
  }
  final String sha256, contentType, fileName, manifestSha256;
  final int byteLength;
  final DateTime expiresAt;
  bool sameAs(AccountExportArtifact other) =>
      sha256 == other.sha256 &&
      byteLength == other.byteLength &&
      contentType == other.contentType &&
      fileName == other.fileName &&
      expiresAt == other.expiresAt &&
      manifestSha256 == other.manifestSha256;
}

final class AccountExportJob {
  const AccountExportJob({
    required this.id,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.cutoffAt,
    required this.expiresAt,
    required this.datasets,
    required this.canResume,
    required this.canDownload,
    this.artifact,
    this.errorCode,
  });
  factory AccountExportJob.fromJson(Object? value) {
    final json = _object(value);
    final id = _text(json, 'id'),
        status = AccountExportJobStatus.parse(json['status']);
    final list = json['datasets'];
    if (!_uuid.hasMatch(id) ||
        json['consistency'] != accountExportConsistency ||
        list is! List<Object?> ||
        list.length > 256 ||
        json['can_resume'] is! bool ||
        json['can_download'] is! bool) {
      throw const FormatException('Export job is invalid.');
    }
    final datasets = list
        .map(AccountExportDataset.fromJson)
        .toList(growable: false);
    if (datasets.map((d) => d.id).toSet().length != datasets.length) {
      throw const FormatException('Export dataset repeated.');
    }
    final artifact = json['artifact'] == null
        ? null
        : AccountExportArtifact.fromJson(json['artifact']);
    final canDownload = json['can_download']! as bool;
    if (json['can_resume'] == true &&
        status != AccountExportJobStatus.authRequired) {
      throw const FormatException('Export resume authority changed.');
    }
    if ((status == AccountExportJobStatus.ready || canDownload) &&
        (status != AccountExportJobStatus.ready ||
            artifact == null ||
            datasets.isEmpty ||
            datasets.any((d) => d.status != 'COMPLETE'))) {
      throw const FormatException('Export is not complete.');
    }
    final error = json['error_code'];
    if (error != null && (error is! String || error.length > 128)) {
      throw const FormatException('Export error is invalid.');
    }
    return AccountExportJob(
      id: id,
      status: status,
      createdAt: _instant(json, 'created_at'),
      updatedAt: _instant(json, 'updated_at'),
      cutoffAt: _instant(json, 'cutoff_at'),
      expiresAt: _instant(json, 'expires_at'),
      datasets: List.unmodifiable(datasets),
      artifact: artifact,
      errorCode: error as String?,
      canResume: json['can_resume']! as bool,
      canDownload: canDownload,
    );
  }
  final String id;
  final AccountExportJobStatus status;
  final DateTime createdAt, updatedAt, cutoffAt, expiresAt;
  final List<AccountExportDataset> datasets;
  final AccountExportArtifact? artifact;
  final String? errorCode;
  final bool canResume, canDownload;
}

final class AccountExportJobPage {
  const AccountExportJobPage({required this.items, this.nextCursor = ''});
  factory AccountExportJobPage.fromJson(Object? value) {
    final json = _object(value),
        items = json['items'],
        cursor = json['next_cursor'] ?? '';
    if (items is! List<Object?> ||
        items.length > 50 ||
        cursor is! String ||
        cursor.length > 2048) {
      throw const FormatException('Export job list is invalid.');
    }
    final jobs = items.map(AccountExportJob.fromJson).toList(growable: false);
    if (jobs.map((j) => j.id).toSet().length != jobs.length) {
      throw const FormatException('Export job repeated.');
    }
    return AccountExportJobPage(
      items: List.unmodifiable(jobs),
      nextCursor: cursor,
    );
  }
  final List<AccountExportJob> items;
  final String nextCursor;
}

abstract interface class AccountExportRemote {
  Future<AccountExportJob> create(String idempotencyKey);
  Future<AccountExportJobPage> list({String after = ''});
  Future<AccountExportJob> detail(String jobId);
  Future<AccountExportJob> resume(String jobId, String idempotencyKey);
  Future<Uint8List> download(
    AccountExportJob job,
    ApiCancellationToken cancellation,
  );
}

final class AccountExportApi implements AccountExportRemote {
  const AccountExportApi(this._client);
  final ApiClient _client;
  static const path = '/v1/me/data-export-jobs';
  @override
  Future<AccountExportJob> create(String idempotencyKey) =>
      _command(path, 'account_export.create', idempotencyKey);
  @override
  Future<AccountExportJob> resume(String jobId, String idempotencyKey) =>
      _command(
        '${_jobPath(jobId)}/resume',
        'account_export.resume',
        idempotencyKey,
      );
  Future<AccountExportJob> _command(
    String url,
    String operation,
    String key,
  ) async {
    final response = await _client.send(
      ApiRequest.command(
        operation: operation,
        method: 'POST',
        path: url,
        body: const {'purpose': accountExportPurpose},
        idempotencyKey: key,
      ),
      AccountExportJob.fromJson,
    );
    if (response.statusCode != 202) {
      throw const FormatException('Export request was not acknowledged.');
    }
    return response.value;
  }

  @override
  Future<AccountExportJobPage> list({String after = ''}) async {
    final response = await _client.send(
      ApiRequest.get(
        operation: 'account_export.list',
        path: path,
        query: {
          'limit': ['50'],
          if (after.isNotEmpty) 'after': [after],
        },
      ),
      AccountExportJobPage.fromJson,
    );
    if (response.statusCode != 200) {
      throw const FormatException('Export list is unavailable.');
    }
    return response.value;
  }

  @override
  Future<AccountExportJob> detail(String jobId) async {
    final response = await _client.send(
      ApiRequest.get(operation: 'account_export.detail', path: _jobPath(jobId)),
      AccountExportJob.fromJson,
    );
    if (response.statusCode != 200 || response.value.id != jobId) {
      throw const FormatException('Export job changed.');
    }
    return response.value;
  }

  @override
  Future<Uint8List> download(
    AccountExportJob job,
    ApiCancellationToken cancellation,
  ) async {
    final artifact = job.artifact;
    if (job.status != AccountExportJobStatus.ready ||
        !job.canDownload ||
        artifact == null) {
      throw const FormatException('Export is not ready.');
    }
    final response = await _client.sendBytes(
      ApiRequest.get(
        operation: 'account_export.download',
        path: '${_jobPath(job.id)}/download',
        headers: const {'Accept': 'application/zip'},
      ),
      maxBytes: artifact.byteLength,
      cancellationToken: cancellation,
    );
    final value = response.value;
    if (value.contentType?.split(';').first.trim().toLowerCase() !=
            artifact.contentType ||
        value.contentLength != artifact.byteLength ||
        value.bytes.length != artifact.byteLength) {
      throw const FormatException('Export archive response changed.');
    }
    return value.bytes;
  }

  static String _jobPath(String id) {
    if (!_uuid.hasMatch(id)) {
      throw const FormatException('Export reference is invalid.');
    }
    return '$path/$id';
  }
}

Map<String, Object?> _object(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const FormatException('Export response is invalid.');
  }
  return value;
}

String _text(Map<String, Object?> value, String key) {
  final result = value[key];
  if (result is! String ||
      result.isEmpty ||
      result.length > 2048 ||
      result.contains(RegExp(r'[\x00-\x1f]'))) {
    throw const FormatException('Export response is invalid.');
  }
  return result;
}

int _integer(Map<String, Object?> value, String key) {
  final result = value[key];
  if (result is! int || result < 0 || result > 9007199254740991) {
    throw const FormatException('Export amount is invalid.');
  }
  return result;
}

DateTime _instant(Map<String, Object?> value, String key) {
  final result = DateTime.tryParse(_text(value, key));
  if (result == null || !result.isUtc) {
    throw const FormatException('Export time is invalid.');
  }
  return result;
}

final _uuid = RegExp(
  r'^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$',
);
final _sha = RegExp(r'^[a-f0-9]{64}$');
final _fileName = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._ -]{0,123}\.zip$');
