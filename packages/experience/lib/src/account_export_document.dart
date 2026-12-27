import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'profile_occupation.dart';

/// A portable copy of the explicitly supported identity export fields. Unknown
/// server fields (including any accidentally added credential) are not copied.
final class AccountExportDocument {
  AccountExportDocument._(this.json, this.fileName, this.excluded);

  factory AccountExportDocument.fromJson(Map<String, Object?> source) {
    final version = source['schema_version'];
    if (version is! int || version < 1 || version > 10) {
      throw const FormatException('Unsupported account export version.');
    }
    final generatedAt = DateTime.parse(
      source['generated_at']! as String,
    ).toUtc();
    final stamp = generatedAt
        .toIso8601String()
        .split('.')
        .first
        .replaceAll('-', '')
        .replaceAll(':', '');
    final coverage = _object(source['coverage']);
    final included = _strings(coverage['included']);
    final excluded = _strings(coverage['excluded']);
    final portable = _project(source, {
      'schema_version',
      'generated_at',
      'identity_id',
      'tenant_id',
      'country',
    });
    portable['roles'] = _strings(source['roles']);
    portable['coverage'] = {'included': included, 'excluded': excluded};
    portable['profile'] = _project(_object(source['profile']), {
      'display_name',
      'email',
      'phone',
      'locale',
      'time_zone',
      'version',
      'updated_at',
    });
    portable['sessions'] = _records(source['sessions'], {
      'id',
      'device_reference',
      'country',
      'authenticated_at',
      'last_seen_at',
      'expires_at',
      'revoked_at',
      'current',
    });
    const consentFields = {
      'evidence_id',
      'purpose',
      'granted',
      'policy_version',
      'recorded_at',
      'version',
    };
    portable['consents'] = _records(source['consents'], consentFields);
    portable['consent_history'] = _records(source['consent_history'], {
      ...consentFields,
      'country',
    });
    if (version >= 2) {
      final snapshots = _records(source['contact_snapshots'], {
        'country',
        'revision',
        'contact_count',
        'policy_version',
        'expires_at',
      });
      for (final snapshot in snapshots) {
        final country = snapshot['country'];
        final revision = snapshot['revision'];
        final count = snapshot['contact_count'];
        final policy = snapshot['policy_version'];
        final expiry = snapshot['expires_at'];
        if (country is! String ||
            !RegExp(r'^[A-Z]{2}$').hasMatch(country) ||
            revision is! int ||
            revision < 1 ||
            count is! int ||
            count < 0 ||
            count > 10000 ||
            (policy != null && (policy is! String || policy.length > 64)) ||
            (expiry != null &&
                (expiry is! String || DateTime.tryParse(expiry) == null))) {
          throw const FormatException('Invalid contact snapshot metadata.');
        }
      }
      portable['contact_snapshots'] = snapshots;
    }
    if (version >= 3) {
      final history = _records(source['deletion_history'], {
        'id',
        'status',
        'reason',
        'requested_at',
        'effective_at',
      });
      for (final request in history) {
        final id = request['id'];
        final status = request['status'];
        final reason = request['reason'];
        final requestedAt = request['requested_at'];
        final effectiveAt = request['effective_at'];
        final requested = requestedAt is String
            ? DateTime.tryParse(requestedAt)
            : null;
        final effective = effectiveAt is String
            ? DateTime.tryParse(effectiveAt)
            : null;
        if (id is! String ||
            !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(id) ||
            status is! String ||
            !{'SCHEDULED', 'CANCELLED', 'COMPLETED'}.contains(status) ||
            reason is! String ||
            reason.runes.length > 500 ||
            requested == null ||
            effective == null ||
            effective.isBefore(requested)) {
          throw const FormatException('Invalid deletion request history.');
        }
      }
      portable['deletion_history'] = history;
      if (source.containsKey('occupation_references')) {
        final rows = source['occupation_references'];
        if (rows is! List || rows.length > 10000) {
          throw const FormatException('Invalid occupation export.');
        }
        final selections = rows
            .map(ProfileOccupationSelection.fromJson)
            .toList(growable: false);
        if (selections.map((item) => item.country).toSet().length !=
            selections.length) {
          throw const FormatException('Duplicate occupation export.');
        }
        portable['occupation_references'] = selections
            .map((item) => item.toJson())
            .toList(growable: false);
      }
    }
    if (version >= 4) {
      final vendor = _records(source['vendor_applications'], {
        'country',
        'revision',
        'status',
        'business_name',
        'business_type',
        'contact_name',
        'created_at',
        'updated_at',
      });
      for (final application in vendor) {
        _validateParticipantRecord(application, {
          'business_name',
          'business_type',
          'contact_name',
        });
      }
      portable['vendor_applications'] = vendor;
      final rider = _records(source['rider_profiles'], {
        'country',
        'revision',
        'status',
        'full_name',
        'vehicle_type',
        'vehicle_number',
        'created_at',
        'updated_at',
      });
      final sourceRiders = source['rider_profiles']! as List;
      for (var i = 0; i < rider.length; i++) {
        final profile = rider[i];
        _validateParticipantRecord(profile, {
          'full_name',
          'vehicle_type',
          'vehicle_number',
        });
        final zones = _object(sourceRiders[i])['zones'];
        if (zones is! List ||
            zones.length > 20 ||
            zones.any(
              (zone) =>
                  zone is! String ||
                  !RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(zone),
            ) ||
            zones.toSet().length != zones.length) {
          throw const FormatException('Invalid rider service zones.');
        }
        profile['zones'] = List<String>.unmodifiable(zones.cast<String>());
      }
      portable['rider_profiles'] = rider;
    }
    if (version >= 5) {
      final addresses = _records(source['customer_addresses'], {
        'id',
        'country',
        'label',
        'line1',
        'line2',
        'postal_code',
        'locality',
        'latitude',
        'longitude',
        'serviceable',
        'default',
        'active',
        'revision',
        'geography_area_id',
        'created_at',
        'updated_at',
      });
      final seen = <String>{};
      for (final address in addresses) {
        final id = address['id'];
        final country = address['country'];
        final revision = address['revision'];
        final created = address['created_at'];
        final updated = address['updated_at'];
        final latitude = address['latitude'];
        final longitude = address['longitude'];
        final area = address['geography_area_id'];
        final createdAt = created is String ? DateTime.tryParse(created) : null;
        final updatedAt = updated is String ? DateTime.tryParse(updated) : null;
        if (id is! String ||
            !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id) ||
            !seen.add(id) ||
            country is! String ||
            !RegExp(r'^[A-Z]{2}$').hasMatch(country) ||
            revision is! int ||
            revision < 1 ||
            address['serviceable'] is! bool ||
            address['default'] is! bool ||
            address['active'] is! bool ||
            !_addressText(address['label'], 1, 60) ||
            !_addressText(address['line1'], 3, 240) ||
            !_addressText(address['line2'], 0, 240) ||
            !_addressText(address['postal_code'], 3, 12) ||
            !_addressText(address['locality'], 2, 100) ||
            (latitude != null &&
                (latitude is! num ||
                    !latitude.isFinite ||
                    latitude < -90 ||
                    latitude > 90)) ||
            (longitude != null &&
                (longitude is! num ||
                    !longitude.isFinite ||
                    longitude < -180 ||
                    longitude > 180)) ||
            (area != null &&
                (area is! String ||
                    !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(area))) ||
            createdAt == null ||
            updatedAt == null ||
            updatedAt.isBefore(createdAt)) {
          throw const FormatException('Invalid saved address export.');
        }
      }
      portable['customer_addresses'] = addresses;
    }
    if (version >= 6) {
      final sourcePosts = source['social_posts'];
      if (sourcePosts is! List || sourcePosts.length > 10000) {
        throw const FormatException('Invalid authored post export.');
      }
      final posts = <Map<String, Object?>>[];
      final seen = <String>{};
      for (final raw in sourcePosts) {
        final post = _object(raw);
        final id = post['id'];
        final country = post['country'];
        final revision = post['revision'];
        final body = post['body'];
        final status = post['status'];
        final hashtags = post['hashtags'];
        final created = post['created_at'];
        final updated = post['updated_at'];
        final createdAt = created is String ? DateTime.tryParse(created) : null;
        final updatedAt = updated is String ? DateTime.tryParse(updated) : null;
        if (id is! String ||
            !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id) ||
            !seen.add(id) ||
            country is! String ||
            !RegExp(r'^[A-Z]{2}$').hasMatch(country) ||
            revision is! int ||
            revision < 1 ||
            body is! String ||
            body.runes.length > 5000 ||
            status is! String ||
            !{'PUBLISHED', 'PENDING_REVIEW', 'REMOVED'}.contains(status) ||
            hashtags is! List ||
            hashtags.length > 100 ||
            hashtags.any((tag) => tag is! String || tag.runes.length > 128) ||
            createdAt == null ||
            updatedAt == null ||
            updatedAt.isBefore(createdAt)) {
          throw const FormatException('Invalid authored post export.');
        }
        posts.add({
          ..._project(post, {
            'id',
            'country',
            'revision',
            'body',
            'status',
            'created_at',
            'updated_at',
          }),
          'hashtags': List<String>.unmodifiable(hashtags.cast<String>()),
        });
      }
      portable['social_posts'] = posts;
    }
    if (version >= 7) {
      final profiles = source['social_profiles'];
      if (profiles is! List || profiles.length > 1) {
        throw const FormatException('Invalid own social profile export.');
      }
      final portableProfiles = <Map<String, Object?>>[];
      for (final raw in profiles) {
        final profile = _object(raw);
        final country = profile['country'];
        final handle = profile['handle'];
        final name = profile['display_name'];
        final bio = profile['bio'];
        final created = profile['created_at'];
        final updated = profile['updated_at'];
        final createdAt = created is String ? DateTime.tryParse(created) : null;
        final updatedAt = updated is String ? DateTime.tryParse(updated) : null;
        if (country is! String ||
            !RegExp(r'^[A-Z]{2}$').hasMatch(country) ||
            handle is! String ||
            !RegExp(r'^[a-z0-9_]{3,30}$').hasMatch(handle) ||
            name is! String ||
            name.runes.length < 2 ||
            name.runes.length > 200 ||
            bio is! String ||
            bio.runes.length > 5000 ||
            profile['private'] is! bool ||
            profile['verified'] is! bool ||
            createdAt == null ||
            updatedAt == null ||
            updatedAt.isBefore(createdAt)) {
          throw const FormatException('Invalid own social profile export.');
        }
        portableProfiles.add(
          _project(profile, {
            'country',
            'handle',
            'display_name',
            'bio',
            'private',
            'verified',
            'created_at',
            'updated_at',
          }),
        );
      }
      portable['social_profiles'] = portableProfiles;
    }
    if (version >= 8) {
      final sourceComments = source['social_comments'];
      if (sourceComments is! List || sourceComments.length > 10000) {
        throw const FormatException('Invalid authored comment export.');
      }
      final comments = <Map<String, Object?>>[];
      final seen = <String>{};
      for (final raw in sourceComments) {
        final comment = _object(raw);
        final id = comment['id'];
        final country = comment['country'];
        final body = comment['body'];
        final status = comment['status'];
        final created = comment['created_at'];
        if (id is! String ||
            !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id) ||
            !seen.add(id) ||
            country is! String ||
            !RegExp(r'^[A-Z]{2}$').hasMatch(country) ||
            body is! String ||
            body.runes.isEmpty ||
            body.runes.length > 1000 ||
            status is! String ||
            !{'PUBLISHED', 'REMOVED'}.contains(status) ||
            created is! String ||
            DateTime.tryParse(created) == null) {
          throw const FormatException('Invalid authored comment export.');
        }
        comments.add(
          _project(comment, {'id', 'country', 'body', 'status', 'created_at'}),
        );
      }
      portable['social_comments'] = comments;
    }
    if (version >= 9) {
      final sourceMessages = source['social_sent_messages'];
      if (sourceMessages is! List || sourceMessages.length > 10000) {
        throw const FormatException('Invalid sent message export.');
      }
      final messages = <Map<String, Object?>>[];
      final seenMessages = <String>{};
      for (final raw in sourceMessages) {
        final message = _object(raw);
        final id = message['id'];
        final country = message['country'];
        final body = message['body'];
        final status = message['status'];
        final created = message['created_at'];
        if (id is! String ||
            !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id) ||
            !seenMessages.add(id) ||
            country is! String ||
            !RegExp(r'^[A-Z]{2}$').hasMatch(country) ||
            body is! String ||
            body.runes.length > 4000 ||
            status is! String ||
            !{'DELIVERED', 'READ', 'REMOVED'}.contains(status) ||
            created is! String ||
            DateTime.tryParse(created) == null) {
          throw const FormatException('Invalid sent message export.');
        }
        messages.add(
          _project(message, {'id', 'country', 'body', 'status', 'created_at'}),
        );
      }
      portable['social_sent_messages'] = messages;

      final sourceCaptions = source['social_ephemeral_captions'];
      if (sourceCaptions is! List || sourceCaptions.length > 10000) {
        throw const FormatException('Invalid story/reel caption export.');
      }
      final captions = <Map<String, Object?>>[];
      final seenCaptions = <String>{};
      for (final raw in sourceCaptions) {
        final caption = _object(raw);
        final id = caption['id'];
        final country = caption['country'];
        final kind = caption['kind'];
        final body = caption['caption'];
        final status = caption['status'];
        final expires = caption['expires_at'];
        final created = caption['created_at'];
        if (id is! String ||
            !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id) ||
            !seenCaptions.add(id) ||
            country is! String ||
            !RegExp(r'^[A-Z]{2}$').hasMatch(country) ||
            kind is! String ||
            !{'STORY', 'REEL'}.contains(kind) ||
            body is! String ||
            body.runes.length > 1000 ||
            status is! String ||
            !{'PUBLISHED', 'EXPIRED', 'TOMBSTONED'}.contains(status) ||
            caption['highlighted'] is! bool ||
            expires is! String ||
            DateTime.tryParse(expires) == null ||
            created is! String ||
            DateTime.tryParse(created) == null) {
          throw const FormatException('Invalid story/reel caption export.');
        }
        captions.add(
          _project(caption, {
            'id',
            'country',
            'kind',
            'caption',
            'status',
            'highlighted',
            'expires_at',
            'created_at',
          }),
        );
      }
      portable['social_ephemeral_captions'] = captions;
    }
    if (version >= 10) {
      final sourceCollections = source['social_collections'];
      if (sourceCollections is! List || sourceCollections.length > 10000) {
        throw const FormatException('Invalid social collection export.');
      }
      final collections = <Map<String, Object?>>[];
      final seen = <String>{};
      for (final raw in sourceCollections) {
        final collection = _object(raw);
        final id = collection['id'];
        final country = collection['country'];
        final name = collection['name'];
        final created = collection['created_at'];
        final updated = collection['updated_at'];
        final createdAt = created is String ? DateTime.tryParse(created) : null;
        final updatedAt = updated is String ? DateTime.tryParse(updated) : null;
        if (id is! String ||
            !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id) ||
            !seen.add(id) ||
            country is! String ||
            !RegExp(r'^[A-Z]{2}$').hasMatch(country) ||
            name is! String ||
            name.runes.length < 2 ||
            name.runes.length > 80 ||
            createdAt == null ||
            updatedAt == null ||
            updatedAt.isBefore(createdAt)) {
          throw const FormatException('Invalid social collection export.');
        }
        collections.add(
          _project(collection, {
            'id',
            'country',
            'name',
            'created_at',
            'updated_at',
          }),
        );
      }
      portable['social_collections'] = collections;
    }
    final encoded = jsonEncode(portable);
    if (utf8.encode(encoded).length > 4 * 1024 * 1024) {
      throw const FormatException('The account export is too large.');
    }
    return AccountExportDocument._(
      encoded,
      'planext4u-account-${stamp}Z.json',
      List.unmodifiable(excluded),
    );
  }

  final String json;
  final String fileName;
  final List<String> excluded;
  Uint8List get bytes => Uint8List.fromList(utf8.encode(json));

  static Map<String, Object?> _object(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('Invalid account export object.');
    }
    return value;
  }

  static List<String> _strings(Object? value) {
    if (value is! List || value.any((item) => item is! String)) {
      throw const FormatException('Invalid account export list.');
    }
    return value.cast<String>();
  }

  static bool _addressText(Object? value, int min, int max) =>
      value is String &&
      value.runes.length >= min &&
      value.runes.length <= max &&
      !value.runes.any((code) => code < 32 || code == 127);

  static List<Map<String, Object?>> _records(
    Object? value,
    Set<String> fields,
  ) {
    if (value is! List || value.length > 10000) {
      throw const FormatException('Invalid account export records.');
    }
    return value.map((item) => _project(_object(item), fields)).toList();
  }

  static Map<String, Object?> _project(
    Map<String, Object?> source,
    Set<String> fields,
  ) {
    final result = <String, Object?>{};
    for (final key in fields) {
      if (!source.containsKey(key)) continue;
      final value = source[key];
      if (value != null &&
          value is! String &&
          value is! num &&
          value is! bool) {
        throw const FormatException('Invalid account export field.');
      }
      result[key] = value;
    }
    return result;
  }

  static void _validateParticipantRecord(
    Map<String, Object?> row,
    Set<String> detailFields,
  ) {
    final country = row['country'];
    final revision = row['revision'];
    final status = row['status'];
    final created = row['created_at'];
    final updated = row['updated_at'];
    final createdAt = created is String ? DateTime.tryParse(created) : null;
    final updatedAt = updated is String ? DateTime.tryParse(updated) : null;
    if (country is! String ||
        !RegExp(r'^[A-Z]{2}$').hasMatch(country) ||
        revision is! int ||
        revision < 1 ||
        status is! String ||
        !RegExp(r'^[A-Z_]{1,64}$').hasMatch(status) ||
        createdAt == null ||
        updatedAt == null ||
        updatedAt.isBefore(createdAt) ||
        detailFields.any((field) {
          final value = row[field];
          return value is! String || value.isEmpty || value.runes.length > 120;
        })) {
      throw const FormatException('Invalid participant export record.');
    }
  }
}
