import 'package:flutter/foundation.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

/// Only an entry-point marker, never evidence of consent or authority to load
/// ads. No identity, policy, provider consent string, device ID or token is saved.
final class AdPrivacyRecord {
  const AdPrivacyRecord({required this.participated, required this.required});
  const AdPrivacyRecord.empty() : participated = false, required = false;
  factory AdPrivacyRecord.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value.length != 2 ||
        value['participated'] is! bool ||
        value['required'] is! bool ||
        (value['required'] == true && value['participated'] != true)) {
      throw const FormatException('Advertising privacy history is invalid.');
    }
    return AdPrivacyRecord(
      participated: value['participated']! as bool,
      required: value['required']! as bool,
    );
  }
  final bool participated, required;
  Map<String, Object> toJson() => {
    'participated': participated,
    'required': required,
  };
}

abstract interface class AdPrivacyHistoryStore {
  Future<AdPrivacyRecord?> read();
  Future<void> write(AdPrivacyRecord record);
}

final class MemoryAdPrivacyHistoryStore implements AdPrivacyHistoryStore {
  AdPrivacyRecord? value;
  @override
  Future<AdPrivacyRecord?> read() async => value;
  @override
  Future<void> write(AdPrivacyRecord record) async => value = record;
}

final class EncryptedAdPrivacyHistoryStore implements AdPrivacyHistoryStore {
  EncryptedAdPrivacyHistoryStore(this._records);
  factory EncryptedAdPrivacyHistoryStore.platform() =>
      EncryptedAdPrivacyHistoryStore(
        EncryptedRecordStore(
          records: FileBinaryRecordStore(namespace: namespace),
          keyProvider: PlatformCacheKeyProvider(namespace: namespace),
          namespace: namespace,
          maxPlaintextBytes: 1024,
        ),
      );
  static const namespace = 'customer.advertising.privacy.v1';
  static const recordKey = 'provider.privacy';
  final EncryptedRecordStore _records;

  // A device-level namespace survives authentication changes. Serialize across
  // adapter instances too, including key creation and atomic file replacement.
  static Future<void> _tail = Future<void>.value();
  Future<T> _serial<T>(Future<T> Function() operation) {
    final next = _tail.then((_) => operation());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  @override
  Future<AdPrivacyRecord?> read() => _serial(() async {
    final result = await _records.get(
      recordKey,
      AdPrivacyRecord.fromJson,
      retainUnreadable: true,
    );
    if (result.freshness == CacheFreshness.missing) return null;
    if (result.freshness != CacheFreshness.fresh || result.value == null) {
      throw const FormatException('Advertising privacy history unavailable.');
    }
    return result.value;
  });

  @override
  Future<void> write(AdPrivacyRecord record) => _serial(() async {
    // The marker must remain usable after consent/policy expiry. Fresh UMP
    // information is requested only on a deliberate privacy-options action.
    final retention = DateTime.utc(9999);
    await _records.put(
      recordKey,
      record.toJson(),
      expiresAt: retention,
      staleUntil: retention,
    );
  });
}

final class AdPrivacyHistory extends ChangeNotifier {
  AdPrivacyHistory(this._store);
  AdPrivacyHistory.memory()
    : _store = MemoryAdPrivacyHistoryStore(),
      _ready = true;
  final AdPrivacyHistoryStore _store;
  AdPrivacyRecord _record = const AdPrivacyRecord.empty();
  bool _ready = false, _failed = false, _disposed = false;
  Future<bool>? _loading;
  Future<void> _tail = Future<void>.value();
  bool get ready => !_disposed && _ready;
  bool get failed => !_disposed && _failed;
  bool get participated => ready && _record.participated;
  bool get lastRequired => ready && _record.required;

  Future<bool> load() {
    if (_disposed) return Future<bool>.value(false);
    if (_ready) return Future<bool>.value(true);
    final active = _loading;
    if (active != null) return active;
    final operation = _load();
    _loading = operation;
    return operation.whenComplete(() {
      if (identical(_loading, operation)) _loading = null;
    });
  }

  Future<bool> _load() async {
    try {
      final record = await _store.read();
      if (_disposed) return false;
      _record = record ?? const AdPrivacyRecord.empty();
      _ready = true;
      _failed = false;
      notifyListeners();
      return true;
    } catch (_) {
      if (!_disposed) {
        _ready = false;
        _failed = true;
        notifyListeners();
      }
      return false;
    }
  }

  /// Persist before entering UMP, so a lost callback or process exit cannot
  /// silently lose access to a provider choice that may already have committed.
  Future<bool> noteAttempt() async {
    if (!await load() || _disposed) return false;
    if (_record.participated) return true;
    return _save(null);
  }

  Future<bool> recordRequired(bool required) async {
    if (!await load() || _disposed) return false;
    return _save(required);
  }

  Future<bool> _save(bool? required) {
    final operation = _tail.then((_) async {
      if (_disposed || !_ready) return false;
      final next = AdPrivacyRecord(
        participated: true,
        required: required ?? _record.required,
      );
      try {
        await _store.write(next);
        if (_disposed) return false;
        _record = next;
        _failed = false;
        notifyListeners();
        return true;
      } catch (_) {
        if (!_disposed) {
          _ready = false;
          _failed = true;
          notifyListeners();
        }
        return false;
      }
    });
    _tail = operation.then<void>((_) {});
    return operation;
  }

  @override
  void dispose() {
    _disposed = true;
    // Device-level history is deliberately retained on logout/disposal.
    super.dispose();
  }
}
