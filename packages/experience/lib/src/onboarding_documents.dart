import 'package:planext4u_storage/planext4u_storage.dart';

abstract interface class OnboardingDocumentStore {
  Future<Map<String, String>> read();
  Future<void> write(Map<String, String> documents);
  Future<void> clear();
  Future<bool> beginReview(String reviewKey);
}

final class MemoryOnboardingDocumentStore implements OnboardingDocumentStore {
  Map<String, String> _documents = {};
  String? _reviewKey;
  @override
  Future<bool> beginReview(String reviewKey) async {
    if (_reviewKey == reviewKey) return false;
    _documents.clear();
    _reviewKey = reviewKey;
    return true;
  }

  @override
  Future<Map<String, String>> read() async => Map.of(_documents);
  @override
  Future<void> write(Map<String, String> documents) async {
    _documents = Map.of(documents);
  }

  @override
  Future<void> clear() async {
    _documents.clear();
    _reviewKey = null;
  }
}

final class EncryptedOnboardingDocumentStore
    implements OnboardingDocumentStore {
  EncryptedOnboardingDocumentStore(
    this._store, {
    Set<String> allowedKinds = const {
      'BUSINESS_REGISTRATION',
      'OWNER_IDENTITY',
      'IDENTITY',
      'DRIVER_LICENSE',
      'VEHICLE_REGISTRATION',
      'INSURANCE',
    },
  }) : _allowedKinds = Set.unmodifiable(allowedKinds);
  factory EncryptedOnboardingDocumentStore.platform(
    String namespace, {
    Set<String> allowedKinds = const {
      'BUSINESS_REGISTRATION',
      'OWNER_IDENTITY',
      'IDENTITY',
      'DRIVER_LICENSE',
      'VEHICLE_REGISTRATION',
      'INSURANCE',
    },
  }) => EncryptedOnboardingDocumentStore(
    EncryptedRecordStore(
      records: FileBinaryRecordStore(namespace: namespace),
      keyProvider: PlatformCacheKeyProvider(namespace: namespace),
      namespace: namespace,
      maxPlaintextBytes: 4096,
    ),
    allowedKinds: allowedKinds,
  );
  final EncryptedRecordStore _store;
  final Set<String> _allowedKinds;
  Future<void> _tail = Future<void>.value();

  Future<T> _serial<T>(Future<T> Function() action) {
    final operation = _tail.then((_) => action());
    _tail = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace trace) {},
    );
    return operation;
  }

  @override
  Future<Map<String, String>> read() => _serial(() async {
    final cached = await _store.get<Map<String, String>>('documents', (value) {
      if (value is! Map<String, Object?> || value.length > 8) {
        throw const FormatException('Invalid onboarding references.');
      }
      final documents = <String, String>{};
      for (final entry in value.entries) {
        if (!_allowedKinds.contains(entry.key) ||
            entry.value is! String ||
            !RegExp(r'^[a-fA-F0-9-]{36}$').hasMatch(entry.value! as String)) {
          throw const FormatException('Invalid onboarding references.');
        }
        documents[entry.key] = entry.value! as String;
      }
      return documents;
    });
    return cached.freshness == CacheFreshness.fresh ? cached.value ?? {} : {};
  });

  @override
  Future<void> write(Map<String, String> documents) {
    final snapshot = Map<String, String>.of(documents);
    return _serial(() async {
      final expires = DateTime.now().toUtc().add(const Duration(days: 7));
      await _store.put(
        'documents',
        snapshot,
        expiresAt: expires,
        staleUntil: expires,
      );
    });
  }

  @override
  Future<bool> beginReview(String reviewKey) => _serial(() async {
    if (reviewKey.isEmpty || reviewKey.length > 160) {
      throw const FormatException('Invalid review revision.');
    }
    final previous = await _store.get<String>(
      'review',
      (value) => value as String,
    );
    if (previous.freshness == CacheFreshness.fresh &&
        previous.value == reviewKey) {
      return false;
    }
    await _store.delete('documents');
    final expires = DateTime.now().toUtc().add(const Duration(days: 7));
    await _store.put(
      'review',
      reviewKey,
      expiresAt: expires,
      staleUntil: expires,
    );
    return true;
  });

  @override
  Future<void> clear() => _serial(() => _store.purge(destroyKey: true));
}

abstract interface class OnboardingDocumentReset {
  Future<void> resetDocuments({String? reviewKey});
}
