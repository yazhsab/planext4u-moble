import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'cancellation.dart';
import 'client.dart';
import 'failures.dart';
import 'request.dart';
import 'transport.dart';

enum PrivateMediaPurpose {
  avatar('AVATAR', 5 << 20),
  identityDocument('IDENTITY_DOCUMENT', 15 << 20),
  socialImage('SOCIAL_IMAGE', 15 << 20),
  socialVideo('SOCIAL_VIDEO', 100 << 20),
  socialVoice('SOCIAL_VOICE', 10 << 20),
  classifiedImage('CLASSIFIED_IMAGE', 15 << 20),
  homeListing('HOME_LISTING', 15 << 20),
  deliveryPhoto('DELIVERY_PHOTO', 10 << 20),
  serviceCompletion('SERVICE_COMPLETION', 10 << 20),
  deliverySignature('DELIVERY_SIGNATURE', 1 << 20);

  const PrivateMediaPurpose(this.wireValue, this.maxBytes);
  final String wireValue;
  final int maxBytes;
}

const _boundEvidencePurposes = {
  PrivateMediaPurpose.serviceCompletion,
  PrivateMediaPurpose.deliveryPhoto,
  PrivateMediaPurpose.deliverySignature,
};

final _resourceReference = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$');

/// A terminal object cannot be retried as verification evidence.
final class PrivateMediaUnavailable extends StateError {
  PrivateMediaUnavailable()
    : super('The file was rejected or expired. Select another file.');
}

/// A private upload was accepted and is waiting for a verified result.
final class PrivateMediaProcessingPending extends StateError {
  PrivateMediaProcessingPending()
    : super('The file is still being checked. Retry to finish this upload.');
}

/// Authenticated control requests and credential-free object PUTs use separate
/// transports. Signed URLs and bytes never enter API diagnostics or storage.
final class PrivateMediaUploads {
  PrivateMediaUploads({
    required ApiClient client,
    ApiTransport? objectTransport,
    this.allowInsecureDevelopmentUploads = false,
  }) : _client = client,
       _objects = objectTransport ?? IoApiTransport(),
       _ownsObjects = objectTransport == null;

  final ApiClient _client;
  final ApiTransport _objects;
  final bool _ownsObjects;
  final bool allowInsecureDevelopmentUploads;
  final Map<String, String> _pending = {};
  final Set<ApiCancellationToken> _active = {};
  bool _closed = false;
  bool get isClosed => _closed;

  Future<String> upload({
    required PrivateMediaPurpose purpose,
    required Uint8List bytes,
    required String contentType,
    String resourceId = '',
    Future<void> Function(String assetId)? onUploaded,
  }) async {
    if (_closed) throw StateError('The upload session has ended.');
    if (_boundEvidencePurposes.contains(purpose) != resourceId.isNotEmpty ||
        (resourceId.isNotEmpty && !_resourceReference.hasMatch(resourceId))) {
      throw const FormatException(
        'Private evidence requires its task or booking reference.',
      );
    }

    if (bytes.isEmpty ||
        bytes.length > purpose.maxBytes ||
        !_allowedType(purpose, contentType)) {
      throw const FormatException('The private media payload is invalid.');
    }
    final checksum = sha256.convert(bytes);
    final key = '${purpose.wireValue}:$resourceId:$checksum';
    final token = ApiCancellationToken();
    _active.add(token);
    try {
      var id = _pending[key];
      if (id == null) {
        final response = await _client.send(
          ApiRequest(
            operation: 'media.create_upload',
            method: 'POST',
            path: '/v1/media/uploads',
            body: {
              'purpose': purpose.wireValue,
              if (resourceId.isNotEmpty) 'resource_id': resourceId,
              'content_type': contentType,
              'size_bytes': bytes.length,
              'sha256': checksum.toString(),
            },
          ),
          _object,
          cancellationToken: token,
        );
        final grant = response.value;
        final asset = _object(grant['asset']);
        id = _assetID(asset);
        if (asset['purpose'] != purpose.wireValue ||
            asset['state'] != 'PENDING_UPLOAD' ||
            asset['sha256'] != checksum.toString() ||
            asset['size_bytes'] != bytes.length ||
            asset['content_type'] != contentType ||
            (asset['resource_id'] ?? '') != resourceId) {
          throw const FormatException(
            'The upload grant does not match the file.',
          );
        }
        final url = Uri.tryParse(grant['upload_url'] as String? ?? '');
        final expiry = DateTime.tryParse(grant['expires_at'] as String? ?? '');
        if (url == null ||
            url.host.isEmpty ||
            url.userInfo.isNotEmpty ||
            url.hasFragment ||
            (url.scheme != 'https' &&
                !(allowInsecureDevelopmentUploads && url.scheme == 'http')) ||
            expiry == null ||
            !expiry.isAfter(DateTime.now().toUtc())) {
          throw const FormatException(
            'The private upload grant is invalid or expired.',
          );
        }
        final headers = <String, String>{};
        for (final entry in _object(grant['headers']).entries) {
          final name = entry.key.toLowerCase();
          final value = entry.value;
          if (!const {
                'content-type',
                'x-amz-checksum-sha256',
                'x-amz-meta-sha256',
                'if-none-match',
              }.contains(name) ||
              value is! String ||
              value.contains(RegExp(r'[\r\n]')) ||
              headers.containsKey(name)) {
            throw const FormatException(
              'The upload grant contains unsafe headers.',
            );
          }
          headers[name] = value;
        }
        if (headers['content-type'] != contentType ||
            headers['x-amz-meta-sha256'] != checksum.toString() ||
            headers['x-amz-checksum-sha256'] != base64Encode(checksum.bytes) ||
            headers['if-none-match'] != '*') {
          throw const FormatException('The signed upload headers are invalid.');
        }
        headers['content-length'] = bytes.length.toString();
        final uploaded = await _objects.send(
          TransportRequest(
            method: 'PUT',
            url: url,
            headers: headers,
            body: bytes,
          ),
          timeout: const Duration(minutes: 2),
          cancellationToken: token,
        );
        if (uploaded.statusCode < 200 || uploaded.statusCode >= 300) {
          throw StateError(
            'Private upload failed. Capture or select the file again.',
          );
        }
        token.throwIfCancelled();
        _pending[key] = id;
      }
      // Persist only the opaque reference after PUT and before processing. A
      // scanner timeout must not require retaining or recapturing private bytes.
      await onUploaded?.call(id);
      token.throwIfCancelled();
      return await _completePending(id, purpose, resourceId, token);
    } finally {
      _active.remove(token);
    }
  }

  /// Reauthorizes a persisted identity-document reference under the current
  /// session. The media service checks ownership; callers cannot supply owners.
  Future<String> resumeIdentityDocument(String id) =>
      resumePrivateMedia(id, PrivateMediaPurpose.identityDocument);

  Future<String> resumePrivateMedia(String id, PrivateMediaPurpose purpose) =>
      _resumePrivateMedia(id, purpose, '');

  /// Reauthorizes a saved opaque evidence reference after a process restart.
  /// Ownership and the exact task or booking binding must both be verified.
  Future<String> resumeBoundEvidence(
    String id, {
    required PrivateMediaPurpose purpose,
    required String resourceId,
  }) {
    if (!_boundEvidencePurposes.contains(purpose) ||
        !_resourceReference.hasMatch(resourceId)) {
      throw const FormatException('Bound private evidence is required.');
    }
    return _resumePrivateMedia(id, purpose, resourceId);
  }

  Future<String> _resumePrivateMedia(
    String id,
    PrivateMediaPurpose purpose,
    String resourceId,
  ) async {
    if (_closed) throw StateError('The upload session has ended.');
    _assetID({'id': id});
    final token = ApiCancellationToken();
    _active.add(token);
    try {
      final response = await _client.send(
        ApiRequest.get(
          operation: 'media.resume_private_upload',
          path: '/v1/media/$id',
        ),
        _object,
        cancellationToken: token,
      );
      _validateReference(response.value, id, purpose, resourceId);
      final state = response.value['state'];
      if (const {'REJECTED', 'EXPIRED', 'DELETED'}.contains(state)) {
        _forget(id);
        throw PrivateMediaUnavailable();
      }
      if (state == 'READY' && _sealedReady(response.value, purpose)) {
        _forget(id);
        return id;
      }
      return await _completePending(id, purpose, resourceId, token);
    } on ApiFailure catch (error) {
      if (const {
        'MEDIA_NOT_FOUND',
        'MEDIA_UPLOAD_EXPIRED',
      }.contains(error.code)) {
        _forget(id);
        throw PrivateMediaUnavailable();
      }
      rethrow;
    } finally {
      _active.remove(token);
    }
  }

  void discardPendingReference(String id) {
    _assetID({'id': id});
    _forget(id);
  }

  void _forget(String id) => _pending.removeWhere((_, value) => value == id);

  void _validateReference(
    Map<String, Object?> asset,
    String id,
    PrivateMediaPurpose purpose,
    String resourceId,
  ) {
    if (_assetID(asset) != id ||
        asset['purpose'] != purpose.wireValue ||
        (asset['resource_id'] ?? '') != resourceId) {
      throw const FormatException(
        'The completed asset does not match the upload.',
      );
    }
  }

  /// Rechecks an already-PUT evidence object without retaining camera bytes or
  /// signed URLs. Only the same authenticated session/resource can resume it.
  Future<String?> resumePendingEvidence({
    required PrivateMediaPurpose purpose,
    required String resourceId,
  }) async {
    if (_closed) throw StateError('The upload session has ended.');
    if (!_boundEvidencePurposes.contains(purpose) ||
        !_resourceReference.hasMatch(resourceId)) {
      throw const FormatException('Bound private evidence is required.');
    }
    final keys = _pending.keys
        .where((key) => key.startsWith('${purpose.wireValue}:$resourceId:'))
        .toList();
    if (keys.isEmpty) return null;
    final key = keys.last;
    final id = _pending[key]!;
    final token = ApiCancellationToken();
    _active.add(token);
    try {
      return await _completePending(id, purpose, resourceId, token);
    } on ApiFailure catch (error) {
      if (const {
        'MEDIA_NOT_FOUND',
        'MEDIA_UPLOAD_EXPIRED',
      }.contains(error.code)) {
        _forget(id);
        throw PrivateMediaUnavailable();
      }
      rethrow;
    } finally {
      _active.remove(token);
    }
  }

  Future<String?> resumePendingMedia(PrivateMediaPurpose purpose) async {
    if (_closed) throw StateError('The upload session has ended.');
    if (!const {
      PrivateMediaPurpose.avatar,
      PrivateMediaPurpose.homeListing,
      PrivateMediaPurpose.classifiedImage,
      PrivateMediaPurpose.socialImage,
      PrivateMediaPurpose.socialVideo,
      PrivateMediaPurpose.socialVoice,
    }.contains(purpose)) {
      throw const FormatException('Unbound publishable media is required.');
    }
    final keys = _pending.keys
        .where((key) => key.startsWith('${purpose.wireValue}::'))
        .toList();
    if (keys.isEmpty) return null;
    final token = ApiCancellationToken();
    _active.add(token);
    try {
      return await _completePending(_pending[keys.last]!, purpose, '', token);
    } finally {
      _active.remove(token);
    }
  }

  Future<String> _completePending(
    String id,
    PrivateMediaPurpose purpose,
    String resourceId,
    ApiCancellationToken token,
  ) async {
    final completed = await _client.send(
      ApiRequest.command(
        operation: 'media.complete_upload',
        method: 'POST',
        path: '/v1/media/$id/complete',
        body: const <String, Object?>{},
      ),
      _object,
      cancellationToken: token,
    );
    _validateReference(completed.value, id, purpose, resourceId);
    final state = completed.value['state'];
    if (const {'REJECTED', 'EXPIRED', 'DELETED'}.contains(state)) {
      _forget(id);
      throw PrivateMediaUnavailable();
    }
    if (const {'PENDING_UPLOAD', 'PENDING_SCAN'}.contains(state)) {
      throw PrivateMediaProcessingPending();
    }
    if (state != 'READY' || !_sealedReady(completed.value, purpose)) {
      throw StateError('The private processing result could not be verified.');
    }
    _forget(id);
    return id;
  }

  void close() {
    _closed = true;
    for (final token in _active) {
      token.cancel();
    }
    _pending.clear();
    if (_ownsObjects) (_objects as IoApiTransport).close(force: true);
  }
}

Map<String, Object?> _object(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const FormatException('Invalid private media response.');
  }
  return value;
}

String _assetID(Map<String, Object?> value) {
  final id = value['id'];
  if (id is! String ||
      !RegExp(
        r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$',
      ).hasMatch(id)) {
    throw const FormatException('The media asset reference is invalid.');
  }
  return id;
}

bool _sealedReady(Map<String, Object?> asset, PrivateMediaPurpose purpose) {
  if (const {
    PrivateMediaPurpose.avatar,
    PrivateMediaPurpose.socialImage,
    PrivateMediaPurpose.socialVideo,
    PrivateMediaPurpose.homeListing,
    PrivateMediaPurpose.classifiedImage,
  }.contains(purpose)) {
    final width = asset['width'], height = asset['height'];
    final duration = asset['duration_ms'] ?? 0;
    return asset['visual_processing_version'] == 'visual-v1' &&
        asset['processed_at'] is String &&
        DateTime.tryParse(asset['processed_at']! as String) != null &&
        width is int &&
        width > 0 &&
        width <= 4096 &&
        height is int &&
        height > 0 &&
        height <= 4096 &&
        width * height <= 20000000 &&
        duration is int &&
        (purpose == PrivateMediaPurpose.socialVideo
            ? asset['content_type'] == 'video/mp4' &&
                  duration > 0 &&
                  duration <= 120000
            : const {
                    'image/jpeg',
                    'image/png',
                  }.contains(asset['content_type']) &&
                  duration == 0);
  }
  if (const {
    PrivateMediaPurpose.socialVoice,
    PrivateMediaPurpose.deliveryPhoto,
    PrivateMediaPurpose.serviceCompletion,
  }.contains(purpose)) {
    return asset['private_processing_version'] == 'private-v1' &&
        asset['processed_at'] is String &&
        DateTime.tryParse(asset['processed_at']! as String) != null;
  }
  return true;
}

bool _allowedType(PrivateMediaPurpose purpose, String type) =>
    switch (purpose) {
      PrivateMediaPurpose.identityDocument => const {
        'image/jpeg',
        'image/png',
        'application/pdf',
      }.contains(type),
      PrivateMediaPurpose.socialVideo => const {
        'video/mp4',
        'video/quicktime',
      }.contains(type),
      PrivateMediaPurpose.socialVoice => const {
        'audio/mp4',
        'audio/aac',
        'audio/m4a',
        'audio/x-m4a',
      }.contains(type),
      PrivateMediaPurpose.deliverySignature => type == 'image/png',
      PrivateMediaPurpose.deliveryPhoto ||
      PrivateMediaPurpose.serviceCompletion => const {
        'image/jpeg',
        'image/png',
      }.contains(type),
      _ => const {'image/jpeg', 'image/png', 'image/webp'}.contains(type),
    };
