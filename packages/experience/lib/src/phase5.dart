import 'dart:convert';
import 'dart:math' as math;
import 'social_library.dart';
import 'social_recipients.dart';
import 'registration_rewards.dart';
import 'social_visual.dart';
import 'classified_discovery.dart';
import 'classified_business.dart';
export 'classified_discovery.dart';

import 'package:flutter/foundation.dart';
import 'voice_playback.dart';
import 'social_rtc.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

enum Phase5Status { idle, loading, ready, submitting, failure }

enum EmergencyRequestNotice {
  sent,
  sharingStopped,
  requestUnconfirmed,
  sharingUnconfirmed,
}

bool isEmergencyDescriptionValid(String value) {
  final size = utf8.encode(value.trim()).length;
  return size >= 5 && size <= 2000;
}

enum CommunityMediaKind {
  storyImage,
  reelVideo,
  classifiedImage,
  homeImage,
  voiceNote,
}

enum CommunityCaptureIssue {
  permissionDenied,
  unavailable,
  invalidEvidence,
  recordingConflict,
}

final class CommunityCaptureException implements Exception {
  const CommunityCaptureException(this.issue, this.message);

  final CommunityCaptureIssue issue;
  final String message;

  @override
  String toString() => message;
}

final class CommunityBinaryMedia {
  const CommunityBinaryMedia({
    required this.bytes,
    required this.contentType,
    this.duration,
  });

  final Uint8List bytes;
  final String contentType;
  final Duration? duration;
}

/// Device image/video capture boundary. Returning `null` means the customer
/// cancelled the platform capture flow.
abstract interface class CommunityVisualCaptureSource {
  Future<CommunityBinaryMedia?> capture(CommunityMediaKind kind);
}

/// Stateful microphone boundary used by the conversation recording controls.
abstract interface class CommunityVoiceCaptureSource {
  Future<void> start();
  Future<CommunityBinaryMedia?> stop();
  Future<void> cancel();
  Future<void> dispose();
}

/// Private upload/moderation boundary. Implementations return only an opaque
/// server-owned asset reference; upload URLs and raw bytes are never persisted
/// by the experience package.
abstract interface class CommunityMediaUploader {
  Future<String> upload({
    required CommunityMediaKind kind,
    required CommunityBinaryMedia media,
  });
}

abstract interface class ResumableCommunityMediaUploader {
  Future<String?> resumePending(CommunityMediaKind kind);
}

final class CommunityMediaCoordinator {
  CommunityMediaCoordinator({
    required CommunityVisualCaptureSource visualSource,
    required CommunityVoiceCaptureSource voiceSource,
    required CommunityMediaUploader uploader,
  }) : _visualSource = visualSource,
       _voiceSource = voiceSource,
       _uploader = uploader;

  static const int maxImageBytes = 15 * 1024 * 1024;
  static const int maxVideoBytes = 100 * 1024 * 1024;
  static const int maxVoiceBytes = 10 * 1024 * 1024;
  static const Duration maxReelDuration = Duration(seconds: 60);
  static const Duration maxVoiceDuration = Duration(seconds: 60);

  final CommunityVisualCaptureSource _visualSource;
  final CommunityVoiceCaptureSource _voiceSource;
  final CommunityMediaUploader _uploader;
  bool _voiceActive = false;
  bool _voiceStarting = false, _disposed = false;
  int _voiceEpoch = 0;

  bool get voiceActive => _voiceActive;

  Future<String?> captureAndUpload(CommunityMediaKind kind) async {
    if (kind == CommunityMediaKind.voiceNote) {
      throw const CommunityCaptureException(
        CommunityCaptureIssue.invalidEvidence,
        'Voice notes require an explicit recording session.',
      );
    }
    final uploader = _uploader;
    if (uploader is ResumableCommunityMediaUploader) {
      final pending = await (uploader as ResumableCommunityMediaUploader)
          .resumePending(kind);
      if (pending != null) return pending;
    }
    final media = await _visualSource.capture(kind);
    if (media == null) return null;
    _validate(kind, media);
    return _upload(kind, media);
  }

  Future<void> startVoice() async {
    if (_voiceActive || _voiceStarting || _disposed) {
      throw const CommunityCaptureException(
        CommunityCaptureIssue.recordingConflict,
        'A voice recording is already active.',
      );
    }
    final epoch = ++_voiceEpoch;
    _voiceStarting = true;
    try {
      await _voiceSource.start();
      if (epoch != _voiceEpoch || _disposed) {
        await _voiceSource.cancel();
        throw const CommunityCaptureException(
          CommunityCaptureIssue.recordingConflict,
          'Voice recording was cancelled.',
        );
      }
      _voiceActive = true;
    } catch (_) {
      _voiceActive = false;
      rethrow;
    } finally {
      _voiceStarting = false;
    }
  }

  Future<String?> stopVoiceAndUpload() async {
    if (!_voiceActive) {
      throw const CommunityCaptureException(
        CommunityCaptureIssue.recordingConflict,
        'No voice recording is active.',
      );
    }
    final epoch = _voiceEpoch;
    try {
      final media = await _voiceSource.stop();
      if (_disposed || epoch != _voiceEpoch) return null;
      if (media == null) return null;
      _validate(CommunityMediaKind.voiceNote, media);
      final reference = await _upload(CommunityMediaKind.voiceNote, media);
      return _disposed || epoch != _voiceEpoch ? null : reference;
    } finally {
      _voiceActive = false;
    }
  }

  Future<void> cancelVoice() async {
    ++_voiceEpoch;
    if (!_voiceActive && !_voiceStarting) return;
    try {
      await _voiceSource.cancel();
    } finally {
      _voiceActive = false;
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await cancelVoice();
    await _voiceSource.dispose();
  }

  Future<String> _upload(
    CommunityMediaKind kind,
    CommunityBinaryMedia media,
  ) async {
    final reference = (await _uploader.upload(kind: kind, media: media)).trim();
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:-]{7,159}$').hasMatch(reference)) {
      throw const CommunityCaptureException(
        CommunityCaptureIssue.invalidEvidence,
        'The media provider returned an invalid private asset reference.',
      );
    }
    return reference;
  }

  static void _validate(CommunityMediaKind kind, CommunityBinaryMedia media) {
    final ({
      int maxBytes,
      Set<String> contentTypes,
      Duration? maxDuration,
      bool durationRequired,
    })
    policy = switch (kind) {
      CommunityMediaKind.storyImage ||
      CommunityMediaKind.classifiedImage ||
      CommunityMediaKind.homeImage => (
        maxBytes: maxImageBytes,
        contentTypes: const {'image/jpeg', 'image/png', 'image/webp'},
        maxDuration: null,
        durationRequired: false,
      ),
      CommunityMediaKind.reelVideo => (
        maxBytes: maxVideoBytes,
        contentTypes: const {'video/mp4', 'video/quicktime'},
        maxDuration: maxReelDuration,
        durationRequired: false,
      ),
      CommunityMediaKind.voiceNote => (
        maxBytes: maxVoiceBytes,
        contentTypes: const {
          'audio/mp4',
          'audio/aac',
          'audio/m4a',
          'audio/x-m4a',
        },
        maxDuration: maxVoiceDuration,
        durationRequired: true,
      ),
    };
    final duration = media.duration;
    if (media.bytes.isEmpty ||
        media.bytes.length > policy.maxBytes ||
        !policy.contentTypes.contains(media.contentType) ||
        (policy.durationRequired &&
            (duration == null || duration <= Duration.zero)) ||
        (duration != null &&
            policy.maxDuration != null &&
            duration > policy.maxDuration!)) {
      throw const CommunityCaptureException(
        CommunityCaptureIssue.invalidEvidence,
        'Captured media does not satisfy the size, type or duration policy.',
      );
    }
  }
}

final class Phase5Money {
  const Phase5Money({required this.amountMinor, required this.currency});
  factory Phase5Money.fromJson(Object? value) {
    final json = _object(value, 'money');
    return Phase5Money(
      amountMinor: _int(json, 'amount_minor'),
      currency: _string(json, 'currency'),
    );
  }
  final int amountMinor;
  final String currency;
  String display() => '$currency ${(amountMinor / 100).toStringAsFixed(2)}';
}

final class SocialEphemeral {
  const SocialEphemeral({
    required this.id,
    required this.kind,
    required this.caption,
    required this.status,
    required this.highlighted,
    required this.expiresAt,
    required this.allowedActions,
    this.mediaAssetId = '',
    this.mediaJobId = '',
  });
  factory SocialEphemeral.fromJson(Object? value) {
    final json = _object(value, 'social ephemeral content');
    return SocialEphemeral(
      id: _string(json, 'id'),
      mediaAssetId: json['media_asset_id'] is String
          ? json['media_asset_id']! as String
          : '',
      mediaJobId: json['media_job_id'] is String
          ? json['media_job_id']! as String
          : '',
      kind: _string(json, 'kind'),
      caption: _string(json, 'caption', allowEmpty: true),
      status: _string(json, 'status'),
      highlighted: _bool(json, 'highlighted'),
      expiresAt: _instant(json, 'expires_at'),
      allowedActions: _strings(json, 'allowed_actions').toSet(),
    );
  }
  final String id;
  final String mediaAssetId, mediaJobId;
  final String kind;
  final String caption;
  final String status;
  final bool highlighted;
  final DateTime expiresAt;
  final Set<String> allowedActions;
}

final class SocialMediaJob {
  const SocialMediaJob({
    required this.id,
    required this.kind,
    required this.state,
    required this.scanStatus,
  });
  factory SocialMediaJob.fromJson(Object? value) {
    final json = _object(value, 'social media');
    return SocialMediaJob(
      id: _string(json, 'id'),
      kind: _string(json, 'kind'),
      state: _string(json, 'state'),
      scanStatus: _string(json, 'scan_status'),
    );
  }
  final String id;
  final String kind;
  final String state;
  final String scanStatus;
}

final class SocialConversation {
  const SocialConversation({
    required this.id,
    required this.participantIds,
    required this.status,
    required this.requestedBy,
    required this.allowedActions,
  });
  factory SocialConversation.fromJson(Object? value) {
    final json = _object(value, 'conversation');
    return SocialConversation(
      id: _string(json, 'id'),
      participantIds: _strings(json, 'participant_ids'),
      status: _string(json, 'status'),
      requestedBy: _string(json, 'requested_by'),
      allowedActions: _strings(json, 'allowed_actions').toSet(),
    );
  }
  final String id;
  final List<String> participantIds;
  final String status;
  final String requestedBy;
  final Set<String> allowedActions;
}

final class SocialMessage {
  const SocialMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.body,
    required this.voiceMediaId,
    required this.status,
    required this.createdAt,
  });
  factory SocialMessage.fromJson(Object? value) {
    final json = _object(value, 'message');
    return SocialMessage(
      id: _string(json, 'id'),
      conversationId: _string(json, 'conversation_id'),
      senderId: _string(json, 'sender_id'),
      body: _optionalString(json, 'body'),
      voiceMediaId: _optionalString(json, 'voice_media_id'),
      status: _string(json, 'status'),
      createdAt: _instant(json, 'created_at'),
    );
  }
  final String id;
  final String conversationId;
  final String senderId;
  final String body;
  final String voiceMediaId;
  final String status;
  final DateTime createdAt;
}

final class SocialCall {
  const SocialCall({
    required this.id,
    required this.conversationId,
    required this.kind,
    required this.status,
    required this.signalCount,
    required this.expiresAt,
    this.initiatorId = '',
  });
  factory SocialCall.fromJson(Object? value) {
    final json = _object(value, 'social call');
    return SocialCall(
      id: _string(json, 'id'),
      conversationId: _string(json, 'conversation_id'),
      initiatorId: json['initiator_id'] as String? ?? '',
      kind: _string(json, 'kind'),
      status: _string(json, 'status'),
      signalCount: _int(json, 'signal_count'),
      expiresAt: _instant(json, 'expires_at'),
    );
  }
  final String id, conversationId, kind, status, initiatorId;
  final int signalCount;
  final DateTime expiresAt;
}

final class HomeEstimate {
  const HomeEstimate({
    required this.version,
    required this.amount,
    required this.pricePerArea,
    this.availability = 'SYNTHETIC',
    this.source = 'SYNTHETIC_FIXTURE',
    this.confidence = '',
    this.asOf,
    this.expiresAt,
    this.sampleCount = 0,
    this.lowerBound,
    this.upperBound,
  });
  factory HomeEstimate.fromJson(Object? value) {
    final json = _object(value, 'home estimate');
    return HomeEstimate(
      version: _optionalString(json, 'version'),
      amount: json['amount'] == null
          ? null
          : Phase5Money.fromJson(json['amount']),
      pricePerArea: json['price_per_area'] == null
          ? null
          : Phase5Money.fromJson(json['price_per_area']),
      availability: _optionalString(json, 'availability').isEmpty
          ? 'SYNTHETIC'
          : _string(json, 'availability'),
      source: _optionalString(json, 'source'),
      confidence: _optionalString(json, 'confidence'),
      asOf: json['as_of'] == null ? null : _instant(json, 'as_of'),
      expiresAt: json['expires_at'] == null
          ? null
          : _instant(json, 'expires_at'),
      sampleCount: json.containsKey('sample_count')
          ? _int(json, 'sample_count')
          : 0,
      lowerBound: json['lower_bound'] == null
          ? null
          : Phase5Money.fromJson(json['lower_bound']),
      upperBound: json['upper_bound'] == null
          ? null
          : Phase5Money.fromJson(json['upper_bound']),
    );
  }
  final String version, availability, source, confidence;
  final Phase5Money? amount, pricePerArea, lowerBound, upperBound;
  final DateTime? asOf, expiresAt;
  final int sampleCount;
  bool get available {
    final now = DateTime.now().toUtc();
    final point = amount;
    final lower = lowerBound;
    final upper = upperBound;
    final observed = asOf;
    final expiry = expiresAt;
    return availability == 'AVAILABLE' &&
        source == 'MARKET_PROVIDER' &&
        version.isNotEmpty &&
        point != null &&
        lower != null &&
        upper != null &&
        lower.currency == point.currency &&
        upper.currency == point.currency &&
        lower.amountMinor > 0 &&
        lower.amountMinor <= point.amountMinor &&
        point.amountMinor <= upper.amountMinor &&
        observed != null &&
        !observed.isAfter(now.add(const Duration(minutes: 1))) &&
        !observed.isBefore(now.subtract(const Duration(hours: 24))) &&
        expiry != null &&
        expiry.isAfter(now) &&
        !expiry.isAfter(observed.add(const Duration(hours: 24))) &&
        sampleCount >= 5 &&
        const {'LOW', 'MEDIUM', 'HIGH'}.contains(confidence);
  }
}

abstract interface class MarketplaceValuationRemote {
  Future<HomeEstimate> homeEstimate(String id);
}

abstract interface class MarketplaceOwnerRemote {
  Future<HomeListing> editHome(
    HomeListing listing,
    Map<String, Object?> input,
    String key,
  );
  Future<HomeListing> withdrawHome(HomeListing listing, String key);
  Future<ClassifiedListing> editClassified(
    ClassifiedListing listing,
    Map<String, Object?> input,
    String key,
  );
  Future<ClassifiedListing> withdrawClassified(
    ClassifiedListing listing,
    String key,
  );
}

final class HomeApproximateLocation {
  const HomeApproximateLocation({
    required this.centerLatitude,
    required this.centerLongitude,
    this.precisionMeters = 8000,
  });
  factory HomeApproximateLocation.fromJson(Object? value) {
    final json = _object(value, 'approximate home location');
    final lat = _number(json, 'center_latitude'),
        lon = _number(json, 'center_longitude');
    if (!lat.isFinite ||
        !lon.isFinite ||
        lat < -90 ||
        lat > 90 ||
        lon < -180 ||
        lon > 180 ||
        _int(json, 'precision_meters') != 8000) {
      throw const FormatException('Invalid approximate home area.');
    }
    return HomeApproximateLocation(centerLatitude: lat, centerLongitude: lon);
  }
  factory HomeApproximateLocation.coarse(double latitude, double longitude) {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      throw const FormatException('Invalid map center.');
    }
    final band = math.min(3599, ((latitude + 90) * 20).floor());
    final lat = band == 0
        ? -90.0
        : band == 3599
        ? 90.0
        : (band + .5) / 20 - 90;
    final edge = math.min(90, lat.abs() + .025);
    final cells = math.max(1, (7200 * math.cos(edge * math.pi / 180)).floor());
    final width = 360 / cells;
    final lng = longitude == 180 ? -180.0 : longitude;
    final lon = (((lng + 180) / width).floor() + .5) * width - 180;
    return HomeApproximateLocation(centerLatitude: lat, centerLongitude: lon);
  }
  final double centerLatitude, centerLongitude;
  final int precisionMeters;
  double distanceKMTo(double latitude, double longitude) {
    final radians = math.pi / 180;
    final latSin = math.sin((centerLatitude - latitude) * radians / 2);
    final lonSin = math.sin((centerLongitude - longitude) * radians / 2);
    final arc =
        latSin * latSin +
        math.cos(centerLatitude * radians) *
            math.cos(latitude * radians) *
            lonSin *
            lonSin;
    return 12742 * math.asin(math.sqrt(arc.clamp(0, 1)));
  }

  Uri get mapUri =>
      Uri.https('www.openstreetmap.org', '/', {
        'mlat': centerLatitude.toStringAsFixed(5),
        'mlon': centerLongitude.toStringAsFixed(5),
      }).replace(
        fragment:
            'map=11/${centerLatitude.toStringAsFixed(5)}/${centerLongitude.toStringAsFixed(5)}',
      );
}

final class HomeDiscoveryResult {
  const HomeDiscoveryResult({
    required this.items,
    required this.area,
    required this.radiusKM,
  });
  final List<HomeListing> items;
  final HomeApproximateLocation area;
  final double radiusKM;
}

abstract interface class MarketplaceGeoRemote {
  Future<HomeDiscoveryResult> discoverHomes({
    required double centerLatitude,
    required double centerLongitude,
    required double radiusKM,
    String query = '',
    String purpose = '',
  });
}

final class HomeListing {
  const HomeListing({
    required this.id,
    required this.revision,
    required this.ownerId,
    required this.title,
    required this.propertyType,
    required this.purpose,
    required this.locality,
    required this.latitude,
    required this.longitude,
    required this.areaSqFt,
    required this.bedrooms,
    required this.price,
    required this.amenities,
    required this.status,
    required this.kycVerified,
    required this.plan,
    required this.estimate,
    required this.allowedActions,
    this.media = const [],
    this.approximateLocation,
  });
  factory HomeListing.fromJson(Object? value) {
    final json = _object(value, 'home listing');
    return HomeListing(
      id: _string(json, 'id'),
      revision: _positive(json, 'revision'),
      ownerId: _optionalString(json, 'owner_id'),
      title: _string(json, 'title'),
      propertyType: _string(json, 'property_type'),
      purpose: _string(json, 'purpose'),
      locality: _string(json, 'locality'),
      latitude: json.containsKey('latitude') ? _number(json, 'latitude') : 0,
      longitude: json.containsKey('longitude') ? _number(json, 'longitude') : 0,
      areaSqFt: _positive(json, 'area_sq_ft'),
      bedrooms: _int(json, 'bedrooms'),
      price: Phase5Money.fromJson(json['price']),
      amenities: _strings(json, 'amenities'),
      status: _optionalString(json, 'status').isEmpty
          ? 'ACTIVE'
          : _string(json, 'status'),
      kycVerified: _bool(json, 'kyc_verified'),
      plan: _string(json, 'plan'),
      estimate: HomeEstimate.fromJson(json['valuation'] ?? json['estimate']),
      allowedActions: _strings(json, 'allowed_actions').toSet(),
      media: _marketplaceMedia(json),
      approximateLocation: json['approximate_location'] == null
          ? null
          : HomeApproximateLocation.fromJson(json['approximate_location']),
    );
  }
  final HomeApproximateLocation? approximateLocation;
  final String id,
      ownerId,
      title,
      propertyType,
      purpose,
      locality,
      status,
      plan;
  final int revision, areaSqFt, bedrooms;
  final double latitude, longitude;
  final Phase5Money price;
  final List<String> amenities;
  final bool kycVerified;
  final HomeEstimate estimate;
  final Set<String> allowedActions;
  final List<MarketplaceImage> media;
}

final class ClassifiedListing {
  const ClassifiedListing({
    required this.id,
    required this.revision,
    required this.ownerId,
    required this.category,
    required this.title,
    required this.description,
    required this.price,
    required this.locality,
    required this.status,
    required this.plan,
    required this.contactMasked,
    required this.contactRevealed,
    required this.whatsAppEnabled,
    required this.expiresAt,
    required this.reportCount,
    required this.allowedActions,
    this.media = const [],
    this.registeredLocation,
    this.geographyStatus = '',
    this.job,
    this.matrimony,
    this.publisherKind = 'USER',
    this.vendorTier = '',
  });
  factory ClassifiedListing.fromJson(Object? value) {
    final json = _object(value, 'classified listing');
    return ClassifiedListing(
      id: _string(json, 'id'),
      revision: _positive(json, 'revision'),
      ownerId: _optionalString(json, 'owner_id'),
      category: _string(json, 'category'),
      title: _string(json, 'title'),
      description: _string(json, 'description'),
      price: Phase5Money.fromJson(json['price']),
      locality: _string(json, 'locality'),
      status: _optionalString(json, 'status').isEmpty
          ? 'PUBLISHED'
          : _string(json, 'status'),
      plan: _string(json, 'plan'),
      contactMasked: _string(json, 'contact_masked'),
      contactRevealed: _optionalString(json, 'contact_revealed'),
      whatsAppEnabled: _bool(json, 'whatsapp_enabled'),
      expiresAt: _instant(json, 'expires_at'),
      reportCount: json.containsKey('report_count')
          ? _int(json, 'report_count')
          : 0,
      allowedActions: _strings(json, 'allowed_actions').toSet(),
      media: _marketplaceMedia(json),
      registeredLocation: json['registered_location'] == null
          ? null
          : ClassifiedRegisteredLocation.fromJson(json['registered_location']),
      geographyStatus: _optionalString(json, 'geography_status'),
      publisherKind: _optionalString(json, 'publisher_kind').isEmpty
          ? 'USER'
          : _string(json, 'publisher_kind'),
      vendorTier: _optionalString(json, 'vendor_tier'),
      job: json['job'] == null
          ? null
          : ClassifiedJobDetails.fromJson(json['job']),
      matrimony: json['matrimony'] == null
          ? null
          : ClassifiedMatrimonyDetails.fromJson(json['matrimony']),
    );
  }
  final String id,
      ownerId,
      category,
      title,
      description,
      locality,
      status,
      plan,
      contactMasked,
      contactRevealed;
  final int revision, reportCount;
  final Phase5Money price;
  final bool whatsAppEnabled;
  final DateTime expiresAt;
  final Set<String> allowedActions;
  final List<MarketplaceImage> media;
  final ClassifiedRegisteredLocation? registeredLocation;
  final String geographyStatus;
  final String publisherKind, vendorTier;
  bool get businessListing => publisherKind == 'VENDOR';
  final ClassifiedJobDetails? job;
  final ClassifiedMatrimonyDetails? matrimony;
}

final class ClassifiedContactDisclosure {
  const ClassifiedContactDisclosure({
    required this.listingId,
    required this.contact,
  });
  factory ClassifiedContactDisclosure.fromJson(Object? value) {
    final json = _object(value, 'classified contact');
    final contact = _string(json, 'contact');
    if (marketplaceContactNumber(contact) == null) {
      throw const FormatException('The seller contact is invalid.');
    }
    return ClassifiedContactDisclosure(
      listingId: _string(json, 'listing_id'),
      contact: contact,
    );
  }
  final String listingId, contact;
  String get contactRevealed => contact;
  Uri? get telephoneUri {
    final number = marketplaceContactNumber(contact);
    return number == null ? null : Uri(scheme: 'tel', path: number);
  }

  Uri? get whatsAppUri {
    final number = marketplaceContactNumber(contact);
    return number == null || !number.startsWith('+')
        ? null
        : Uri.https('wa.me', '/${number.substring(1)}');
  }
}

String? marketplaceContactNumber(String raw) {
  final value = raw.trim();
  if (!RegExp(r'^\+?[0-9 ()\-.]{8,32}$').hasMatch(value)) return null;
  final normalized = value.replaceAll(RegExp(r'[ ()\-.]'), '');
  return RegExp(r'^\+?[1-9][0-9]{7,14}$').hasMatch(normalized)
      ? normalized
      : null;
}

final class MarketplaceImage {
  const MarketplaceImage({
    required this.assetId,
    required this.resolvePath,
    required this.altText,
  });
  factory MarketplaceImage.fromJson(Object? value) {
    final json = _object(value, 'listing image');
    return MarketplaceImage(
      assetId: _string(json, 'asset_id'),
      resolvePath: _string(json, 'resolve_path'),
      altText: _optionalString(json, 'alt_text'),
    );
  }
  final String assetId, resolvePath, altText;
}

final class MarketplaceResolvedImage {
  const MarketplaceResolvedImage({
    required this.assetId,
    required this.url,
    required this.expiresAt,
  });
  factory MarketplaceResolvedImage.fromJson(Object? value) {
    final json = _object(value, 'private listing image');
    final url = Uri.tryParse(_string(json, 'url'));
    final expiry = _instant(json, 'expires_at');
    if (url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        !expiry.isAfter(DateTime.now().toUtc()) ||
        !const {
          'image/jpeg',
          'image/png',
          'image/webp',
        }.contains(_string(json, 'content_type'))) {
      throw const FormatException('Private listing image is unavailable.');
    }
    return MarketplaceResolvedImage(
      assetId: _string(json, 'asset_id'),
      url: url,
      expiresAt: expiry,
    );
  }
  final String assetId;
  final Uri url;
  final DateTime expiresAt;
}

final class HomeInquiry {
  const HomeInquiry({
    required this.id,
    required this.listingId,
    required this.listingTitle,
    required this.revision,
    required this.message,
    required this.response,
    required this.status,
    required this.allowedActions,
  });
  factory HomeInquiry.fromJson(Object? value) {
    final json = _object(value, 'home inquiry');
    return HomeInquiry(
      id: _string(json, 'id'),
      listingId: _string(json, 'listing_id'),
      listingTitle: _string(json, 'listing_title'),
      revision: _positive(json, 'revision'),
      message: _string(json, 'message'),
      response: _optionalString(json, 'response'),
      status: _string(json, 'status'),
      allowedActions: _strings(json, 'allowed_actions').toSet(),
    );
  }
  final String id, listingId, listingTitle, message, response, status;
  final int revision;
  final Set<String> allowedActions;
}

final class HomeVisit {
  const HomeVisit({
    required this.id,
    required this.listingId,
    required this.listingTitle,
    required this.revision,
    required this.scheduledAt,
    required this.status,
    required this.allowedActions,
  });
  factory HomeVisit.fromJson(Object? value) {
    final json = _object(value, 'home visit');
    return HomeVisit(
      id: _string(json, 'id'),
      listingId: _string(json, 'listing_id'),
      listingTitle: _string(json, 'listing_title'),
      revision: _positive(json, 'revision'),
      scheduledAt: _instant(json, 'scheduled_at'),
      status: _string(json, 'status'),
      allowedActions: _strings(json, 'allowed_actions').toSet(),
    );
  }
  final String id, listingId, listingTitle, status;
  final int revision;
  final DateTime scheduledAt;
  final Set<String> allowedActions;
}

final class HostedMarketplaceSession {
  const HostedMarketplaceSession({
    required this.id,
    required this.status,
    required this.expiresAt,
    this.continueUrl,
    this.verifiedUntil,
    this.price,
  });
  factory HostedMarketplaceSession.fromJson(Object? value) {
    final json = _object(value, 'hosted marketplace session');
    final raw = _optionalString(json, 'continue_url');
    final location = raw.isEmpty ? null : Uri.tryParse(raw);
    if (raw.isNotEmpty &&
        (location == null ||
            location.scheme != 'https' ||
            location.host.isEmpty ||
            location.userInfo.isNotEmpty ||
            location.hasFragment)) {
      throw const FormatException('The secure checkout page is invalid.');
    }
    final status = _string(json, 'status');
    if (!const {
      'CREATING',
      'PENDING',
      'VERIFIED',
      'REJECTED',
      'EXPIRED',
      'REVOKED',
    }.contains(status)) {
      throw const FormatException('Unknown verification status.');
    }
    return HostedMarketplaceSession(
      id: _string(json, 'id'),
      status: status,
      expiresAt: _instant(json, 'expires_at'),
      continueUrl: location,
      verifiedUntil: json['verified_until'] == null
          ? null
          : _instant(json, 'verified_until'),
      price: json['price'] == null ? null : Phase5Money.fromJson(json['price']),
    );
  }
  final String id, status;
  final DateTime expiresAt;
  final Uri? continueUrl;
  final DateTime? verifiedUntil;
  final Phase5Money? price;
  bool get canContinue =>
      status == 'PENDING' &&
      continueUrl != null &&
      expiresAt.isAfter(DateTime.now().toUtc());
  bool get verified =>
      status == 'VERIFIED' &&
      verifiedUntil != null &&
      verifiedUntil!.isAfter(DateTime.now().toUtc());
}

abstract interface class HostedMarketplaceRemote {
  Future<HostedMarketplaceSession> currentOwnerVerification();
  Future<HostedMarketplaceSession> startOwnerVerification(
    String legalName,
    String key,
  );
  Future<HostedMarketplaceSession> refreshOwnerVerification(String id);
  Future<HostedMarketplaceSession> currentPlanPurchase(
    String kind,
    String id,
    String plan,
  );
  Future<HostedMarketplaceSession> startPlanPurchase(
    String kind,
    String id,
    String plan,
    String key,
  );
  Future<HostedMarketplaceSession> refreshPlanPurchase(String sessionId);
  Future<void> applyPurchasedPlan(
    String kind,
    String id,
    String plan,
    String key,
  );
}

abstract interface class MarketplaceRemote {
  Future<List<HomeListing>> ownedHomes();
  Future<List<ClassifiedListing>> ownedClassifieds();
  Future<List<HomeInquiry>> homeInquiries();
  Future<List<HomeVisit>> homeVisits();
  Future<HomeInquiry> transitionInquiry(
    HomeInquiry item,
    String status, {
    required String idempotencyKey,
    String response = '',
  });
  Future<HomeVisit> transitionVisit(
    HomeVisit item,
    String status, {
    required String idempotencyKey,
  });
  Future<HomeListing> createHomeWithKey(Map<String, Object?> input, String key);
  Future<ClassifiedListing> createClassifiedWithKey(
    Map<String, Object?> input,
    String key,
  );
  Future<MarketplaceResolvedImage> resolveListingImage(MarketplaceImage image);
}

final class EmergencyLocation {
  const EmergencyLocation({
    required this.latitude,
    required this.longitude,
    required this.accuracyM,
    required this.capturedAt,
  });
  factory EmergencyLocation.fromJson(Object? value) {
    final json = _object(value, 'emergency location');
    return EmergencyLocation(
      latitude: json.containsKey('latitude') ? _number(json, 'latitude') : 0,
      longitude: json.containsKey('longitude') ? _number(json, 'longitude') : 0,
      accuracyM: _number(json, 'accuracy_m'),
      capturedAt: _instant(json, 'captured_at'),
    );
  }
  final double latitude, longitude, accuracyM;
  final DateTime capturedAt;
  bool stale(DateTime now) =>
      now.toUtc().difference(capturedAt) > const Duration(minutes: 2);
}

final class EmergencyAssistance {
  const EmergencyAssistance({
    required this.id,
    required this.revision,
    required this.category,
    required this.description,
    required this.priority,
    required this.status,
    required this.assignedResponder,
    required this.locationConsent,
    required this.location,
    required this.escalationLevel,
    required this.slaDeadline,
    required this.allowedActions,
  });
  factory EmergencyAssistance.fromJson(Object? value) {
    final json = _object(value, 'emergency assistance');
    return EmergencyAssistance(
      id: _string(json, 'id'),
      revision: _positive(json, 'revision'),
      category: _string(json, 'category'),
      description: _string(json, 'description'),
      priority: _string(json, 'priority'),
      status: _string(json, 'status'),
      assignedResponder: _optionalString(json, 'assigned_responder'),
      locationConsent: _bool(json, 'location_consent'),
      location: json['current_location'] == null
          ? null
          : EmergencyLocation.fromJson(json['current_location']),
      escalationLevel: _int(json, 'escalation_level'),
      slaDeadline: _instant(json, 'sla_deadline'),
      allowedActions: _strings(json, 'allowed_actions').toSet(),
    );
  }
  final String id, category, description, priority, status, assignedResponder;
  final int revision, escalationLevel;
  final bool locationConsent;
  final EmergencyLocation? location;
  final DateTime slaDeadline;
  final Set<String> allowedActions;
}

final class EmergencyMessage {
  const EmergencyMessage({
    required this.id,
    required this.requestId,
    required this.senderId,
    required this.body,
    required this.status,
    required this.createdAt,
  });
  factory EmergencyMessage.fromJson(Object? value) {
    final json = _object(value, 'emergency message');
    return EmergencyMessage(
      id: _string(json, 'id'),
      requestId: _string(json, 'request_id'),
      senderId: _string(json, 'sender_id'),
      body: _string(json, 'body'),
      status: _string(json, 'status'),
      createdAt: _instant(json, 'created_at'),
    );
  }
  final String id, requestId, senderId, body, status;
  final DateTime createdAt;
}

final class AccountDataExport {
  const AccountDataExport({
    required this.generatedAt,
    required this.identityId,
    required this.sessionCount,
    required this.consentCount,
  });
  factory AccountDataExport.fromJson(Object? value) {
    final json = _object(value, 'account data export');
    return AccountDataExport(
      generatedAt: _instant(json, 'generated_at'),
      identityId: _string(json, 'identity_id'),
      sessionCount: _list(json, 'sessions').length,
      consentCount: _list(json, 'consents').length,
    );
  }
  final DateTime generatedAt;
  final String identityId;
  final int sessionCount, consentCount;
}

final class AccountDeletionRequest {
  const AccountDeletionRequest({
    required this.id,
    required this.status,
    required this.requestedAt,
    required this.effectiveAt,
  });
  factory AccountDeletionRequest.fromJson(Object? value) {
    final json = _object(value, 'account deletion request');
    return AccountDeletionRequest(
      id: _string(json, 'id'),
      status: _string(json, 'status'),
      requestedAt: _instant(json, 'requested_at'),
      effectiveAt: _instant(json, 'effective_at'),
    );
  }
  final String id, status;
  final DateTime requestedAt, effectiveAt;
}

abstract interface class AccountDeletionLifecycleRemote {
  Future<AccountDeletionRequest?> currentAccountDeletion();
  Future<AccountDeletionRequest> cancelAccountDeletion(String requestId);
}

abstract interface class AccountPrivacyRemote {
  Future<AccountDataExport> exportAccountData();
  Future<AccountDeletionRequest> requestAccountDeletion(String reason);
}

abstract interface class Phase5Remote implements AccountPrivacyRemote {
  Future<List<SocialEphemeral>> ephemeral();
  Future<SocialMediaJob> createMedia(String assetId, String kind);
  Future<SocialEphemeral> createEphemeral(
    String kind,
    String mediaJobId,
    String caption,
  );
  Future<SocialEphemeral> setHighlight(String id, bool active);
  Future<void> createCollection(String name);
  Future<List<SocialConversation>> conversations();
  Future<SocialConversation> openConversation(String profileId);
  Future<SocialConversation> acceptConversation(String id);
  Future<List<SocialMessage>> messages(String conversationId);
  Future<SocialMessage> sendMessage(
    String conversationId,
    String body, {
    String? voiceMediaId,
  });
  Future<void> setPresence(String state);
  Future<SocialCall> createCall(String conversationId, String kind);
  Future<SocialCall> signalCall(String callId, String type, String payload);
  Future<List<HomeListing>> homes({
    String query = '',
    String locality = '',
    String propertyType = '',
    String purpose = '',
  });
  Future<HomeListing> createHome(Map<String, Object?> input);
  Future<HomeListing> publishHome(HomeListing listing);
  Future<void> inquireHome(String id, String message);
  Future<void> scheduleVisit(String id, DateTime scheduledAt);
  Future<HomeListing> upgradeHome(String id, String plan);
  Future<List<ClassifiedListing>> classifieds({
    String query = '',
    String category = '',
    String locality = '',
  });
  Future<ClassifiedListing> createClassified(Map<String, Object?> input);
  Future<ClassifiedContactDisclosure> revealContact(String id, String channel);
  Future<ClassifiedListing> reportClassified(String id, String reason);
  Future<ClassifiedListing> repostClassified(String id);
  Future<ClassifiedListing> upgradeClassified(String id, String plan);
  Future<List<EmergencyAssistance>> emergencies();
  Future<EmergencyAssistance> createEmergency({
    required String category,
    required String description,
    required String priority,
    required double latitude,
    required double longitude,
    required double accuracyM,
    required DateTime capturedAt,
  });
  Future<EmergencyAssistance> updateEmergencyLocation(
    String id, {
    required bool consent,
    double? latitude,
    double? longitude,
    double? accuracyM,
  });
  Future<List<EmergencyMessage>> emergencyMessages(
    String id, {
    ApiCancellationToken? cancellationToken,
  });
  Future<EmergencyMessage> sendEmergencyMessage(
    String id,
    String body, {
    required String idempotencyKey,
    ApiCancellationToken? cancellationToken,
  });
}

abstract interface class SocialVoiceDraftRemote {
  Future<SocialMediaJob> createVoiceMedia(
    String assetId, {
    required String idempotencyKey,
  });
  Future<SocialMessage> sendVoiceMessage(
    String conversationId,
    String mediaJobId, {
    required String idempotencyKey,
  });
}

final class Phase5Api
    implements
        Phase5Remote,
        AccountDeletionLifecycleRemote,
        SocialVoicePlaybackRemote,
        SocialCallRelayRemote,
        SocialVoiceDraftRemote,
        MarketplaceRemote,
        HostedMarketplaceRemote,
        MarketplaceOwnerRemote,
        MarketplaceValuationRemote,
        MarketplaceGeoRemote,
        ClassifiedDiscoveryRemote,
        ClassifiedBusinessRemote,
        SocialLibraryProvider,
        SocialVisualProvider,
        SocialRecipientProvider,
        RegistrationRewardProvider {
  const Phase5Api(this._client);
  final ApiClient _client;
  @override
  SocialRecipientRemote get socialRecipients => SocialRecipientApi(_client);
  @override
  RegistrationRewardRemote get registrationRewards =>
      RegistrationRewardApi(_client);
  @override
  Future<ClassifiedGeographyPage> classifiedGeography({
    required String kind,
    String parentId = '',
    String cursor = '',
  }) => _get(
    'classifieds.geography',
    '/v1/classifieds/geography',
    ClassifiedGeographyPage.fromJson,
    query: {
      'kind': [kind],
      'limit': ['100'],
      if (parentId.isNotEmpty) 'parent_id': [parentId],
      if (cursor.isNotEmpty) 'cursor': [cursor],
    },
  );
  @override
  Future<List<ClassifiedListing>> discoverClassifieds(
    ClassifiedDiscoveryFilter filter,
  ) => _marketplacePages(
    'classifieds.browse',
    '/v1/classifieds/listings',
    ClassifiedListing.fromJson,
    query: filter.toQuery(),
  );
  @override
  Future<ClassifiedViewerLocationPage> classifiedViewerLocations({
    String cursor = '',
  }) => _get(
    'classifieds.viewer_locations',
    '/v1/classifieds/viewer-locations',
    ClassifiedViewerLocationPage.fromJson,
    query: {
      'limit': ['20'],
      if (cursor.isNotEmpty) 'cursor': [cursor],
    },
  );
  @override
  Future<ClassifiedListingPage> classifiedPage(
    ClassifiedDiscoveryFilter filter, {
    String cursor = '',
  }) async {
    validateClassifiedViewerAddress(filter.viewerAddressId);
    final page = await _get(
      'classifieds.browse_page',
      '/v1/classifieds/listings',
      ClassifiedListingPage.fromJson,
      query: {
        ...filter.toQuery(),
        'limit': ['50'],
        if (cursor.isNotEmpty) 'cursor': [cursor],
      },
    );
    if (page.items.any(
      (v) =>
          !const {'USER', 'VENDOR'}.contains(v.publisherKind) ||
          (v.businessListing && filter.viewerAddressId.isEmpty),
    )) {
      throw const FormatException('Classified audience authority is invalid.');
    }
    return page;
  }

  Map<String, List<String>> _viewerQuery(String id) {
    validateClassifiedViewerAddress(id);
    return {
      if (id.isNotEmpty) 'viewer_address_id': [id],
    };
  }

  @override
  Future<ClassifiedListing> classifiedAt(
    String id, {
    required String viewerAddressId,
  }) => _get(
    'classifieds.detail',
    '/v1/classifieds/listings/${Uri.encodeComponent(id)}',
    ClassifiedListing.fromJson,
    query: _viewerQuery(viewerAddressId),
  );
  @override
  Future<ClassifiedContactDisclosure> classifiedContactAt(
    String id,
    String channel, {
    required String viewerAddressId,
    required String key,
  }) async {
    final value = await _command(
      'classifieds.contact',
      'POST',
      '/v1/classifieds/listings/${Uri.encodeComponent(id)}/contact',
      {'channel': channel, 'consent': true},
      ClassifiedContactDisclosure.fromJson,
      query: _viewerQuery(viewerAddressId),
      idempotencyKey: key,
    );
    if (value.listingId != id) {
      throw const FormatException(
        'Seller disclosure does not match the listing.',
      );
    }
    return value;
  }

  @override
  Future<ClassifiedListing> classifiedReportAt(
    String id,
    String reason, {
    required String viewerAddressId,
    required String key,
  }) => _command(
    'classifieds.report',
    'POST',
    '/v1/classifieds/listings/${Uri.encodeComponent(id)}/reports',
    {'reason': reason},
    ClassifiedListing.fromJson,
    query: _viewerQuery(viewerAddressId),
    idempotencyKey: key,
  );
  @override
  Future<MarketplaceResolvedImage> classifiedImageAt(
    MarketplaceImage image, {
    required String viewerAddressId,
  }) {
    validateClassifiedViewerAddress(viewerAddressId);
    if (!image.resolvePath.startsWith('/v1/classifieds/listings/')) {
      throw const FormatException('Invalid classified image.');
    }
    return _resolveListingImage(image, viewerAddressId: viewerAddressId);
  }

  @override
  SocialVisualRemote get visualMedia => SocialVisualApi(_client);
  @override
  SocialLibraryRemote get socialLibrary => SocialLibraryApi(_client);
  @override
  Future<HomeListing> editHome(
    HomeListing listing,
    Map<String, Object?> input,
    String key,
  ) => _command(
    'homes.edit',
    'POST',
    '/v1/homes/listings/${Uri.encodeComponent(listing.id)}/edit',
    input,
    HomeListing.fromJson,
    headers: {'If-Match': '"${listing.revision}"'},
    idempotencyKey: key,
  );
  @override
  Future<HomeListing> withdrawHome(HomeListing listing, String key) => _command(
    'homes.withdraw',
    'POST',
    '/v1/homes/listings/${Uri.encodeComponent(listing.id)}/withdraw',
    const {},
    HomeListing.fromJson,
    headers: {'If-Match': '"${listing.revision}"'},
    idempotencyKey: key,
  );
  @override
  Future<ClassifiedListing> editClassified(
    ClassifiedListing listing,
    Map<String, Object?> input,
    String key,
  ) => _command(
    'classifieds.edit',
    'POST',
    '/v1/classifieds/listings/${Uri.encodeComponent(listing.id)}/edit',
    input,
    ClassifiedListing.fromJson,
    headers: {'If-Match': '"${listing.revision}"'},
    idempotencyKey: key,
  );
  @override
  Future<ClassifiedListing> withdrawClassified(
    ClassifiedListing listing,
    String key,
  ) => _command(
    'classifieds.withdraw',
    'POST',
    '/v1/classifieds/listings/${Uri.encodeComponent(listing.id)}/withdraw',
    const {},
    ClassifiedListing.fromJson,
    headers: {'If-Match': '"${listing.revision}"'},
    idempotencyKey: key,
  );
  Future<T> _get<T>(
    String operation,
    String path,
    T Function(Object?) decode, {
    Map<String, List<String>> query = const {},
    ApiCancellationToken? cancellationToken,
  }) async => (await _client.send(
    ApiRequest.get(operation: operation, path: path, query: query),
    decode,
    cancellationToken: cancellationToken,
  )).value;
  Future<T> _command<T>(
    String operation,
    String method,
    String path,
    Object? body,
    T Function(Object?) decode, {
    Map<String, String> headers = const {},
    Map<String, List<String>> query = const {},
    String? idempotencyKey,
    ApiCancellationToken? cancellationToken,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: operation,
      method: method,
      path: path,
      body: body,
      headers: headers,
      query: query,
      idempotencyKey: idempotencyKey,
    ),
    decode,
    cancellationToken: cancellationToken,
  )).value;
  List<T> _items<T>(Object? value, T Function(Object?) decode) {
    final json = _object(value, 'page');
    return _list(json, 'items').map(decode).toList(growable: false);
  }

  Future<List<T>> _marketplacePages<T>(
    String operation,
    String path,
    T Function(Object?) decode, {
    Map<String, List<String>> query = const {},
    void Function(Map<String, Object?>)? inspectPage,
  }) async {
    final results = <T>[], seen = <String>{}, cursors = <String>{};
    String? cursor;
    for (var page = 0; page < 10; page++) {
      final raw = await _get(
        operation,
        path,
        (value) => _object(value, 'marketplace page'),
        query: {
          ...query,
          'limit': ['50'],
          if (cursor != null) 'cursor': [cursor],
        },
      );
      inspectPage?.call(raw);
      for (final value in _list(raw, 'items')) {
        final object = _object(value, 'marketplace row');
        final id = _string(object, 'id');
        if (!seen.add(id)) {
          throw const FormatException('Duplicate marketplace records.');
        }
        results.add(decode(value));
      }
      final next = _optionalString(raw, 'next_cursor');
      if (next.isEmpty) return List.unmodifiable(results);
      if (!cursors.add(next)) {
        throw const FormatException('Repeated marketplace cursor.');
      }
      cursor = next;
    }
    throw const FormatException(
      'Too many marketplace records. Narrow the search or contact support.',
    );
  }

  @override
  Future<HomeDiscoveryResult> discoverHomes({
    required double centerLatitude,
    required double centerLongitude,
    required double radiusKM,
    String query = '',
    String purpose = '',
  }) async {
    if (!centerLatitude.isFinite ||
        !centerLongitude.isFinite ||
        !radiusKM.isFinite ||
        centerLatitude < -90 ||
        centerLatitude > 90 ||
        centerLongitude < -180 ||
        centerLongitude > 180 ||
        radiusKM < 10 ||
        radiusKM > 200) {
      throw const FormatException(
        'Enter a valid center and radius of 10–200 km.',
      );
    }
    final publicCenter = HomeApproximateLocation.coarse(
      centerLatitude,
      centerLongitude,
    );
    HomeApproximateLocation? area;
    final homes = await _marketplacePages(
      'homes.discover',
      '/v1/homes/listings',
      HomeListing.fromJson,
      query: {
        'center_latitude': [publicCenter.centerLatitude.toString()],
        'center_longitude': [publicCenter.centerLongitude.toString()],
        'radius_km': [radiusKM.toString()],
        if (query.isNotEmpty) 'q': [query],
        if (purpose.isNotEmpty) 'purpose': [purpose],
      },
      inspectPage: (raw) {
        final metadata = _object(raw['search_area'], 'home search area');
        if (_number(metadata, 'radius_km') != radiusKM) {
          throw const FormatException('Home search radius mismatch.');
        }
        final location = HomeApproximateLocation.fromJson(metadata);
        if (location.distanceKMTo(centerLatitude, centerLongitude) > 8.01) {
          throw const FormatException(
            'Home search center does not match the request.',
          );
        }
        if (area != null &&
            (area!.centerLatitude != location.centerLatitude ||
                area!.centerLongitude != location.centerLongitude)) {
          throw const FormatException(
            'Home search center changed across pages.',
          );
        }
        area = location;
      },
    );
    if (area == null) {
      throw const FormatException('Missing approximate search area.');
    }
    return HomeDiscoveryResult(items: homes, area: area!, radiusKM: radiusKM);
  }

  @override
  Future<HomeEstimate> homeEstimate(String id) => _get(
    'homes.market_estimate',
    '/v1/homes/listings/${Uri.encodeComponent(id)}/valuation',
    HomeEstimate.fromJson,
  );
  @override
  Future<HostedMarketplaceSession> currentOwnerVerification() => _get(
    'homes.owner_verification_current',
    '/v1/homes/owner-verifications/current',
    HostedMarketplaceSession.fromJson,
  );
  @override
  Future<HostedMarketplaceSession> startOwnerVerification(
    String name,
    String key,
  ) => _command(
    'homes.owner_verification_start',
    'POST',
    '/v1/homes/owner-verifications',
    {'legal_name': name},
    HostedMarketplaceSession.fromJson,
    idempotencyKey: key,
  );
  @override
  Future<HostedMarketplaceSession> refreshOwnerVerification(String id) =>
      _command(
        'homes.owner_verification_refresh',
        'POST',
        '/v1/homes/owner-verifications/${Uri.encodeComponent(id)}/refresh',
        const {},
        HostedMarketplaceSession.fromJson,
      );
  @override
  Future<HostedMarketplaceSession> currentPlanPurchase(
    String kind,
    String id,
    String plan,
  ) => _get(
    'marketplace.plan_current',
    '/v1/marketplace/plan-sessions/current',
    HostedMarketplaceSession.fromJson,
    query: {
      'listing_kind': [kind],
      'listing_id': [id],
      'plan': [plan],
    },
  );
  @override
  Future<HostedMarketplaceSession> startPlanPurchase(
    String kind,
    String id,
    String plan,
    String key,
  ) => _command(
    'marketplace.plan_start',
    'POST',
    '/v1/marketplace/plan-sessions',
    {'listing_kind': kind, 'listing_id': id, 'plan': plan},
    HostedMarketplaceSession.fromJson,
    idempotencyKey: key,
  );
  @override
  Future<HostedMarketplaceSession> refreshPlanPurchase(String id) => _command(
    'marketplace.plan_refresh',
    'POST',
    '/v1/marketplace/plan-sessions/${Uri.encodeComponent(id)}/refresh',
    const {},
    HostedMarketplaceSession.fromJson,
  );
  @override
  Future<void> applyPurchasedPlan(
    String kind,
    String id,
    String plan,
    String key,
  ) => _command(
    'marketplace.apply_plan',
    'POST',
    '/v1/${kind == 'HOME' ? 'homes' : 'classifieds'}/listings/${Uri.encodeComponent(id)}/upgrade',
    {'plan': plan},
    (_) {},
    idempotencyKey: key,
  );
  @override
  Future<List<HomeListing>> ownedHomes() =>
      _marketplacePages('homes.owned', '/v1/homes/owned', HomeListing.fromJson);
  @override
  Future<List<ClassifiedListing>> ownedClassifieds() => _marketplacePages(
    'classifieds.owned',
    '/v1/classifieds/owned',
    ClassifiedListing.fromJson,
  );
  @override
  Future<List<HomeInquiry>> homeInquiries() => _marketplacePages(
    'homes.inquiries',
    '/v1/homes/inquiries',
    HomeInquiry.fromJson,
  );
  @override
  Future<List<HomeVisit>> homeVisits() =>
      _marketplacePages('homes.visits', '/v1/homes/visits', HomeVisit.fromJson);
  @override
  Future<HomeInquiry> transitionInquiry(
    HomeInquiry item,
    String status, {
    required String idempotencyKey,
    String response = '',
  }) => _command(
    'homes.inquiry_transition',
    'POST',
    '/v1/homes/inquiries/${Uri.encodeComponent(item.id)}/transition',
    {'status': status, if (response.isNotEmpty) 'response': response},
    HomeInquiry.fromJson,
    headers: {'If-Match': '"${item.revision}"'},
    idempotencyKey: idempotencyKey,
  );
  @override
  Future<HomeVisit> transitionVisit(
    HomeVisit item,
    String status, {
    required String idempotencyKey,
  }) => _command(
    'homes.visit_transition',
    'POST',
    '/v1/homes/visits/${Uri.encodeComponent(item.id)}/transition',
    {'status': status},
    HomeVisit.fromJson,
    headers: {'If-Match': '"${item.revision}"'},
    idempotencyKey: idempotencyKey,
  );
  @override
  Future<HomeListing> createHomeWithKey(
    Map<String, Object?> input,
    String key,
  ) => _command(
    'homes.create',
    'POST',
    '/v1/homes/listings',
    input,
    HomeListing.fromJson,
    idempotencyKey: key,
  );
  @override
  Future<ClassifiedListing> createClassifiedWithKey(
    Map<String, Object?> input,
    String key,
  ) => _command(
    'classifieds.create',
    'POST',
    '/v1/classifieds/listings',
    input,
    ClassifiedListing.fromJson,
    idempotencyKey: key,
  );
  @override
  Future<MarketplaceResolvedImage> resolveListingImage(
    MarketplaceImage image,
  ) => _resolveListingImage(image);
  Future<MarketplaceResolvedImage> _resolveListingImage(
    MarketplaceImage image, {
    String viewerAddressId = '',
  }) async {
    final path = Uri.tryParse(image.resolvePath);
    if (path == null ||
        path.hasScheme ||
        path.hasAuthority ||
        path.hasQuery ||
        path.hasFragment ||
        !RegExp(
          r'^/v1/(homes|classifieds)/listings/[A-Za-z0-9._:-]+/media/[A-Za-z0-9._-]+:resolve$',
        ).hasMatch(image.resolvePath)) {
      throw const FormatException('Invalid listing image reference.');
    }
    final result = await _command(
      'marketplace.resolve_image',
      'POST',
      image.resolvePath,
      const {},
      MarketplaceResolvedImage.fromJson,
      query: _viewerQuery(viewerAddressId),
    );
    if (result.assetId != image.assetId) {
      throw const FormatException('Mismatched listing image.');
    }
    return result;
  }

  @override
  Future<List<SocialEphemeral>> ephemeral() => _get(
    'social.ephemeral',
    '/v1/social/ephemeral',
    (v) => _items(v, SocialEphemeral.fromJson),
  );
  @override
  Future<SocialMediaJob> createMedia(String assetId, String kind) => _command(
    'social.create_media',
    'POST',
    '/v1/social/media',
    {'asset_id': assetId, 'kind': kind},
    SocialMediaJob.fromJson,
  );
  @override
  Future<SocialEphemeral> createEphemeral(
    String kind,
    String mediaJobId,
    String caption,
  ) => _command(
    'social.create_ephemeral',
    'POST',
    '/v1/social/ephemeral',
    {'kind': kind, 'media_job_id': mediaJobId, 'caption': caption},
    SocialEphemeral.fromJson,
  );
  @override
  Future<SocialEphemeral> setHighlight(String id, bool active) => _command(
    'social.set_highlight',
    'PUT',
    '/v1/social/ephemeral/${Uri.encodeComponent(id)}/highlight',
    {'active': active},
    SocialEphemeral.fromJson,
  );
  @override
  Future<void> createCollection(String name) => _command(
    'social.create_collection',
    'POST',
    '/v1/social/collections',
    {'name': name},
    (_) {},
  );
  @override
  Future<List<SocialConversation>> conversations() => _get(
    'social.conversations',
    '/v1/social/conversations',
    (v) => _items(v, SocialConversation.fromJson),
  );
  @override
  Future<SocialConversation> openConversation(String profileId) => _command(
    'social.open_conversation',
    'POST',
    '/v1/social/conversations',
    {'profile_id': profileId},
    SocialConversation.fromJson,
  );
  @override
  Future<SocialConversation> acceptConversation(String id) => _command(
    'social.accept_conversation',
    'POST',
    '/v1/social/conversations/${Uri.encodeComponent(id)}/accept',
    null,
    SocialConversation.fromJson,
  );
  @override
  Future<SocialVoiceGrant> resolveVoice(
    String conversationId,
    String messageId,
  ) async => (await _client.send(
    ApiRequest(
      operation: 'social.resolve_voice',
      method: 'POST',
      path:
          '/v1/social/conversations/${Uri.encodeComponent(conversationId)}/messages/${Uri.encodeComponent(messageId)}/voice:resolve',
      body: const <String, Object?>{},
      replayPolicy: ApiReplayPolicy.safe,
    ),
    SocialVoiceGrant.fromJson,
  )).value;

  @override
  Future<SocialMediaJob> createVoiceMedia(
    String assetId, {
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'social.create_voice_media',
      method: 'POST',
      path: '/v1/social/media',
      body: {'asset_id': assetId, 'kind': 'VOICE'},
      idempotencyKey: idempotencyKey,
    ),
    SocialMediaJob.fromJson,
  )).value;
  @override
  Future<SocialMessage> sendVoiceMessage(
    String id,
    String job, {
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'social.send_voice_message',
      method: 'POST',
      path: '/v1/social/conversations/${Uri.encodeComponent(id)}/messages',
      body: {'body': '', 'voice_media_id': job},
      idempotencyKey: idempotencyKey,
    ),
    SocialMessage.fromJson,
  )).value;

  @override
  Future<List<SocialMessage>> messages(String id) => _get(
    'social.messages',
    '/v1/social/conversations/${Uri.encodeComponent(id)}/messages',
    (v) => _items(v, SocialMessage.fromJson),
  );
  @override
  Future<SocialMessage> sendMessage(
    String id,
    String body, {
    String? voiceMediaId,
  }) => _command(
    'social.send_message',
    'POST',
    '/v1/social/conversations/${Uri.encodeComponent(id)}/messages',
    {
      'body': body,
      if (voiceMediaId?.isNotEmpty == true) 'voice_media_id': voiceMediaId,
    },
    SocialMessage.fromJson,
  );
  @override
  Future<void> setPresence(String state) => _command(
    'social.set_presence',
    'PUT',
    '/v1/social/presence',
    {'state': state},
    (_) {},
  );
  @override
  Future<SocialCallInbox> incomingCalls({
    ApiCancellationToken? cancellationToken,
  }) => _get(
    'social.incoming_calls',
    '/v1/social/calls/incoming',
    SocialCallInbox.fromJson,
    cancellationToken: cancellationToken,
  );
  @override
  Future<SocialCall> callSession(String id) => _get(
    'social.call_session',
    '/v1/social/calls/${Uri.encodeComponent(id)}',
    SocialCall.fromJson,
  );
  @override
  Future<SocialRelayPage> callFrames(String id, int after) => _get(
    'social.call_frames',
    '/v1/social/calls/${Uri.encodeComponent(id)}/signals?after=$after',
    SocialRelayPage.fromJson,
  );
  @override
  Future<SocialIceConfiguration> callIce(String id) => _get(
    'social.call_ice',
    '/v1/social/calls/${Uri.encodeComponent(id)}/ice-config',
    SocialIceConfiguration.fromJson,
  );
  @override
  Future<SocialCall> sendCallFrame(
    String id,
    String type,
    String payload,
    String key,
  ) async => (await _client.send(
    ApiRequest.command(
      operation: 'social.call_frame',
      method: 'POST',
      path: '/v1/social/calls/${Uri.encodeComponent(id)}/signals',
      body: {'type': type, 'payload': payload},
      idempotencyKey: key,
    ),
    SocialCall.fromJson,
  )).value;
  @override
  Future<SocialCall> createCall(String id, String kind) => _command(
    'social.create_call',
    'POST',
    '/v1/social/conversations/${Uri.encodeComponent(id)}/calls',
    {'kind': kind},
    SocialCall.fromJson,
  );
  @override
  Future<SocialCall> signalCall(String id, String type, String payload) =>
      _command(
        'social.signal_call',
        'POST',
        '/v1/social/calls/${Uri.encodeComponent(id)}/signals',
        {'type': type, 'payload': payload},
        SocialCall.fromJson,
      );
  @override
  Future<List<HomeListing>> homes({
    String query = '',
    String locality = '',
    String propertyType = '',
    String purpose = '',
  }) => _marketplacePages(
    'homes.search',
    '/v1/homes/listings',
    HomeListing.fromJson,
    query: {
      if (query.isNotEmpty) 'q': [query],
      if (locality.isNotEmpty) 'locality': [locality],
      if (propertyType.isNotEmpty) 'property_type': [propertyType],
      if (purpose.isNotEmpty) 'purpose': [purpose],
    },
  );
  @override
  Future<HomeListing> createHome(Map<String, Object?> input) => _command(
    'homes.create',
    'POST',
    '/v1/homes/listings',
    input,
    HomeListing.fromJson,
  );
  @override
  Future<HomeListing> publishHome(HomeListing listing) => _command(
    'homes.publish',
    'POST',
    '/v1/homes/listings/${Uri.encodeComponent(listing.id)}/publish',
    null,
    HomeListing.fromJson,
    headers: {'If-Match': '"${listing.revision}"'},
  );
  @override
  Future<void> inquireHome(String id, String message) => _command(
    'homes.inquire',
    'POST',
    '/v1/homes/listings/${Uri.encodeComponent(id)}/inquiries',
    {'message': message},
    (_) {},
  );
  @override
  Future<void> scheduleVisit(String id, DateTime scheduledAt) => _command(
    'homes.schedule_visit',
    'POST',
    '/v1/homes/listings/${Uri.encodeComponent(id)}/visits',
    {'scheduled_at': scheduledAt.toUtc().toIso8601String()},
    (_) {},
  );
  @override
  Future<HomeListing> upgradeHome(String id, String plan) => _command(
    'homes.upgrade',
    'POST',
    '/v1/homes/listings/${Uri.encodeComponent(id)}/upgrade',
    {'plan': plan},
    HomeListing.fromJson,
  );
  @override
  Future<List<ClassifiedListing>> classifieds({
    String query = '',
    String category = '',
    String locality = '',
  }) => _marketplacePages(
    'classifieds.browse',
    '/v1/classifieds/listings',
    ClassifiedListing.fromJson,
    query: {
      if (query.isNotEmpty) 'q': [query],
      if (category.isNotEmpty) 'category': [category],
      if (locality.isNotEmpty) 'locality': [locality],
    },
  );
  @override
  Future<ClassifiedListing> createClassified(Map<String, Object?> input) =>
      _command(
        'classifieds.create',
        'POST',
        '/v1/classifieds/listings',
        input,
        ClassifiedListing.fromJson,
      );
  @override
  Future<ClassifiedContactDisclosure> revealContact(
    String id,
    String channel,
  ) async {
    final disclosure = await _command(
      'classifieds.contact',
      'POST',
      '/v1/classifieds/listings/${Uri.encodeComponent(id)}/contact',
      {'channel': channel, 'consent': true},
      ClassifiedContactDisclosure.fromJson,
    );
    if (disclosure.listingId != id) {
      throw const FormatException(
        'Seller disclosure does not match the listing.',
      );
    }
    return disclosure;
  }

  @override
  Future<ClassifiedListing> reportClassified(String id, String reason) =>
      _command(
        'classifieds.report',
        'POST',
        '/v1/classifieds/listings/${Uri.encodeComponent(id)}/reports',
        {'reason': reason, 'details': 'Reported from customer mobile'},
        ClassifiedListing.fromJson,
      );
  @override
  Future<ClassifiedListing> repostClassified(String id) => _command(
    'classifieds.repost',
    'POST',
    '/v1/classifieds/listings/${Uri.encodeComponent(id)}/repost',
    null,
    ClassifiedListing.fromJson,
  );
  @override
  Future<ClassifiedListing> upgradeClassified(String id, String plan) =>
      _command(
        'classifieds.upgrade',
        'POST',
        '/v1/classifieds/listings/${Uri.encodeComponent(id)}/upgrade',
        {'plan': plan},
        ClassifiedListing.fromJson,
      );
  @override
  Future<List<EmergencyAssistance>> emergencies() => _get(
    'emergency.list',
    '/v1/emergency/requests',
    (v) => _items(v, EmergencyAssistance.fromJson),
  );
  @override
  Future<EmergencyAssistance> createEmergency({
    required String category,
    required String description,
    required String priority,
    required double latitude,
    required double longitude,
    required double accuracyM,
    required DateTime capturedAt,
  }) => _command(
    'emergency.create',
    'POST',
    '/v1/emergency/requests',
    {
      'category': category,
      'description': description,
      'priority': priority,
      'location_consent': true,
      'location': {
        'latitude': latitude,
        'longitude': longitude,
        'accuracy_m': accuracyM,
        'captured_at': capturedAt.toUtc().toIso8601String(),
      },
    },
    EmergencyAssistance.fromJson,
  );
  @override
  Future<EmergencyAssistance> updateEmergencyLocation(
    String id, {
    required bool consent,
    double? latitude,
    double? longitude,
    double? accuracyM,
  }) => _command(
    'emergency.update_location',
    'PUT',
    '/v1/emergency/requests/${Uri.encodeComponent(id)}/location',
    {
      'consent': consent,
      'location': {
        'latitude': latitude ?? 0,
        'longitude': longitude ?? 0,
        'accuracy_m': accuracyM ?? 1,
        'captured_at': DateTime.now().toUtc().toIso8601String(),
      },
    },
    EmergencyAssistance.fromJson,
  );

  @override
  Future<List<EmergencyMessage>> emergencyMessages(
    String id, {
    ApiCancellationToken? cancellationToken,
  }) => _get(
    'emergency.communications',
    '/v1/emergency/requests/${Uri.encodeComponent(id)}/communications',
    (value) => _items(value, EmergencyMessage.fromJson),
    cancellationToken: cancellationToken,
  );

  @override
  Future<EmergencyMessage> sendEmergencyMessage(
    String id,
    String body, {
    required String idempotencyKey,
    ApiCancellationToken? cancellationToken,
  }) => _command(
    'emergency.send_communication',
    'POST',
    '/v1/emergency/requests/${Uri.encodeComponent(id)}/communications',
    {'body': body},
    EmergencyMessage.fromJson,
    idempotencyKey: idempotencyKey,
    cancellationToken: cancellationToken,
  );

  @override
  Future<AccountDeletionRequest?> currentAccountDeletion() => _get(
    'identity.get_account_deletion',
    '/v1/me/deletion-requests',
    (value) {
      final json = _object(value, 'account deletion status');
      if (!json.containsKey('request')) {
        throw const FormatException('Deletion status is incomplete.');
      }
      return json['request'] == null
          ? null
          : AccountDeletionRequest.fromJson(json['request']);
    },
  );
  @override
  Future<AccountDeletionRequest> cancelAccountDeletion(String requestId) =>
      _command(
        'identity.cancel_account_deletion',
        'POST',
        '/v1/me/deletion-requests/${Uri.encodeComponent(requestId)}/cancel',
        {'confirmation': 'CANCEL ACCOUNT DELETION'},
        AccountDeletionRequest.fromJson,
      );

  @override
  Future<AccountDataExport> exportAccountData() => _get(
    'identity.export_account_data',
    '/v1/me/data-export',
    AccountDataExport.fromJson,
  );

  @override
  Future<AccountDeletionRequest> requestAccountDeletion(String reason) =>
      _command(
        'identity.request_account_deletion',
        'POST',
        '/v1/me/deletion-requests',
        {'confirmation': 'DELETE MY ACCOUNT', 'reason': reason.trim()},
        AccountDeletionRequest.fromJson,
      );
}

final class Phase5State {
  const Phase5State({
    this.status = Phase5Status.idle,
    this.stories = const [],
    this.conversations = const [],
    this.homes = const [],
    this.classifieds = const [],
    this.classifiedsLoading = false,
    this.classifiedsError,
    this.emergencies = const [],
    this.emergencyStatus = Phase5Status.idle,
    this.emergencyNotice,
    this.ownedHomes = const [],
    this.ownedClassifieds = const [],
    this.homeInquiries = const [],
    this.homeVisits = const [],
    this.marketplaceLoading = false,
    this.marketplaceError,
    this.message,
  });
  final Phase5Status status;
  final List<SocialEphemeral> stories;
  final List<SocialConversation> conversations;
  final List<HomeListing> homes;
  final List<ClassifiedListing> classifieds;
  final bool classifiedsLoading;
  final String? classifiedsError;
  final List<EmergencyAssistance> emergencies;
  final Phase5Status emergencyStatus;
  final EmergencyRequestNotice? emergencyNotice;
  bool get emergenciesBusy =>
      emergencyStatus == Phase5Status.loading ||
      emergencyStatus == Phase5Status.submitting;
  final List<HomeListing> ownedHomes;
  final List<ClassifiedListing> ownedClassifieds;
  final List<HomeInquiry> homeInquiries;
  final List<HomeVisit> homeVisits;
  final bool marketplaceLoading;
  final String? marketplaceError;
  final String? message;
  bool get busy =>
      status == Phase5Status.loading || status == Phase5Status.submitting;
  Phase5State copyWith({
    Phase5Status? status,
    List<SocialEphemeral>? stories,
    List<SocialConversation>? conversations,
    List<HomeListing>? homes,
    List<ClassifiedListing>? classifieds,
    bool? classifiedsLoading,
    String? classifiedsError,
    bool clearClassifiedsError = false,
    List<EmergencyAssistance>? emergencies,
    Phase5Status? emergencyStatus,
    EmergencyRequestNotice? emergencyNotice,
    bool clearEmergencyNotice = false,
    List<HomeListing>? ownedHomes,
    List<ClassifiedListing>? ownedClassifieds,
    List<HomeInquiry>? homeInquiries,
    List<HomeVisit>? homeVisits,
    bool? marketplaceLoading,
    String? marketplaceError,
    bool clearMarketplaceError = false,
    String? message,
    bool clearMessage = false,
  }) => Phase5State(
    status: status ?? this.status,
    stories: stories ?? this.stories,
    conversations: conversations ?? this.conversations,
    homes: homes ?? this.homes,
    classifieds: classifieds ?? this.classifieds,
    classifiedsLoading: classifiedsLoading ?? this.classifiedsLoading,
    classifiedsError: clearClassifiedsError
        ? null
        : classifiedsError ?? this.classifiedsError,
    emergencies: emergencies ?? this.emergencies,
    emergencyStatus: emergencyStatus ?? this.emergencyStatus,
    emergencyNotice: clearEmergencyNotice
        ? null
        : emergencyNotice ?? this.emergencyNotice,
    ownedHomes: ownedHomes ?? this.ownedHomes,
    ownedClassifieds: ownedClassifieds ?? this.ownedClassifieds,
    homeInquiries: homeInquiries ?? this.homeInquiries,
    homeVisits: homeVisits ?? this.homeVisits,
    marketplaceLoading: marketplaceLoading ?? this.marketplaceLoading,
    marketplaceError: clearMarketplaceError
        ? null
        : marketplaceError ?? this.marketplaceError,
    message: clearMessage ? null : message ?? this.message,
  );
}

final class Phase5Controller extends ChangeNotifier {
  Phase5Controller({
    required Phase5Remote remote,
    this.voicePlayerFactory,
    this.currency = "INR",
  }) : _remote = remote;
  final String currency;
  final SocialVoicePlayerFactory? voicePlayerFactory;
  bool _controllerDisposed = false;
  final Map<String, String> _voicePrepareKeys = {},
      _voiceMessageKeys = {},
      _preparedVoices = {};
  void discardVoiceDraft(String cid, {String? assetId, String? jobId}) {
    if (assetId != null) {
      _voicePrepareKeys.remove(assetId);
      _preparedVoices.remove(assetId);
    }
    if (jobId != null) _voiceMessageKeys.remove('$cid:$jobId');
  }

  final Set<SocialVoicePlaybackController> _voicePlayers = {};
  SocialVoicePlaybackController? createVoicePlayback() {
    final remote = _remote, factory = voicePlayerFactory;
    if (remote is! SocialVoicePlaybackRemote || factory == null) return null;
    late SocialVoicePlaybackController controller;
    controller = SocialVoicePlaybackController(
      remote as SocialVoicePlaybackRemote,
      factory,
      onDisposed: () => _voicePlayers.remove(controller),
    );
    _voicePlayers.add(controller);
    return controller;
  }

  @override
  void dispose() {
    _controllerDisposed = true;
    _callingAvailability.dispose();
    _marketplaceGeneration++;
    _marketplaceKeys.clear();
    _recipientOpenKeys.clear();
    _recipientScope = null;
    _creatorVisualScope = null;
    _voicePrepareKeys.clear();
    _voiceMessageKeys.clear();
    _preparedVoices.clear();
    for (final call in List<SocialRtcCallController>.of(_rtcCalls)) {
      call.dispose();
    }
    _rtcCalls.clear();
    for (final player in _voicePlayers.toList()) {
      player.dispose();
    }
    _voicePlayers.clear();
    super.dispose();
  }

  final Phase5Remote _remote;
  RegistrationRewardRemote? _registrationRewards;
  RegistrationRewardRemote? get registrationRewards {
    if (_controllerDisposed || _remote is! RegistrationRewardProvider) {
      return null;
    }
    return _registrationRewards ??= scopedRegistrationRewards(
      (_remote as RegistrationRewardProvider).registrationRewards,
      () => !_controllerDisposed,
    );
  }

  final Map<String, String> _recipientOpenKeys = {};
  SocialRecipientRemote? _recipientScope;
  SocialRecipientRemote? get socialRecipients {
    if (_controllerDisposed || _remote is! SocialRecipientProvider) return null;
    return _recipientScope ??= scopedSocialRecipients(
      (_remote as SocialRecipientProvider).socialRecipients,
      () => !_controllerDisposed,
    );
  }

  Future<SocialConversation?> openRecipient(SocialRecipientEntry entry) async {
    final remote = socialRecipients;
    if (remote == null || _controllerDisposed || _state.busy) return null;
    final key = _recipientOpenKeys.putIfAbsent(
      entry.profileId,
      IdempotencyKey.generate,
    );
    SocialConversation? result;
    await _mutate(
      () async {
        result = await remote.open(entry, key);
        return result;
      },
      'Conversation opened.',
      reload: true,
    );
    if (_controllerDisposed) return null;
    if (result != null) _recipientOpenKeys.remove(entry.profileId);
    return result;
  }

  int _classifiedGeneration = 0;
  String _classifiedNextCursor = '';
  bool _classifiedLoadingMore = false, _classifiedActionBusy = false;
  final _classifiedSeenCursors = <String>{};
  bool get hasMoreClassifieds =>
      !_controllerDisposed && _classifiedNextCursor.isNotEmpty;
  bool get loadingMoreClassifieds => _classifiedLoadingMore;
  ClassifiedBusinessRemote? get classifiedBusiness =>
      !_controllerDisposed && _remote is ClassifiedBusinessRemote
      ? _remote as ClassifiedBusinessRemote
      : null;
  Future<ClassifiedListingPage> _classifiedPage(
    ClassifiedDiscoveryFilter filter, {
    String cursor = '',
  }) async {
    validateClassifiedViewerAddress(filter.viewerAddressId);
    final business = classifiedBusiness;
    if (business != null) {
      final page = await business.classifiedPage(filter, cursor: cursor);
      if (page.items.any(
        (v) =>
            !const {'USER', 'VENDOR'}.contains(v.publisherKind) ||
            (v.businessListing && filter.viewerAddressId.isEmpty),
      )) {
        throw const FormatException(
          'Classified audience authority is invalid.',
        );
      }
      return page;
    }
    if (filter.viewerAddressId.isNotEmpty || cursor.isNotEmpty) {
      throw StateError('Saved classifieds location is unavailable.');
    }
    final remote = classifiedDiscovery;
    return ClassifiedListingPage(
      items: remote == null
          ? await _remote.classifieds(
              query: filter.query,
              category: filter.category,
            )
          : await remote.discoverClassifieds(filter),
    );
  }

  void _resetClassifiedPages() {
    _classifiedNextCursor = '';
    _classifiedLoadingMore = false;
    _classifiedSeenCursors.clear();
  }

  void _acceptClassifiedCursor(String cursor) {
    if (cursor.isNotEmpty && !_classifiedSeenCursors.add(cursor)) {
      throw const FormatException('Classified continuation repeated.');
    }
    _classifiedNextCursor = cursor;
  }

  Future<void> loadMoreClassifieds() async {
    if (_controllerDisposed ||
        _classifiedLoadingMore ||
        _classifiedNextCursor.isEmpty ||
        _state.classifiedsLoading) {
      return;
    }
    final generation = _classifiedGeneration,
        filter = _classifiedFilter,
        cursor = _classifiedNextCursor;
    _classifiedLoadingMore = true;
    _set(_state.copyWith(clearClassifiedsError: true));
    try {
      final page = await _classifiedPage(filter, cursor: cursor);
      if (_controllerDisposed || generation != _classifiedGeneration) return;
      final seen = _state.classifieds.map((v) => v.id).toSet();
      if (page.items.any((v) => !seen.add(v.id))) {
        throw const FormatException('Classified records repeated.');
      }
      _acceptClassifiedCursor(page.nextCursor);
      _classifiedLoadingMore = false;
      _set(
        _state.copyWith(
          classifieds: List.unmodifiable([
            ..._state.classifieds,
            ...page.items,
          ]),
          clearClassifiedsError: true,
        ),
      );
    } catch (_) {
      if (_controllerDisposed || generation != _classifiedGeneration) return;
      _resetClassifiedPages();
      _set(
        _state.copyWith(
          classifieds: const [],
          classifiedsError:
              'Current listings could not be confirmed. Refresh the search or choose another saved location.',
        ),
      );
    }
  }

  ClassifiedDiscoveryFilter _classifiedFilter =
      const ClassifiedDiscoveryFilter();
  ClassifiedDiscoveryFilter get classifiedFilter => _classifiedFilter;
  ClassifiedDiscoveryRemote? get classifiedDiscovery =>
      _remote is ClassifiedDiscoveryRemote
      ? _remote as ClassifiedDiscoveryRemote
      : null;
  Future<void> discoverClassifieds(ClassifiedDiscoveryFilter filter) async {
    if (_controllerDisposed) return;
    final generation = ++_classifiedGeneration;
    _resetClassifiedPages();
    _classifiedFilter = filter;
    _set(
      _state.copyWith(
        classifieds: const [],
        classifiedsLoading: true,
        clearClassifiedsError: true,
      ),
    );
    try {
      final page = await _classifiedPage(filter);
      if (_controllerDisposed || generation != _classifiedGeneration) return;
      _acceptClassifiedCursor(page.nextCursor);
      _set(
        _state.copyWith(
          classifieds: List.unmodifiable(page.items),
          classifiedsLoading: false,
          clearClassifiedsError: true,
        ),
      );
    } catch (_) {
      if (_controllerDisposed || generation != _classifiedGeneration) return;
      _set(
        _state.copyWith(
          classifieds: const [],
          classifiedsLoading: false,
          classifiedsError:
              'The selected listings could not be loaded. Refresh the registered location and try again.',
        ),
      );
    }
  }

  SocialVisualRemote? _creatorVisualScope;
  SocialVisualRemote? get visualMedia {
    if (_controllerDisposed || _remote is! SocialVisualProvider) return null;
    return _creatorVisualScope ??= scopedSocialVisualRemote(
      (_remote as SocialVisualProvider).visualMedia,
      () => !_controllerDisposed,
    );
  }

  SocialLibraryRemote? get socialLibrary => _remote is SocialLibraryProvider
      ? (_remote as SocialLibraryProvider).socialLibrary
      : null;
  Phase5State _state = const Phase5State();
  Phase5State get state => _state;
  Future<void> load() async {
    if (_controllerDisposed || _state.busy) return;
    final classifiedGeneration = ++_classifiedGeneration;
    _resetClassifiedPages();
    _set(
      _state.copyWith(
        status: Phase5Status.loading,
        clearMessage: true,
        classifieds: const [],
        classifiedsLoading: false,
        clearClassifiedsError: true,
      ),
    );
    final emergencyLoad = loadEmergencies();
    try {
      final values = await Future.wait<Object>([
        _remote.ephemeral(),
        _remote.conversations(),
        _remote.homes(),
        _classifiedPage(_classifiedFilter),
      ]);
      if (_controllerDisposed) return;
      if (classifiedGeneration == _classifiedGeneration) {
        _acceptClassifiedCursor(
          (values[3] as ClassifiedListingPage).nextCursor,
        );
      }
      _set(
        _state.copyWith(
          status: Phase5Status.ready,
          stories: List.unmodifiable(values[0] as List<SocialEphemeral>),
          conversations: List.unmodifiable(
            values[1] as List<SocialConversation>,
          ),
          homes: List.unmodifiable(values[2] as List<HomeListing>),
          classifieds: classifiedGeneration == _classifiedGeneration
              ? List.unmodifiable((values[3] as ClassifiedListingPage).items)
              : _state.classifieds,
          classifiedsLoading: classifiedGeneration == _classifiedGeneration
              ? false
              : _state.classifiedsLoading,
        ),
      );
      await _remote.setPresence('ONLINE');
    } catch (error) {
      _fail(error, 'Community services could not be loaded.');
    }
    await emergencyLoad;
  }

  Future<void> loadEmergencies() async {
    if (_controllerDisposed || _state.emergenciesBusy) return;
    _set(_state.copyWith(emergencyStatus: Phase5Status.loading));
    try {
      final requests = await _remote.emergencies();
      _set(
        _state.copyWith(
          emergencyStatus: Phase5Status.ready,
          emergencies: List.unmodifiable(requests),
          clearEmergencyNotice: true,
        ),
      );
    } catch (_) {
      _set(_state.copyWith(emergencyStatus: Phase5Status.failure));
    }
  }

  int _marketplaceGeneration = 0;
  final Map<String, String> _marketplaceKeys = {};
  bool get supportsHomeDiscovery => _remote is MarketplaceGeoRemote;
  Future<HomeDiscoveryResult> discoverHomes({
    required double centerLatitude,
    required double centerLongitude,
    required double radiusKM,
    String query = '',
    String purpose = '',
  }) {
    final remote = _remote;
    if (remote is! MarketplaceGeoRemote || _controllerDisposed) {
      throw StateError('Nearby home search is unavailable.');
    }
    return (remote as MarketplaceGeoRemote).discoverHomes(
      centerLatitude: centerLatitude,
      centerLongitude: centerLongitude,
      radiusKM: radiusKM,
      query: query,
      purpose: purpose,
    );
  }

  bool get supportsValuation => _remote is MarketplaceValuationRemote;
  Future<HomeEstimate> homeEstimate(String id) {
    final remote = _remote;
    if (remote is! MarketplaceValuationRemote || _controllerDisposed) {
      throw StateError('Market estimates are unavailable.');
    }
    return (remote as MarketplaceValuationRemote).homeEstimate(id);
  }

  bool get supportsMarketplace => _remote is MarketplaceRemote;
  bool get supportsHostedMarketplace => _remote is HostedMarketplaceRemote;
  Future<HostedMarketplaceSession?> currentHostedSession({
    String? kind,
    String? listingId,
    String? plan,
  }) async {
    final remote = _remote;
    if (remote is! HostedMarketplaceRemote) {
      throw StateError('Secure marketplace verification is unavailable.');
    }
    try {
      return kind == null
          ? await (remote as HostedMarketplaceRemote).currentOwnerVerification()
          : await (remote as HostedMarketplaceRemote).currentPlanPurchase(
              kind,
              listingId!,
              plan!,
            );
    } on ApiFailure catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<HostedMarketplaceSession> startHostedSession({
    String legalName = '',
    String? kind,
    String? listingId,
    String? plan,
  }) async {
    final remote = _remote;
    if (remote is! HostedMarketplaceRemote) {
      throw StateError('Secure marketplace verification is unavailable.');
    }
    final fingerprint = kind == null
        ? 'owner-verification:$legalName'
        : 'plan-checkout:$kind:$listingId:$plan';
    final key = _marketplaceKeys.putIfAbsent(
      fingerprint,
      IdempotencyKey.generate,
    );
    final session = kind == null
        ? await (remote as HostedMarketplaceRemote).startOwnerVerification(
            legalName,
            key,
          )
        : await (remote as HostedMarketplaceRemote).startPlanPurchase(
            kind,
            listingId!,
            plan!,
            key,
          );
    _marketplaceKeys.remove(fingerprint);
    return session;
  }

  Future<HostedMarketplaceSession> refreshHostedSession(
    HostedMarketplaceSession session, {
    bool ownerVerification = false,
  }) async {
    final remote = _remote;
    if (remote is! HostedMarketplaceRemote) {
      throw StateError('Secure marketplace verification is unavailable.');
    }
    return ownerVerification
        ? await (remote as HostedMarketplaceRemote).refreshOwnerVerification(
            session.id,
          )
        : await (remote as HostedMarketplaceRemote).refreshPlanPurchase(
            session.id,
          );
  }

  Future<void> applyHostedPlan(
    HostedMarketplaceSession session,
    String kind,
    String listingId,
    String plan,
  ) async {
    if (!session.verified) {
      throw StateError('The provider has not verified the purchase.');
    }
    final remote = _remote;
    if (remote is! HostedMarketplaceRemote) {
      throw StateError('Secure marketplace verification is unavailable.');
    }
    final fingerprint = 'plan-apply:${session.id}';
    final key = _marketplaceKeys.putIfAbsent(
      fingerprint,
      IdempotencyKey.generate,
    );
    await (remote as HostedMarketplaceRemote).applyPurchasedPlan(
      kind,
      listingId,
      plan,
      key,
    );
    _marketplaceKeys.remove(fingerprint);
    await loadMarketplace();
    await load();
  }

  Future<void> loadMarketplace() async {
    final remote = _remote;
    if (remote is! MarketplaceRemote || _controllerDisposed) return;
    final generation = ++_marketplaceGeneration;
    _set(
      _state.copyWith(marketplaceLoading: true, clearMarketplaceError: true),
    );
    try {
      final values = await Future.wait<Object>([
        (remote as MarketplaceRemote).ownedHomes(),
        (remote as MarketplaceRemote).ownedClassifieds(),
        (remote as MarketplaceRemote).homeInquiries(),
        (remote as MarketplaceRemote).homeVisits(),
      ]);
      if (_controllerDisposed || generation != _marketplaceGeneration) return;
      _set(
        _state.copyWith(
          marketplaceLoading: false,
          ownedHomes: List.unmodifiable(values[0] as List<HomeListing>),
          ownedClassifieds: List.unmodifiable(
            values[1] as List<ClassifiedListing>,
          ),
          homeInquiries: List.unmodifiable(values[2] as List<HomeInquiry>),
          homeVisits: List.unmodifiable(values[3] as List<HomeVisit>),
        ),
      );
    } catch (error) {
      if (_controllerDisposed || generation != _marketplaceGeneration) return;
      _set(
        _state.copyWith(
          marketplaceLoading: false,
          marketplaceError: error is ApiFailure
              ? error.message
              : 'Marketplace activity could not be loaded. Retry.',
        ),
      );
    }
  }

  Future<void> transitionInquiry(
    HomeInquiry item,
    String status, {
    String response = '',
  }) async {
    final remote = _remote;
    if (remote is! MarketplaceRemote ||
        _state.marketplaceLoading ||
        !item.allowedActions.contains(status)) {
      return;
    }
    final fingerprint = 'inquiry:${item.id}:${item.revision}:$status:$response';
    final key = _marketplaceKeys.putIfAbsent(
      fingerprint,
      IdempotencyKey.generate,
    );
    _set(
      _state.copyWith(marketplaceLoading: true, clearMarketplaceError: true),
    );
    try {
      await (remote as MarketplaceRemote).transitionInquiry(
        item,
        status,
        idempotencyKey: key,
        response: response,
      );
      _marketplaceKeys.remove(fingerprint);
      await loadMarketplace();
    } catch (error) {
      if (!_controllerDisposed) {
        _set(
          _state.copyWith(
            marketplaceLoading: false,
            marketplaceError: error is ApiFailure
                ? error.message
                : 'The inquiry could not be updated. Retry.',
          ),
        );
      }
    }
  }

  Future<void> transitionVisit(HomeVisit item, String status) async {
    final remote = _remote;
    if (remote is! MarketplaceRemote ||
        _state.marketplaceLoading ||
        !item.allowedActions.contains(status)) {
      return;
    }
    final fingerprint = 'visit:${item.id}:${item.revision}:$status';
    final key = _marketplaceKeys.putIfAbsent(
      fingerprint,
      IdempotencyKey.generate,
    );
    _set(
      _state.copyWith(marketplaceLoading: true, clearMarketplaceError: true),
    );
    try {
      await (remote as MarketplaceRemote).transitionVisit(
        item,
        status,
        idempotencyKey: key,
      );
      _marketplaceKeys.remove(fingerprint);
      await loadMarketplace();
    } catch (error) {
      if (!_controllerDisposed) {
        _set(
          _state.copyWith(
            marketplaceLoading: false,
            marketplaceError: error is ApiFailure
                ? error.message
                : 'The visit could not be updated. Retry.',
          ),
        );
      }
    }
  }

  Future<MarketplaceResolvedImage> resolveListingImage(
    MarketplaceImage image,
  ) async {
    if (_controllerDisposed) throw StateError('This account has changed.');
    final generation = _classifiedGeneration,
        address = _classifiedFilter.viewerAddressId;
    final remote = _remote;
    final business = classifiedBusiness;
    final classified = image.resolvePath.startsWith(
      '/v1/classifieds/listings/',
    );
    final result = classified && business != null
        ? await business.classifiedImageAt(image, viewerAddressId: address)
        : remote is MarketplaceRemote
        ? await (remote as MarketplaceRemote).resolveListingImage(image)
        : throw StateError('Listing photos are unavailable.');
    if (_controllerDisposed ||
        (classified &&
            (generation != _classifiedGeneration ||
                address != _classifiedFilter.viewerAddressId))) {
      throw StateError('Choose the current classifieds location again.');
    }
    return result;
  }

  Future<void> createCollection(String name) =>
      _mutate(() => _remote.createCollection(name), 'Collection created.');
  Future<SocialConversation?> openConversation(String profileId) async {
    SocialConversation? result;
    await _mutate(
      () async {
        result = await _remote.openConversation(profileId);
        return result;
      },
      'Message request created.',
      reload: true,
    );
    return result;
  }

  Future<List<SocialMessage>> messages(String id) => _remote.messages(id);
  Future<void> sendMessage(String id, String body, {String? voiceMediaId}) =>
      _mutate(
        () => _remote.sendMessage(id, body, voiceMediaId: voiceMediaId),
        'Message delivered.',
      );
  Future<String?> prepareVoiceMessage(String assetId) async {
    if (_controllerDisposed || _state.busy) return null;
    if (!_validCommunityMediaReference(assetId)) {
      _fail(
        const FormatException('Voice reference invalid.'),
        'Record a voice note with the private media provider first.',
      );
      return null;
    }
    final known = _preparedVoices[assetId];
    if (known != null) return known;
    _set(_state.copyWith(status: Phase5Status.submitting, clearMessage: true));
    try {
      final remote = _remote;
      final key = _voicePrepareKeys.putIfAbsent(
        assetId,
        IdempotencyKey.generate,
      );
      final media = remote is SocialVoiceDraftRemote
          ? await (remote as SocialVoiceDraftRemote).createVoiceMedia(
              assetId,
              idempotencyKey: key,
            )
          : await remote.createMedia(assetId, 'VOICE');
      if (media.kind != 'VOICE' ||
          !const {'READY', 'QUARANTINED'}.contains(media.state)) {
        throw const FormatException(
          'Voice safety processing rejected this file.',
        );
      }
      _preparedVoices[assetId] = media.id;
      _set(_state.copyWith(status: Phase5Status.ready));
      return media.id;
    } catch (error) {
      _fail(
        error,
        'Voice note could not be prepared. Retry without recording again.',
      );
      return null;
    }
  }

  Future<SocialMessage?> submitVoiceMessage(String cid, String job) async {
    if (_controllerDisposed || _state.busy) return null;
    if (!_validCommunityMediaReference(job)) {
      _fail(
        const FormatException('Invalid voice job.'),
        'A private voice note is required.',
      );
      return null;
    }
    _set(_state.copyWith(status: Phase5Status.submitting, clearMessage: true));
    final draft = '$cid:$job';
    try {
      final remote = _remote,
          key = _voiceMessageKeys.putIfAbsent(draft, IdempotencyKey.generate);
      final result = remote is SocialVoiceDraftRemote
          ? await (remote as SocialVoiceDraftRemote).sendVoiceMessage(
              cid,
              job,
              idempotencyKey: key,
            )
          : await remote.sendMessage(cid, '', voiceMediaId: job);
      if (result.conversationId != cid ||
          result.voiceMediaId != job ||
          !const {
            'PENDING_REVIEW',
            'DELIVERED',
            'TOMBSTONED',
          }.contains(result.status)) {
        throw const FormatException('Invalid voice publication response.');
      }
      _voiceMessageKeys.remove(draft);
      final assets = _preparedVoices.entries
          .where((entry) => entry.value == job)
          .map((entry) => entry.key)
          .toList();
      for (final asset in assets) {
        _preparedVoices.remove(asset);
        _voicePrepareKeys.remove(asset);
      }
      _set(
        _state.copyWith(
          status: Phase5Status.ready,
          message: result.status == 'PENDING_REVIEW'
              ? 'Voice note awaiting safety review.'
              : result.status == 'DELIVERED'
              ? 'Voice note sent.'
              : 'Voice note was not approved.',
        ),
      );
      return result;
    } catch (error) {
      _fail(
        error,
        'Voice note could not be sent. Retry without recording again.',
      );
      return null;
    }
  }

  Future<void> acceptConversation(String id) => _mutate(
    () => _remote.acceptConversation(id),
    'Message request accepted.',
    reload: true,
  );
  SocialCallRelayRemote? get callRelay => _remote is SocialCallRelayRemote
      ? _remote as SocialCallRelayRemote
      : null;
  final _callingAvailability = ValueNotifier(
    SocialCallingAvailability.checking,
  );
  ValueListenable<SocialCallingAvailability> get callingAvailability =>
      _callingAvailability;

  void updateCallingAvailability(SocialCallingAvailability value) {
    if (!_controllerDisposed) _callingAvailability.value = value;
  }

  final _rtcCalls = <SocialRtcCallController>{};
  bool get hasActiveRtcCall => _rtcCalls.isNotEmpty;
  SocialRtcCallController? createRtcCall({
    required SocialCall call,
    required SocialRtcPeer peer,
    required bool incoming,
  }) {
    final relay = callRelay;
    if (relay == null || hasActiveRtcCall) return null;
    late SocialRtcCallController active;
    active = SocialRtcCallController(
      call: call,
      peer: peer,
      remote: relay,
      incoming: incoming,
      onClosed: () => _rtcCalls.remove(active),
    );
    _rtcCalls.add(active);
    return active;
  }

  Future<SocialCall?> createCall(String id, String kind) async {
    SocialCall? call;
    await _mutate(() async {
      call = await _remote.createCall(id, kind);
      return call;
    }, '$kind call started.');
    return call;
  }

  Future<SocialCall?> signalCall(
    String callId,
    String type, {
    String payload = '',
  }) async {
    SocialCall? call;
    await _mutate(() async {
      call = await _remote.signalCall(callId, type, payload);
      return call;
    }, type == 'END' ? 'Call ended.' : 'Call signalling updated.');
    return call;
  }

  Future<void> createStory({
    required String assetId,
    required String kind,
    required String caption,
  }) async {
    if (_state.busy) return;
    final normalizedKind = kind.trim().toUpperCase();
    final normalizedCaption = caption.trim();
    if (!_validCommunityMediaReference(assetId) ||
        !const {'STORY', 'REEL'}.contains(normalizedKind) ||
        normalizedCaption.length > 1000) {
      _fail(
        const FormatException('Media asset reference is invalid.'),
        'Select valid media and caption from the private provider before publishing.',
      );
      return;
    }
    _set(_state.copyWith(status: Phase5Status.submitting, clearMessage: true));
    try {
      final media = await _remote.createMedia(
        assetId,
        normalizedKind == 'STORY' ? 'IMAGE' : 'VIDEO',
      );
      final publication = await _remote.createEphemeral(
        normalizedKind,
        media.id,
        normalizedCaption,
      );
      _set(_state.copyWith(status: Phase5Status.ready));
      await load();
      if (_state.status != Phase5Status.failure) {
        _set(
          _state.copyWith(
            message: publication.status == 'PUBLISHED'
                ? '$normalizedKind published.'
                : 'Media submitted to the safety pipeline. It will publish automatically after approval.',
          ),
        );
      }
    } catch (error) {
      _fail(error, 'Media could not be submitted.');
    }
  }

  Future<void> setHighlight(SocialEphemeral item, bool active) => _mutate(
    () => _remote.setHighlight(item.id, active),
    active ? 'Added to highlights.' : 'Removed from highlights.',
    reload: true,
  );
  Future<void> inquireHome(String id, String message) => _mutate(
    () => _remote.inquireHome(id, message),
    'Inquiry sent to the verified owner.',
  );
  Future<void> scheduleVisit(String id, DateTime when) =>
      _mutate(() => _remote.scheduleVisit(id, when), 'Visit requested.');
  Future<void> upgradeHome(String id, String plan) => _mutate(
    () => _remote.upgradeHome(id, plan),
    'Home listing upgraded.',
    reload: true,
  );
  Future<void> createHome(Map<String, Object?> input) async {
    HomeListing? created;
    await _mutate(() async {
      final remote = _remote;
      final key = _marketplaceKeys.putIfAbsent(
        "home-create:${jsonEncode(input)}",
        IdempotencyKey.generate,
      );
      created = remote is MarketplaceRemote
          ? await (remote as MarketplaceRemote).createHomeWithKey(input, key)
          : await remote.createHome(input);
      return created;
    }, 'Home listing saved as a KYC-gated draft.');
    if (created != null) {
      _set(
        _state.copyWith(homes: List.unmodifiable([created!, ..._state.homes])),
      );
    }
  }

  bool get supportsOwnerCommands => _remote is MarketplaceOwnerRemote;
  Future<bool> saveOwnedHome(HomeListing listing, Map<String, Object?> input) =>
      _ownerListingCommand(
        'home-edit:${listing.id}:${listing.revision}:${jsonEncode(input)}',
        listing.allowedActions.contains('EDIT'),
        (remote, key) => remote.editHome(listing, input, key),
      );
  Future<bool> withdrawOwnedHome(HomeListing listing) => _ownerListingCommand(
    'home-withdraw:${listing.id}:${listing.revision}',
    listing.allowedActions.contains('WITHDRAW'),
    (remote, key) => remote.withdrawHome(listing, key),
  );
  Future<bool> saveOwnedClassified(
    ClassifiedListing listing,
    Map<String, Object?> input,
  ) => _ownerListingCommand(
    'classified-edit:${listing.id}:${listing.revision}:${jsonEncode(input)}',
    listing.allowedActions.contains('EDIT'),
    (remote, key) => remote.editClassified(listing, input, key),
  );
  Future<bool> withdrawOwnedClassified(ClassifiedListing listing) =>
      _ownerListingCommand(
        'classified-withdraw:${listing.id}:${listing.revision}',
        listing.allowedActions.contains('WITHDRAW'),
        (remote, key) => remote.withdrawClassified(listing, key),
      );
  Future<bool> _ownerListingCommand(
    String fingerprint,
    bool allowed,
    Future<Object> Function(MarketplaceOwnerRemote, String) execute,
  ) async {
    final remote = _remote;
    if (remote is! MarketplaceOwnerRemote ||
        !allowed ||
        _state.busy ||
        _controllerDisposed) {
      return false;
    }
    final key = _marketplaceKeys.putIfAbsent(
      fingerprint,
      IdempotencyKey.generate,
    );
    var committed = false;
    await _mutate(() async {
      await execute(remote as MarketplaceOwnerRemote, key);
      committed = true;
      return null;
    }, 'Listing saved.');
    if (!committed || _controllerDisposed) return false;
    _marketplaceKeys.remove(fingerprint);
    await loadMarketplace();
    await load();
    return true;
  }

  Future<void> publishHome(HomeListing listing) => _mutate(
    () => _remote.publishHome(listing),
    'Home listing published.',
    reload: true,
  );
  Future<ClassifiedContactDisclosure?> revealContact(
    String id,
    String channel, {
    String? expectedViewerAddressId,
  }) async {
    if (_controllerDisposed ||
        _state.busy ||
        _classifiedActionBusy ||
        (expectedViewerAddressId != null &&
            expectedViewerAddressId != _classifiedFilter.viewerAddressId)) {
      return null;
    }
    final generation = _classifiedGeneration,
        address = _classifiedFilter.viewerAddressId,
        business = classifiedBusiness;
    if (business == null && address.isNotEmpty) return null;
    final intent = 'classified-contact:$id:$channel:$address';
    final key = _marketplaceKeys.putIfAbsent(intent, IdempotencyKey.generate);
    _classifiedActionBusy = true;
    try {
      final value = business == null
          ? await _remote.revealContact(id, channel)
          : await business.classifiedContactAt(
              id,
              channel,
              viewerAddressId: address,
              key: key,
            );
      if (_controllerDisposed ||
          generation != _classifiedGeneration ||
          address != _classifiedFilter.viewerAddressId) {
        return null;
      }
      _marketplaceKeys.remove(intent);
      _set(
        _state.copyWith(
          status: Phase5Status.ready,
          message: 'Contact revealed with your consent.',
        ),
      );
      return value;
    } catch (error) {
      if (!_controllerDisposed && generation == _classifiedGeneration) {
        _fail(
          error,
          'The seller contact could not be confirmed. Refresh the location and retry.',
        );
      }
      return null;
    } finally {
      _classifiedActionBusy = false;
    }
  }

  Future<void> reportClassified(
    String id, {
    String? expectedViewerAddressId,
  }) async {
    if (_controllerDisposed ||
        _state.busy ||
        _classifiedActionBusy ||
        (expectedViewerAddressId != null &&
            expectedViewerAddressId != _classifiedFilter.viewerAddressId)) {
      return;
    }
    final generation = _classifiedGeneration,
        address = _classifiedFilter.viewerAddressId,
        business = classifiedBusiness;
    if (business == null && address.isNotEmpty) return;
    final intent = 'classified-report:$id:$address';
    final key = _marketplaceKeys.putIfAbsent(intent, IdempotencyKey.generate);
    _classifiedActionBusy = true;
    try {
      if (business == null) {
        await _remote.reportClassified(id, 'SCAM');
      } else {
        await business.classifiedReportAt(
          id,
          'SCAM',
          viewerAddressId: address,
          key: key,
        );
      }
      if (_controllerDisposed || generation != _classifiedGeneration) return;
      _marketplaceKeys.remove(intent);
      _set(
        _state.copyWith(
          status: Phase5Status.ready,
          message: 'Report sent for moderation.',
        ),
      );
      await discoverClassifieds(_classifiedFilter);
    } catch (error) {
      if (!_controllerDisposed && generation == _classifiedGeneration) {
        _fail(
          error,
          'The report could not be confirmed. Retry the original action.',
        );
      }
    } finally {
      _classifiedActionBusy = false;
    }
  }

  Future<void> createClassified(Map<String, Object?> input) async {
    ClassifiedListing? created;
    await _mutate(() async {
      final remote = _remote;
      final key = _marketplaceKeys.putIfAbsent(
        "classified-create:${jsonEncode(input)}",
        IdempotencyKey.generate,
      );
      created = remote is MarketplaceRemote
          ? await (remote as MarketplaceRemote).createClassifiedWithKey(
              input,
              key,
            )
          : await remote.createClassified(input);
      return created;
    }, 'Classified submitted for publication.');
    if (created != null) {
      if (classifiedDiscovery != null) {
        await discoverClassifieds(_classifiedFilter);
        return;
      }
      _set(
        _state.copyWith(
          classifieds: List.unmodifiable([created!, ..._state.classifieds]),
        ),
      );
    }
  }

  Future<void> repostClassified(String id) => _mutate(
    () => _remote.repostClassified(id),
    'Classified reposted.',
    reload: true,
  );
  Future<void> upgradeClassified(String id, String plan) => _mutate(
    () => _remote.upgradeClassified(id, plan),
    'Classified upgraded.',
    reload: true,
  );
  Future<bool> createEmergency({
    required String category,
    required String description,
    required double latitude,
    required double longitude,
    required double accuracyM,
    required DateTime capturedAt,
  }) {
    if (!isEmergencyDescriptionValid(description) ||
        _state.emergencyNotice == EmergencyRequestNotice.requestUnconfirmed) {
      return Future.value(false);
    }
    return _changeEmergency(
      () => _remote.createEmergency(
        category: category,
        description: description.trim(),
        priority: 'CRITICAL',
        latitude: latitude,
        longitude: longitude,
        accuracyM: accuracyM,
        capturedAt: capturedAt,
      ),
      valid: (receipt) =>
          receipt.category == category &&
          receipt.description == description.trim() &&
          receipt.locationConsent,
      success: EmergencyRequestNotice.sent,
      failure: EmergencyRequestNotice.requestUnconfirmed,
    );
  }

  Future<void> revokeEmergencyLocation(String id) async {
    await _changeEmergency(
      () => _remote.updateEmergencyLocation(id, consent: false),
      valid: (receipt) =>
          receipt.id == id &&
          !receipt.locationConsent &&
          receipt.location == null,
      success: EmergencyRequestNotice.sharingStopped,
      failure: EmergencyRequestNotice.sharingUnconfirmed,
    );
  }

  Future<bool> _changeEmergency(
    Future<EmergencyAssistance> Function() command, {
    required bool Function(EmergencyAssistance) valid,
    required EmergencyRequestNotice success,
    required EmergencyRequestNotice failure,
  }) async {
    if (_controllerDisposed || _state.emergenciesBusy) return false;
    _set(
      _state.copyWith(
        emergencyStatus: Phase5Status.submitting,
        clearEmergencyNotice: true,
      ),
    );
    try {
      final request = await command();
      if (_controllerDisposed) return false;
      if (!valid(request)) {
        throw const FormatException('Unexpected emergency receipt.');
      }
      _set(
        _state.copyWith(
          emergencyStatus: Phase5Status.ready,
          emergencyNotice: success,
          emergencies: List.unmodifiable([
            request,
            ..._state.emergencies.where((item) => item.id != request.id),
          ]),
        ),
      );
      return true;
    } catch (_) {
      _set(
        _state.copyWith(
          emergencyStatus: Phase5Status.failure,
          emergencyNotice: failure,
        ),
      );
      return false;
    }
  }

  Future<List<EmergencyMessage>> emergencyMessages(
    String id, {
    ApiCancellationToken? cancellationToken,
  }) async {
    _requireEmergencySession();
    final messages = await _remote.emergencyMessages(
      id,
      cancellationToken: cancellationToken,
    );
    _requireEmergencySession();
    if (messages.any((message) => message.requestId != id)) {
      throw const FormatException('Emergency updates have an invalid scope.');
    }
    return messages;
  }

  Future<EmergencyMessage> sendEmergencyMessage(
    String id,
    String body, {
    required String idempotencyKey,
    ApiCancellationToken? cancellationToken,
  }) async {
    _requireEmergencySession();
    final message = await _remote.sendEmergencyMessage(
      id,
      body,
      idempotencyKey: idempotencyKey,
      cancellationToken: cancellationToken,
    );
    _requireEmergencySession();
    if (message.requestId != id ||
        message.body != body ||
        message.status != 'DELIVERED') {
      throw const FormatException('Emergency update could not be confirmed.');
    }
    return message;
  }

  void _requireEmergencySession() {
    if (_controllerDisposed) throw StateError('This account has changed.');
  }

  Future<AccountDataExport?> exportAccountData() async {
    AccountDataExport? value;
    await _mutate(() async {
      value = await _remote.exportAccountData();
      return value;
    }, 'Account data export generated.');
    return value;
  }

  Future<AccountDeletionRequest?> requestAccountDeletion(String reason) async {
    AccountDeletionRequest? value;
    await _mutate(() async {
      value = await _remote.requestAccountDeletion(reason);
      return value;
    }, 'Account deletion scheduled.');
    return value;
  }

  Future<void> _mutate(
    Future<Object?> Function() command,
    String success, {
    bool reload = false,
  }) async {
    if (_state.busy) return;
    _set(_state.copyWith(status: Phase5Status.submitting, clearMessage: true));
    try {
      await command();
      _set(_state.copyWith(status: Phase5Status.ready, message: success));
      if (reload) await load();
    } catch (error) {
      _fail(error, 'The action could not be completed.');
    }
  }

  void clearMessage() => _set(_state.copyWith(clearMessage: true));
  void _fail(Object error, String fallback) => _set(
    _state.copyWith(
      status: Phase5Status.failure,
      message: error is ApiFailure ? error.message : fallback,
    ),
  );
  void _set(Phase5State value) {
    if (_controllerDisposed) return;
    _state = value;
    notifyListeners();
  }
}

bool _validCommunityMediaReference(String value) =>
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:-]{7,159}$').hasMatch(value);

Map<String, Object?> _object(Object? value, String label) {
  if (value is! Map<String, Object?>) {
    throw FormatException('$label must be an object.');
  }
  return value;
}

String _string(
  Map<String, Object?> json,
  String key, {
  bool allowEmpty = false,
}) {
  final value = json[key];
  if (value is! String || (!allowEmpty && value.trim().isEmpty)) {
    throw FormatException('$key must be a string.');
  }
  return value;
}

String _optionalString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return '';
  if (value is! String) throw FormatException('$key must be a string.');
  return value;
}

int _int(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int || value < 0) {
    throw FormatException('$key must be a non-negative integer.');
  }
  return value;
}

int _positive(Map<String, Object?> json, String key) {
  final value = _int(json, key);
  if (value < 1) throw FormatException('$key must be positive.');
  return value;
}

double _number(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! num) throw FormatException('$key must be a number.');
  return value.toDouble();
}

bool _bool(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! bool) throw FormatException('$key must be a boolean.');
  return value;
}

List<Object?> _list(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! List<Object?>) throw FormatException('$key must be a list.');
  return value;
}

List<String> _strings(Map<String, Object?> json, String key) {
  final value = _list(json, key);
  if (value.any((item) => item is! String)) {
    throw FormatException('$key must contain strings.');
  }
  return List.unmodifiable(value.cast<String>());
}

DateTime _instant(Map<String, Object?> json, String key) {
  final value = DateTime.tryParse(_string(json, key));
  if (value == null || !value.isUtc) throw FormatException('$key must be UTC.');
  return value;
}

List<MarketplaceImage> _marketplaceMedia(Map<String, Object?> json) {
  final media = json['media'];
  if (media is List) {
    return List.unmodifiable(media.map(MarketplaceImage.fromJson));
  }
  final kind = json.containsKey('property_type') ? 'homes' : 'classifieds';
  final id = _string(json, 'id');
  return List.unmodifiable(
    (json['media_asset_ids'] as List<Object?>? ?? const []).cast<String>().map(
      (asset) => MarketplaceImage(
        assetId: asset,
        resolvePath: '/v1/$kind/listings/$id/media/$asset:resolve',
        altText: _string(json, 'title'),
      ),
    ),
  );
}
