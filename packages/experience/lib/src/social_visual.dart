import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'social_creator.dart';

abstract interface class SocialVisualRemote {
  Future<SocialVisualPresentation> resolvePostVisual(
    String postId,
    String assetId,
  );
  Future<SocialVisualPresentation> resolveEphemeralVisual(
    String contentId,
    String assetId,
  );
}

abstract interface class SocialVisualProvider {
  SocialVisualRemote get visualMedia;
}

final class SocialVisualPresentation {
  const SocialVisualPresentation({
    required this.assetId,
    required this.url,
    required this.contentType,
    required this.expiresAt,
    required this.width,
    required this.height,
    this.durationMs = 0,
  });

  factory SocialVisualPresentation.fromJson(Object? input, String assetId) {
    if (input is! Map<String, Object?>) {
      throw const FormatException('Private media is unavailable.');
    }
    final rawUrl = input['url'];
    final url = rawUrl is String ? Uri.tryParse(rawUrl) : null;
    final type = input['content_type'];
    final expiry = input['expires_at'];
    final width = input['width'], height = input['height'];
    final duration = input['duration_ms'] ?? 0;
    if (input['asset_id'] != assetId ||
        url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.fragment.isNotEmpty ||
        !const {'image/jpeg', 'image/png', 'video/mp4'}.contains(type) ||
        expiry is! String ||
        DateTime.tryParse(expiry) == null ||
        width is! int ||
        height is! int ||
        width < 1 ||
        height < 1 ||
        width > 4096 ||
        height > 4096 ||
        width * height > 20000000 ||
        duration is! int ||
        (type == 'video/mp4'
            ? duration < 1 || duration > 120000
            : duration != 0)) {
      throw const FormatException('Private media safety metadata is invalid.');
    }
    return SocialVisualPresentation(
      assetId: assetId,
      url: url,
      contentType: type! as String,
      expiresAt: DateTime.parse(expiry).toUtc(),
      width: width,
      height: height,
      durationMs: duration,
    );
  }
  final String assetId, contentType;
  final Uri url;
  final DateTime expiresAt;
  final int width, height, durationMs;
  bool get isVideo => contentType == 'video/mp4';
  bool usableAt(DateTime now) =>
      expiresAt.isAfter(now) &&
      expiresAt.difference(now) <= const Duration(seconds: 60);
}

final class SocialVisualApi
    implements SocialVisualRemote, SocialTelemetryProvider {
  const SocialVisualApi(this._client);
  final ApiClient _client;
  @override
  SocialQualifiedViewRemote get socialTelemetry => SocialCreatorApi(_client);
  @override
  Future<SocialVisualPresentation> resolvePostVisual(
    String postId,
    String assetId,
  ) => _resolve(
    '/v1/social/posts/${Uri.encodeComponent(postId)}/media/${Uri.encodeComponent(assetId)}/resolve',
    assetId,
  );
  @override
  Future<SocialVisualPresentation> resolveEphemeralVisual(
    String contentId,
    String assetId,
  ) => _resolve(
    '/v1/social/ephemeral/${Uri.encodeComponent(contentId)}/media/resolve',
    assetId,
  );
  Future<SocialVisualPresentation> _resolve(
    String path,
    String assetId,
  ) async => (await _client.send(
    ApiRequest(
      operation: 'social.resolve_visual',
      method: 'POST',
      path: path,
      body: const <String, Object?>{},
    ),
    (input) => SocialVisualPresentation.fromJson(input, assetId),
  )).value;
}

SocialVisualRemote scopedSocialVisualRemote(
  SocialVisualRemote remote,
  bool Function() active,
) => remote is SocialTelemetryProvider
    ? _ScopedSocialVisual(
        remote,
        (remote as SocialTelemetryProvider).socialTelemetry,
        active,
      )
    : remote;

final class _ScopedSocialVisual
    implements SocialVisualRemote, SocialTelemetryProvider {
  _ScopedSocialVisual(
    this.remote,
    SocialQualifiedViewRemote telemetry,
    this.active,
  ) : socialTelemetry = _ScopedViewTelemetry(telemetry, active);
  final SocialVisualRemote remote;
  final bool Function() active;
  @override
  final SocialQualifiedViewRemote socialTelemetry;
  void check() {
    if (!active()) {
      throw const ApiAuthenticationFailure(
        code: 'SOCIAL_SESSION_CHANGED',
        message: 'Sign in again to open this content.',
        correlationId: 'social-session',
      );
    }
  }

  @override
  Future<SocialVisualPresentation> resolvePostVisual(
    String postId,
    String assetId,
  ) async {
    check();
    final result = await remote.resolvePostVisual(postId, assetId);
    check();
    return result;
  }

  @override
  Future<SocialVisualPresentation> resolveEphemeralVisual(
    String contentId,
    String assetId,
  ) async {
    check();
    final result = await remote.resolveEphemeralVisual(contentId, assetId);
    check();
    return result;
  }
}

final class _ScopedViewTelemetry implements SocialQualifiedViewRemote {
  _ScopedViewTelemetry(this.remote, this.active);
  final SocialQualifiedViewRemote remote;
  final bool Function() active;
  void check() {
    if (!active()) {
      throw const ApiAuthenticationFailure(
        code: 'VIEW_SESSION_CHANGED',
        message: 'Sign in again to continue.',
        correlationId: 'view-session',
      );
    }
  }

  @override
  Future<SocialQualifiedViewSession> startView(
    String kind,
    String id,
    String key,
  ) async {
    check();
    final result = await remote.startView(kind, id, key);
    check();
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
    check();
    final result = await remote.pulseView(
      session,
      key: key,
      foreground: foreground,
      playing: playing,
      positionMs: positionMs,
    );
    check();
    return result;
  }
}
