import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'social.dart';
import 'social_avatar.dart';

final class SocialOwnerProfile {
  const SocialOwnerProfile({required this.profile, required this.revision});
  factory SocialOwnerProfile.fromJson(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('Invalid owned profile.');
    }
    final revision = value['revision'];
    final profile = SocialProfile.fromJson(value);
    if (revision is! int ||
        revision < 1 ||
        profile.relationship != 'SELF' ||
        !profile.allowedActions.contains('EDIT') ||
        !profile.allowedActions.contains('PRIVACY')) {
      throw const FormatException('Invalid owned profile authority.');
    }
    return SocialOwnerProfile(profile: profile, revision: revision);
  }
  final SocialProfile profile;
  final int revision;
}

abstract interface class SocialOwnerProfileProvider {
  SocialOwnerProfileRemote get socialOwnerProfile;
}

abstract interface class SocialOwnerProfileRemote {
  Future<SocialOwnerProfile> current();
  Future<SocialOwnerProfile> save(
    SocialOwnerProfile current, {
    required String displayName,
    required String bio,
    required bool isPrivate,
    required String key,
    String? avatarAssetId,
  });
}

final class SocialOwnerProfileApi
    implements SocialOwnerProfileRemote, SocialAvatarReaderProvider {
  const SocialOwnerProfileApi(this.client);
  final ApiClient client;
  @override
  SocialAvatarReader get socialAvatars => SocialAvatarApi(client);
  @override
  Future<SocialOwnerProfile> current() async => (await client.send(
    ApiRequest.get(
      operation: 'social.owner_profile',
      path: '/v1/social/me/profile',
    ),
    SocialOwnerProfile.fromJson,
  )).value;
  @override
  Future<SocialOwnerProfile> save(
    SocialOwnerProfile current, {
    required String displayName,
    required String bio,
    required bool isPrivate,
    required String key,
    String? avatarAssetId,
  }) async {
    final value = (await client.send(
      ApiRequest.command(
        operation: 'social.update_owner_profile',
        method: 'POST',
        path: '/v1/social/me/profile',
        headers: {'If-Match': '"${current.revision}"'},
        idempotencyKey: key,
        body: {
          'display_name': displayName.trim(),
          'bio': bio.trim(),
          'private': isPrivate,
          'avatar_asset_id': ?avatarAssetId,
        },
      ),
      SocialOwnerProfile.fromJson,
    )).value;
    if (value.profile.id != current.profile.id ||
        value.revision <= current.revision) {
      throw const FormatException('Profile update context mismatch.');
    }
    return value;
  }
}
