import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'catalog.dart';
import 'localization.dart' show VendorPromotionText;
import 'vendor_boost_quote.dart' show validVendorBoostPlacement;
import 'vendor_money_input.dart';
import 'vendor_bank_replacement.dart';
import 'vendor_promotion_review.dart';
import 'phase5.dart' show EmergencyAssistance, isEmergencyDescriptionValid;
import 'service_booking.dart' show ServiceBookingAddress;
import 'shipment_fulfillment.dart';

export 'shipment_fulfillment.dart' show ChatMessageRecord, OrderConversation;
export 'vendor_promotion_review.dart';

enum OperationsStatus { idle, loading, ready, submitting, offline, failure }

/// Opaque document references returned by a private onboarding provider.
///
/// The mobile application never receives or persists extracted KYC fields.
final class VendorOnboardingDocument {
  const VendorOnboardingDocument({required this.kind, required this.assetId});

  final String kind;
  final String assetId;

  Map<String, Object?> toJson() => {'kind': kind, 'asset_id': assetId};
}

/// Masked bank metadata plus the provider-owned token used by the backend.
final class VendorOnboardingBankAccount {
  const VendorOnboardingBankAccount({
    required this.reference,
    required this.holderName,
    required this.last4,
    required this.ifsc,
  });

  final String reference;
  final String holderName;
  final String last4;
  final String ifsc;

  Map<String, Object?> toJson() => {
    'reference': reference,
    'holder_name': holderName,
    'last4': last4,
    'ifsc': ifsc,
  };
}

/// Integration boundary for OCR/KYC and bank-tokenization SDKs.
///
/// Production apps leave this unset until the approved private providers are
/// configured. The UI then fails closed instead of accepting raw documents or
/// bank account numbers.
abstract interface class VendorOnboardingProvider {
  Future<List<VendorOnboardingDocument>> collectDocuments();
  Future<VendorOnboardingBankAccount> tokenizeBankAccount();
}

final class VendorFieldVisitDraft {
  const VendorFieldVisitDraft({
    required this.scheduledAt,
    required this.latitude,
    required this.longitude,
    required this.allowedRadiusMeters,
  });

  final DateTime scheduledAt;
  final double latitude;
  final double longitude;
  final int allowedRadiusMeters;

  Map<String, Object?> toJson() => {
    'scheduled_at': scheduledAt.toUtc().toIso8601String(),
    'latitude': latitude,
    'longitude': longitude,
    'allowed_radius_m': allowedRadiusMeters,
  };
}

final class RiderOnboardingEvidence {
  const RiderOnboardingEvidence({
    required this.documents,
    required this.bankReference,
  });

  final List<RiderDocumentDraft> documents;
  final String bankReference;
}

/// Integration boundary for rider KYC, private uploads and bank tokenization.
abstract interface class RiderOnboardingProvider {
  Future<RiderOnboardingEvidence> collectEvidence({
    required String vehicleType,
  });
}

enum RiderPodEvidenceKind { blurredPhoto, signature }

final class RiderPodBinaryEvidence {
  const RiderPodBinaryEvidence({
    required this.bytes,
    required this.contentType,
  });

  final Uint8List bytes;
  final String contentType;
}

/// Device-camera boundary. Returning `null` means the rider cancelled capture.
abstract interface class RiderPodPhotoSource {
  Future<RiderPodBinaryEvidence?> capture(RiderTask task);
}

/// Private upload/processing boundary. Photo implementations must return only
/// the server-owned reference for the privacy-processed (blurred) result.
abstract interface class RiderPodEvidenceUploader {
  Future<String> upload({
    required RiderTask task,
    required RiderPodEvidenceKind kind,
    required RiderPodBinaryEvidence evidence,
  });
}

/// A restart-safe Rider journal stores only opaque references for this
/// account. A receipt retires the matching reference for that exact task.
abstract interface class RiderPodPhotoJournal {
  Future<String?> read(String taskId);
  Future<void> remember(String taskId, String assetId);
  Future<void> discard(String taskId, String assetId);
}

/// A task's upload can finish processing after the original request returns.
abstract interface class ResumableRiderPodPhotoUploader
    implements RiderPodEvidenceUploader {
  Future<String?> resumePhoto(RiderTask task);
}

final class RiderPodCaptureCoordinator {
  const RiderPodCaptureCoordinator({
    required RiderPodPhotoSource photoSource,
    required RiderPodEvidenceUploader uploader,
  }) : _photoSource = photoSource,
       _uploader = uploader;

  static const int maxPhotoBytes = 10 * 1024 * 1024;
  static const int maxSignatureBytes = 1024 * 1024;

  final RiderPodPhotoSource _photoSource;
  final RiderPodEvidenceUploader _uploader;

  Future<String?> capturePhoto(RiderTask task) async {
    final uploader = _uploader;
    if (uploader is ResumableRiderPodPhotoUploader) {
      final pending = await uploader.resumePhoto(task);
      if (pending != null) return _verifiedReference(pending);
    }
    final evidence = await _photoSource.capture(task);
    if (evidence == null) return null;
    _validateEvidence(
      evidence,
      kind: RiderPodEvidenceKind.blurredPhoto,
      maximumBytes: maxPhotoBytes,
      allowedContentTypes: const {'image/jpeg', 'image/png'},
    );
    return _upload(task, RiderPodEvidenceKind.blurredPhoto, evidence);
  }

  Future<String?> uploadSignature(RiderTask task, Uint8List bytes) async {
    final evidence = RiderPodBinaryEvidence(
      bytes: bytes,
      contentType: 'image/png',
    );
    _validateEvidence(
      evidence,
      kind: RiderPodEvidenceKind.signature,
      maximumBytes: maxSignatureBytes,
      allowedContentTypes: const {'image/png'},
    );
    return _upload(task, RiderPodEvidenceKind.signature, evidence);
  }

  Future<String> _upload(
    RiderTask task,
    RiderPodEvidenceKind kind,
    RiderPodBinaryEvidence evidence,
  ) async {
    return _verifiedReference(
      await _uploader.upload(task: task, kind: kind, evidence: evidence),
    );
  }

  static String _verifiedReference(String value) {
    final reference = value.trim();
    if (!_validPrivateReference(reference)) {
      throw const FormatException(
        'POD provider returned an invalid private asset reference.',
      );
    }
    return reference;
  }

  static void _validateEvidence(
    RiderPodBinaryEvidence evidence, {
    required RiderPodEvidenceKind kind,
    required int maximumBytes,
    required Set<String> allowedContentTypes,
  }) {
    if (evidence.bytes.isEmpty ||
        evidence.bytes.length > maximumBytes ||
        !allowedContentTypes.contains(evidence.contentType)) {
      throw FormatException('Invalid ${kind.name} evidence payload.');
    }
  }
}

final class VendorDocumentSummary {
  const VendorDocumentSummary({
    required this.kind,
    required this.ocrStatus,
    this.reviewReason,
  });

  factory VendorDocumentSummary.fromJson(Object? value) {
    final json = _roleObject(value, 'vendor document');
    return VendorDocumentSummary(
      kind: _roleString(json, 'kind'),
      ocrStatus: _roleString(json, 'ocr_status'),
      reviewReason: _optionalRoleString(json, 'review_reason'),
    );
  }

  final String kind;
  final String ocrStatus;
  final String? reviewReason;
}

final class VendorServiceZoneSummary {
  const VendorServiceZoneSummary({
    required this.id,
    required this.postalCodes,
    required this.radiusKm,
    required this.policyVersion,
  });

  factory VendorServiceZoneSummary.fromJson(Object? value) {
    final json = _roleObject(value, 'vendor service zone');
    final radius = json['radius_km'];
    if (radius is! num || !radius.toDouble().isFinite || radius <= 0) {
      throw const FormatException('radius_km is invalid.');
    }
    return VendorServiceZoneSummary(
      id: _roleString(json, 'id'),
      postalCodes: List.unmodifiable(
        _roleList(json, 'postal_codes').cast<String>(),
      ),
      radiusKm: radius.toDouble(),
      policyVersion: _roleString(json, 'policy_version'),
    );
  }

  final String id;
  final List<String> postalCodes;
  final double radiusKm;
  final String policyVersion;
}

final class VendorBankSummary {
  const VendorBankSummary({
    required this.holderName,
    required this.last4,
    required this.ifsc,
    required this.status,
  });

  factory VendorBankSummary.fromJson(Object? value) {
    final json = _roleObject(value, 'vendor bank account');
    return VendorBankSummary(
      holderName: _roleString(json, 'holder_name'),
      last4: _roleString(json, 'last4'),
      ifsc: _roleString(json, 'ifsc'),
      status: _roleString(json, 'status'),
    );
  }

  final String holderName;
  final String last4;
  final String ifsc;
  final String status;
}

final class VendorFieldVisitSummary {
  const VendorFieldVisitSummary({
    required this.id,
    required this.scheduledAt,
    this.checkedInAt,
  });

  factory VendorFieldVisitSummary.fromJson(Object? value) {
    final json = _roleObject(value, 'vendor field visit');
    return VendorFieldVisitSummary(
      id: _roleString(json, 'id'),
      scheduledAt: _roleInstant(json, 'scheduled_at'),
      checkedInAt: _optionalRoleInstant(json, 'checked_in_at'),
    );
  }

  final String id;
  final DateTime scheduledAt;
  final DateTime? checkedInAt;
}

final class VendorTimelineEvent {
  const VendorTimelineEvent({
    required this.status,
    required this.actor,
    required this.createdAt,
    this.reason,
  });

  factory VendorTimelineEvent.fromJson(Object? value) {
    final json = _roleObject(value, 'vendor timeline event');
    return VendorTimelineEvent(
      status: _roleString(json, 'status'),
      actor: _roleString(json, 'actor'),
      createdAt: _roleInstant(json, 'created_at'),
      reason: _optionalRoleString(json, 'reason'),
    );
  }

  final String status;
  final String actor;
  final DateTime createdAt;
  final String? reason;
}

final class VendorApplication {
  const VendorApplication({
    required this.id,
    required this.revision,
    required this.status,
    required this.businessName,
    required this.documents,
    required this.zoneCount,
    required this.bankStatus,
    required this.verified,
    required this.allowedActions,
    this.businessType = '',
    this.contactName = '',
    this.documentSummaries = const [],
    this.serviceZones = const [],
    this.bank,
    this.fieldVisit,
    this.timeline = const [],
    this.updatedAt,
  });

  factory VendorApplication.fromJson(Object? value) {
    final json = _roleObject(value, 'vendor application');
    final bank = json['bank_account'];
    final documents = _roleList(json, 'documents');
    final documentSummaries = documents
        .map(VendorDocumentSummary.fromJson)
        .toList(growable: false);
    final serviceZones = _roleList(json, 'service_zones');
    return VendorApplication(
      id: _roleString(json, 'id'),
      revision: _roleInteger(json, 'revision'),
      status: _roleString(json, 'status'),
      businessName: _roleString(json, 'business_name'),
      businessType: _roleString(json, 'business_type'),
      contactName: _roleString(json, 'contact_name'),
      documents: List.unmodifiable([
        for (final document in documentSummaries)
          <String, Object?>{
            'kind': document.kind,
            'ocr_status': document.ocrStatus,
            if (document.reviewReason != null)
              'review_reason': document.reviewReason,
          },
      ]),
      documentSummaries: List.unmodifiable(documentSummaries),
      zoneCount: serviceZones.length,
      serviceZones: List.unmodifiable(
        serviceZones.map(VendorServiceZoneSummary.fromJson),
      ),
      bankStatus: bank is Map<String, Object?>
          ? bank['status'] as String? ?? 'NOT_CONFIGURED'
          : 'NOT_CONFIGURED',
      bank: bank == null ? null : VendorBankSummary.fromJson(bank),
      fieldVisit: json['field_visit'] == null
          ? null
          : VendorFieldVisitSummary.fromJson(json['field_visit']),
      timeline: List.unmodifiable(
        _roleList(json, 'timeline').map(VendorTimelineEvent.fromJson),
      ),
      updatedAt: _roleInstant(json, 'updated_at'),
      verified: _roleBoolean(json, 'verified'),
      allowedActions: Set.unmodifiable(
        _roleList(json, 'allowed_actions').cast<String>(),
      ),
    );
  }

  final String id;
  final int revision;
  final String status;
  final String businessName;
  final String businessType;
  final String contactName;
  final List<Object?> documents;
  final List<VendorDocumentSummary> documentSummaries;
  final int zoneCount;
  final List<VendorServiceZoneSummary> serviceZones;
  final String bankStatus;
  final VendorBankSummary? bank;
  final VendorFieldVisitSummary? fieldVisit;
  final List<VendorTimelineEvent> timeline;
  final DateTime? updatedAt;
  final bool verified;
  final Set<String> allowedActions;
}

final class VendorCatalogItem {
  const VendorCatalogItem({
    required this.id,
    required this.revision,
    required this.kind,
    required this.name,
    required this.sku,
    required this.price,
    required this.stock,
    required this.approvalStatus,
    required this.active,
    required this.schedules,
    required this.allowedActions,
    this.description = '',
    this.updatedAt,
  });

  factory VendorCatalogItem.fromJson(Object? value) {
    final json = _roleObject(value, 'vendor catalog item');
    return VendorCatalogItem(
      id: _roleString(json, 'id'),
      revision: _roleInteger(json, 'revision'),
      kind: _roleString(json, 'kind'),
      name: _roleString(json, 'name'),
      description: _roleString(json, 'description'),
      sku: _roleString(json, 'sku'),
      price: CatalogMoney.fromJson(json['price']),
      stock: _roleInteger(json, 'stock'),
      approvalStatus: _roleString(json, 'approval_status'),
      active: _roleBoolean(json, 'active'),
      schedules: List.unmodifiable(_roleList(json, 'schedules')),
      allowedActions: Set.unmodifiable(
        _roleList(json, 'allowed_actions').cast<String>(),
      ),
      updatedAt: _roleInstant(json, 'updated_at'),
    );
  }

  final String id;
  final int revision;
  final String kind;
  final String name;
  final String description;
  final String sku;
  final CatalogMoney price;
  final int stock;
  final String approvalStatus;
  final bool active;
  final List<Object?> schedules;
  final Set<String> allowedActions;
  final DateTime? updatedAt;
}

final class VendorQueueLine {
  const VendorQueueLine({
    required this.name,
    required this.quantity,
    this.variant = '',
    this.options = const [],
    this.note = '',
  });

  factory VendorQueueLine.fromJson(Object? value) {
    final json = _roleObject(value, 'vendor queue line');
    final name = _roleString(json, 'name');
    final quantity = _roleInteger(json, 'quantity');
    if (name.trim().isEmpty || quantity < 1) {
      throw const FormatException('The vendor queue line is invalid.');
    }
    return VendorQueueLine(
      name: name,
      quantity: quantity,
      variant: json['variant'] as String? ?? '',
      options: List.unmodifiable(_roleList(json, 'options').cast<String>()),
      note: json['note'] as String? ?? '',
    );
  }

  final String name;
  final int quantity;
  final String variant;
  final List<String> options;
  final String note;
}

final class VendorWorkItem {
  const VendorWorkItem({
    required this.id,
    required this.referenceType,
    required this.status,
    required this.total,
    required this.customerLabel,
    required this.allowedActions,
    this.referenceId = '',
    this.shipmentId = '',
    this.refundState = '',
    this.carrierShipping = false,
    this.revision = 0,
    this.title = '',
    this.startsAt,
    this.updatedAt,
    this.lines = const [],
    this.serviceAddress,
  });

  factory VendorWorkItem.fromJson(Object? value) {
    final json = _roleObject(value, 'vendor work item');
    if (json.containsKey('kind')) {
      final kind = _roleString(json, 'kind');
      final revision = _roleInteger(json, 'revision');
      final id = _roleString(json, 'id');
      if (!const {'PRODUCT', 'FOOD', 'SERVICE'}.contains(kind) ||
          revision < 1 ||
          !RegExp(
            r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$',
          ).hasMatch(id)) {
        throw const FormatException('The vendor queue reference is invalid.');
      }
      DateTime? instant(String key) {
        final raw = json[key];
        if (raw == null) return null;
        if (raw is! String || DateTime.tryParse(raw) == null) {
          throw const FormatException('The queue time is invalid.');
        }
        return DateTime.parse(raw).toUtc();
      }

      return VendorWorkItem(
        id: id,
        referenceType: kind,
        referenceId: id,
        shipmentId: json['shipment_id'] as String? ?? '',
        refundState: json['refund_state'] as String? ?? '',
        carrierShipping: json['carrier_shipping'] == null
            ? false
            : _roleBoolean(json, 'carrier_shipping'),
        revision: revision,
        title: _roleString(json, 'title'),
        status: _roleString(json, 'status'),
        total: CatalogMoney.fromJson(json['total']),
        customerLabel: _roleString(json, 'customer_label'),
        serviceAddress: json['service_address'] == null
            ? null
            : ServiceBookingAddress.fromJson(json['service_address']),
        lines: List.unmodifiable(
          (json['lines'] as List<Object?>? ?? const []).map(
            VendorQueueLine.fromJson,
          ),
        ),
        allowedActions: Set.unmodifiable(
          _roleList(json, 'allowed_actions').cast<String>().where(
            (action) => vendorQueueActions(kind).contains(action),
          ),
        ),
        startsAt: instant('starts_at'),
        updatedAt: instant('updated_at'),
      );
    }
    return VendorWorkItem(
      id: _roleString(json, 'id'),
      referenceType: _roleString(json, 'reference_type'),
      referenceId: _roleString(json, 'reference_id'),
      status: _roleString(json, 'status'),
      total: CatalogMoney.fromJson(json['total']),
      customerLabel: _roleString(json, 'customer_label'),
      allowedActions: Set.unmodifiable(
        _roleList(json, 'allowed_actions').cast<String>(),
      ),
      updatedAt: _roleInstant(json, 'updated_at'),
    );
  }

  final String id;
  final String referenceType;
  final String referenceId;
  final String shipmentId;
  final String refundState;
  final bool carrierShipping;
  final int revision;
  final String title;
  final DateTime? startsAt;
  bool get isAuthoritativeQueueItem =>
      revision > 0 &&
      const {'PRODUCT', 'FOOD', 'SERVICE'}.contains(referenceType);
  final String status;
  final CatalogMoney total;
  final String customerLabel;
  final Set<String> allowedActions;
  final DateTime? updatedAt;
  final List<VendorQueueLine> lines;
  final ServiceBookingAddress? serviceAddress;
}

Set<String> vendorQueueActions(String kind) => switch (kind) {
  'PRODUCT' => const {'ACCEPTED', 'REJECTED', 'PACKING', 'READY_FOR_HANDOVER'},
  'FOOD' => const {'ACCEPTED', 'REJECTED', 'PREPARING', 'READY'},
  'SERVICE' => const {
    'ACCEPTED',
    'DECLINED',
    'PROVIDER_EN_ROUTE',
    'ARRIVED',
    'START_OTP_REQUIRED',
    'START',
    'COMPLETION_EVIDENCE_REQUIRED',
    'COMPLETE_WITH_EVIDENCE',
  },
  _ => const {},
};

final class VendorQueueLimitException implements Exception {
  const VendorQueueLimitException();
}

enum VendorQueueView { active, history }

abstract interface class VendorQueueHistoryRemote {
  Future<List<VendorWorkItem>> queue(VendorQueueView view);
}

abstract interface class VendorQueueRemote {
  Future<VendorWorkItem> transitionQueue(
    VendorWorkItem item,
    String status, {
    required String idempotencyKey,
    String reason = '',
    String otp = '',
    String photoAssetId = '',
  });
}

final class VendorCarrierHandoff {
  const VendorCarrierHandoff._({
    required this.approvalId,
    required this.expiresAt,
    this.bindingId,
    this.boundAt,
  });

  factory VendorCarrierHandoff.fromJson(Object? value) {
    final json = _roleObject(value, 'carrier handoff');
    final approvalId = _carrierId(json, 'approval_id');
    final expiresAt = _roleInstant(json, 'expires_at').toUtc();
    final bindingId = json['binding_id'] == null
        ? null
        : _carrierId(json, 'binding_id');
    final boundAt = json['bound_at'] == null
        ? null
        : _roleInstant(json, 'bound_at').toUtc();
    if ((bindingId == null) != (boundAt == null) ||
        (boundAt != null && !boundAt.isBefore(expiresAt))) {
      throw const FormatException('The carrier binding receipt is invalid.');
    }
    return VendorCarrierHandoff._(
      approvalId: approvalId,
      expiresAt: expiresAt,
      bindingId: bindingId,
      boundAt: boundAt,
    );
  }

  final String approvalId;
  final DateTime expiresAt;
  final String? bindingId;
  final DateTime? boundAt;
  bool get isBound => bindingId != null;
}

String _carrierId(Map<String, Object?> json, String key) {
  final value = _roleString(json, key);
  if (!RegExp(r'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$').hasMatch(value) ||
      value == '00000000-0000-0000-0000-000000000000') {
    throw const FormatException('The carrier reference is invalid.');
  }
  return value;
}

abstract interface class VendorCarrierHandoffRemote {
  Future<VendorCarrierHandoff?> carrierHandoff(VendorWorkItem item);
  Future<VendorCarrierHandoff> bindCarrier(
    VendorWorkItem item,
    VendorCarrierHandoff handoff,
  );
}

abstract interface class VendorShipmentChatRemote {
  Future<OrderConversation> shipmentConversation(
    String orderId,
    String shipmentId,
  );
  Future<ChatMessageRecord> sendShipmentMessage(
    String conversationId,
    String body, {
    required String idempotencyKey,
  });
}

final class SettlementEntry {
  const SettlementEntry({
    required this.id,
    required this.kind,
    required this.referenceId,
    required this.gross,
    required this.commission,
    required this.tax,
    required this.net,
    required this.calculationVersion,
    required this.availableAt,
    this.payoutEligible = false,
    this.payoutState = 'REQUIRES_REVIEW',
  });

  factory SettlementEntry.fromJson(Object? value) {
    final json = _roleObject(value, 'settlement entry');
    return SettlementEntry(
      id: _roleString(json, 'id'),
      kind: _roleString(json, 'kind'),
      referenceId: _roleString(json, 'reference_id'),
      gross: CatalogMoney.fromJson(json['gross']),
      commission: CatalogMoney.fromJson(json['commission']),
      tax: CatalogMoney.fromJson(json['tax']),
      net: CatalogMoney.fromJson(json['net']),
      calculationVersion: _roleString(json, 'calculation_version'),
      availableAt: _roleInstant(json, 'available_at'),
      payoutEligible: json.containsKey('payout_eligible')
          ? _roleBoolean(json, 'payout_eligible')
          : false,
      payoutState: json['payout_state'] is String
          ? json['payout_state']! as String
          : 'REQUIRES_REVIEW',
    );
  }

  final String id;
  final String kind;
  final String referenceId;
  final CatalogMoney gross;
  final CatalogMoney commission;
  final CatalogMoney tax;
  final CatalogMoney net;
  final String calculationVersion;
  final DateTime availableAt;
  final bool payoutEligible;
  final String payoutState;
}

final class PayoutRecord {
  const PayoutRecord({
    required this.id,
    required this.revision,
    required this.amount,
    required this.status,
    required this.entryIds,
    required this.attemptCount,
    this.verifiedPaidMinor = 0,
    this.requiresReconciliation = false,
  });

  factory PayoutRecord.fromJson(Object? value) {
    final json = _roleObject(value, 'payout');
    final amount = CatalogMoney.fromJson(json['amount']);
    final paid = json.containsKey('verified_paid_minor')
        ? _roleInteger(json, 'verified_paid_minor')
        : 0;
    if (paid < 0 ||
        paid > amount.amountMinor ||
        paid != 0 && paid != amount.amountMinor) {
      throw const FormatException('The verified payout amount is invalid.');
    }
    final status = _roleString(json, 'status');
    return PayoutRecord(
      id: _roleString(json, 'id'),
      revision: _roleInteger(json, 'revision'),
      amount: amount,
      status: status,
      entryIds: List.unmodifiable(_roleList(json, 'entry_ids').cast<String>()),
      attemptCount: _roleInteger(json, 'attempt_count'),
      verifiedPaidMinor: paid,
      requiresReconciliation:
          (json.containsKey('requires_reconciliation')
              ? _roleBoolean(json, 'requires_reconciliation')
              : false) ||
          status == 'PAID' && paid == 0,
    );
  }

  final String id;
  final int revision;
  final CatalogMoney amount;
  final String status;
  final List<String> entryIds;
  final int attemptCount;
  final int verifiedPaidMinor;
  final bool requiresReconciliation;
  bool get isVerifiedPaid => verifiedPaidMinor > 0;
  bool get reservesEntries =>
      isVerifiedPaid || status != 'FAILED' && status != 'CANCELLED';
  String get displayStatus => isVerifiedPaid
      ? 'PAID'
      : status == 'PAID'
      ? 'REQUIRES_REVIEW'
      : status;
}

List<SettlementEntry> availablePayoutEntries(
  List<SettlementEntry> ledger,
  List<PayoutRecord> payouts,
) {
  final reserved = payouts
      .where((payout) => payout.reservesEntries)
      .expand((payout) => payout.entryIds)
      .toSet();
  return List.unmodifiable(
    ledger.where(
      (entry) =>
          entry.payoutEligible &&
          entry.payoutState == 'AVAILABLE' &&
          entry.net.amountMinor > 0 &&
          !reserved.contains(entry.id),
    ),
  );
}

abstract interface class VendorOperationsRemote {
  Future<VendorApplication> register({
    required String businessName,
    required String businessType,
    required String contactName,
  });
  Future<VendorApplication> application();
  Future<VendorApplication> submitDocuments(
    int revision,
    List<Map<String, Object?>> documents,
  );
  Future<VendorApplication> scheduleVisit(
    int revision,
    VendorFieldVisitDraft visit,
  );
  Future<VendorApplication> setZones(
    int revision,
    List<Map<String, Object?>> zones,
  );
  Future<VendorApplication> setBank(int revision, Map<String, Object?> bank);
  Future<Map<String, Object?>> dashboard();
  Future<List<VendorCatalogItem>> catalog();
  Future<VendorCatalogItem> createCatalog(Map<String, Object?> value);
  Future<VendorCatalogItem> updateCatalog(
    VendorCatalogItem item,
    Map<String, Object?> value,
  );
  Future<VendorCatalogItem> setInventory(VendorCatalogItem item, int stock);
  Future<VendorCatalogItem> setSchedule(
    VendorCatalogItem item,
    List<Map<String, Object?>> schedules,
  );
  Future<List<VendorWorkItem>> work();
  Future<VendorWorkItem> transitionWork(String id, String status);
  Future<void> createPromotion(Map<String, Object?> value);
  Future<List<SettlementEntry>> ledger();
  Future<List<PayoutRecord>> payouts();
  Future<PayoutRecord> requestPayout(List<String> entryIds);
}

final class VendorPromotionReceipt {
  const VendorPromotionReceipt({required this.id, required this.status});
  factory VendorPromotionReceipt.fromJson(Object? value) {
    final json = _roleObject(value, 'promotion receipt');
    final id = _roleString(json, 'id'), status = _roleString(json, 'status');
    if (!_vendorSafeId.hasMatch(id) ||
        !RegExp(r'^[A-Z_]{1,40}$').hasMatch(status)) {
      throw const FormatException('Promotion receipt is invalid.');
    }
    return VendorPromotionReceipt(id: id, status: status);
  }
  final String id, status;
}

abstract interface class VendorPromotionReceiptRemote {
  Future<VendorPromotionReceipt> savePromotionReceipt(
    Map<String, Object?> value,
  );
}

abstract interface class VendorPromotionSaveRetryRemote {
  Future<VendorPromotionReceipt> savePromotionWithKey(
    Map<String, Object?> value, {
    required String idempotencyKey,
  });
}

abstract interface class VendorProfileCorrectionRemote {
  Future<VendorApplication> correctProfile(
    int revision, {
    required String businessName,
    required String businessType,
    required String contactName,
  });
}

final class VendorOperationsApi
    implements
        VendorOperationsRemote,
        VendorPromotionReceiptRemote,
        VendorPromotionReviewRemote,
        VendorPromotionBoostRemote,
        VendorPromotionSaveRetryRemote,
        VendorProfileCorrectionRemote,
        VendorBankReplacementRemote,
        VendorQueueRemote,
        VendorQueueHistoryRemote,
        VendorCarrierHandoffRemote,
        VendorShipmentChatRemote {
  const VendorOperationsApi(this._client);
  final ApiClient _client;

  @override
  Future<VendorApplication> register({
    required String businessName,
    required String businessType,
    required String contactName,
  }) => _command('supply.register_vendor', '/v1/vendor/applications', {
    'business_name': businessName,
    'business_type': businessType,
    'contact_name': contactName,
  }, VendorApplication.fromJson);

  @override
  Future<VendorApplication> correctProfile(
    int revision, {
    required String businessName,
    required String businessType,
    required String contactName,
  }) => _revisionPutCommand(
    'supply.correct_profile',
    '/v1/vendor/application/profile',
    revision,
    {
      'business_name': businessName,
      'business_type': businessType,
      'contact_name': contactName,
    },
    VendorApplication.fromJson,
  );

  @override
  Future<VendorApplication> application() => _get(
    'supply.get_application',
    '/v1/vendor/application',
    VendorApplication.fromJson,
  );

  static const _bankReplacementPath = '/v1/vendor/bank-replacement-requests';

  @override
  Future<VendorBankReplacement?> currentBankReplacement() => _get(
    'supply.get_current_vendor_bank_replacement',
    '$_bankReplacementPath/current',
    VendorBankReplacement.fromJson,
  );

  @override
  Future<VendorBankReplacement> proposeBankReplacement({
    required int expectedRevision,
    required String reference,
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'supply.submit_vendor_bank_replacement',
      method: 'POST',
      path: _bankReplacementPath,
      body: {
        'expected_application_revision': expectedRevision,
        'replacement_bank_reference': reference,
      },
      idempotencyKey: idempotencyKey,
    ),
    VendorBankReplacement.fromJson,
  )).value;

  @override
  Future<VendorBankReplacement> cancelBankReplacement(String id) => _command(
    'supply.cancel_vendor_bank_replacement',
    '$_bankReplacementPath/$id/cancel',
    const <String, Object?>{},
    VendorBankReplacement.fromJson,
  );

  @override
  Future<VendorApplication> submitDocuments(
    int revision,
    List<Map<String, Object?>> documents,
  ) => _revisionCommand(
    'supply.submit_documents',
    '/v1/vendor/application/documents',
    revision,
    {'documents': documents},
    VendorApplication.fromJson,
  );

  @override
  Future<VendorApplication> scheduleVisit(
    int revision,
    VendorFieldVisitDraft visit,
  ) => _revisionCommand(
    'supply.schedule_visit',
    '/v1/vendor/application/field-visit',
    revision,
    visit.toJson(),
    VendorApplication.fromJson,
  );

  @override
  Future<VendorApplication> setZones(
    int revision,
    List<Map<String, Object?>> zones,
  ) => _revisionCommand(
    'supply.set_zones',
    '/v1/vendor/application/zones',
    revision,
    {'zones': zones},
    VendorApplication.fromJson,
  );

  @override
  Future<VendorApplication> setBank(int revision, Map<String, Object?> bank) =>
      _revisionCommand(
        'supply.set_bank',
        '/v1/vendor/application/bank',
        revision,
        bank,
        VendorApplication.fromJson,
      );

  @override
  Future<Map<String, Object?>> dashboard() => _get(
    'supply.get_dashboard',
    '/v1/vendor/dashboard',
    (value) => _roleObject(value, 'vendor dashboard'),
  );

  @override
  Future<List<VendorCatalogItem>> catalog() => _get(
    'supply.list_catalog',
    '/v1/vendor/catalog',
    (value) =>
        _roleDecodeWrappedList(value, 'items', VendorCatalogItem.fromJson),
  );

  @override
  Future<VendorCatalogItem> createCatalog(Map<String, Object?> value) =>
      _command(
        'supply.create_catalog',
        '/v1/vendor/catalog',
        value,
        VendorCatalogItem.fromJson,
      );

  @override
  Future<VendorCatalogItem> updateCatalog(
    VendorCatalogItem item,
    Map<String, Object?> value,
  ) => _revisionPutCommand(
    'supply.update_catalog',
    '/v1/vendor/catalog/${Uri.encodeComponent(item.id)}',
    item.revision,
    value,
    VendorCatalogItem.fromJson,
  );

  @override
  Future<VendorCatalogItem> setInventory(VendorCatalogItem item, int stock) =>
      _revisionCommand(
        'supply.set_inventory',
        '/v1/vendor/catalog/${Uri.encodeComponent(item.id)}/inventory',
        item.revision,
        {'stock': stock},
        VendorCatalogItem.fromJson,
      );

  @override
  Future<VendorCatalogItem> setSchedule(
    VendorCatalogItem item,
    List<Map<String, Object?>> schedules,
  ) => _revisionCommand(
    'supply.set_schedule',
    '/v1/vendor/catalog/${Uri.encodeComponent(item.id)}/schedule',
    item.revision,
    {'windows': schedules},
    VendorCatalogItem.fromJson,
  );

  @override
  Future<List<VendorWorkItem>> work() => queue(VendorQueueView.active);

  @override
  Future<List<VendorWorkItem>> queue(VendorQueueView view) async {
    final items = <VendorWorkItem>[];
    final identities = <String>{};
    final cursors = <String>{};
    String? cursor;
    for (var page = 0; page < 5; page++) {
      final response = await _client.send(
        ApiRequest.get(
          operation: 'vendor_queue.list',
          path: '/v1/vendor/queue',
          query: {
            'view': [view.name],
            'limit': ['100'],
            if (cursor != null) 'cursor': [cursor],
          },
        ),
        (value) => _roleObject(value, 'vendor queue page'),
      );
      final values = _roleDecodeWrappedList(
        response.value,
        'items',
        VendorWorkItem.fromJson,
      );
      if (values.length > 100) {
        throw const FormatException('The vendor queue page exceeds its bound.');
      }
      for (final item in values) {
        if (!item.isAuthoritativeQueueItem ||
            !identities.add(
              '${item.referenceType}:${item.id}:${item.shipmentId}',
            )) {
          throw const FormatException(
            'The vendor queue contains an invalid duplicate.',
          );
        }
        items.add(item);
      }
      final next = response.value['next_cursor'];
      if (next == null || next == '') return List.unmodifiable(items);
      if (next is! String ||
          next.length > 2048 ||
          values.isEmpty ||
          !cursors.add(next)) {
        throw const FormatException('The vendor queue cursor is invalid.');
      }
      cursor = next;
    }
    throw const VendorQueueLimitException();
  }

  @override
  Future<VendorWorkItem> transitionWork(String id, String status) async =>
      throw StateError(
        'A current vendor queue item and revision are required.',
      );

  @override
  Future<VendorWorkItem> transitionQueue(
    VendorWorkItem item,
    String status, {
    required String idempotencyKey,
    String reason = '',
    String otp = '',
    String photoAssetId = '',
  }) async {
    if (!item.isAuthoritativeQueueItem ||
        !item.allowedActions.contains(status) ||
        !vendorQueueActions(item.referenceType).contains(status)) {
      throw const FormatException('This queue action is unavailable.');
    }
    final updated = (await _client.send(
      ApiRequest.command(
        operation: 'vendor_queue.transition',
        method: 'POST',
        path:
            '/v1/vendor/queue/${item.referenceType}/${Uri.encodeComponent(item.id)}/transition',
        headers: {'If-Match': '"${item.revision}"'},
        idempotencyKey: idempotencyKey,
        body: {
          'status': status,
          if (item.shipmentId.isNotEmpty) 'shipment_id': item.shipmentId,
          if (reason.isNotEmpty) 'reason': reason,
          if (otp.isNotEmpty) 'otp': otp,
          if (photoAssetId.isNotEmpty) 'photo_asset_id': photoAssetId,
        },
      ),
      VendorWorkItem.fromJson,
    )).value;
    if (updated.id != item.id ||
        updated.shipmentId != item.shipmentId ||
        updated.referenceType != item.referenceType ||
        updated.revision <= item.revision) {
      throw const FormatException(
        'The queue response does not match the submitted revision.',
      );
    }
    return updated;
  }

  String _carrierPath(VendorWorkItem item) {
    if (!item.isAuthoritativeQueueItem ||
        !item.carrierShipping ||
        item.referenceType != 'PRODUCT' ||
        item.status != 'READY_FOR_HANDOVER') {
      throw StateError('Carrier handoff requires the exact ready product.');
    }
    return '/v1/vendor/queue/PRODUCT/${Uri.encodeComponent(item.id)}/carrier';
  }

  @override
  Future<VendorCarrierHandoff?> carrierHandoff(VendorWorkItem item) async {
    try {
      return (await _client.send(
        ApiRequest.get(
          operation: 'vendor_queue.carrier_handoff',
          path: _carrierPath(item),
          headers: {'If-Match': '"${item.revision}"'},
          query: {
            if (item.shipmentId.isNotEmpty) 'shipment_id': [item.shipmentId],
          },
        ),
        VendorCarrierHandoff.fromJson,
      )).value;
    } on ApiFailure catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<VendorCarrierHandoff> bindCarrier(
    VendorWorkItem item,
    VendorCarrierHandoff handoff,
  ) async {
    final path = _carrierPath(item);
    if (handoff.isBound) throw StateError('The carrier is already bound.');
    return (await _client.send(
      ApiRequest.command(
        operation: 'vendor_queue.bind_carrier',
        method: 'POST',
        path: path,
        headers: {'If-Match': '"${item.revision}"'},
        idempotencyKey: 'carrier-${handoff.approvalId}',
        body: {
          'approval_id': handoff.approvalId,
          if (item.shipmentId.isNotEmpty) 'shipment_id': item.shipmentId,
        },
      ),
      (value) {
        final json = _roleObject(value, 'carrier binding');
        if (_roleString(json, 'state') != 'BOUND') {
          throw const FormatException('The carrier binding state is invalid.');
        }
        final receipt = VendorCarrierHandoff.fromJson({
          'approval_id': handoff.approvalId,
          'expires_at': handoff.expiresAt.toIso8601String(),
          'binding_id': json['binding_id'],
          'bound_at': json['updated_at'],
        });
        if (!receipt.isBound) {
          throw const FormatException(
            'The carrier binding receipt is missing.',
          );
        }
        return receipt;
      },
    )).value;
  }

  @override
  Future<OrderConversation> shipmentConversation(
    String orderId,
    String shipmentId,
  ) async {
    final value = await _get(
      'vendor_queue.shipment_conversation',
      '/v1/orders/${Uri.encodeComponent(orderId)}/shipments/${Uri.encodeComponent(shipmentId)}/conversation',
      OrderConversation.fromJson,
    );
    if (value.orderId != orderId || value.shipmentId != shipmentId) {
      throw const FormatException('Chat does not match this vendor shipment.');
    }
    return value;
  }

  @override
  Future<ChatMessageRecord> sendShipmentMessage(
    String conversationId,
    String body, {
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'vendor_queue.send_shipment_message',
      method: 'POST',
      path: '/v1/order-chats/${Uri.encodeComponent(conversationId)}/messages',
      body: {'body': body},
      idempotencyKey: idempotencyKey,
    ),
    ChatMessageRecord.fromJson,
  )).value;

  @override
  Future<void> createPromotion(Map<String, Object?> value) async {
    await savePromotionReceipt(value);
  }

  @override
  Future<VendorPromotionReceipt> savePromotionReceipt(
    Map<String, Object?> value,
  ) => savePromotionWithKey(value, idempotencyKey: IdempotencyKey.generate());

  @override
  Future<VendorPromotionReceipt> savePromotionWithKey(
    Map<String, Object?> value, {
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'supply.create_promotion',
      method: 'POST',
      path: '/v1/vendor/promotions',
      body: value,
      idempotencyKey: idempotencyKey,
    ),
    VendorPromotionReceipt.fromJson,
  )).value;

  @override
  Future<VendorPromotionPage> savedPromotions({String? after}) => _get(
    'supply.list_promotions',
    '/v1/vendor/promotions',
    VendorPromotionPage.fromJson,
    query: {
      if (after != null) 'after': [after],
    },
  );

  @override
  Future<VendorSavedPromotion> savedPromotion(String id) => _get(
    'supply.get_promotion',
    '/v1/vendor/promotions/${Uri.encodeComponent(id)}',
    VendorSavedPromotion.fromJson,
  );

  @override
  Future<VendorBoostPlacements> boostPlacements(
    VendorSavedPromotion row, {
    String? after,
  }) async {
    if (!row.boostQuoteEligible ||
        (after != null && !validVendorBoostPlacement(after))) {
      throw const FormatException('Boost placement request is invalid.');
    }
    return _get(
      'supply.list_boost_placements',
      '/v1/vendor/promotions/${Uri.encodeComponent(row.id)}/boost-placements',
      (value) {
        final page = VendorBoostPlacements.fromJson(value);
        if (!page.matches(row.id, row.revision, after: after)) {
          throw const FormatException('Boost placement scope changed.');
        }
        return page;
      },
      query: {
        'revision': [row.revision.toString()],
        if (after != null) 'after': [after],
      },
    );
  }

  @override
  Future<VendorBoostQuote> boostQuote(
    VendorSavedPromotion row,
    String placement,
  ) async {
    if (!row.boostQuoteEligible || !validVendorBoostPlacement(placement)) {
      throw const FormatException('Boost quote request is invalid.');
    }
    return _get(
      'supply.quote_boost_placement',
      '/v1/vendor/promotions/${Uri.encodeComponent(row.id)}/boost-quote',
      (value) {
        final quote = VendorBoostQuote.fromJson(value);
        if (!row.matchesBoostQuote(quote, placement)) {
          throw const FormatException('Boost quote scope or terms changed.');
        }
        return quote;
      },
      query: {
        'revision': [row.revision.toString()],
        'placement_code': [placement],
      },
    );
  }

  @override
  Future<VendorSavedPromotion> submitSavedPromotion(
    VendorSavedPromotion draft, {
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'supply.submit_promotion',
      method: 'POST',
      path: '/v1/vendor/promotions/${Uri.encodeComponent(draft.id)}/submit',
      body: null,
      headers: {'If-Match': '"${draft.revision}"'},
      idempotencyKey: idempotencyKey,
    ),
    VendorSavedPromotion.fromJson,
  )).value;

  @override
  Future<List<SettlementEntry>> ledger() => _get(
    'settlement.list_ledger',
    '/v1/settlements/ledger',
    (value) => _roleDecodeWrappedList(value, 'items', SettlementEntry.fromJson),
    query: const {
      'application_role': ['VENDOR'],
    },
  );

  @override
  Future<List<PayoutRecord>> payouts() => _get(
    'settlement.list_payouts',
    '/v1/payouts',
    (value) => _roleDecodeWrappedList(value, 'items', PayoutRecord.fromJson),
  );

  @override
  Future<PayoutRecord> requestPayout(List<String> entryIds) => _command(
    'settlement.request_payout',
    '/v1/payouts',
    {'entry_ids': entryIds, 'application_role': 'VENDOR'},
    PayoutRecord.fromJson,
  );

  Future<T> _get<T>(
    String operation,
    String path,
    T Function(Object?) decode, {
    Map<String, List<String>> query = const {},
  }) async => (await _client.send(
    ApiRequest.get(operation: operation, path: path, query: query),
    decode,
  )).value;

  Future<T> _command<T>(
    String operation,
    String path,
    Object? body,
    T Function(Object?) decode,
  ) async => (await _client.send(
    ApiRequest.command(
      operation: operation,
      method: 'POST',
      path: path,
      body: body,
    ),
    decode,
  )).value;

  Future<T> _revisionCommand<T>(
    String operation,
    String path,
    int revision,
    Object? body,
    T Function(Object?) decode,
  ) async => (await _client.send(
    ApiRequest.command(
      operation: operation,
      method: 'POST',
      path: path,
      headers: {'If-Match': '"$revision"'},
      body: body,
    ),
    decode,
  )).value;

  Future<T> _revisionPutCommand<T>(
    String operation,
    String path,
    int revision,
    Object? body,
    T Function(Object?) decode,
  ) async => (await _client.send(
    ApiRequest.command(
      operation: operation,
      method: 'PUT',
      path: path,
      headers: {'If-Match': '"$revision"'},
      body: body,
    ),
    decode,
  )).value;
}

enum VendorDraftSyncStatus {
  none,
  draft,
  syncing,
  synced,
  offline,
  conflict,
  failure,
}

final class VendorCatalogDraft {
  const VendorCatalogDraft({
    required this.kind,
    required this.name,
    required this.description,
    required this.sku,
    required this.amountMinor,
    this.currency = 'INR',
  });

  final String kind;
  final String name;
  final String description;
  final String sku;
  final int amountMinor;
  final String currency;
}

final class VendorScheduleDraft {
  const VendorScheduleDraft({
    required this.itemId,
    required this.baseRevision,
    required this.schedules,
  });

  final String itemId;
  final int baseRevision;
  final List<Map<String, Object?>> schedules;
}

final class VendorPromotionDraft {
  const VendorPromotionDraft({
    required this.title,
    required this.budgetMinor,
    required this.durationDays,
    this.currency = 'INR',
  });

  final String title;
  final int budgetMinor;
  final int durationDays;
  final String currency;
}

final class VendorOperationsState {
  const VendorOperationsState({
    this.status = OperationsStatus.idle,
    this.application,
    this.dashboard = const {},
    this.catalog = const [],
    this.work = const [],
    this.queueView = VendorQueueView.active,
    this.queueStatus = OperationsStatus.idle,
    this.queueMessage,
    this.ledger = const [],
    this.payouts = const [],
    this.catalogDraft,
    this.scheduleDraft,
    this.promotionDraft,
    this.promotionReceipt,
    this.catalogDraftStatus = VendorDraftSyncStatus.none,
    this.scheduleDraftStatus = VendorDraftSyncStatus.none,
    this.promotionDraftStatus = VendorDraftSyncStatus.none,
    this.promotionMessage,
    this.message,
  });
  final OperationsStatus status;
  final VendorApplication? application;
  final Map<String, Object?> dashboard;
  final List<VendorCatalogItem> catalog;
  final List<VendorWorkItem> work;
  final VendorQueueView queueView;
  final OperationsStatus queueStatus;
  final String? queueMessage;
  final List<SettlementEntry> ledger;
  final List<PayoutRecord> payouts;
  final VendorCatalogDraft? catalogDraft;
  final VendorScheduleDraft? scheduleDraft;
  final VendorPromotionDraft? promotionDraft;
  final VendorPromotionReceipt? promotionReceipt;
  final VendorDraftSyncStatus catalogDraftStatus;
  final VendorDraftSyncStatus scheduleDraftStatus;
  final VendorDraftSyncStatus promotionDraftStatus;
  final VendorPromotionText? promotionMessage;
  final String? message;

  VendorOperationsState copyWith({
    OperationsStatus? status,
    VendorApplication? application,
    Map<String, Object?>? dashboard,
    List<VendorCatalogItem>? catalog,
    List<VendorWorkItem>? work,
    VendorQueueView? queueView,
    OperationsStatus? queueStatus,
    String? queueMessage,
    bool clearQueueMessage = false,
    List<SettlementEntry>? ledger,
    List<PayoutRecord>? payouts,
    VendorCatalogDraft? catalogDraft,
    VendorScheduleDraft? scheduleDraft,
    VendorPromotionDraft? promotionDraft,
    VendorPromotionReceipt? promotionReceipt,
    bool clearPromotionReceipt = false,
    VendorDraftSyncStatus? catalogDraftStatus,
    VendorDraftSyncStatus? scheduleDraftStatus,
    VendorDraftSyncStatus? promotionDraftStatus,
    bool clearCatalogDraft = false,
    bool clearScheduleDraft = false,
    bool clearPromotionDraft = false,
    VendorPromotionText? promotionMessage,
    String? message,
    bool clearMessage = false,
  }) => VendorOperationsState(
    status: status ?? this.status,
    application: application ?? this.application,
    dashboard: dashboard ?? this.dashboard,
    catalog: catalog ?? this.catalog,
    work: work ?? this.work,
    queueView: queueView ?? this.queueView,
    queueStatus: queueStatus ?? this.queueStatus,
    queueMessage: clearQueueMessage ? null : queueMessage ?? this.queueMessage,
    ledger: ledger ?? this.ledger,
    payouts: payouts ?? this.payouts,
    catalogDraft: clearCatalogDraft ? null : catalogDraft ?? this.catalogDraft,
    scheduleDraft: clearScheduleDraft
        ? null
        : scheduleDraft ?? this.scheduleDraft,
    promotionDraft: clearPromotionDraft
        ? null
        : promotionDraft ?? this.promotionDraft,
    catalogDraftStatus: catalogDraftStatus ?? this.catalogDraftStatus,
    scheduleDraftStatus: scheduleDraftStatus ?? this.scheduleDraftStatus,
    promotionDraftStatus: promotionDraftStatus ?? this.promotionDraftStatus,
    promotionReceipt: clearPromotionReceipt
        ? null
        : promotionReceipt ?? this.promotionReceipt,
    promotionMessage: clearMessage
        ? null
        : promotionMessage ?? (message == null ? this.promotionMessage : null),
    message: clearMessage ? null : message ?? this.message,
  );
}

final class VendorOperationsController extends ChangeNotifier {
  VendorOperationsController(this._remote, {String catalogCurrency = 'INR'})
    : catalogCurrency = VendorMoneyInput.currency(catalogCurrency) {
    final remote = _remote;
    promotionReview = remote is VendorPromotionReviewRemote
        ? VendorPromotionReviewController(remote as VendorPromotionReviewRemote)
        : null;
    bankReplacement = remote is VendorBankReplacementRemote
        ? VendorBankReplacementController(remote as VendorBankReplacementRemote)
        : null;
  }
  late final VendorPromotionReviewController? promotionReview;
  late final VendorBankReplacementController? bankReplacement;
  String? _promotionSaveKey;
  Map<String, Object?>? _promotionSavePayload;
  bool get promotionSaveOutcomeUnknown => _promotionSaveKey != null;
  bool get canPreparePromotion =>
      !_disposed &&
      !promotionSaveOutcomeUnknown &&
      _state.promotionDraftStatus != VendorDraftSyncStatus.syncing;

  final String catalogCurrency;
  final VendorOperationsRemote _remote;
  final Map<String, String> _queueKeys = {};
  final Set<String> _queueInFlight = {};
  int _queueRequest = 0;
  bool _disposed = false;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  bool get queueCommandBusy => _queueInFlight.isNotEmpty;
  bool get supportsQueueHistory => _remote is VendorQueueHistoryRemote;
  VendorOperationsState _state = const VendorOperationsState();
  VendorOperationsState get state => _state;

  Future<void> loadAll() async {
    if (_disposed) return;
    final request = ++_queueRequest, view = _state.queueView;
    _state = _state.copyWith(
      queueStatus: OperationsStatus.loading,
      clearQueueMessage: true,
    );
    await _run(() async {
      VendorApplication? application;
      try {
        application = await _remote.application();
      } catch (error) {
        if (error is! StateError &&
            (error is! ApiFailure || error.statusCode != 404)) {
          rethrow;
        }
        // A first-time vendor has no application yet.
      }
      final dashboard = application == null
          ? const <String, Object?>{}
          : await _remote.dashboard();
      final catalog = application?.verified == true
          ? await _remote.catalog()
          : const <VendorCatalogItem>[];
      final work = application?.verified == true
          ? await _fetchQueue(view)
          : const <VendorWorkItem>[];
      if (_disposed) return;
      _state = _state.copyWith(
        application: application,
        dashboard: dashboard,
        catalog: catalog,
        work: request == _queueRequest ? work : null,
        queueStatus: request == _queueRequest ? OperationsStatus.ready : null,
      );
    });
    if (!_disposed &&
        request == _queueRequest &&
        _state.queueStatus == OperationsStatus.loading) {
      _state = _state.copyWith(
        queueStatus: _state.status,
        queueMessage: _state.message,
      );
      _notify();
    }
  }

  Future<List<VendorWorkItem>> _fetchQueue(VendorQueueView view) {
    final remote = _remote;
    if (remote is VendorQueueHistoryRemote) {
      return (remote as VendorQueueHistoryRemote).queue(view);
    }
    if (view == VendorQueueView.active) return remote.work();
    throw StateError('Queue history is unavailable.');
  }

  Future<void> selectQueueView(VendorQueueView view) => _loadQueueView(view);
  Future<void> refreshQueue() => _loadQueueView(_state.queueView);

  Future<void> _loadQueueView(
    VendorQueueView view, {
    bool afterCommand = false,
  }) async {
    if (_disposed || (queueCommandBusy && !afterCommand)) return;
    if (view == VendorQueueView.history && !supportsQueueHistory) return;
    final request = ++_queueRequest, switched = view != _state.queueView;
    _state = _state.copyWith(
      queueView: view,
      work: switched ? const [] : null,
      queueStatus: OperationsStatus.loading,
      clearQueueMessage: true,
    );
    _notify();
    try {
      final work = await _fetchQueue(view);
      if (_disposed || request != _queueRequest) return;
      _state = _state.copyWith(work: work, queueStatus: OperationsStatus.ready);
    } catch (error) {
      if (_disposed || request != _queueRequest) return;
      _state = _state.copyWith(
        queueStatus: error is ApiTransportFailure
            ? OperationsStatus.offline
            : OperationsStatus.failure,
        queueMessage: error is VendorQueueLimitException
            ? 'This queue is too large to load safely. Contact operations to narrow the queue.'
            : error is ApiTransportFailure
            ? 'This queue is offline. Reconnect and refresh before acting.'
            : 'This queue could not be loaded. Refresh to try again.',
      );
    }
    _notify();
  }

  Future<void> register({
    required String businessName,
    required String businessType,
    required String contactName,
  }) => _run(() async {
    final value = await _remote.register(
      businessName: businessName,
      businessType: businessType,
      contactName: contactName,
    );
    _state = _state.copyWith(application: value);
  });

  Future<void> correctProfile({
    required String businessName,
    required String businessType,
    required String contactName,
  }) => _run(() async {
    final current = _state.application;
    final remote = _remote;
    if (current == null || remote is! VendorProfileCorrectionRemote) {
      throw StateError('Profile correction is unavailable.');
    }
    final value = await (remote as VendorProfileCorrectionRemote)
        .correctProfile(
          current.revision,
          businessName: businessName,
          businessType: businessType,
          contactName: contactName,
        );
    _state = _state.copyWith(application: value);
  });

  Future<void> submitDocuments(List<Map<String, Object?>> documents) {
    if (documents.isEmpty || documents.length > 10) {
      throw const FormatException('Vendor documents are invalid.');
    }
    final normalizedDocuments = <Map<String, Object?>>[];
    final kinds = <String>{};
    for (final document in documents) {
      final kind = document['kind'];
      final assetId = document['asset_id'];
      if (kind is! String ||
          !const {
            'BUSINESS_REGISTRATION',
            'OWNER_IDENTITY',
            'TAX_REGISTRATION',
            'ADDRESS_PROOF',
          }.contains(kind) ||
          assetId is! String ||
          !_validPrivateReference(assetId)) {
        throw const FormatException('Vendor document reference is invalid.');
      }
      if (!kinds.add(kind)) {
        throw const FormatException('Vendor document kinds must be unique.');
      }
      normalizedDocuments.add({'kind': kind, 'asset_id': assetId});
    }
    if (!kinds.containsAll(const {'BUSINESS_REGISTRATION', 'OWNER_IDENTITY'})) {
      throw const FormatException(
        'Vendor business and owner identity documents are required.',
      );
    }
    return _applicationCommand(
      (application) => _remote.submitDocuments(
        application.revision,
        List.unmodifiable(normalizedDocuments),
      ),
    );
  }

  Future<void> submitOnboardingDocuments(
    List<VendorOnboardingDocument> documents,
  ) => submitDocuments(
    documents.map((document) => document.toJson()).toList(growable: false),
  );

  Future<void> scheduleFieldVisit(VendorFieldVisitDraft visit) {
    final now = DateTime.now().toUtc();
    final scheduledAt = visit.scheduledAt.toUtc();
    if (!visit.latitude.isFinite ||
        visit.latitude < -90 ||
        visit.latitude > 90 ||
        !visit.longitude.isFinite ||
        visit.longitude < -180 ||
        visit.longitude > 180 ||
        visit.allowedRadiusMeters < 25 ||
        visit.allowedRadiusMeters > 1000 ||
        !scheduledAt.isAfter(now) ||
        scheduledAt.isAfter(now.add(const Duration(days: 90)))) {
      throw const FormatException('Vendor field visit details are invalid.');
    }
    return _applicationCommand(
      (application) => _remote.scheduleVisit(application.revision, visit),
    );
  }

  Future<void> configureZones(List<Map<String, Object?>> zones) {
    if (zones.isEmpty || zones.length > 20) {
      throw const FormatException('Vendor service zones are invalid.');
    }
    final normalizedZones = <Map<String, Object?>>[];
    final zoneIds = <String>{};
    for (final zone in zones) {
      final id = zone['id'];
      final postalCodes = zone['postal_codes'];
      final latitude = zone['latitude'];
      final longitude = zone['longitude'];
      final radius = zone['radius_km'];
      final policy = zone['policy_version'];
      if (id is! String ||
          id.trim().isEmpty ||
          postalCodes is! List<Object?> ||
          postalCodes.isEmpty ||
          postalCodes.any(
            (value) =>
                value is! String || !RegExp(r'^[0-9]{4,10}$').hasMatch(value),
          ) ||
          latitude is! num ||
          latitude < -90 ||
          latitude > 90 ||
          longitude is! num ||
          longitude < -180 ||
          longitude > 180 ||
          radius is! num ||
          radius <= 0 ||
          radius > 250 ||
          policy is! String ||
          policy.trim().isEmpty) {
        throw const FormatException('Vendor service zone is invalid.');
      }
      if (!zoneIds.add(id)) {
        throw const FormatException('Vendor service-zone IDs must be unique.');
      }
      normalizedZones.add({
        'id': id,
        'postal_codes': List<String>.unmodifiable(
          postalCodes.whereType<String>(),
        ),
        'latitude': latitude,
        'longitude': longitude,
        'radius_km': radius,
        'policy_version': policy,
      });
    }
    return _applicationCommand(
      (application) => _remote.setZones(
        application.revision,
        List.unmodifiable(normalizedZones),
      ),
    );
  }

  Future<void> configureBank(Map<String, Object?> bank) {
    final reference = bank['reference'];
    final holderName = bank['holder_name'];
    final last4 = bank['last4'];
    final ifsc = bank['ifsc'];
    if (reference is! String ||
        !_validPrivateReference(reference) ||
        holderName is! String ||
        holderName.trim().length < 2 ||
        last4 is! String ||
        !RegExp(r'^[0-9]{4}$').hasMatch(last4) ||
        ifsc is! String ||
        !RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc)) {
      throw const FormatException(
        'Tokenized vendor bank reference is invalid.',
      );
    }
    return _applicationCommand(
      (application) => _remote.setBank(
        application.revision,
        Map.unmodifiable({
          'reference': reference,
          'holder_name': holderName.trim(),
          'last4': last4,
          'ifsc': ifsc,
        }),
      ),
    );
  }

  Future<void> configureOnboardingBank(VendorOnboardingBankAccount bank) =>
      configureBank(bank.toJson());

  Future<void> _applicationCommand(
    Future<VendorApplication> Function(VendorApplication application) action,
  ) => _run(() async {
    final current = _state.application;
    if (current == null) throw StateError('Vendor application is required.');
    _state = _state.copyWith(application: await action(current));
  });

  Future<void> createCatalog({
    required String kind,
    required String name,
    required int amountMinor,
    String? description,
    String? sku,
  }) async {
    saveCatalogDraft(
      kind: kind,
      name: name,
      description: description,
      sku: sku,
      amountMinor: amountMinor,
    );
    await publishCatalogDraft();
  }

  void saveCatalogDraft({
    required String kind,
    required String name,
    required int amountMinor,
    String? description,
    String? sku,
    String? currency,
  }) {
    final normalizedCurrency = VendorMoneyInput.currency(
      currency ?? catalogCurrency,
    );
    final normalizedKind = kind.trim().toUpperCase();
    final normalizedName = name.trim();
    final normalizedDescription = description?.trim().isNotEmpty == true
        ? description!.trim()
        : '$normalizedName published from the vendor mobile app';
    final generatedPrefix = normalizedKind.isEmpty
        ? 'I'
        : normalizedKind.substring(0, 1);
    final normalizedSku = sku?.trim().isNotEmpty == true
        ? sku!.trim()
        : '$generatedPrefix-${DateTime.now().millisecondsSinceEpoch}';
    if (!{'PRODUCT', 'SERVICE', 'FOOD'}.contains(normalizedKind) ||
        normalizedName.length < 3 ||
        normalizedName.length > 120 ||
        normalizedDescription.length < 3 ||
        normalizedDescription.length > 500 ||
        !_vendorSafeId.hasMatch(normalizedSku) ||
        amountMinor < 1 ||
        amountMinor > VendorMoneyInput.maximumMinor) {
      throw const FormatException('Catalog draft is invalid.');
    }
    _state = _state.copyWith(
      catalogDraft: VendorCatalogDraft(
        kind: normalizedKind,
        name: normalizedName,
        description: normalizedDescription,
        sku: normalizedSku,
        amountMinor: amountMinor,
        currency: normalizedCurrency,
      ),
      catalogDraftStatus: VendorDraftSyncStatus.draft,
      clearMessage: true,
    );
    _notify();
  }

  Future<void> publishCatalogDraft() async {
    final draft = _state.catalogDraft;
    if (draft == null) throw StateError('A catalog draft is required.');
    _state = _state.copyWith(
      status: OperationsStatus.submitting,
      catalogDraftStatus: VendorDraftSyncStatus.syncing,
      clearMessage: true,
    );
    _notify();
    try {
      final value = await _remote.createCatalog({
        'kind': draft.kind,
        'name': draft.name,
        'description': draft.description,
        'sku': draft.sku,
        'price': {
          'amount_minor': draft.amountMinor,
          'currency': draft.currency,
        },
      });
      _state = _state.copyWith(
        status: OperationsStatus.ready,
        catalog: [value, ..._state.catalog],
        catalogDraftStatus: VendorDraftSyncStatus.synced,
        clearCatalogDraft: true,
        message:
            'Catalog item submitted with server revision ${value.revision}.',
      );
    } catch (error) {
      _state = _state.copyWith(
        status: _draftOperationStatus(error),
        catalogDraftStatus: _draftFailureStatus(error),
        message: _draftFailureMessage(error),
      );
    }
    _notify();
  }

  Future<void> updateCatalog({
    required VendorCatalogItem item,
    required String kind,
    required String name,
    required String description,
    required String sku,
    required int amountMinor,
    String currency = 'INR',
  }) {
    final normalizedKind = kind.trim().toUpperCase();
    final normalizedName = name.trim();
    final normalizedDescription = description.trim();
    final normalizedSku = sku.trim();
    final normalizedCurrency = currency.trim().toUpperCase();
    if (!item.allowedActions.contains('EDIT') ||
        !{'PRODUCT', 'SERVICE', 'FOOD'}.contains(normalizedKind) ||
        normalizedName.length < 3 ||
        normalizedName.length > 120 ||
        normalizedDescription.length < 3 ||
        normalizedDescription.length > 500 ||
        !_vendorSafeId.hasMatch(normalizedSku) ||
        amountMinor < 0 ||
        amountMinor > VendorMoneyInput.maximumMinor ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(normalizedCurrency)) {
      throw const FormatException('Catalog update is invalid.');
    }
    return _run(() async {
      final updated = await _remote.updateCatalog(item, {
        'kind': normalizedKind,
        'name': normalizedName,
        'description': normalizedDescription,
        'sku': normalizedSku,
        'price': {'amount_minor': amountMinor, 'currency': normalizedCurrency},
      });
      _replaceCatalog(updated);
    });
  }

  Future<void> setInventory(VendorCatalogItem item, int stock) {
    if (!item.allowedActions.contains('SET_INVENTORY') ||
        stock < 0 ||
        stock > 1000000) {
      throw const FormatException('Inventory quantity is invalid.');
    }
    return _run(() async {
      final updated = await _remote.setInventory(item, stock);
      _replaceCatalog(updated);
    });
  }

  Future<void> setSchedule(VendorCatalogItem item) async {
    saveScheduleDraft(item);
    await publishScheduleDraft();
  }

  void saveScheduleDraft(
    VendorCatalogItem item, {
    List<Map<String, Object?>> schedules = const [
      {
        'weekday': 1,
        'starts_minute': 540,
        'ends_minute': 1020,
        'time_zone': 'Asia/Kolkata',
        'capacity': 4,
        'buffer_minutes': 30,
      },
    ],
  }) {
    if (!item.allowedActions.contains('SET_SCHEDULE')) {
      throw const FormatException('Schedule changes are not allowed.');
    }
    final normalizedSchedules = _normalizeVendorSchedules(schedules);
    _state = _state.copyWith(
      scheduleDraft: VendorScheduleDraft(
        itemId: item.id,
        baseRevision: item.revision,
        schedules: normalizedSchedules,
      ),
      scheduleDraftStatus: VendorDraftSyncStatus.draft,
      clearMessage: true,
    );
    _notify();
  }

  Future<void> publishScheduleDraft() async {
    final draft = _state.scheduleDraft;
    if (draft == null) throw StateError('A schedule draft is required.');
    final item = _state.catalog
        .where((value) => value.id == draft.itemId)
        .firstOrNull;
    if (item == null || item.revision != draft.baseRevision) {
      _state = _state.copyWith(
        status: OperationsStatus.failure,
        scheduleDraftStatus: VendorDraftSyncStatus.conflict,
        message: 'This schedule changed. Refresh and review the saved draft.',
      );
      _notify();
      return;
    }
    _state = _state.copyWith(
      status: OperationsStatus.submitting,
      scheduleDraftStatus: VendorDraftSyncStatus.syncing,
      clearMessage: true,
    );
    _notify();
    try {
      final updated = await _remote.setSchedule(item, draft.schedules);
      _replaceCatalog(updated);
      _state = _state.copyWith(
        status: OperationsStatus.ready,
        scheduleDraftStatus: VendorDraftSyncStatus.synced,
        clearScheduleDraft: true,
        message: 'Availability synced at revision ${updated.revision}.',
      );
    } catch (error) {
      _state = _state.copyWith(
        status: _draftOperationStatus(error),
        scheduleDraftStatus: _draftFailureStatus(error),
        message: _draftFailureMessage(error),
      );
    }
    _notify();
  }

  bool get carrierHandoffAvailable =>
      !_disposed && _remote is VendorCarrierHandoffRemote;

  VendorCarrierHandoffRemote _carrierRemote(VendorWorkItem item) {
    final remote = _remote;
    if (_disposed ||
        _state.queueView != VendorQueueView.active ||
        _state.queueStatus == OperationsStatus.loading ||
        remote is! VendorCarrierHandoffRemote ||
        !item.carrierShipping ||
        !_state.work.any(
          (current) =>
              current.carrierShipping &&
              current.referenceType == 'PRODUCT' &&
              current.status == 'READY_FOR_HANDOVER' &&
              current.id == item.id &&
              current.shipmentId == item.shipmentId &&
              current.revision == item.revision,
        )) {
      throw StateError('Refresh the exact carrier handoff before continuing.');
    }
    return remote as VendorCarrierHandoffRemote;
  }

  Future<VendorCarrierHandoff?> carrierHandoff(VendorWorkItem item) async {
    final remote = _carrierRemote(item);
    final handoff = await remote.carrierHandoff(item);
    _carrierRemote(item);
    return handoff;
  }

  VendorCarrierHandoff _confirmedCarrierHandoff(
    VendorWorkItem item,
    VendorCarrierHandoff reviewed,
    VendorCarrierHandoff confirmed,
  ) {
    _carrierRemote(item);
    if (!confirmed.isBound ||
        confirmed.approvalId != reviewed.approvalId ||
        !confirmed.expiresAt.isAtSameMomentAs(reviewed.expiresAt)) {
      throw const FormatException(
        'The carrier receipt does not match the reviewed approval.',
      );
    }
    return confirmed;
  }

  Future<VendorCarrierHandoff> confirmCarrierHandoff(
    VendorWorkItem item,
    VendorCarrierHandoff handoff,
  ) async {
    final remote = _carrierRemote(item);
    final identity = 'PRODUCT:${item.id}:${item.shipmentId}';
    if (!_queueInFlight.add(identity)) {
      throw StateError('This order already has a command in progress.');
    }
    try {
      final confirmed = await remote.bindCarrier(item, handoff);
      return _confirmedCarrierHandoff(item, handoff, confirmed);
    } on ApiFailure catch (error) {
      if (!_disposed && (error.retryable || error is ApiContractFailure)) {
        try {
          _carrierRemote(item);
          final recovered = await remote.carrierHandoff(item);
          if (recovered != null) {
            return _confirmedCarrierHandoff(item, handoff, recovered);
          }
        } catch (_) {
          // Preserve the original failure when the authoritative read fails.
        }
      }
      rethrow;
    } finally {
      _queueInFlight.remove(identity);
    }
  }

  bool get shipmentChatAvailable =>
      !_disposed && _remote is VendorShipmentChatRemote;

  Future<OrderConversation> shipmentConversation(VendorWorkItem item) {
    final remote = _remote;
    if (_disposed ||
        item.shipmentId.isEmpty ||
        remote is! VendorShipmentChatRemote) {
      throw StateError('Vendor shipment chat is unavailable.');
    }
    return (remote as VendorShipmentChatRemote).shipmentConversation(
      item.id,
      item.shipmentId,
    );
  }

  Future<ChatMessageRecord> sendShipmentMessage(
    String conversationId,
    String body, {
    required String idempotencyKey,
  }) {
    final remote = _remote;
    if (_disposed || remote is! VendorShipmentChatRemote) {
      throw StateError('Vendor shipment chat is unavailable.');
    }
    return (remote as VendorShipmentChatRemote).sendShipmentMessage(
      conversationId,
      body,
      idempotencyKey: idempotencyKey,
    );
  }

  Future<void> transitionWork(
    VendorWorkItem item,
    String status, {
    String reason = '',
    String otp = '',
    String photoAssetId = '',
  }) async {
    if (_disposed ||
        _state.queueView == VendorQueueView.history ||
        _state.queueStatus == OperationsStatus.loading) {
      return;
    }
    if (!item.isAuthoritativeQueueItem) {
      await _run(() async {
        final updated = await _remote.transitionWork(item.id, status);
        _state = _state.copyWith(
          work: [
            for (final value in _state.work)
              if (value.id == updated.id) updated else value,
          ],
        );
      });
      return;
    }
    if (!item.allowedActions.contains(status) ||
        !vendorQueueActions(item.referenceType).contains(status) ||
        (const {'REJECTED', 'DECLINED'}.contains(status) &&
            (reason.trim().length < (item.referenceType == 'FOOD' ? 8 : 3) ||
                reason.trim().length > 500)) ||
        (status == 'START' && !RegExp(r'^[0-9]{6}$').hasMatch(otp)) ||
        (status == 'COMPLETE_WITH_EVIDENCE' &&
            !RegExp(r'^[a-fA-F0-9-]{36}$').hasMatch(photoAssetId))) {
      throw const FormatException(
        'Complete the required queue evidence first.',
      );
    }
    final identity = '${item.referenceType}:${item.id}:${item.shipmentId}';
    if (_queueInFlight.contains(identity)) return;
    _queueInFlight.add(identity);
    try {
      await _run(() async {
        final remote = _remote;
        if (remote is! VendorQueueRemote) {
          throw StateError('The authoritative queue is unavailable.');
        }
        final signature = jsonEncode([
          identity,
          item.revision,
          status,
          reason.trim(),
          otp,
          photoAssetId,
        ]);
        final key = _queueKeys.putIfAbsent(signature, IdempotencyKey.generate);
        VendorWorkItem updated;
        try {
          updated = await (remote as VendorQueueRemote).transitionQueue(
            item,
            status,
            idempotencyKey: key,
            reason: reason.trim(),
            otp: otp,
            photoAssetId: photoAssetId,
          );
        } on ApiConflictFailure {
          _queueKeys.remove(signature);
          try {
            final request = ++_queueRequest, view = _state.queueView;
            final work = await _fetchQueue(view);
            if (!_disposed && request == _queueRequest) {
              _state = _state.copyWith(work: work);
            }
          } catch (_) {
            /* Keep the last safe snapshot if refresh fails. */
          }
          rethrow;
        }
        _queueKeys.remove(signature);
        _state = _state.copyWith(
          work: [
            for (final value in _state.work)
              if (value.id == updated.id &&
                  value.shipmentId == updated.shipmentId &&
                  value.referenceType == updated.referenceType)
                updated
              else
                value,
          ],
        );
        await _loadQueueView(_state.queueView, afterCommand: true);
      });
    } finally {
      _queueInFlight.remove(identity);
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _queueKeys.clear();
    _queueInFlight.clear();
    _clearPromotionSaveAttempt();
    promotionReview?.dispose();
    bankReplacement?.dispose();
    super.dispose();
  }

  void savePromotionDraft({
    required String title,
    required int budgetMinor,
    required int durationDays,
    String? currency,
  }) {
    if (!canPreparePromotion) {
      throw StateError('Resolve the original draft save first.');
    }
    final normalizedCurrency = VendorMoneyInput.currency(
      currency ?? catalogCurrency,
    );
    final normalizedTitle = title.trim();
    if (normalizedTitle.length < 3 ||
        normalizedTitle.length > 120 ||
        budgetMinor < 1 ||
        budgetMinor > VendorMoneyInput.maximumMinor ||
        durationDays < 1 ||
        durationDays > 90) {
      throw const FormatException('Promotion draft is invalid.');
    }
    _state = _state.copyWith(
      promotionDraft: VendorPromotionDraft(
        title: normalizedTitle,
        budgetMinor: budgetMinor,
        durationDays: durationDays,
        currency: normalizedCurrency,
      ),
      promotionDraftStatus: VendorDraftSyncStatus.draft,
      clearPromotionReceipt: true,
      clearMessage: true,
    );
    _notify();
  }

  Future<void> publishPromotionDraft() async {
    if (_disposed ||
        _state.promotionDraftStatus == VendorDraftSyncStatus.syncing) {
      return;
    }
    final draft = _state.promotionDraft;
    if (draft == null) throw StateError('A promotion draft is required.');
    _state = _state.copyWith(
      status: OperationsStatus.submitting,
      promotionDraftStatus: VendorDraftSyncStatus.syncing,
      clearMessage: true,
    );
    _notify();
    final now = DateTime.now().toUtc();
    try {
      final payload =
          _promotionSavePayload ??
          <String, Object?>{
            'title': draft.title,
            'kind': 'DISCOUNT',
            'budget': {
              'amount_minor': draft.budgetMinor,
              'currency': draft.currency,
            },
            'starts_at': now.toIso8601String(),
            'ends_at': now
                .add(Duration(days: draft.durationDays))
                .toIso8601String(),
          };
      final remote = _remote;
      VendorPromotionReceipt? receipt;
      if (remote is VendorPromotionSaveRetryRemote) {
        _promotionSaveKey ??= IdempotencyKey.generate();
        _promotionSavePayload = payload;
        receipt = await (remote as VendorPromotionSaveRetryRemote)
            .savePromotionWithKey(payload, idempotencyKey: _promotionSaveKey!);
      } else if (remote is VendorPromotionReceiptRemote) {
        receipt = await (remote as VendorPromotionReceiptRemote)
            .savePromotionReceipt(payload);
      } else {
        await remote.createPromotion(payload);
      }
      if (_disposed) return;
      _clearPromotionSaveAttempt();
      _state = _state.copyWith(
        status: OperationsStatus.ready,
        promotionReceipt: receipt,
        clearPromotionReceipt: receipt == null,
        promotionDraftStatus: VendorDraftSyncStatus.synced,
        clearPromotionDraft: true,
        promotionMessage: receipt == null || receipt.status == 'DRAFT'
            ? VendorPromotionText.promotionDraftSaved
            : VendorPromotionText.promotionSaved,
        message: receipt == null || receipt.status == 'DRAFT'
            ? 'Promotion draft saved.'
            : 'Promotion saved.',
      );
      promotionReview?.draftSaved();
    } catch (error) {
      if (_disposed) return;
      if (error is ApiValidationFailure &&
          error.code == 'SUPPLY_REQUEST_INVALID' &&
          error.statusCode == 422) {
        _clearPromotionSaveAttempt();
      }
      _state = _state.copyWith(
        status: _draftOperationStatus(error),
        promotionDraftStatus: _draftFailureStatus(error),
        promotionMessage: promotionSaveOutcomeUnknown
            ? VendorPromotionText.saveUnconfirmed
            : switch (error) {
                ApiTransportFailure() => VendorPromotionText.draftOffline,
                ApiConflictFailure() =>
                  VendorPromotionText.draftRevisionChanged,
                _ => VendorPromotionText.draftSaveFailed,
              },
        message: promotionSaveOutcomeUnknown
            ? 'Save not confirmed. Retry the same draft or check Saved promotions.'
            : _draftFailureMessage(error),
      );
    }
    _notify();
  }

  void _clearPromotionSaveAttempt() {
    _promotionSaveKey = null;
    _promotionSavePayload = null;
  }

  Future<void> loadSettlements() => _run(() async {
    final results = await Future.wait([_remote.ledger(), _remote.payouts()]);
    _state = _state.copyWith(
      ledger: results[0] as List<SettlementEntry>,
      payouts: results[1] as List<PayoutRecord>,
    );
  });

  Future<void> requestPayout() => _run(() async {
    final ids = availablePayoutEntries(
      _state.ledger,
      _state.payouts,
    ).take(500).map((entry) => entry.id).toList();
    if (ids.isEmpty) {
      throw StateError('No verified earnings are available for payout.');
    }
    final payout = await _remote.requestPayout(ids);
    _state = _state.copyWith(
      payouts: [payout, ..._state.payouts.where((p) => p.id != payout.id)],
    );
  });

  OperationsStatus _draftOperationStatus(Object error) =>
      error is ApiTransportFailure
      ? OperationsStatus.offline
      : OperationsStatus.failure;

  VendorDraftSyncStatus _draftFailureStatus(Object error) => switch (error) {
    ApiTransportFailure() => VendorDraftSyncStatus.offline,
    ApiConflictFailure() => VendorDraftSyncStatus.conflict,
    _ => VendorDraftSyncStatus.failure,
  };

  String _draftFailureMessage(Object error) => switch (error) {
    ApiTransportFailure() =>
      'Saved as a draft while offline. Reconnect to sync it.',
    ApiConflictFailure() =>
      'The server revision changed. Refresh and review the saved draft.',
    _ => 'The saved draft could not be submitted safely.',
  };

  void _replaceCatalog(VendorCatalogItem updated) {
    _state = _state.copyWith(
      catalog: [
        for (final value in _state.catalog)
          if (value.id == updated.id) updated else value,
      ],
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_disposed) return;
    _state = _state.copyWith(
      status: OperationsStatus.loading,
      clearMessage: true,
    );
    _notify();
    try {
      await action();
      _state = _state.copyWith(status: OperationsStatus.ready);
    } on VendorQueueLimitException {
      _state = _state.copyWith(
        status: OperationsStatus.failure,
        message:
            'The active queue is too large to load safely. Contact operations to narrow the queue.',
      );
    } on ApiTransportFailure {
      _state = _state.copyWith(
        status: OperationsStatus.offline,
        message: 'Offline. The last safe snapshot remains available.',
      );
    } on ApiConflictFailure {
      _state = _state.copyWith(
        status: OperationsStatus.failure,
        message: 'This record changed elsewhere. Refresh before retrying.',
      );
    } catch (_) {
      _state = _state.copyWith(
        status: OperationsStatus.failure,
        message: 'The operation could not be completed.',
      );
    }
    _notify();
  }
}

final class RiderProfile {
  const RiderProfile({
    required this.id,
    this.vehicleType = 'MOTORBIKE',
    this.reviewReason = '',
    required this.revision,
    required this.status,
    required this.fullName,
    required this.vehicleNumber,
    required this.bankStatus,
    required this.zones,
    required this.maxConcurrent,
    required this.allowedActions,
  });
  factory RiderProfile.fromJson(Object? value) {
    final json = _roleObject(value, 'rider profile');
    return RiderProfile(
      id: _roleString(json, 'id'),
      vehicleType: json['vehicle_type'] as String? ?? 'MOTORBIKE',
      reviewReason: json['review_reason'] as String? ?? '',
      revision: _roleInteger(json, 'revision'),
      status: _roleString(json, 'status'),
      fullName: _roleString(json, 'full_name'),
      vehicleNumber: _roleString(json, 'vehicle_number'),
      bankStatus: json['bank_status'] as String? ?? 'NOT_CONFIGURED',
      zones: List.unmodifiable(_roleList(json, 'zones').cast<String>()),
      maxConcurrent: _roleInteger(json, 'max_concurrent'),
      allowedActions: Set.unmodifiable(
        _roleList(json, 'allowed_actions').cast<String>(),
      ),
    );
  }
  final String id;
  final String vehicleType, reviewReason;
  final int revision;
  final String status;
  final String fullName;
  final String vehicleNumber;
  final String bankStatus;
  final List<String> zones;
  final int maxConcurrent;
  final Set<String> allowedActions;
}

final class RiderDuty {
  const RiderDuty({
    required this.id,
    required this.revision,
    required this.status,
    required this.zoneId,
    required this.activeTasks,
    required this.lastSeenAt,
  });
  factory RiderDuty.fromJson(Object? value) {
    final json = _roleObject(value, 'rider duty');
    return RiderDuty(
      id: _roleString(json, 'id'),
      revision: _roleInteger(json, 'revision'),
      status: _roleString(json, 'status'),
      zoneId: _roleString(json, 'zone_id'),
      activeTasks: _roleInteger(json, 'active_tasks'),
      lastSeenAt: _roleInstant(json, 'last_seen_at'),
    );
  }
  final String id;
  final int revision;
  final String status;
  final String zoneId;
  final int activeTasks;
  final DateTime lastSeenAt;
}

final class RiderEndDutyIntent {
  RiderEndDutyIntent({required this.dutyId, required this.revision}) {
    if (!_safeId.hasMatch(dutyId) || revision < 1) {
      throw const FormatException('End-duty intent is invalid.');
    }
  }

  factory RiderEndDutyIntent.fromJson(Object? value) {
    final json = _roleObject(value, 'end-duty intent');
    if (json.length != 2) {
      throw const FormatException('End-duty intent is invalid.');
    }
    return RiderEndDutyIntent(
      dutyId: _roleString(json, 'duty_id'),
      revision: _roleInteger(json, 'revision'),
    );
  }

  static final _safeId = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$');
  final String dutyId;
  final int revision;
  String get idempotencyKey => 'rider-end-$dutyId-$revision';

  Map<String, Object?> toJson() => {'duty_id': dutyId, 'revision': revision};

  bool matches(RiderEndDutyIntent other) =>
      dutyId == other.dutyId && revision == other.revision;
}

abstract interface class RiderEndDutyIntentStore {
  Future<RiderEndDutyIntent?> read();
  Future<void> save(RiderEndDutyIntent intent);
  Future<bool> remove(RiderEndDutyIntent intent);
}

final class MemoryRiderEndDutyIntentStore implements RiderEndDutyIntentStore {
  RiderEndDutyIntent? _intent;

  @override
  Future<RiderEndDutyIntent?> read() async => _intent;

  @override
  Future<void> save(RiderEndDutyIntent intent) async {
    final pending = _intent;
    if (pending != null &&
        (pending.dutyId != intent.dutyId ||
            pending.revision > intent.revision)) {
      throw StateError('A different end-duty command is pending.');
    }
    _intent = intent;
  }

  @override
  Future<bool> remove(RiderEndDutyIntent intent) async {
    if (_intent?.matches(intent) == false) return false;
    _intent = null;
    return true;
  }
}

final class RiderTask {
  static const terminalStatuses = {
    'DELIVERED',
    'COMPLETED',
    'CANCELLED',
    'EXPIRED',
    'REASSIGNED',
  };

  const RiderTask({
    required this.id,
    required this.revision,
    required this.orderId,
    required this.orderType,
    required this.status,
    required this.pickupLabel,
    required this.dropoffLabel,
    required this.distanceMeters,
    required this.earning,
    required this.offerExpiresAt,
    required this.allowedActions,
    required this.podAssetId,
    this.requiredEvidence = const {'OTP', 'PHOTO'},
    this.shipmentId = '',
    this.codAmount,
    this.pickupLatitude,
    this.pickupLongitude,
    this.dropoffLatitude,
    this.dropoffLongitude,
  });
  factory RiderTask.fromJson(Object? value) {
    final json = _roleObject(value, 'rider task');
    final pickup = _roleObject(json['pickup'], 'pickup');
    final dropoff = _roleObject(json['dropoff'], 'dropoff');
    final pickupPoint = pickup['point'] == null
        ? null
        : _roleObject(pickup['point'], 'pickup point');
    final dropoffPoint = dropoff['point'] == null
        ? null
        : _roleObject(dropoff['point'], 'dropoff point');
    final rawEvidence = json['required_evidence'];
    final status = _roleString(json, 'status');
    if (rawEvidence != null &&
        (rawEvidence is! List<Object?> ||
            rawEvidence.any(
              (value) =>
                  value is! String ||
                  !{'OTP', 'PHOTO', 'SIGNATURE'}.contains(value),
            ))) {
      throw const FormatException('Delivery evidence policy is invalid.');
    }
    return RiderTask(
      id: _roleString(json, 'id'),
      revision: _roleInteger(json, 'revision'),
      orderId: _roleString(json, 'order_id'),
      shipmentId: json['shipment_id'] as String? ?? '',
      codAmount: json['cod_amount'] == null
          ? null
          : CatalogMoney.fromJson(json['cod_amount']),
      orderType: _roleString(json, 'order_type'),
      status: status,
      pickupLabel: _roleString(pickup, 'label'),
      dropoffLabel: _roleString(dropoff, 'label'),
      distanceMeters: _roleInteger(json, 'distance_meters'),
      earning: CatalogMoney.fromJson(json['earning']),
      offerExpiresAt: json['offer_expires_at'] is String
          ? DateTime.parse(json['offer_expires_at']! as String).toUtc()
          : null,
      allowedActions:
          json['allowed_actions'] == null && terminalStatuses.contains(status)
          ? const {}
          : Set.unmodifiable(_roleList(json, 'allowed_actions').cast<String>()),
      podAssetId: json['pod_blurred_asset_id'] as String? ?? '',
      requiredEvidence: rawEvidence == null
          ? const {'OTP', 'PHOTO'}
          : Set.unmodifiable((rawEvidence as List<Object?>).cast<String>()),
      pickupLatitude: _roleCoordinate(pickupPoint, 'latitude', latitude: true),
      pickupLongitude: _roleCoordinate(
        pickupPoint,
        'longitude',
        latitude: false,
      ),
      dropoffLatitude: _roleCoordinate(
        dropoffPoint,
        'latitude',
        latitude: true,
      ),
      dropoffLongitude: _roleCoordinate(
        dropoffPoint,
        'longitude',
        latitude: false,
      ),
    );
  }
  final String id;
  final int revision;
  final String orderId;
  final String shipmentId;
  final CatalogMoney? codAmount;
  final String orderType;
  final String status;
  final String pickupLabel;
  final String dropoffLabel;
  final int distanceMeters;
  final CatalogMoney earning;
  final DateTime? offerExpiresAt;
  final Set<String> allowedActions;
  final String podAssetId;
  final Set<String> requiredEvidence;
  final double? pickupLatitude;
  final double? pickupLongitude;
  final double? dropoffLatitude;
  final double? dropoffLongitude;

  ({double latitude, double longitude})? get navigationDestination {
    final pickup = allowedActions.contains('NAVIGATE_PICKUP');
    final latitude = pickup ? pickupLatitude : dropoffLatitude;
    final longitude = pickup ? pickupLongitude : dropoffLongitude;
    if (latitude == null || longitude == null) return null;
    return (latitude: latitude, longitude: longitude);
  }

  bool get isTerminal => terminalStatuses.contains(status);

  bool get canCompleteDelivery =>
      !isTerminal &&
      (allowedActions.contains('COMPLETE_DELIVERY') ||
          allowedActions.contains('COMPLETE'));

  Duration offerRemaining(DateTime now) {
    final expiry = offerExpiresAt;
    if (expiry == null) return Duration.zero;
    final value = expiry.difference(now.toUtc());
    return value.isNegative ? Duration.zero : value;
  }
}

enum RiderOfferDeclineReason {
  tooFar('TOO_FAR', 'Pickup is too far'),
  vehicleOrCapacity('VEHICLE_OR_CAPACITY', 'Vehicle or capacity mismatch'),
  endingDuty('ENDING_DUTY', 'Ending duty soon'),
  safetyConcern('SAFETY_CONCERN', 'Safety concern'),
  other('OTHER', 'Other');

  const RiderOfferDeclineReason(this.code, this.label);
  final String code;
  final String label;
}

final class RiderOfferDecline {
  const RiderOfferDecline({
    required this.taskId,
    required this.taskRevision,
    required this.reason,
    required this.declinedAt,
    this.note = '',
  });

  factory RiderOfferDecline.fromJson(Object? value) {
    final json = _roleObject(value, 'rider offer decline');
    final reasonCode = _roleString(json, 'reason_code');
    final reasons = RiderOfferDeclineReason.values.where(
      (reason) => reason.code == reasonCode,
    );
    if (reasons.isEmpty) {
      throw const FormatException('Rider offer decline reason is invalid.');
    }
    return RiderOfferDecline(
      taskId: _roleString(json, 'task_id'),
      taskRevision: _roleInteger(json, 'task_revision'),
      reason: reasons.single,
      declinedAt: _roleInstant(json, 'declined_at'),
      note: json['note'] as String? ?? '',
    );
  }

  final String taskId;
  final int taskRevision;
  final RiderOfferDeclineReason reason;
  final DateTime declinedAt;
  final String note;
}

final class RiderLocationCommand {
  const RiderLocationCommand({
    required this.sequence,
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.capturedAt,
  });
  final int sequence;
  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final DateTime capturedAt;
  Map<String, Object?> toJson() => {
    'sequence': sequence,
    'point': {'latitude': latitude, 'longitude': longitude},
    'accuracy_m': accuracyMeters,
    'captured_at': capturedAt.toUtc().toIso8601String(),
  };
}

/// An exact Rider command identity without its evidence or cash payload.
final class RiderTaskIntent {
  RiderTaskIntent({
    required this.taskId,
    required this.revision,
    required this.idempotencyKey,
    required this.createdAt,
  }) {
    if (!_taskIdPattern.hasMatch(taskId) ||
        revision < 1 ||
        !IdempotencyKey.isValid(idempotencyKey) ||
        !createdAt.isUtc) {
      throw const FormatException('Rider task intent is invalid.');
    }
  }

  factory RiderTaskIntent.fromJson(Object? value) {
    final json = _roleObject(value, 'Rider task intent');
    if (json.length != 4) {
      throw const FormatException('Rider task intent is invalid.');
    }
    final timestamp = _roleString(json, 'created_at');
    final createdAt = DateTime.parse(timestamp);
    if (createdAt.toIso8601String() != timestamp) {
      throw const FormatException('Rider task intent time is invalid.');
    }
    return RiderTaskIntent(
      taskId: _roleString(json, 'task_id'),
      revision: _roleInteger(json, 'revision'),
      idempotencyKey: _roleString(json, 'idempotency_key'),
      createdAt: createdAt,
    );
  }

  static const maxPending = 10;
  static final _taskIdPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,127}$');
  final String taskId;
  final int revision;
  final String idempotencyKey;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'task_id': taskId,
    'revision': revision,
    'idempotency_key': idempotencyKey,
    'created_at': createdAt.toIso8601String(),
  };

  bool matches(RiderTaskIntent other) =>
      taskId == other.taskId &&
      revision == other.revision &&
      idempotencyKey == other.idempotencyKey &&
      createdAt == other.createdAt;
}

typedef RiderPickupIntent = RiderTaskIntent;

abstract interface class RiderTaskIntentStore {
  Future<List<RiderTaskIntent>> pending();

  /// Reuses an existing intent for the same task and revision.
  Future<RiderTaskIntent> save(RiderTaskIntent intent);
  Future<bool> remove(RiderTaskIntent intent);
}

typedef RiderPickupIntentStore = RiderTaskIntentStore;

enum RiderCompletionState { confirmed, open, changed }

final class RiderCompletionRecovery {
  const RiderCompletionRecovery(this.state, [this.task]);

  factory RiderCompletionRecovery.fromJson(Object? value) {
    final json = _roleObject(value, 'Rider completion recovery');
    final state = switch (json['state']) {
      'CONFIRMED' => RiderCompletionState.confirmed,
      'OPEN' => RiderCompletionState.open,
      'CHANGED' => RiderCompletionState.changed,
      _ => throw const FormatException('Invalid delivery confirmation state.'),
    };
    final rawTask = json['task'];
    return RiderCompletionRecovery(
      state,
      rawTask == null ? null : RiderTask.fromJson(rawTask),
    );
  }

  final RiderCompletionState state;
  final RiderTask? task;
}

final class RiderTrackedPosition {
  const RiderTrackedPosition({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.capturedAt,
  });

  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final DateTime capturedAt;
}

enum RiderLocationIssue {
  serviceDisabled,
  permissionDenied,
  permissionPermanentlyDenied,
  unavailable,
}

final class RiderLocationException implements Exception {
  const RiderLocationException(this.issue, this.message);

  final RiderLocationIssue issue;
  final String message;

  @override
  String toString() => message;
}

enum RiderLocationStatus {
  unknown,
  ready,
  tracking,
  serviceDisabled,
  permissionDenied,
  permissionPermanentlyDenied,
  unavailable,
}

/// Platform location streams live in the rider application. Keeping the
/// boundary here lets the controller tie tracking strictly to an active duty
/// session without making unit tests depend on device plugins.
abstract interface class RiderLocationTracker {
  Future<void> start(
    Future<void> Function(RiderTrackedPosition position) onPosition,
  );
  Future<void> stop();
  Future<void> openAppSettings();
  Future<void> openServiceSettings();
}

/// Stops invalidate a pending start immediately, including an outstanding
/// permission prompt, and prevent that start from installing a subscription.
abstract interface class RiderLocationFailureTracker
    implements RiderLocationTracker {
  Future<void> startWithFailureReporting(
    Future<void> Function(RiderTrackedPosition position) onPosition,
    void Function(RiderLocationException error) onFailure,
  );
}

final class MemoryRiderPickupIntentStore implements RiderPickupIntentStore {
  final _intents = <String, RiderPickupIntent>{};

  @override
  Future<List<RiderPickupIntent>> pending() async =>
      List.unmodifiable(_intents.values);
  @override
  Future<RiderPickupIntent> save(RiderPickupIntent intent) async {
    final existing = _intents[intent.taskId];
    if (existing != null) {
      if (existing.revision != intent.revision) {
        throw StateError('A different pickup revision is pending.');
      }
      return existing;
    }
    if (_intents.length >= RiderPickupIntent.maxPending) {
      throw StateError('Too many pickups are awaiting confirmation.');
    }
    return _intents[intent.taskId] = intent;
  }

  @override
  Future<bool> remove(RiderPickupIntent intent) async {
    if (_intents[intent.taskId]?.matches(intent) == false) return false;
    _intents.remove(intent.taskId);
    return true;
  }
}

abstract interface class RiderOperationsRemote {
  Future<RiderProfile> register(Map<String, Object?> value);
  Future<RiderProfile> profile();
  Future<RiderDuty> startDuty(String zoneId);
  Future<RiderDuty> duty();
  Future<RiderDuty> endDuty(RiderEndDutyIntent intent);
  Future<List<RiderTask>> offers();
  Future<List<RiderTask>> tasks();
  Future<RiderTask> accept(RiderTask task);
  Future<RiderOfferDecline> decline(
    RiderTask task, {
    required RiderOfferDeclineReason reason,
    String note,
  });
  Future<RiderTask> pickupWithIntent(
    RiderPickupIntent intent,
    ApiCancellationToken cancellation,
  );
  Future<RiderTask> complete(
    RiderTask task, {
    required String otp,
    required String blurredPhotoAssetId,
    String signatureAssetId,
  });
  Future<void> updateLocation(String dutyId, RiderLocationCommand command);
  Future<OrderConversation> conversation(String orderId);
  Future<ChatMessageRecord> sendMessage(String conversationId, String body);
  Future<List<SettlementEntry>> ledger();
  Future<List<PayoutRecord>> payouts();
  Future<PayoutRecord> requestPayout(List<String> entryIds);
  Future<EmergencyAssistance> createEmergencyIncident({
    required String category,
    required String description,
    required RiderTrackedPosition location,
  });
  Future<EmergencyAssistance> emergencyIncident(String incidentId);
  Future<EmergencyAssistance> updateEmergencyIncidentLocation(
    String incidentId, {
    required bool consent,
    RiderTrackedPosition? location,
  });
}

abstract interface class RiderCashCollectionRemote {
  Future<RiderTask> completeWithCash(
    RiderTask task, {
    required String otp,
    required String blurredPhotoAssetId,
    required bool cashCollected,
    String signatureAssetId,
  });
}

abstract interface class RiderPickupTaskRemote
    implements RiderOperationsRemote {
  Future<RiderTask?> pickupTask(String taskId);
}

abstract interface class RiderCompletionRecoveryRemote
    implements RiderOperationsRemote {
  Future<RiderCompletionRecovery> recoverCompletion(RiderTaskIntent intent);
  Future<RiderTask> submitCompletion(
    RiderTaskIntent intent, {
    required String otp,
    required String blurredPhotoAssetId,
    required String signatureAssetId,
    required bool cashCollected,
    required ApiCancellationToken cancellation,
  });
}

abstract interface class RiderShipmentChatRemote {
  Future<OrderConversation> shipmentConversation(
    String orderId,
    String shipmentId,
  );
  Future<ChatMessageRecord> sendShipmentMessage(
    String conversationId,
    String body, {
    required String idempotencyKey,
  });
}

abstract interface class RiderResubmissionRemote {
  Future<RiderProfile> resubmit(
    RiderProfile profile,
    Map<String, Object?> value,
  );
}

abstract interface class RiderCancellableLocationRemote {
  Future<void> updateLocationWithCancellation(
    String dutyId,
    RiderLocationCommand command,
    ApiCancellationToken cancellation,
  );
}

final class RiderOperationsApi
    implements
        RiderCancellableLocationRemote,
        RiderResubmissionRemote,
        RiderShipmentChatRemote,
        RiderCashCollectionRemote,
        RiderPickupTaskRemote,
        RiderCompletionRecoveryRemote {
  const RiderOperationsApi(this._client);
  final ApiClient _client;

  @override
  Future<RiderProfile> register(Map<String, Object?> value) => _command(
    'rider.register',
    '/v1/rider/applications',
    value,
    RiderProfile.fromJson,
  );
  @override
  Future<RiderProfile> resubmit(
    RiderProfile profile,
    Map<String, Object?> value,
  ) => _revisionCommand(
    'rider.resubmit',
    '/v1/rider/application/resubmission',
    profile.revision,
    value,
    RiderProfile.fromJson,
  );
  @override
  Future<RiderProfile> profile() =>
      _get('rider.get_profile', '/v1/rider/profile', RiderProfile.fromJson);
  @override
  Future<RiderDuty> startDuty(String zoneId) => _command(
    'rider.start_duty',
    '/v1/rider/duty/start',
    {'zone_id': zoneId},
    _decodeDuty,
  );
  @override
  Future<RiderDuty> duty() =>
      _get('rider.get_duty', '/v1/rider/duty', _decodeDuty);
  @override
  Future<RiderDuty> endDuty(RiderEndDutyIntent intent) async =>
      (await _client.send(
        ApiRequest.command(
          operation: 'rider.end_duty',
          method: 'POST',
          path: '${_dutyPath(intent.dutyId)}/end',
          headers: {'If-Match': '"${intent.revision}"'},
          idempotencyKey: intent.idempotencyKey,
          body: null,
        ),
        _decodeDuty,
      )).value;
  @override
  Future<List<RiderTask>> offers() => _get(
    'rider.list_offers',
    '/v1/rider/offers',
    (value) => _roleDecodeWrappedList(value, 'items', RiderTask.fromJson),
  );
  @override
  Future<List<RiderTask>> tasks() => _get(
    'rider.list_tasks',
    '/v1/rider/tasks',
    (value) => _roleDecodeWrappedList(value, 'items', RiderTask.fromJson),
  );
  @override
  Future<RiderTask?> pickupTask(String taskId) => _get(
    'rider.get_pickup_task',
    '/v1/rider/tasks',
    (value) {
      final tasks = _roleDecodeWrappedList(value, 'items', RiderTask.fromJson);
      // An older server may ignore the optional filter.
      final matching = tasks.where((task) => task.id == taskId);
      if (matching.length > 1) {
        throw const FormatException('The scoped pickup task is ambiguous.');
      }
      return matching.firstOrNull;
    },
    query: {
      'task_id': [taskId],
    },
  );
  @override
  Future<RiderTask> accept(RiderTask task) => _revisionCommand(
    'rider.accept_offer',
    '/v1/rider/tasks/${Uri.encodeComponent(task.id)}/accept',
    task.revision,
    const {},
    RiderTask.fromJson,
  );
  @override
  Future<RiderOfferDecline> decline(
    RiderTask task, {
    required RiderOfferDeclineReason reason,
    String note = '',
  }) => _revisionCommand(
    'rider.decline_offer',
    '/v1/rider/offers/${Uri.encodeComponent(task.id)}/decline',
    task.revision,
    {
      'reason_code': reason.code,
      if (note.trim().isNotEmpty) 'note': note.trim(),
    },
    RiderOfferDecline.fromJson,
  );
  @override
  Future<RiderTask> pickupWithIntent(
    RiderPickupIntent intent,
    ApiCancellationToken cancellation,
  ) async => (await _client.send(
    ApiRequest.command(
      operation: 'rider.pickup',
      method: 'POST',
      path: '/v1/rider/tasks/${Uri.encodeComponent(intent.taskId)}/pickup',
      headers: {'If-Match': '"${intent.revision}"'},
      idempotencyKey: intent.idempotencyKey,
      body: null,
    ),
    RiderTask.fromJson,
    cancellationToken: cancellation,
  )).value;
  @override
  Future<RiderTask> complete(
    RiderTask task, {
    required String otp,
    required String blurredPhotoAssetId,
    String signatureAssetId = '',
  }) => _sendCompletion(
    task.id,
    task.revision,
    otp: otp,
    blurredPhotoAssetId: blurredPhotoAssetId,
    signatureAssetId: signatureAssetId,
  );
  @override
  Future<RiderTask> completeWithCash(
    RiderTask task, {
    required String otp,
    required String blurredPhotoAssetId,
    required bool cashCollected,
    String signatureAssetId = '',
  }) => _sendCompletion(
    task.id,
    task.revision,
    otp: otp,
    blurredPhotoAssetId: blurredPhotoAssetId,
    signatureAssetId: signatureAssetId,
    cashCollected: cashCollected,
  );

  @override
  Future<RiderCompletionRecovery> recoverCompletion(
    RiderTaskIntent intent,
  ) async => (await _client.send(
    ApiRequest.get(
      operation: 'rider.recover_completion',
      path: _completionPath(intent.taskId),
      headers: {
        'If-Match': '"${intent.revision}"',
        'Completion-Command-Key': intent.idempotencyKey,
      },
    ),
    RiderCompletionRecovery.fromJson,
  )).value;

  @override
  Future<RiderTask> submitCompletion(
    RiderTaskIntent intent, {
    required String otp,
    required String blurredPhotoAssetId,
    required String signatureAssetId,
    required bool cashCollected,
    required ApiCancellationToken cancellation,
  }) => _sendCompletion(
    intent.taskId,
    intent.revision,
    otp: otp,
    blurredPhotoAssetId: blurredPhotoAssetId,
    signatureAssetId: signatureAssetId,
    cashCollected: cashCollected ? true : null,
    key: intent.idempotencyKey,
    cancellation: cancellation,
  );

  Future<RiderTask> _sendCompletion(
    String taskId,
    int revision, {
    required String otp,
    required String blurredPhotoAssetId,
    required String signatureAssetId,
    bool? cashCollected,
    String? key,
    ApiCancellationToken? cancellation,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: cashCollected == null
          ? 'rider.complete'
          : 'rider.complete_with_cash',
      method: 'POST',
      path: _completionPath(taskId),
      headers: {'If-Match': '"$revision"'},
      idempotencyKey: key,
      body: {
        if (otp.isNotEmpty) 'otp': otp,
        'blurred_photo_asset_id': blurredPhotoAssetId,
        if (signatureAssetId.isNotEmpty) 'signature_asset_id': signatureAssetId,
        'cash_collected': ?cashCollected,
      },
    ),
    RiderTask.fromJson,
    cancellationToken: cancellation,
  )).value;

  String _completionPath(String taskId) =>
      '/v1/rider/tasks/${Uri.encodeComponent(taskId)}/completion';

  @override
  Future<void> updateLocation(String dutyId, RiderLocationCommand command) =>
      _sendLocation(dutyId, command);

  @override
  Future<void> updateLocationWithCancellation(
    String dutyId,
    RiderLocationCommand command,
    ApiCancellationToken cancellation,
  ) => _sendLocation(dutyId, command, cancellation: cancellation);

  Future<void> _sendLocation(
    String dutyId,
    RiderLocationCommand command, {
    ApiCancellationToken? cancellation,
  }) async {
    await _command<Object?>(
      'rider.update_location',
      '${_dutyPath(dutyId)}/location',
      command.toJson(),
      (value) => value,
      cancellation: cancellation,
    );
  }

  static final _canonicalDutyId = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  RiderDuty _decodeDuty(Object? value) {
    final duty = RiderDuty.fromJson(value);
    if (!_canonicalDutyId.hasMatch(duty.id) ||
        duty.revision < 1 ||
        !const {'ACTIVE', 'ONLINE', 'ENDED', 'OFFLINE'}.contains(duty.status)) {
      throw const FormatException('Duty response is invalid.');
    }
    return duty;
  }

  String _dutyPath(String dutyId) {
    if (!_canonicalDutyId.hasMatch(dutyId)) {
      throw const FormatException('Duty ID is invalid.');
    }
    return '/v1/rider/duties/$dutyId';
  }

  @override
  Future<OrderConversation> conversation(String orderId) => _get(
    'chat.get_conversation',
    '/v1/order-chats/${Uri.encodeComponent(orderId)}',
    OrderConversation.fromJson,
  );
  @override
  Future<OrderConversation> shipmentConversation(
    String orderId,
    String shipmentId,
  ) async {
    final value = await _get(
      'chat.get_shipment_conversation',
      '/v1/orders/${Uri.encodeComponent(orderId)}/shipments/${Uri.encodeComponent(shipmentId)}/conversation',
      OrderConversation.fromJson,
    );
    if (value.orderId != orderId || value.shipmentId != shipmentId) {
      throw const FormatException(
        'Chat does not match this delivery shipment.',
      );
    }
    return value;
  }

  @override
  Future<ChatMessageRecord> sendShipmentMessage(
    String conversationId,
    String body, {
    required String idempotencyKey,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: 'chat.send_shipment_message',
      method: 'POST',
      path: '/v1/order-chats/${Uri.encodeComponent(conversationId)}/messages',
      body: {'body': body},
      idempotencyKey: idempotencyKey,
    ),
    ChatMessageRecord.fromJson,
  )).value;

  @override
  Future<ChatMessageRecord> sendMessage(String conversationId, String body) =>
      _command(
        'chat.send_message',
        '/v1/order-chats/${Uri.encodeComponent(conversationId)}/messages',
        {'body': body},
        ChatMessageRecord.fromJson,
      );
  @override
  Future<List<SettlementEntry>> ledger() => _get(
    'settlement.list_ledger',
    '/v1/settlements/ledger',
    (value) => _roleDecodeWrappedList(value, 'items', SettlementEntry.fromJson),
    query: const {
      'application_role': ['RIDER'],
    },
  );
  @override
  Future<List<PayoutRecord>> payouts() => _get(
    'settlement.list_payouts',
    '/v1/payouts',
    (value) => _roleDecodeWrappedList(value, 'items', PayoutRecord.fromJson),
  );
  @override
  Future<PayoutRecord> requestPayout(List<String> entryIds) => _command(
    'settlement.request_payout',
    '/v1/payouts',
    {'entry_ids': entryIds, 'application_role': 'RIDER'},
    PayoutRecord.fromJson,
  );
  @override
  Future<EmergencyAssistance> createEmergencyIncident({
    required String category,
    required String description,
    required RiderTrackedPosition location,
  }) => _command(
    'rider.create_emergency_incident',
    '/v1/rider/emergency-incidents',
    {
      'category': category,
      'description': description.trim(),
      'priority': 'CRITICAL',
      'location_consent': true,
      'location': {
        'latitude': location.latitude,
        'longitude': location.longitude,
        'accuracy_m': location.accuracyMeters,
        'captured_at': location.capturedAt.toUtc().toIso8601String(),
      },
    },
    EmergencyAssistance.fromJson,
  );
  @override
  Future<EmergencyAssistance> emergencyIncident(String incidentId) => _get(
    'rider.get_emergency_incident',
    '/v1/rider/emergency-incidents/${Uri.encodeComponent(incidentId)}',
    EmergencyAssistance.fromJson,
  );
  @override
  Future<EmergencyAssistance> updateEmergencyIncidentLocation(
    String incidentId, {
    required bool consent,
    RiderTrackedPosition? location,
  }) => _command(
    'rider.update_emergency_location',
    '/v1/rider/emergency-incidents/${Uri.encodeComponent(incidentId)}/location',
    {
      'consent': consent,
      'location': {
        'latitude': location?.latitude ?? 0,
        'longitude': location?.longitude ?? 0,
        'accuracy_m': location?.accuracyMeters ?? 0,
        if (consent && location != null)
          'captured_at': location.capturedAt.toUtc().toIso8601String(),
      },
    },
    EmergencyAssistance.fromJson,
  );

  Future<T> _get<T>(
    String operation,
    String path,
    T Function(Object?) decode, {
    Map<String, List<String>> query = const {},
  }) async => (await _client.send(
    ApiRequest.get(operation: operation, path: path, query: query),
    decode,
  )).value;
  Future<T> _command<T>(
    String operation,
    String path,
    Object? body,
    T Function(Object?) decode, {
    ApiCancellationToken? cancellation,
  }) async => (await _client.send(
    ApiRequest.command(
      operation: operation,
      method: 'POST',
      path: path,
      body: body,
    ),
    decode,
    cancellationToken: cancellation,
  )).value;
  Future<T> _revisionCommand<T>(
    String operation,
    String path,
    int revision,
    Object? body,
    T Function(Object?) decode,
  ) async => (await _client.send(
    ApiRequest.command(
      operation: operation,
      method: 'POST',
      path: path,
      headers: {'If-Match': '"$revision"'},
      body: body,
    ),
    decode,
  )).value;
}

final class RiderOperationsState {
  const RiderOperationsState({
    this.status = OperationsStatus.idle,
    this.profile,
    this.duty,
    this.offers = const [],
    this.tasks = const [],
    this.ledger = const [],
    this.payouts = const [],
    this.conversation,
    this.emergencyIncident,
    this.pendingPickupTaskIds = const {},
    this.pendingCompletionTaskIds = const {},
    this.retryableCompletionTaskIds = const {},
    this.completionRecoveryReady = true,
    this.locationStatus = RiderLocationStatus.unknown,
    this.message,
  });
  final OperationsStatus status;
  final RiderProfile? profile;
  final RiderDuty? duty;
  final List<RiderTask> offers;
  final List<RiderTask> tasks;
  final List<SettlementEntry> ledger;
  final List<PayoutRecord> payouts;
  final OrderConversation? conversation;
  final EmergencyAssistance? emergencyIncident;
  final Set<String> pendingPickupTaskIds;
  final Set<String> pendingCompletionTaskIds;
  final Set<String> retryableCompletionTaskIds;
  final bool completionRecoveryReady;
  int get pendingCommands => pendingPickupTaskIds.length;
  final RiderLocationStatus locationStatus;
  final String? message;

  RiderOperationsState copyWith({
    OperationsStatus? status,
    RiderProfile? profile,
    RiderDuty? duty,
    List<RiderTask>? offers,
    List<RiderTask>? tasks,
    List<SettlementEntry>? ledger,
    List<PayoutRecord>? payouts,
    OrderConversation? conversation,
    EmergencyAssistance? emergencyIncident,
    Set<String>? pendingPickupTaskIds,
    Set<String>? pendingCompletionTaskIds,
    Set<String>? retryableCompletionTaskIds,
    bool? completionRecoveryReady,
    RiderLocationStatus? locationStatus,
    String? message,
    bool clearProfile = false,
    bool clearDuty = false,
    bool clearMessage = false,
    bool clearConversation = false,
  }) => RiderOperationsState(
    status: status ?? this.status,
    profile: clearProfile ? null : profile ?? this.profile,
    duty: clearDuty ? null : duty ?? this.duty,
    offers: offers ?? this.offers,
    tasks: tasks ?? this.tasks,
    ledger: ledger ?? this.ledger,
    payouts: payouts ?? this.payouts,
    conversation: clearConversation ? null : conversation ?? this.conversation,
    emergencyIncident: emergencyIncident ?? this.emergencyIncident,
    pendingPickupTaskIds: pendingPickupTaskIds ?? this.pendingPickupTaskIds,
    pendingCompletionTaskIds:
        pendingCompletionTaskIds ?? this.pendingCompletionTaskIds,
    retryableCompletionTaskIds:
        retryableCompletionTaskIds ?? this.retryableCompletionTaskIds,
    completionRecoveryReady:
        completionRecoveryReady ?? this.completionRecoveryReady,
    locationStatus: locationStatus ?? this.locationStatus,
    message: clearMessage ? null : message ?? this.message,
  );
}

final class RiderDocumentDraft {
  const RiderDocumentDraft({required this.kind, required this.assetId});

  final String kind;
  final String assetId;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'asset_id': assetId,
    'ocr_status': 'PENDING',
  };
}

final class RiderRegistrationDraft {
  const RiderRegistrationDraft({
    required this.fullName,
    required this.vehicleType,
    required this.vehicleNumber,
    required this.documents,
    required this.bankReference,
    required this.zones,
    required this.dutyLocationConsent,
  });

  final String fullName;
  final String vehicleType;
  final String vehicleNumber;
  final List<RiderDocumentDraft> documents;
  final String bankReference;
  final List<String> zones;
  final bool dutyLocationConsent;

  Map<String, Object?> toJson() {
    final name = fullName.trim();
    final vehicle = vehicleNumber.trim().toUpperCase();
    final documentKinds = documents.map((value) => value.kind).toSet();
    final requiredDocumentKinds = <String>{'IDENTITY'};
    if (vehicleType != 'BICYCLE') {
      requiredDocumentKinds.addAll(const {
        'DRIVER_LICENSE',
        'VEHICLE_REGISTRATION',
        'INSURANCE',
      });
    }
    if (name.length < 2 ||
        name.length > 120 ||
        !const {'BICYCLE', 'MOTORBIKE', 'CAR', 'VAN'}.contains(vehicleType) ||
        !RegExp(r'^[A-Z0-9 -]{4,20}$').hasMatch(vehicle) ||
        documents.isEmpty ||
        documents.length > 8 ||
        documentKinds.length != documents.length ||
        !documentKinds.containsAll(requiredDocumentKinds) ||
        documents.any(
          (document) =>
              !const {
                'DRIVER_LICENSE',
                'IDENTITY',
                'VEHICLE_REGISTRATION',
                'INSURANCE',
              }.contains(document.kind) ||
              !_validPrivateReference(document.assetId),
        ) ||
        !_validPrivateReference(bankReference) ||
        !dutyLocationConsent ||
        zones.isEmpty ||
        zones.length > 20 ||
        zones.any((zone) => !RegExp(r'^[0-9]{4,10}$').hasMatch(zone))) {
      throw const FormatException('Rider registration draft is invalid.');
    }
    return {
      'full_name': name,
      'vehicle_type': vehicleType,
      'vehicle_number': vehicle,
      'documents': documents.map((value) => value.toJson()).toList(),
      'bank_reference': bankReference,
      'zones': List<String>.unmodifiable(zones),
    };
  }
}

final class RiderOperationsController extends ChangeNotifier {
  RiderOperationsController(
    this._remote, {
    RiderEndDutyIntentStore? endDutyIntents,
    RiderPickupIntentStore? pickupIntents,
    RiderTaskIntentStore? completionIntents,
    this.photoJournal,
    RiderLocationTracker? locationTracker,
    DateTime Function()? clock,
  }) : _endDutyIntents = endDutyIntents ?? MemoryRiderEndDutyIntentStore(),
       _pickupIntents = pickupIntents ?? MemoryRiderPickupIntentStore(),
       _completionIntents = completionIntents,
       _state = RiderOperationsState(
         completionRecoveryReady: completionIntents == null,
       ),
       _locationTracker = locationTracker,
       _clock = clock ?? DateTime.now;
  final RiderOperationsRemote _remote;
  final RiderEndDutyIntentStore _endDutyIntents;
  final RiderPickupIntentStore _pickupIntents;
  final RiderTaskIntentStore? _completionIntents;
  final RiderPodPhotoJournal? photoJournal;
  final RiderLocationTracker? _locationTracker;
  final DateTime Function() _clock;
  RiderOperationsState _state;
  RiderOperationsState get state => _state;
  int _taskRefresh = 0;
  bool _taskMutationPending = false;
  ApiCancellationToken? _pickupCancellation;
  ApiCancellationToken? _completionCancellation;
  final _tasksRequiringRefresh = <String>{};
  int _locationSequence = 0;
  int _dutyRefresh = 0;
  bool _dutyMutationPending = false;
  RiderEndDutyIntent? _pendingEndDuty;
  int _locationGeneration = 0;
  String? _locationDutyId;
  ApiCancellationToken? _locationCancellation;
  Future<void> _trackerTransition = Future<void>.value();
  RiderTrackedPosition? _lastTrackedPosition;
  final Set<String> _submittedCompletions = {};

  bool _disposed = false;
  bool _locationSuspendedForSignOut = false;
  int _chatRequest = 0;
  final Map<String, String> _chatKeys = {};
  bool _sendingChat = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  bool get _dutyAuthorityOpen => !_disposed && !_locationSuspendedForSignOut;

  void suspendLocationForSignOut() {
    if (!_dutyAuthorityOpen) return;
    _locationSuspendedForSignOut = true;
    _dutyRefresh++;
    _pickupCancellation?.cancel();
    _completionCancellation?.cancel();
    _state = _state.copyWith(clearDuty: true);
    _pauseLocationTracking().ignore();
    _notify();
  }

  Future<void> load() async {
    if (!_dutyAuthorityOpen || _dutyMutationPending) return;
    final refresh = ++_dutyRefresh;
    final taskRefresh = _taskRefresh;
    bool current() => _dutyAuthorityOpen && refresh == _dutyRefresh;
    Future<void>? recovery;
    void restoreTaskIntents() {
      if (current()) recovery ??= _restoreTaskIntents(current);
    }

    await _run(
      () => _loadDuty(current, restoreTaskIntents),
      current: current,
      statusCurrent: () => taskRefresh == _taskRefresh,
      dutyOperation: true,
    );
    restoreTaskIntents();
    await recovery;
  }

  Future<void> _restoreTaskIntents(bool Function() current) async {
    await _restorePickups(current);
    final store = _completionIntents;
    if (store == null || !current()) return;
    try {
      final pending = await _readCompletionIntents(store);
      if (!current()) return;
      _notify();
      if (pending.isNotEmpty) await recoverCompletions();
    } catch (_) {
      if (current()) _notify();
    }
  }

  Future<void> _loadDuty(
    bool Function() current,
    void Function() restoreTaskIntents,
  ) async {
    RiderProfile? profile;
    RiderDuty? duty;
    try {
      final stored = await _endDutyIntents.read();
      if (!current()) return;
      _pendingEndDuty = stored ?? _pendingEndDuty;
      if (_pendingEndDuty != null && _locationCancellation != null) {
        await _pauseLocationTracking();
        if (!current()) return;
      }
      try {
        profile = await _remote.profile();
      } catch (error) {
        if (!_riderRecordMissing(error)) rethrow;
        // Registration UI remains available for a first-time rider.
      }
      if (!current()) return;
      if (profile?.status == 'APPROVED') {
        duty = await _readActiveDuty();
      }
    } catch (error) {
      if (current()) {
        if (_riderAuthorityDenied(error)) {
          _state = _state.copyWith(clearProfile: true, clearDuty: true);
        }
        // Keep the last known server duty for retry after a network failure,
        // but pause device sharing until a fresh read confirms authority.
        await _pauseLocationTracking();
      }
      rethrow;
    }
    if (!current()) return;

    final pending = _pendingEndDuty;
    if (pending != null &&
        profile?.status == 'APPROVED' &&
        duty?.id != pending.dutyId) {
      await _clearEndIntent(pending, current);
      if (!current()) return;
    }
    final canResumeTracking = duty != null && _pendingEndDuty == null;
    final sameAuthority =
        canResumeTracking &&
        duty.id == _locationDutyId &&
        profile?.id == _state.profile?.id;
    _state = _state.copyWith(
      profile: profile,
      clearProfile: profile == null,
      duty: duty,
      clearDuty: duty == null,
      offers: _state.duty != null && _state.duty?.id != duty?.id
          ? const []
          : null,
    );
    if (!sameAuthority) {
      await _pauseLocationTracking();
      if (!current()) return;
      if (canResumeTracking) {
        // A platform permission prompt can outlive normal network requests.
        // Recover scoped task journals while native tracking is pending.
        restoreTaskIntents();
        _notify();
        final generation = await _startLocationTracking();
        if (!current()) {
          if (_currentLocationGeneration(generation)) {
            await _pauseLocationTracking();
          }
          return;
        }
        _authorizeLocation(duty, generation);
      }
    }
    if (pending != null &&
        duty?.id == pending.dutyId &&
        duty?.revision == pending.revision) {
      // Replaying the same command is safe if its first response was lost.
      // A new revision requires an explicit new End duty action.
      await _resolveEndIntent(pending, current);
      if (!current()) return;
    }
  }

  Future<RiderDuty?> _readActiveDuty() async {
    try {
      final duty = await _remote.duty();
      return _dutyIsActive(duty) ? duty : null;
    } catch (error) {
      if (!_riderRecordMissing(error)) rethrow;
      return null;
    }
  }

  Future<void> _mutateDuty(Future<void> Function() action) async {
    if (!_dutyAuthorityOpen || _dutyMutationPending) return;
    _dutyMutationPending = true;
    _dutyRefresh++;
    try {
      await _run(
        () async {
          try {
            await action();
          } catch (error) {
            if (_dutyAuthorityOpen && _riderAuthorityDenied(error)) {
              _state = _state.copyWith(clearProfile: true, clearDuty: true);
              await _pauseLocationTracking();
            }
            rethrow;
          }
        },
        current: () => _dutyAuthorityOpen,
        dutyOperation: true,
      );
    } finally {
      _dutyMutationPending = false;
    }
  }

  Future<void> register(RiderRegistrationDraft draft) => _mutateDuty(() async {
    await _applyRiderProfile(await _remote.register(draft.toJson()));
  });

  Future<void> resubmit(RiderRegistrationDraft draft) => _mutateDuty(() async {
    final profile = _state.profile;
    final remote = _remote;
    if (profile == null || remote is! RiderResubmissionRemote) {
      throw StateError('Application resubmission is unavailable.');
    }
    await _applyRiderProfile(
      await (remote as RiderResubmissionRemote).resubmit(
        profile,
        draft.toJson(),
      ),
    );
  });

  Future<void> _applyRiderProfile(RiderProfile profile) async {
    if (!_dutyAuthorityOpen) return;
    final hasAuthority =
        profile.status == 'APPROVED' && profile.id == _state.profile?.id;
    _state = _state.copyWith(profile: profile, clearDuty: !hasAuthority);
    if (!hasAuthority) await _pauseLocationTracking();
  }

  Future<void> startDuty({String? zoneId}) => _mutateDuty(() async {
    final profile = _state.profile;
    if (profile == null || profile.status != 'APPROVED') {
      throw StateError('An approved rider profile is required.');
    }
    final selectedZone = zoneId ?? profile.zones.firstOrNull;
    if (selectedZone == null || !profile.zones.contains(selectedZone)) {
      throw const FormatException('Select an approved rider service zone.');
    }
    if (_dutyIsActive(_state.duty)) return;
    if (_pendingEndDuty != null) {
      throw StateError('Check duty status before starting a new session.');
    }
    await _pauseLocationTracking();
    if (!_dutyAuthorityOpen) return;
    final generation = await _startLocationTracking();
    if (!_currentLocationGeneration(generation)) return;
    final RiderDuty duty;
    try {
      duty = await _remote.startDuty(selectedZone);
    } catch (_) {
      if (_currentLocationGeneration(generation)) {
        await _pauseLocationTracking();
      }
      rethrow;
    }
    if (!_dutyAuthorityOpen) return;
    if (!_dutyIsActive(duty)) {
      if (_currentLocationGeneration(generation)) {
        await _pauseLocationTracking();
      }
      return;
    }
    _state = _state.copyWith(duty: duty, offers: const []);
    _authorizeLocation(duty, generation);
    await refreshTasks();
  });

  Future<void> endDuty() => _mutateDuty(() async {
    final duty = _state.duty;
    if (!_dutyIsActive(duty)) return;
    final intent = RiderEndDutyIntent(
      dutyId: duty!.id,
      revision: duty.revision,
    );
    _pendingEndDuty = intent;
    _pauseLocationTracking().ignore();
    // Commit the exact intent before attempting a command that may lose its
    // response or outlive this controller.
    await _endDutyIntents.save(intent);
    if (_dutyAuthorityOpen) {
      await _resolveEndIntent(intent, () => _dutyAuthorityOpen);
    }
  });

  Future<void> _resolveEndIntent(
    RiderEndDutyIntent intent,
    bool Function() current,
  ) async {
    RiderDuty? ended;
    try {
      ended = await _remote.endDuty(intent);
    } on ApiFailure catch (error) {
      if (error.statusCode != 404 || !current()) rethrow;
      // A router on an older backend can also return 404. Only the established
      // read endpoint can prove this exact duty is no longer current.
      final active = await _readActiveDuty();
      if (active?.id == intent.dutyId) rethrow;
    }
    if (!current()) return;
    if (ended != null &&
        (ended.id != intent.dutyId ||
            !const {'ENDED', 'OFFLINE'}.contains(ended.status) ||
            ended.revision <= intent.revision)) {
      throw const FormatException(
        'End-duty response does not match the intent.',
      );
    }
    await _clearEndIntent(intent, current);
    if (current()) {
      _state = _state.copyWith(duty: ended, clearDuty: ended == null);
    }
  }

  Future<void> _clearEndIntent(
    RiderEndDutyIntent intent,
    bool Function() current,
  ) async {
    if (!await _endDutyIntents.remove(intent)) {
      throw StateError('The pending end-duty intent changed.');
    }
    if (current()) _pendingEndDuty = null;
  }

  Future<void> refreshTasks() async {
    if (!_dutyAuthorityOpen || _taskMutationPending) return;
    final refresh = ++_taskRefresh;
    bool current() => _dutyAuthorityOpen && refresh == _taskRefresh;
    await _run(() => _refreshTaskLists(current), current: current);
  }

  Future<void> _refreshTaskLists(bool Function() current) async {
    final dutyId = _state.duty?.id;
    final results = await Future.wait([_remote.offers(), _remote.tasks()]);
    if (!current()) return;
    _tasksRequiringRefresh.clear();
    _state = _state.copyWith(
      offers: dutyId != null && dutyId != _state.duty?.id
          ? const []
          : results[0],
      tasks: results[1],
    );
  }

  Duration offerRemaining(RiderTask task) => task.offerRemaining(_clock());

  bool canRespondToOffer(RiderTask task, String action) {
    if (!_dutyAuthorityOpen ||
        _dutyMutationPending ||
        _taskMutationPending ||
        _pendingEndDuty != null ||
        _state.profile?.status != 'APPROVED' ||
        !_dutyIsActive(_state.duty) ||
        _tasksRequiringRefresh.contains(task.id) ||
        task.status != 'OFFERED' ||
        !task.allowedActions.contains(action)) {
      return false;
    }
    return _state.offers.any(
      (current) =>
          current.id == task.id &&
          current.revision == task.revision &&
          current.status == 'OFFERED' &&
          current.offerExpiresAt == task.offerExpiresAt &&
          current.allowedActions.contains(action) &&
          offerRemaining(current) > Duration.zero,
    );
  }

  Future<void> accept(RiderTask task) async {
    if (!canRespondToOffer(task, 'ACCEPT')) return;
    await _interactiveTaskCommand(
      task,
      () => _remote.accept(task),
      completing: false,
    );
  }

  Future<void> decline(
    RiderTask task, {
    required RiderOfferDeclineReason reason,
    String note = '',
  }) async {
    if (!canRespondToOffer(task, 'DECLINE')) return;
    final normalizedNote = note.trim();
    if (normalizedNote.length > 240 ||
        (reason == RiderOfferDeclineReason.other &&
            normalizedNote.length < 3)) {
      throw const FormatException('Provide a valid offer decline reason.');
    }
    await _mutateTask(
      () async {
        try {
          final result = await _remote.decline(
            task,
            reason: reason,
            note: normalizedNote,
          );
          if (!_dutyAuthorityOpen) return;
          if (result.taskId != task.id ||
              result.taskRevision != task.revision ||
              result.reason != reason ||
              result.note != normalizedNote) {
            throw const FormatException(
              'The decline response does not match the offer.',
            );
          }
        } catch (error) {
          if (_dutyAuthorityOpen &&
              (_uncertainTaskResult(error) || _taskConflict(error))) {
            _tasksRequiringRefresh.add(task.id);
          }
          rethrow;
        }
        _state = _state.copyWith(
          offers: _state.offers
              .where((item) => item.id != task.id)
              .toList(growable: false),
          message: 'Offer declined.',
        );
      },
      failureMessage:
          'The offer changed or is no longer available. Refresh offers.',
      offlineMessage:
          'Decline was not queued because this offer may expire. Reconnect and refresh offers.',
    );
  }

  Future<void> pickup(RiderTask task) => _mutateTask(
    () async {
      final pending = await _readPickupIntents();
      if (!_dutyAuthorityOpen) return;
      final previous = pending
          .where((intent) => intent.taskId == task.id)
          .firstOrNull;
      if (previous != null) {
        await _reconcilePickups([previous]);
        return;
      }
      final current = _assignedTask(task.id);
      if (!_canPickUp(task) ||
          current == null ||
          current.revision != task.revision ||
          !_canPickUp(current)) {
        _state = _state.copyWith(
          status: OperationsStatus.failure,
          message: 'Refresh this assignment before marking pickup.',
        );
        return;
      }
      final saved = await _pickupIntents.save(
        RiderPickupIntent(
          taskId: task.id,
          revision: task.revision,
          idempotencyKey: IdempotencyKey.generate(),
          createdAt: DateTime.now().toUtc(),
        ),
      );
      if (!_dutyAuthorityOpen) return;
      if (saved.taskId != task.id || saved.revision != task.revision) {
        throw StateError(
          'The saved pickup intent does not match the assignment.',
        );
      }
      _state = _state.copyWith(
        pendingPickupTaskIds: Set.unmodifiable({
          ..._state.pendingPickupTaskIds,
          saved.taskId,
        }),
      );
      _notify();
      await _submitPickup(saved);
    },
    failureMessage: 'Pickup could not be confirmed. Refresh this assignment.',
    offlineMessage: 'Pickup is awaiting confirmation. Reconnect to retry it.',
  );
  Future<void> complete(
    RiderTask task, {
    required String otp,
    String blurredPhotoAssetId = '',
    String signatureAssetId = '',
    bool cashCollected = false,
  }) {
    if (!_dutyAuthorityOpen || _taskMutationPending) {
      return Future<void>.value();
    }
    final cashRequired = (task.codAmount?.amountMinor ?? 0) > 0;
    if (cashRequired && !cashCollected) {
      throw const FormatException(
        'Confirm receipt of the exact cash amount before completing delivery.',
      );
    }
    if (!cashRequired && cashCollected) {
      throw const FormatException(
        'This task does not authorize cash collection.',
      );
    }
    if (cashRequired &&
        _remote is! RiderCashCollectionRemote &&
        !(_completionIntents != null &&
            _remote is RiderCompletionRecoveryRemote)) {
      throw StateError(
        'Cash collection is unavailable for this delivery task.',
      );
    }
    final required = task.requiredEvidence;
    final requiresOtp = required.contains('OTP');
    final requiresPhoto = required.contains('PHOTO');
    final requiresSignature = required.contains('SIGNATURE');
    if (!task.canCompleteDelivery) {
      throw StateError('This task cannot accept proof of delivery.');
    }
    if (required.any(
          (value) => !const {'OTP', 'PHOTO', 'SIGNATURE'}.contains(value),
        ) ||
        !requiresPhoto ||
        (!requiresOtp && !requiresSignature)) {
      throw const FormatException(
        'The server supplied an unsupported delivery evidence policy.',
      );
    }
    if (requiresOtp && !RegExp(r'^\d{4,8}$').hasMatch(otp)) {
      throw const FormatException('A valid delivery OTP is required.');
    }
    if (!requiresOtp && otp.isNotEmpty) {
      throw const FormatException('Unexpected delivery OTP evidence.');
    }
    if (!_validPrivateReference(blurredPhotoAssetId)) {
      throw const FormatException('A private delivery photo is required.');
    }
    if (requiresSignature && !_validPrivateReference(signatureAssetId)) {
      throw const FormatException('A recipient signature is required.');
    }
    if (!requiresSignature && signatureAssetId.isNotEmpty) {
      throw const FormatException('Unexpected recipient signature evidence.');
    }
    final submissionKey = '${task.id}:${task.revision}';
    if (!_submittedCompletions.add(submissionKey)) return Future<void>.value();
    final current = _state.tasks
        .where((value) => value.id == task.id)
        .firstOrNull;
    if (current != null &&
        (current.revision != task.revision || !current.canCompleteDelivery)) {
      _submittedCompletions.remove(submissionKey);
      throw StateError(
        'Refresh this task before submitting delivery evidence.',
      );
    }
    return _completeOnce(
      task,
      submissionKey: submissionKey,
      otp: otp,
      blurredPhotoAssetId: blurredPhotoAssetId,
      signatureAssetId: signatureAssetId,
      cashCollected: cashCollected,
    );
  }

  Future<void> _completeOnce(
    RiderTask task, {
    required String submissionKey,
    required String otp,
    required String blurredPhotoAssetId,
    required String signatureAssetId,
    required bool cashCollected,
  }) async {
    try {
      final remote = _remote;
      final store = _completionIntents;
      if (remote is RiderCompletionRecoveryRemote && store != null) {
        await _submitRecoverableCompletion(
          remote,
          store,
          task,
          otp: otp,
          blurredPhotoAssetId: blurredPhotoAssetId,
          signatureAssetId: signatureAssetId,
          cashCollected: cashCollected,
        );
        return;
      }
      await _interactiveTaskCommand(
        task,
        () => cashCollected
            ? (_remote as RiderCashCollectionRemote).completeWithCash(
                task,
                otp: otp,
                blurredPhotoAssetId: blurredPhotoAssetId,
                signatureAssetId: signatureAssetId,
                cashCollected: true,
              )
            : _remote.complete(
                task,
                otp: otp,
                blurredPhotoAssetId: blurredPhotoAssetId,
                signatureAssetId: signatureAssetId,
              ),
        completing: true,
      );
    } finally {
      _submittedCompletions.remove(submissionKey);
    }
  }

  Future<void> _submitRecoverableCompletion(
    RiderCompletionRecoveryRemote remote,
    RiderTaskIntentStore store,
    RiderTask task, {
    required String otp,
    required String blurredPhotoAssetId,
    required String signatureAssetId,
    required bool cashCollected,
  }) => _mutateTask(
    () async {
      final pending = await _readCompletionIntents(store);
      if (!_dutyAuthorityOpen) return;
      final previous = pending
          .where((intent) => intent.taskId == task.id)
          .firstOrNull;
      final RiderTaskIntent intent;
      if (previous != null) {
        final recovery = await _observeCompletion(remote, store, previous);
        if (!_dutyAuthorityOpen ||
            recovery != RiderCompletionState.open ||
            previous.revision != task.revision) {
          return;
        }
        intent = previous;
      } else {
        final requested = RiderTaskIntent(
          taskId: task.id,
          revision: task.revision,
          idempotencyKey: IdempotencyKey.generate(),
          createdAt: DateTime.now().toUtc(),
        );
        intent = await store.save(requested);
        if (!_dutyAuthorityOpen) return;
        if (!intent.matches(requested)) {
          // A different controller saved this assignment before this write.
          await _observeCompletion(remote, store, intent);
          return;
        }
      }
      _state = _state.copyWith(
        pendingCompletionTaskIds: Set.unmodifiable({
          ..._state.pendingCompletionTaskIds,
          intent.taskId,
        }),
        retryableCompletionTaskIds: Set.unmodifiable(
          _state.retryableCompletionTaskIds.where((id) => id != intent.taskId),
        ),
        clearMessage: true,
      );
      _notify();
      final cancellation = ApiCancellationToken();
      _completionCancellation = cancellation;
      try {
        final updated = await remote.submitCompletion(
          intent,
          otp: otp,
          blurredPhotoAssetId: blurredPhotoAssetId,
          signatureAssetId: signatureAssetId,
          cashCollected: cashCollected,
          cancellation: cancellation,
        );
        if (!_dutyAuthorityOpen) return;
        if (!_confirmedCompletion(intent, updated) ||
            updated.revision - 1 != intent.revision) {
          throw const FormatException(
            'The receipt does not match this delivery.',
          );
        }
        await _confirmCompletion(store, intent, updated);
      } catch (error) {
        if (!_dutyAuthorityOpen) return;
        if (!_uncertainTaskResult(error) && !_taskConflict(error)) rethrow;
        await _observeCompletion(remote, store, intent);
      } finally {
        if (identical(_completionCancellation, cancellation)) {
          _completionCancellation = null;
        }
      }
    },
    failureMessage:
        'Delivery completion could not be confirmed. Check its status.',
    offlineMessage:
        'Delivery confirmation is pending. Reconnect and check its status.',
  );

  Future<void> recoverCompletions() => _mutateTask(
    () async {
      final remote = _remote;
      final store = _completionIntents;
      if (remote is! RiderCompletionRecoveryRemote || store == null) return;
      for (final intent in await _readCompletionIntents(store)) {
        if (!_dutyAuthorityOpen) return;
        await _observeCompletion(remote, store, intent);
      }
    },
    failureMessage:
        'Delivery completion could not be confirmed. Check its status.',
    offlineMessage:
        'Delivery confirmation is pending. Reconnect and check its status.',
  );

  Future<List<RiderTaskIntent>> _readCompletionIntents(
    RiderTaskIntentStore store,
  ) async {
    try {
      final pending = await store.pending();
      final ids = pending.map((intent) => intent.taskId).toSet();
      if (pending.length > RiderTaskIntent.maxPending ||
          ids.length != pending.length) {
        throw const FormatException(
          'The delivery completion journal is invalid.',
        );
      }
      if (_dutyAuthorityOpen) {
        _state = _state.copyWith(
          completionRecoveryReady: true,
          pendingCompletionTaskIds: Set.unmodifiable(ids),
          retryableCompletionTaskIds: Set.unmodifiable(
            _state.retryableCompletionTaskIds.intersection(ids),
          ),
        );
      }
      return pending;
    } catch (_) {
      if (_dutyAuthorityOpen) {
        _state = _state.copyWith(
          completionRecoveryReady: false,
          retryableCompletionTaskIds: const {},
        );
      }
      rethrow;
    }
  }

  Future<RiderCompletionState> _observeCompletion(
    RiderCompletionRecoveryRemote remote,
    RiderTaskIntentStore store,
    RiderTaskIntent intent,
  ) async {
    _state = _state.copyWith(
      retryableCompletionTaskIds: Set.unmodifiable(
        _state.retryableCompletionTaskIds.where((id) => id != intent.taskId),
      ),
    );
    final result = await remote.recoverCompletion(intent);
    if (!_dutyAuthorityOpen) return result.state;
    final task = result.task;
    switch (result.state) {
      case RiderCompletionState.confirmed:
        if (task == null || !_confirmedCompletion(intent, task)) {
          throw const FormatException(
            'The confirmed assignment does not match.',
          );
        }
        await _confirmCompletion(store, intent, task);
      case RiderCompletionState.open:
        if (task == null ||
            task.id != intent.taskId ||
            task.revision != intent.revision ||
            !task.canCompleteDelivery) {
          throw const FormatException('The open assignment does not match.');
        }
        _replaceTask(task);
        _state = _state.copyWith(
          retryableCompletionTaskIds: Set.unmodifiable({
            ..._state.retryableCompletionTaskIds,
            intent.taskId,
          }),
          message:
              'Delivery is still open. Re-enter the required evidence to try again.',
        );
      case RiderCompletionState.changed:
        if (task != null) {
          throw const FormatException(
            'The assignment is outside recovery scope.',
          );
        }
        await _retireCompletion(store, intent);
        if (!_dutyAuthorityOpen) return result.state;
        _state = _state.copyWith(
          tasks: _state.tasks
              .where((task) => task.id != intent.taskId)
              .toList(),
          message:
              'The assignment changed. Refresh before taking another action.',
        );
    }
    return result.state;
  }

  bool _confirmedCompletion(RiderTaskIntent intent, RiderTask task) =>
      task.id == intent.taskId &&
      task.status == 'DELIVERED' &&
      task.revision > intent.revision;

  Future<void> _confirmCompletion(
    RiderTaskIntentStore store,
    RiderTaskIntent intent,
    RiderTask task,
  ) async {
    await _retireCompletion(store, intent);
    if (!_dutyAuthorityOpen) return;
    final current = _assignedTask(task.id);
    if (current == null || current.revision <= task.revision) {
      _replaceTask(task);
    }
    _state = _state.copyWith(message: 'Delivery completion confirmed.');
    if (task.podAssetId.isNotEmpty) {
      try {
        await photoJournal?.discard(task.id, task.podAssetId);
      } catch (_) {
        // Reference cleanup cannot undo a confirmed delivery.
      }
    }
  }

  Future<void> _retireCompletion(
    RiderTaskIntentStore store,
    RiderTaskIntent intent,
  ) async {
    if (!await store.remove(intent)) {
      throw StateError('The saved delivery command changed.');
    }
    if (!_dutyAuthorityOpen) return;
    _state = _state.copyWith(
      pendingCompletionTaskIds: Set.unmodifiable(
        _state.pendingCompletionTaskIds.where((id) => id != intent.taskId),
      ),
      retryableCompletionTaskIds: Set.unmodifiable(
        _state.retryableCompletionTaskIds.where((id) => id != intent.taskId),
      ),
    );
  }

  Future<void> _interactiveTaskCommand(
    RiderTask task,
    Future<RiderTask> Function() operation, {
    required bool completing,
  }) => _mutateTask(
    () async {
      if (_tasksRequiringRefresh.contains(task.id)) {
        _state = _state.copyWith(
          status: OperationsStatus.failure,
          message: 'Refresh delivery tasks before trying this action again.',
        );
        return;
      }
      bool confirmed(RiderTask? value) =>
          value != null &&
          value.id == task.id &&
          value.revision > task.revision &&
          (completing
              ? const {'DELIVERED', 'COMPLETED'}.contains(value.status)
              : const {
                  'ASSIGNED',
                  'PICKED_UP',
                  'DELIVERED',
                  'COMPLETED',
                }.contains(value.status));
      try {
        final updated = await operation();
        if (!_dutyAuthorityOpen) return;
        if (!confirmed(updated)) {
          throw const FormatException(
            'The delivery response did not confirm this action.',
          );
        }
        _replaceTask(updated);
      } catch (error) {
        if (!_dutyAuthorityOpen) return;
        if (!_uncertainTaskResult(error) && !_taskConflict(error)) rethrow;
        _tasksRequiringRefresh.add(task.id);
        try {
          await _refreshTaskLists(() => _dutyAuthorityOpen);
        } catch (_) {
          if (!_dutyAuthorityOpen) return;
          _state = _state.copyWith(
            offers: _state.offers
                .where((offer) => offer.id != task.id)
                .toList(),
            tasks: _state.tasks.where((item) => item.id != task.id).toList(),
            status: OperationsStatus.offline,
            message: completing
                ? 'Delivery completion is unconfirmed. Reconnect and refresh before entering evidence again.'
                : 'Offer acceptance is unconfirmed. Reconnect and refresh offers before trying again.',
          );
          return;
        }
        if (!_dutyAuthorityOpen) return;
        final latest = _assignedTask(task.id);
        if (confirmed(latest)) {
          _state = _state.copyWith(
            message: completing
                ? 'Delivery completion confirmed.'
                : 'Offer acceptance confirmed.',
          );
        } else {
          final retryable = completing
              ? latest?.canCompleteDelivery == true
              : _state.offers.any(
                  (offer) =>
                      offer.id == task.id &&
                      offer.allowedActions.contains('ACCEPT'),
                );
          _state = _state.copyWith(
            status: OperationsStatus.failure,
            message: retryable
                ? completing
                      ? 'Delivery is still open. Re-enter the required evidence to try again.'
                      : 'The offer is still available. Review it before accepting again.'
                : 'This delivery action is no longer available.',
          );
        }
      }
    },
    failureMessage: completing
        ? 'Delivery completion was not confirmed. Check the task and its evidence.'
        : 'Offer acceptance was not confirmed. Refresh offers.',
    offlineMessage: 'Reconnect and refresh delivery tasks before trying again.',
  );

  bool _uncertainTaskResult(Object error) =>
      error is FormatException ||
      error is ApiContractFailure ||
      error is ApiTransportFailure ||
      error is ApiTimeoutFailure ||
      error is ApiDependencyFailure ||
      (error is ApiFailure && (error.statusCode ?? 0) >= 500);

  bool _taskConflict(Object error) =>
      error is ApiFailure &&
      const {403, 404, 409, 410}.contains(error.statusCode);

  Future<void> _mutateTask(
    Future<void> Function() action, {
    required String failureMessage,
    required String offlineMessage,
  }) async {
    if (!_dutyAuthorityOpen || _taskMutationPending) return;
    _taskMutationPending = true;
    _taskRefresh++;
    _state = _state.copyWith(
      status: OperationsStatus.submitting,
      clearMessage: true,
    );
    _notify();
    try {
      await action();
      if (_dutyAuthorityOpen && _state.status == OperationsStatus.submitting) {
        _state = _state.copyWith(status: OperationsStatus.ready);
      }
    } catch (error) {
      if (!_dutyAuthorityOpen) return;
      final offline =
          error is ApiTransportFailure ||
          error is ApiTimeoutFailure ||
          error is ApiDependencyFailure;
      _state = _state.copyWith(
        status: offline ? OperationsStatus.offline : OperationsStatus.failure,
        message: offline ? offlineMessage : failureMessage,
      );
    } finally {
      _taskMutationPending = false;
      if (_dutyAuthorityOpen) _notify();
    }
  }

  Future<List<RiderPickupIntent>> _readPickupIntents() async {
    final pending = await _pickupIntents.pending();
    final ids = pending.map((intent) => intent.taskId).toSet();
    if (pending.length > RiderPickupIntent.maxPending ||
        ids.length != pending.length) {
      throw const FormatException('The pickup journal is invalid.');
    }
    if (_dutyAuthorityOpen) {
      _state = _state.copyWith(pendingPickupTaskIds: Set.unmodifiable(ids));
    }
    return pending;
  }

  Future<void> _restorePickups(bool Function() current) async {
    try {
      final pending = await _readPickupIntents();
      if (!current() || pending.isEmpty) return;
      _notify();
      await recoverOffline();
    } catch (_) {
      if (!current()) return;
      _state = _state.copyWith(
        message:
            'Pickup recovery storage is unavailable. Refresh before retrying.',
      );
      _notify();
    }
  }

  Future<void> recoverOffline() => _mutateTask(
    () async {
      final pending = await _readPickupIntents();
      if (_dutyAuthorityOpen && pending.isNotEmpty) {
        await _reconcilePickups(pending);
      }
    },
    failureMessage: 'Pickup could not be confirmed. Refresh the assignment.',
    offlineMessage: 'Pickup is awaiting confirmation. Reconnect to retry it.',
  );

  RiderTask? _assignedTask(String taskId) =>
      _state.tasks.where((task) => task.id == taskId).firstOrNull;

  bool _canPickUp(RiderTask task) =>
      task.status == 'ASSIGNED' &&
      task.allowedActions.contains('MARK_PICKED_UP');

  bool _pickupStillRelevant(RiderPickupIntent intent, RiderTask? task) =>
      task != null &&
      ((_canPickUp(task) && task.revision == intent.revision) ||
          (task.status == 'PICKED_UP' && task.revision > intent.revision));

  Future<void> _readScopedTasks() async {
    final tasks = await _remote.tasks();
    if (!_dutyAuthorityOpen) return;
    if (tasks.map((task) => task.id).toSet().length != tasks.length) {
      throw const FormatException('The scoped task list is invalid.');
    }
    _state = _state.copyWith(tasks: tasks);
  }

  Future<void> _reconcilePickups(List<RiderPickupIntent> pending) async {
    final remote = _remote;
    if (remote is! RiderPickupTaskRemote) await _readScopedTasks();
    for (final intent in pending) {
      if (!_dutyAuthorityOpen) return;
      final task = remote is RiderPickupTaskRemote
          ? await _readExactPickupTask(remote, intent.taskId)
          : _assignedTask(intent.taskId);
      if (!_dutyAuthorityOpen) return;
      if (_pickupStillRelevant(intent, task)) {
        await _submitPickup(intent);
      } else {
        await _retireChangedPickup(intent);
      }
    }
  }

  Future<RiderTask?> _readExactPickupTask(
    RiderPickupTaskRemote remote,
    String taskId,
  ) async {
    final task = await remote.pickupTask(taskId);
    if (!_dutyAuthorityOpen) return null;
    if (task == null) {
      _state = _state.copyWith(
        tasks: _state.tasks.where((value) => value.id != taskId).toList(),
      );
    } else {
      if (task.id != taskId) {
        throw const FormatException('The pickup task is outside its scope.');
      }
      _replaceTask(task);
    }
    return task;
  }

  Future<void> _submitPickup(RiderPickupIntent intent) async {
    final cancellation = ApiCancellationToken();
    _pickupCancellation = cancellation;
    try {
      final updated = await _remote.pickupWithIntent(intent, cancellation);
      if (!_dutyAuthorityOpen) return;
      if (updated.id != intent.taskId ||
          updated.revision != intent.revision + 1 ||
          updated.status != 'PICKED_UP') {
        throw const FormatException(
          'The pickup receipt does not match the saved intent.',
        );
      }
      await _retirePickup(intent);
      if (!_dutyAuthorityOpen) return;
      final latest = _assignedTask(intent.taskId);
      if (latest == null || latest.revision < updated.revision) {
        _replaceTask(updated);
      }
      _state = _state.copyWith(message: 'Pickup confirmed.');
    } on ApiFailure catch (error) {
      if (!_dutyAuthorityOpen || !_taskConflict(error)) rethrow;
      final remote = _remote;
      if (remote is RiderPickupTaskRemote) {
        await _readExactPickupTask(remote, intent.taskId);
      } else {
        await _readScopedTasks();
      }
      if (!_dutyAuthorityOpen) return;
      final task = _assignedTask(intent.taskId);
      if (task?.status == 'PICKED_UP' && task!.revision > intent.revision) {
        await _retirePickup(intent);
        if (_dutyAuthorityOpen) {
          _state = _state.copyWith(message: 'Pickup confirmed.');
        }
      } else if (!_pickupStillRelevant(intent, task)) {
        await _retireChangedPickup(intent);
      } else {
        rethrow;
      }
    } finally {
      if (identical(_pickupCancellation, cancellation)) {
        _pickupCancellation = null;
      }
    }
  }

  Future<void> _retireChangedPickup(RiderPickupIntent intent) async {
    await _retirePickup(intent);
    if (!_dutyAuthorityOpen) return;
    _state = _state.copyWith(
      message:
          'This assignment changed. Review the current task before marking pickup.',
    );
  }

  Future<void> _retirePickup(RiderPickupIntent intent) async {
    if (!await _pickupIntents.remove(intent)) {
      throw StateError('The saved pickup intent changed.');
    }
    if (!_dutyAuthorityOpen) return;
    _state = _state.copyWith(
      pendingPickupTaskIds: Set.unmodifiable(
        _state.pendingPickupTaskIds.where((taskId) => taskId != intent.taskId),
      ),
    );
  }

  Future<void> updateLocation({
    required double latitude,
    required double longitude,
    required double accuracyMeters,
  }) => _run(
    () => _publishTrackedPosition(
      RiderTrackedPosition(
        latitude: latitude,
        longitude: longitude,
        accuracyMeters: accuracyMeters,
        capturedAt: DateTime.now().toUtc(),
      ),
    ),
    dutyOperation: true,
  );

  bool _riderRecordMissing(Object error) =>
      error is StateError ||
      (error is ApiFailure &&
          error.statusCode == 404 &&
          error.code == 'FULFILLMENT_NOT_FOUND');

  bool _riderAuthorityDenied(Object error) =>
      error is ApiAuthenticationFailure || error is ApiAuthorizationFailure;

  bool _currentLocationGeneration(int generation) =>
      _dutyAuthorityOpen && generation == _locationGeneration;

  Future<void> _changeTracker(Future<void> Function() change) {
    final next = _trackerTransition.then((_) => change());
    _trackerTransition = next.catchError((Object _) {});
    return next;
  }

  Future<void> _pauseLocationTracking() {
    // Invalidate callbacks before waiting for the platform subscription.
    _locationGeneration++;
    _locationDutyId = null;
    _lastTrackedPosition = null;
    _locationCancellation?.cancel();
    _locationCancellation = null;
    final tracker = _locationTracker;
    _state = _state.copyWith(
      locationStatus: tracker == null
          ? RiderLocationStatus.unavailable
          : RiderLocationStatus.ready,
    );
    return switch (tracker) {
      RiderLocationFailureTracker() => tracker.stop(),
      RiderLocationTracker() => _changeTracker(tracker.stop),
      null => Future<void>.value(),
    };
  }

  Future<int> _startLocationTracking() async {
    final generation = ++_locationGeneration;
    final tracker = _locationTracker;
    if (tracker == null) return generation;
    Future<void> onPosition(RiderTrackedPosition position) async {
      if (_currentLocationGeneration(generation)) {
        await _publishTrackedPosition(position);
      }
    }

    try {
      if (tracker is RiderLocationFailureTracker) {
        await tracker.startWithFailureReporting(
          onPosition,
          (error) => _trackerFailed(generation, error),
        );
      } else {
        await _changeTracker(() async {
          if (_currentLocationGeneration(generation)) {
            await tracker.start(onPosition);
          }
        });
      }
    } catch (_) {
      if (_currentLocationGeneration(generation)) {
        await _pauseLocationTracking();
      }
      rethrow;
    }
    return generation;
  }

  void _authorizeLocation(RiderDuty duty, int generation) {
    if (!_currentLocationGeneration(generation) || _pendingEndDuty != null) {
      return;
    }
    _locationDutyId = duty.id;
    _locationCancellation = ApiCancellationToken();
    _state = _state.copyWith(
      locationStatus: _locationTracker == null
          ? RiderLocationStatus.unavailable
          : RiderLocationStatus.tracking,
    );
  }

  void _trackerFailed(int generation, RiderLocationException error) {
    if (!_currentLocationGeneration(generation)) return;
    _pauseLocationTracking().ignore();
    _setLocationFailure(error, locationOnly: _taskMutationPending);
    _notify();
  }

  Future<void> _publishTrackedPosition(RiderTrackedPosition position) async {
    final generation = _locationGeneration;
    final duty = _state.duty;
    final cancellation = _locationCancellation;
    if (!_currentLocationGeneration(generation) ||
        _state.profile?.status != 'APPROVED' ||
        _pendingEndDuty != null ||
        !_dutyIsActive(duty) ||
        _locationDutyId != duty!.id ||
        cancellation == null) {
      return;
    }
    if (position.accuracyMeters <= 0 || position.accuracyMeters > 100) {
      throw const FormatException('Location accuracy is unsafe.');
    }
    _lastTrackedPosition = position;
    // A new controller must continue beyond sequences sent by the previous
    // process. Keep repeated samples monotonic without replacing capture time.
    final capturedSequence = position.capturedAt.microsecondsSinceEpoch;
    _locationSequence = capturedSequence > _locationSequence
        ? capturedSequence
        : _locationSequence + 1;
    final command = RiderLocationCommand(
      sequence: _locationSequence,
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMeters: position.accuracyMeters,
      capturedAt: position.capturedAt.toUtc(),
    );
    try {
      if (_remote case final RiderCancellableLocationRemote remote) {
        await remote.updateLocationWithCancellation(
          duty.id,
          command,
          cancellation,
        );
      } else {
        await _remote.updateLocation(duty.id, command);
      }
    } on ApiFailure catch (error) {
      if (!_currentLocationGeneration(generation)) return;
      if (error.statusCode == 410 &&
          error.code == 'FULFILLMENT_LOCATION_STALE') {
        return;
      }
      if (_riderAuthorityDenied(error)) {
        _dutyRefresh++;
        _state = _state.copyWith(clearDuty: true);
      } else if (_boundDutyRejected(error)) {
        _dutyRefresh++;
      } else if (error is! ApiTransportFailure && error is! ApiTimeoutFailure) {
        rethrow;
      }
      final stopped = _pauseLocationTracking();
      _setOperationFailure(error, dutyOperation: true);
      _notify();
      await stopped;
      rethrow;
    }
  }

  bool _boundDutyRejected(Object error) =>
      error is ApiFailure &&
      (error.statusCode == 404 || error.statusCode == 409);

  Future<void> openLocationSettings() async {
    final tracker = _locationTracker;
    if (tracker == null) return;
    if (_state.locationStatus == RiderLocationStatus.serviceDisabled) {
      await tracker.openServiceSettings();
    } else {
      await tracker.openAppSettings();
    }
  }

  Future<OrderConversation> _loadConversation(
    String orderId,
    String shipmentId,
  ) => shipmentId.isEmpty
      ? _remote.conversation(orderId)
      : shipmentConversation(orderId, shipmentId);

  bool get shipmentChatAvailable =>
      !_disposed &&
      !_locationSuspendedForSignOut &&
      _remote is RiderShipmentChatRemote;

  Future<OrderConversation> shipmentConversation(
    String orderId,
    String shipmentId,
  ) {
    final remote = _remote;
    if (!shipmentChatAvailable ||
        shipmentId.isEmpty ||
        remote is! RiderShipmentChatRemote) {
      throw StateError('Shipment chat is unavailable.');
    }
    return (remote as RiderShipmentChatRemote).shipmentConversation(
      orderId,
      shipmentId,
    );
  }

  Future<ChatMessageRecord> sendShipmentMessage(
    String conversationId,
    String body, {
    required String idempotencyKey,
  }) {
    final remote = _remote;
    if (!shipmentChatAvailable || remote is! RiderShipmentChatRemote) {
      throw StateError('Shipment chat is unavailable.');
    }
    return (remote as RiderShipmentChatRemote).sendShipmentMessage(
      conversationId,
      body,
      idempotencyKey: idempotencyKey,
    );
  }

  Future<void> openChat(String orderId, {String shipmentId = ''}) async {
    if (_disposed) return;
    final request = ++_chatRequest;
    _state = _state.copyWith(
      status: OperationsStatus.loading,
      clearConversation: true,
      clearMessage: true,
    );
    _notify();
    try {
      final conversation = await _loadConversation(orderId, shipmentId);
      if (_disposed || request != _chatRequest) return;
      if (conversation.orderId != orderId ||
          conversation.shipmentId != shipmentId) {
        throw const FormatException('Chat does not match this delivery.');
      }
      _state = _state.copyWith(
        status: OperationsStatus.ready,
        conversation: conversation,
      );
    } catch (_) {
      if (_disposed || request != _chatRequest) return;
      _state = _state.copyWith(
        status: OperationsStatus.failure,
        clearConversation: true,
        message: 'Safe chat is unavailable for this delivery shipment.',
      );
    }
    _notify();
  }

  Future<bool> sendMessage(String body) async {
    final text = body.trim(), conversation = _state.conversation;
    if (_disposed ||
        _sendingChat ||
        text.isEmpty ||
        text.length > 2000 ||
        conversation == null ||
        !conversation.availableAt(DateTime.now())) {
      return false;
    }
    final request = _chatRequest;
    _sendingChat = true;
    _state = _state.copyWith(
      status: OperationsStatus.submitting,
      clearMessage: true,
    );
    _notify();
    var confirmed = false;
    try {
      final remote = _remote;
      final signature = jsonEncode([conversation.id, text]);
      if (conversation.shipmentId.isNotEmpty) {
        final key = _chatKeys.putIfAbsent(signature, IdempotencyKey.generate);
        await sendShipmentMessage(conversation.id, text, idempotencyKey: key);
        _chatKeys.remove(signature);
      } else {
        await remote.sendMessage(conversation.id, text);
      }
      confirmed = true;
      if (_disposed || request != _chatRequest) return confirmed;
      final updated = await _loadConversation(
        conversation.orderId,
        conversation.shipmentId,
      );
      if (updated.orderId != conversation.orderId ||
          updated.shipmentId != conversation.shipmentId) {
        throw const FormatException('Chat does not match this delivery.');
      }
      if (!_disposed && request == _chatRequest) {
        _state = _state.copyWith(
          status: OperationsStatus.ready,
          conversation: updated,
        );
      }
    } catch (_) {
      if (!_disposed && request == _chatRequest) {
        _state = _state.copyWith(
          status: OperationsStatus.failure,
          message: confirmed
              ? 'Message sent. Refresh this shipment chat for updates.'
              : 'Message was not confirmed. Retry keeps the same message reference.',
        );
      }
    } finally {
      _sendingChat = false;
      _notify();
    }
    return confirmed;
  }

  Future<void> loadSettlements() => _run(() async {
    final results = await Future.wait([_remote.ledger(), _remote.payouts()]);
    _state = _state.copyWith(
      ledger: results[0] as List<SettlementEntry>,
      payouts: results[1] as List<PayoutRecord>,
    );
  });

  Future<void> requestPayout() => _run(() async {
    final ids = availablePayoutEntries(
      _state.ledger,
      _state.payouts,
    ).take(500).map((entry) => entry.id).toList();
    if (ids.isEmpty) {
      throw StateError('No verified earnings are available for payout.');
    }
    final payout = await _remote.requestPayout(ids);
    _state = _state.copyWith(
      payouts: [payout, ..._state.payouts.where((p) => p.id != payout.id)],
    );
  });

  bool _emergencyBusy = false;

  Future<void> createEmergencyIncident({
    required String category,
    required String description,
    required bool locationConsent,
  }) => _emergencyMutation(() async {
    if (!_dutyIsActive(_state.duty)) {
      throw StateError('Start duty before requesting emergency assistance.');
    }
    if (!locationConsent) {
      throw const FormatException(
        'Explicit location consent is required for an emergency incident.',
      );
    }
    final normalizedCategory = category.trim().toUpperCase();
    final normalizedDescription = description.trim();
    if (!const {
          'MEDICAL',
          'SAFETY',
          'FIRE',
          'ACCIDENT',
          'OTHER',
        }.contains(normalizedCategory) ||
        !isEmergencyDescriptionValid(normalizedDescription)) {
      throw const FormatException('Emergency incident details are invalid.');
    }
    final incident = await _remote.createEmergencyIncident(
      category: normalizedCategory,
      description: normalizedDescription,
      location: _freshEmergencyPosition(),
    );
    if (_disposed) return;
    _state = _state.copyWith(
      emergencyIncident: incident,
      message: 'Emergency incident created. Keep your phone available.',
    );
  });

  Future<void> refreshEmergencyIncident() => _run(() async {
    final incident = _state.emergencyIncident;
    if (incident == null) return;
    _state = _state.copyWith(
      emergencyIncident: await _remote.emergencyIncident(incident.id),
    );
  });

  Future<void> setEmergencyLocationConsent(bool consent) =>
      _emergencyMutation(() async {
        final incident = _state.emergencyIncident;
        if (incident == null || incident.status == 'RESOLVED') return;
        _state = _state.copyWith(
          emergencyIncident: await _remote.updateEmergencyIncidentLocation(
            incident.id,
            consent: consent,
            location: consent ? _freshEmergencyPosition() : null,
          ),
          message: consent
              ? 'Emergency location refreshed.'
              : 'Emergency location sharing stopped.',
        );
      });

  RiderTrackedPosition _freshEmergencyPosition() {
    final position = _lastTrackedPosition;
    final age = position == null
        ? null
        : DateTime.now().toUtc().difference(position.capturedAt.toUtc());
    if (position == null ||
        age == null ||
        age > const Duration(minutes: 2) ||
        age < const Duration(seconds: -5) ||
        !position.latitude.isFinite ||
        position.latitude.abs() > 90 ||
        !position.longitude.isFinite ||
        position.longitude.abs() > 180 ||
        !position.accuracyMeters.isFinite ||
        position.accuracyMeters <= 0 ||
        position.accuracyMeters > 100) {
      throw StateError(
        'A fresh on-duty location is required. Check location permissions and try again.',
      );
    }
    return position;
  }

  Future<void> _emergencyMutation(Future<void> Function() action) async {
    if (_disposed || _emergencyBusy) return;
    _emergencyBusy = true;
    _state = _state.copyWith(
      status: OperationsStatus.submitting,
      clearMessage: true,
    );
    _notify();
    try {
      await action();
      if (_disposed) return;
      _state = _state.copyWith(status: OperationsStatus.ready);
    } on ApiTransportFailure {
      _state = _state.copyWith(
        status: OperationsStatus.offline,
        message:
            'Emergency incidents are never queued offline. Contact local emergency services now and retry when connected.',
      );
    } on FormatException catch (error) {
      _state = _state.copyWith(
        status: OperationsStatus.failure,
        message: error.message,
      );
    } on StateError catch (error) {
      _state = _state.copyWith(
        status: OperationsStatus.failure,
        message: error.message,
      );
    } catch (_) {
      _state = _state.copyWith(
        status: OperationsStatus.failure,
        message: 'The emergency incident could not be updated safely.',
      );
    } finally {
      _emergencyBusy = false;
      if (!_disposed) _notify();
    }
  }

  void clearMessage() {
    if (_state.message == null) return;
    _state = _state.copyWith(clearMessage: true);
    _notify();
  }

  void _replaceTask(RiderTask updated) {
    _state = _state.copyWith(
      offers: _state.offers.where((item) => item.id != updated.id).toList(),
      tasks: [updated, ..._state.tasks.where((item) => item.id != updated.id)],
    );
  }

  Future<void> _run(
    Future<void> Function() action, {
    bool Function()? current,
    bool Function()? statusCurrent,
    bool dutyOperation = false,
  }) async {
    if (_disposed) return;
    _state = _state.copyWith(
      status: OperationsStatus.loading,
      clearMessage: true,
    );
    _notify();
    try {
      await action();
      if (current?.call() == false) return;
      if (statusCurrent?.call() != false) {
        _state = _state.copyWith(status: OperationsStatus.ready);
      }
    } on RiderLocationException catch (error) {
      if (current?.call() == false) return;
      _setLocationFailure(error, locationOnly: statusCurrent?.call() == false);
    } catch (error) {
      if (current?.call() == false) return;
      if (statusCurrent?.call() != false) {
        _setOperationFailure(error, dutyOperation: dutyOperation);
      }
    }
    _notify();
  }

  void _setLocationFailure(
    RiderLocationException error, {
    bool locationOnly = false,
  }) {
    _state = _state.copyWith(
      status: locationOnly ? null : OperationsStatus.failure,
      locationStatus: switch (error.issue) {
        RiderLocationIssue.serviceDisabled =>
          RiderLocationStatus.serviceDisabled,
        RiderLocationIssue.permissionDenied =>
          RiderLocationStatus.permissionDenied,
        RiderLocationIssue.permissionPermanentlyDenied =>
          RiderLocationStatus.permissionPermanentlyDenied,
        RiderLocationIssue.unavailable => RiderLocationStatus.unavailable,
      },
      message: locationOnly ? null : error.message,
    );
  }

  void _setOperationFailure(Object error, {required bool dutyOperation}) {
    final offline =
        error is ApiTransportFailure ||
        (dutyOperation && error is ApiTimeoutFailure);
    _state = _state.copyWith(
      status: offline ? OperationsStatus.offline : OperationsStatus.failure,
      message: switch ((offline, dutyOperation)) {
        (true, true) =>
          'Offline. Location sharing is paused. Refresh duty when connected.',
        (true, false) => 'Offline. Live data will resume when connected.',
        (false, true) when _riderAuthorityDenied(error) =>
          'Duty access needs to be verified. Refresh before sharing location.',
        (false, true) when _boundDutyRejected(error) =>
          'Check your duty status. Location sharing is paused.',
        _ => 'The operation could not be completed safely.',
      },
    );
  }

  bool _dutyIsActive(RiderDuty? duty) =>
      duty != null && {'ACTIVE', 'ONLINE'}.contains(duty.status);

  @override
  void dispose() {
    _disposed = true;
    _pickupCancellation?.cancel();
    _completionCancellation?.cancel();
    _chatRequest++;
    _chatKeys.clear();
    _pauseLocationTracking().ignore();
    super.dispose();
  }
}

Map<String, Object?> _roleObject(Object? value, String label) {
  if (value is! Map<String, Object?>) {
    throw FormatException('$label contract is invalid.');
  }
  return value;
}

final RegExp _vendorSafeId = RegExp(r'^[A-Za-z0-9._:-]{1,128}$');

bool _validPrivateReference(String value) =>
    RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._:-]{7,159}$').hasMatch(value);

String _roleString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('$key is invalid.');
  }
  return value;
}

String? _optionalRoleString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) throw FormatException('$key is invalid.');
  final normalized = value.trim();
  return normalized.isEmpty ? null : normalized;
}

int _roleInteger(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int) throw FormatException('$key is invalid.');
  return value;
}

bool _roleBoolean(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! bool) throw FormatException('$key is invalid.');
  return value;
}

List<Object?> _roleList(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! List<Object?>) throw FormatException('$key is invalid.');
  return value;
}

DateTime _roleInstant(Map<String, Object?> json, String key) {
  final value = DateTime.tryParse(_roleString(json, key));
  if (value == null) throw FormatException('$key is invalid.');
  return value.toUtc();
}

DateTime? _optionalRoleInstant(Map<String, Object?> json, String key) {
  if (json[key] == null) return null;
  return _roleInstant(json, key);
}

List<Map<String, Object?>> _normalizeVendorSchedules(
  List<Map<String, Object?>> schedules,
) {
  if (schedules.isEmpty || schedules.length > 28) {
    throw const FormatException('Schedule draft is invalid.');
  }
  final normalized = <Map<String, Object?>>[];
  for (final schedule in schedules) {
    final weekday = schedule['weekday'];
    final startsMinute = schedule['starts_minute'];
    final endsMinute = schedule['ends_minute'];
    final timeZone = schedule['time_zone'];
    final capacity = schedule['capacity'];
    final bufferMinutes = schedule['buffer_minutes'];
    if (weekday is! int ||
        weekday < 1 ||
        weekday > 7 ||
        startsMinute is! int ||
        startsMinute < 0 ||
        endsMinute is! int ||
        endsMinute > 1440 ||
        endsMinute <= startsMinute ||
        timeZone is! String ||
        timeZone.trim().isEmpty ||
        capacity is! int ||
        capacity < 1 ||
        bufferMinutes is! int ||
        bufferMinutes < 0) {
      throw const FormatException('Schedule draft is invalid.');
    }
    normalized.add(
      Map.unmodifiable({
        'weekday': weekday,
        'starts_minute': startsMinute,
        'ends_minute': endsMinute,
        'time_zone': timeZone.trim(),
        'capacity': capacity,
        'buffer_minutes': bufferMinutes,
      }),
    );
  }
  for (var index = 0; index < normalized.length; index++) {
    final value = normalized[index];
    for (var other = index + 1; other < normalized.length; other++) {
      final candidate = normalized[other];
      if (value['weekday'] == candidate['weekday'] &&
          (value['starts_minute']! as int) <
              (candidate['ends_minute']! as int) &&
          (candidate['starts_minute']! as int) <
              (value['ends_minute']! as int)) {
        throw const FormatException('Schedule windows cannot overlap.');
      }
    }
  }
  return List.unmodifiable(normalized);
}

double? _roleCoordinate(
  Map<String, Object?>? json,
  String key, {
  required bool latitude,
}) {
  if (json == null) return null;
  final value = json[key];
  if (value is! num) throw FormatException('$key must be a number.');
  final coordinate = value.toDouble();
  final limit = latitude ? 90 : 180;
  if (!coordinate.isFinite || coordinate < -limit || coordinate > limit) {
    throw FormatException('$key is outside the valid coordinate range.');
  }
  return coordinate;
}

List<T> _roleDecodeWrappedList<T>(
  Object? value,
  String key,
  T Function(Object?) decode,
) {
  final json = _roleObject(value, 'list response');
  return _roleList(json, key).map(decode).toList(growable: false);
}
