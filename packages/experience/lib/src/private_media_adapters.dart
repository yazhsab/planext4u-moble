import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'phase5.dart';
import 'onboarding_documents.dart';
import 'role_operations.dart';

final class ApiCommunityMediaUploader
    implements CommunityMediaUploader, ResumableCommunityMediaUploader {
  ApiCommunityMediaUploader(this.uploads, {this.pendingDocuments});
  final PrivateMediaUploads uploads;
  final OnboardingDocumentStore? pendingDocuments;
  PrivateMediaPurpose _purpose(CommunityMediaKind kind) => switch (kind) {
    CommunityMediaKind.storyImage => PrivateMediaPurpose.socialImage,
    CommunityMediaKind.reelVideo => PrivateMediaPurpose.socialVideo,
    CommunityMediaKind.voiceNote => PrivateMediaPurpose.socialVoice,
    CommunityMediaKind.classifiedImage => PrivateMediaPurpose.classifiedImage,
    CommunityMediaKind.homeImage => PrivateMediaPurpose.homeListing,
  };
  Future<void> _storeTail = Future<void>.value();
  Future<void> _updatePending(void Function(Map<String, String>) update) {
    final store = pendingDocuments;
    if (store == null) return Future<void>.value();
    final operation = _storeTail.then((_) async {
      if (uploads.isClosed) throw const TransportCancelledException();
      final values = await store.read();
      if (uploads.isClosed) throw const TransportCancelledException();
      update(values);
      await store.write(values);
      if (uploads.isClosed) throw const TransportCancelledException();
    });
    _storeTail = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _save(CommunityMediaKind kind, String id) =>
      const {
        CommunityMediaKind.homeImage,
        CommunityMediaKind.classifiedImage,
      }.contains(kind)
      ? _updatePending((values) => values[kind.name] = id)
      : Future<void>.value();
  Future<void> _remove(CommunityMediaKind kind) =>
      _updatePending((values) => values.remove(kind.name));
  @override
  Future<String?> resumePending(CommunityMediaKind kind) async {
    final stored = await pendingDocuments?.read();
    final id = stored?[kind.name];
    try {
      final ready = id == null
          ? await uploads.resumePendingMedia(_purpose(kind))
          : await uploads.resumePrivateMedia(id, _purpose(kind));
      if (ready != null) await _remove(kind);
      return ready;
    } on PrivateMediaUnavailable {
      await _remove(kind);
      return null;
    }
  }

  @override
  Future<String> upload({
    required CommunityMediaKind kind,
    required CommunityBinaryMedia media,
  }) async {
    final ready = await uploads.upload(
      purpose: _purpose(kind),
      bytes: media.bytes,
      contentType: media.contentType,
      onUploaded: (id) => _save(kind, id),
    );
    await _remove(kind);
    return ready;
  }
}

final class ApiVendorServiceEvidenceUploader {
  const ApiVendorServiceEvidenceUploader(this.uploads);
  final PrivateMediaUploads uploads;
  Future<String?> resume(VendorWorkItem item) {
    if (!item.isAuthoritativeQueueItem || item.referenceType != 'SERVICE') {
      throw const FormatException('A service booking is required.');
    }
    return uploads.resumePendingEvidence(
      purpose: PrivateMediaPurpose.serviceCompletion,
      resourceId: item.id,
    );
  }

  Future<String> upload({
    required VendorWorkItem item,
    required CommunityBinaryMedia evidence,
  }) {
    if (!item.isAuthoritativeQueueItem || item.referenceType != 'SERVICE') {
      throw const FormatException('A service booking is required.');
    }
    return uploads.upload(
      purpose: PrivateMediaPurpose.serviceCompletion,
      bytes: evidence.bytes,
      contentType: evidence.contentType,
      resourceId: item.id,
    );
  }
}

final class ApiRiderPodUploader implements ResumableRiderPodPhotoUploader {
  const ApiRiderPodUploader(this.uploads, {this.photos});
  final PrivateMediaUploads uploads;
  final RiderPodPhotoJournal? photos;

  void _checkSession() {
    if (uploads.isClosed) throw const TransportCancelledException();
  }

  @override
  Future<String?> resumePhoto(RiderTask task) async {
    _checkSession();
    final journal = photos;
    final saved = await journal?.read(task.id);
    _checkSession();
    if (saved == null) {
      return uploads.resumePendingEvidence(
        purpose: PrivateMediaPurpose.deliveryPhoto,
        resourceId: task.id,
      );
    }
    try {
      return await uploads.resumeBoundEvidence(
        saved,
        purpose: PrivateMediaPurpose.deliveryPhoto,
        resourceId: task.id,
      );
    } on PrivateMediaUnavailable {
      _checkSession();
      await journal!.discard(task.id, saved);
      rethrow;
    }
  }

  @override
  Future<String> upload({
    required RiderTask task,
    required RiderPodEvidenceKind kind,
    required RiderPodBinaryEvidence evidence,
  }) {
    final journal = photos;
    final photo = kind == RiderPodEvidenceKind.blurredPhoto;
    return uploads.upload(
      purpose: photo
          ? PrivateMediaPurpose.deliveryPhoto
          : PrivateMediaPurpose.deliverySignature,
      bytes: evidence.bytes,
      contentType: evidence.contentType,
      resourceId: task.id,
      onUploaded: photo && journal != null
          ? (id) async {
              _checkSession();
              await journal.remember(task.id, id);
              _checkSession();
            }
          : null,
    );
  }
}

abstract interface class PrivateDocumentSource {
  Future<CommunityBinaryMedia?> capture(String kind);
}

/// Each camera capture is explicitly labelled and confirmed. Identity bytes are
/// uploaded immediately; this adapter retains only opaque, scan-approved IDs.
final class ImagePickerPrivateDocumentSource implements PrivateDocumentSource {
  ImagePickerPrivateDocumentSource(
    this.context, {
    ImagePicker? picker,
    this.purpose = PrivateMediaPurpose.identityDocument,
    this.explanation =
        'Photograph only this document. It will be uploaded privately for verification.',
  }) : _picker = picker ?? ImagePicker();
  final BuildContext context;
  final ImagePicker _picker;
  final PrivateMediaPurpose purpose;
  final String explanation;
  @override
  Future<CommunityBinaryMedia?> capture(String kind) async {
    if (!context.mounted) return null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Capture ${kind.replaceAll('_', ' ').toLowerCase()}'),
        content: Text(explanation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Open camera'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return null;
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
      maxWidth: 2400,
      maxHeight: 2400,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    try {
      if (await file.length() > purpose.maxBytes) {
        throw const FormatException(
          'The photo is too large. Capture it again.',
        );
      }
      final type =
          file.mimeType ??
          (file.name.toLowerCase().endsWith('.png')
              ? 'image/png'
              : 'image/jpeg');
      return CommunityBinaryMedia(
        bytes: await file.readAsBytes(),
        contentType: type,
      );
    } finally {
      // ImagePicker camera captures are temporary files, not gallery originals.
      // Do not retain raw identity documents in the application's cache.
      try {
        await File(file.path).delete();
      } on FileSystemException {
        /* OS cache cleanup remains the fallback. */
      }
    }
  }
}

abstract interface class OnboardingBankCapability {
  bool get bankProviderAvailable;
}

abstract interface class RiderDocumentCollectionProvider {
  Future<List<RiderDocumentDraft>> collectDocuments({
    required String vehicleType,
  });
}

final class PrivateVendorOnboardingProvider
    implements
        VendorOnboardingProvider,
        OnboardingBankCapability,
        OnboardingDocumentReset {
  PrivateVendorOnboardingProvider(
    this.uploads,
    this.source, {
    this.bankProvider,
    OnboardingDocumentStore? documents,
  }) : _documentStore = documents ?? MemoryOnboardingDocumentStore();
  final PrivateMediaUploads uploads;
  final PrivateDocumentSource source;
  final Future<VendorOnboardingBankAccount> Function()? bankProvider;
  final Map<String, String> _documents = {};
  final OnboardingDocumentStore _documentStore;
  bool _loaded = false;
  Future<void> _restoreDocuments() async {
    if (!_loaded) {
      _documents.addAll(await _documentStore.read());
      _loaded = true;
    }
  }

  @override
  Future<void> resetDocuments({String? reviewKey}) async {
    if (reviewKey != null && !await _documentStore.beginReview(reviewKey)) {
      return;
    }
    _documents.clear();
    _loaded = true;
    if (reviewKey == null) await _documentStore.clear();
  }

  @override
  bool get bankProviderAvailable => bankProvider != null;
  @override
  Future<List<VendorOnboardingDocument>> collectDocuments() async {
    await _restoreDocuments();
    for (final kind in const ['BUSINESS_REGISTRATION', 'OWNER_IDENTITY']) {
      await _ensureOnboardingDocument(
        kind,
        uploads,
        source,
        _documents,
        _documentStore,
      );
    }
    return _documents.entries
        .map(
          (entry) =>
              VendorOnboardingDocument(kind: entry.key, assetId: entry.value),
        )
        .toList();
  }

  @override
  Future<VendorOnboardingBankAccount> tokenizeBankAccount() async {
    final provider = bankProvider;
    if (provider == null) {
      throw StateError('Bank verification is not configured.');
    }
    return provider();
  }
}

final class PrivateRiderOnboardingProvider
    implements
        RiderOnboardingProvider,
        RiderDocumentCollectionProvider,
        OnboardingBankCapability,
        NamedRiderOnboardingProvider,
        OnboardingDocumentReset {
  PrivateRiderOnboardingProvider(
    this.uploads,
    this.source, {
    this.bankProvider,
    OnboardingDocumentStore? documents,
  }) : _documentStore = documents ?? MemoryOnboardingDocumentStore();
  final PrivateMediaUploads uploads;
  final PrivateDocumentSource source;
  final Future<String> Function(String holderName)? bankProvider;
  final Map<String, String> _documents = {};
  final OnboardingDocumentStore _documentStore;
  bool _loaded = false;
  Future<void> _restoreDocuments() async {
    if (!_loaded) {
      _documents.addAll(await _documentStore.read());
      _loaded = true;
    }
  }

  @override
  Future<void> resetDocuments({String? reviewKey}) async {
    if (reviewKey != null && !await _documentStore.beginReview(reviewKey)) {
      return;
    }
    _documents.clear();
    _loaded = true;
    if (reviewKey == null) await _documentStore.clear();
  }

  @override
  bool get bankProviderAvailable => bankProvider != null;
  @override
  Future<List<RiderDocumentDraft>> collectDocuments({
    required String vehicleType,
  }) async {
    await _restoreDocuments();
    final kinds = vehicleType == 'BICYCLE'
        ? const ['IDENTITY']
        : const [
            'IDENTITY',
            'DRIVER_LICENSE',
            'VEHICLE_REGISTRATION',
            'INSURANCE',
          ];
    for (final kind in kinds) {
      await _ensureOnboardingDocument(
        kind,
        uploads,
        source,
        _documents,
        _documentStore,
      );
    }
    return kinds
        .map(
          (kind) => RiderDocumentDraft(kind: kind, assetId: _documents[kind]!),
        )
        .toList();
  }

  @override
  Future<RiderOnboardingEvidence> collectEvidence({
    required String vehicleType,
  }) async {
    return collectEvidenceForPerson(vehicleType: vehicleType, holderName: '');
  }

  @override
  Future<RiderOnboardingEvidence> collectEvidenceForPerson({
    required String vehicleType,
    required String holderName,
  }) async {
    final provider = bankProvider;
    if (provider == null) {
      throw StateError(
        'Bank verification is not configured. Your private documents can be uploaded separately.',
      );
    }
    final documents = await collectDocuments(vehicleType: vehicleType);
    return RiderOnboardingEvidence(
      documents: documents,
      bankReference: await provider(holderName),
    );
  }
}

Future<void> _ensureOnboardingDocument(
  String kind,
  PrivateMediaUploads uploads,
  PrivateDocumentSource source,
  Map<String, String> documents,
  OnboardingDocumentStore store,
) async {
  final known = documents[kind];
  if (known != null) {
    try {
      await uploads.resumeIdentityDocument(known);
      return;
    } on PrivateMediaUnavailable {
      documents.remove(kind);
      await store.write(documents);
      rethrow;
    }
  }
  final document = await source.capture(kind);
  if (document == null) {
    throw StateError(
      'Document capture cancelled. Uploaded documents can be resumed.',
    );
  }
  await uploads.upload(
    purpose: PrivateMediaPurpose.identityDocument,
    bytes: document.bytes,
    contentType: document.contentType,
    onUploaded: (id) async {
      documents[kind] = id;
      await store.write(documents);
    },
  );
}

abstract interface class NamedRiderOnboardingProvider {
  Future<RiderOnboardingEvidence> collectEvidenceForPerson({
    required String vehicleType,
    required String holderName,
  });
}
