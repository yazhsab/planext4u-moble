import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'onboarding_documents.dart';

final class SocialAvatarPresentation {
  const SocialAvatarPresentation({
    required this.assetId,
    required this.url,
    required this.expiresAt,
    required this.width,
    required this.height,
  });
  final String assetId;
  final Uri url;
  final DateTime expiresAt;
  final int width, height;
  factory SocialAvatarPresentation.fromJson(
    Object? value, {
    required String expectedAssetId,
    DateTime? now,
  }) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('Invalid profile photo.');
    }
    final url = Uri.tryParse(value['url'] as String? ?? '');
    final expiry = DateTime.tryParse(value['expires_at'] as String? ?? '');
    final clock = now ?? DateTime.now().toUtc();
    final width = value['width'], height = value['height'];
    if (value['asset_id'] != expectedAssetId ||
        url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        expiry == null ||
        !expiry.isAfter(clock) ||
        expiry.isAfter(clock.add(const Duration(seconds: 60))) ||
        !const {'image/jpeg', 'image/png'}.contains(value['content_type']) ||
        width is! int ||
        height is! int ||
        width < 1 ||
        height < 1 ||
        width > 4096 ||
        height > 4096) {
      throw const FormatException(
        'Profile photo access expired or is invalid.',
      );
    }
    return SocialAvatarPresentation(
      assetId: expectedAssetId,
      url: url,
      expiresAt: expiry,
      width: width,
      height: height,
    );
  }
}

abstract interface class SocialAvatarReader {
  Future<SocialAvatarPresentation> resolve(String profileId, String assetId);
}

abstract interface class SocialAvatarReaderProvider {
  SocialAvatarReader get socialAvatars;
}

final class SocialAvatarApi implements SocialAvatarReader {
  const SocialAvatarApi(this.client);
  final ApiClient client;
  @override
  bool operator ==(Object other) =>
      other is SocialAvatarApi && identical(other.client, client);
  @override
  int get hashCode => identityHashCode(client);
  @override
  Future<SocialAvatarPresentation> resolve(
    String profileId,
    String assetId,
  ) async => (await client.send(
    ApiRequest.command(
      operation: 'social.resolve_avatar',
      method: 'POST',
      path:
          '/v1/social/profiles/${Uri.encodeComponent(profileId)}/avatar:resolve',
      body: {'asset_id': assetId},
    ),
    (value) =>
        SocialAvatarPresentation.fromJson(value, expectedAssetId: assetId),
  )).value;
}

final class SocialAvatarCapture {
  const SocialAvatarCapture({
    required this.bytes,
    required this.contentType,
    required this.width,
    required this.height,
  });
  final Uint8List bytes;
  final String contentType;
  final int width, height;
}

final class SocialAvatarSelection {
  const SocialAvatarSelection({required this.assetId, this.preview});
  final String assetId;
  final Uint8List? preview;
}

abstract interface class SocialAvatarCaptureSource {
  Future<SocialAvatarCapture?> capture();
}

abstract interface class SocialAvatarUploader {
  Future<SocialAvatarSelection?> captureAndUpload();
  Future<SocialAvatarSelection?> resumePending();
  Future<void> acknowledge(String assetId);
  Future<void> discardPending();
  Future<void> dispose();
}

final class SocialAvatarUploadScope extends InheritedWidget {
  const SocialAvatarUploadScope({
    required this.uploader,
    required super.child,
    super.key,
  });
  final SocialAvatarUploader uploader;
  static SocialAvatarUploader? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<SocialAvatarUploadScope>()
      ?.uploader;
  @override
  bool updateShouldNotify(SocialAvatarUploadScope oldWidget) =>
      uploader != oldWidget.uploader;
}

final class ApiSocialAvatarUploader implements SocialAvatarUploader {
  ApiSocialAvatarUploader({
    required this.uploads,
    required this.captureSource,
    required this.pendingAvatars,
  });
  final PrivateMediaUploads uploads;
  final SocialAvatarCaptureSource captureSource;
  final OnboardingDocumentStore pendingAvatars;
  bool _closed = false, _busy = false;
  Future<void> _tail = Future<void>.value();
  void _check() {
    if (_closed || uploads.isClosed) {
      throw const TransportCancelledException();
    }
  }

  Future<void> _record(String? id) {
    return _updatePending((current) {
      if (id == null) {
        current.remove('avatar');
      } else {
        current['avatar'] = id;
      }
    });
  }

  Future<void> _updatePending(void Function(Map<String, String>) update) {
    final operation = _tail.then((_) async {
      _check();
      final current = await pendingAvatars.read();
      _check();
      update(current);
      await pendingAvatars.write(current);
      _check();
    });
    _tail = operation.catchError((Object _) {});
    return operation;
  }

  @override
  Future<SocialAvatarSelection?> captureAndUpload() async {
    _check();
    if (_busy) {
      throw StateError('A profile photo is already being prepared.');
    }
    _busy = true;
    try {
      final captured = await captureSource.capture();
      _check();
      if (captured == null) return null;
      if (captured.bytes.isEmpty ||
          captured.bytes.length > 5 << 20 ||
          !const {'image/jpeg', 'image/png'}.contains(captured.contentType) ||
          captured.width < 1 ||
          captured.height < 1 ||
          captured.width > 4096 ||
          captured.height > 4096) {
        throw const FormatException(
          'Choose a valid profile photo smaller than 5 MB.',
        );
      }
      final previous = (await pendingAvatars.read())['avatar'];
      _check();
      if (previous != null) uploads.discardPendingReference(previous);
      await _record(null);
      final id = await uploads.upload(
        purpose: PrivateMediaPurpose.avatar,
        bytes: captured.bytes,
        contentType: captured.contentType,
        onUploaded: _record,
      );
      _check();
      await _record(id);
      return SocialAvatarSelection(
        assetId: id,
        preview: Uint8List.fromList(captured.bytes),
      );
    } finally {
      _busy = false;
    }
  }

  @override
  Future<SocialAvatarSelection?> resumePending() async {
    _check();
    if (_busy) return null;
    _busy = true;
    try {
      final id = (await pendingAvatars.read())['avatar'];
      _check();
      if (id == null) return null;
      try {
        final ready = await uploads.resumePrivateMedia(
          id,
          PrivateMediaPurpose.avatar,
        );
        _check();
        return SocialAvatarSelection(assetId: ready);
      } on PrivateMediaUnavailable {
        await _record(null);
        return null;
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Future<void> acknowledge(String assetId) async {
    await _updatePending((current) {
      if (current['avatar'] == assetId) current.remove('avatar');
    });
  }

  @override
  Future<void> discardPending() async {
    _check();
    final id = (await pendingAvatars.read())['avatar'];
    _check();
    if (id != null) uploads.discardPendingReference(id);
    await _record(null);
  }

  @override
  Future<void> dispose() async {
    _closed = true;
    await _tail;
  }
}
