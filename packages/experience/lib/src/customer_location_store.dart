import 'package:planext4u_storage/planext4u_storage.dart';
import 'location.dart';

abstract interface class CustomerLocationStore {
  Future<ServiceLocation?> read();
  Future<void> write(ServiceLocation value);
  Future<bool> readSkipChoice();
  Future<void> writeSkipChoice(bool skip);
}

/// A remembered precise location belongs to one authenticated account/country.
/// Closing a controller lifetime invalidates queued work; shared namespace queues
/// also order encryption/key creation, writes and explicit logout purges.
final class ScopedCustomerLocationStore implements CustomerLocationStore {
  ScopedCustomerLocationStore({
    required this.namespace,
    required EncryptedRecordStore records,
    Future<void> Function()? prepare,
  }) : _records = records,
       _prepare = prepare;
  factory ScopedCustomerLocationStore.platform({
    required String tenantId,
    required String country,
    required String identityId,
  }) {
    final namespace = namespaceFor(
      tenantId: tenantId,
      country: country,
      identityId: identityId,
    );
    return ScopedCustomerLocationStore(
      namespace: namespace,
      records: EncryptedRecordStore(
        records: FileBinaryRecordStore(namespace: namespace),
        keyProvider: PlatformCacheKeyProvider(namespace: namespace),
        namespace: namespace,
        maxPlaintextBytes: 4096,
      ),
      prepare: eraseLegacyUnscopedLocation,
    );
  }
  static String namespaceFor({
    required String tenantId,
    required String country,
    required String identityId,
  }) {
    final uuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    if (!uuid.hasMatch(tenantId) ||
        !uuid.hasMatch(identityId) ||
        !RegExp(r'^[A-Z]{2}$').hasMatch(country)) {
      throw const FormatException('Account location scope is invalid.');
    }
    return 'customer.location.v2.$tenantId.$country.$identityId'.toLowerCase();
  }

  final String namespace;
  final EncryptedRecordStore _records;
  final Future<void> Function()? _prepare;
  bool _closed = false;
  static final _tails = <String, Future<void>>{};
  static Future<void>? _legacyCleanup;
  static const _key = 'serviceability.location';
  static const _choiceKey = 'serviceability.onboarding';

  /// Old bytes have no trustworthy account attribution. Erase the app-owned
  /// namespace and key without decrypting, reading or adopting those coordinates.
  static Future<void> eraseLegacyUnscopedLocation() {
    final pending = _legacyCleanup;
    if (pending != null) return pending;
    final store = EncryptedRecordStore(
      records: FileBinaryRecordStore(namespace: 'customer-selected-location'),
      keyProvider: PlatformCacheKeyProvider(namespace: 'planext4u.location.v1'),
      namespace: 'customer-selected-location',
    );
    final operation = LegacyLocationCacheEraser(store).erase();
    _legacyCleanup = operation;
    return operation.catchError((Object error) {
      if (identical(_legacyCleanup, operation)) _legacyCleanup = null;
      throw error;
    });
  }

  Future<T> _serial<T>(Future<T> Function() operation) {
    final next = (_tails[namespace] ?? Future<void>.value()).then(
      (_) => operation(),
    );
    final settled = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _tails[namespace] = settled;
    settled.then((_) {
      if (identical(_tails[namespace], settled)) _tails.remove(namespace);
    });
    return next;
  }

  @override
  Future<ServiceLocation?> read() => _serial(() async {
    if (_closed) return null;
    await _prepare?.call();
    if (_closed) return null;
    final result = await _records.get<ServiceLocation>(
      _key,
      _decode,
      retainUnreadable: true,
    );
    if (_closed || result.freshness != CacheFreshness.fresh) return null;
    return result.value;
  });
  @override
  Future<void> write(ServiceLocation value) => _serial(() async {
    if (_closed) return;
    await _prepare?.call();
    if (_closed) return;
    // Apply the same semantic validation to local writes and decrypted reads.
    final json = _json(value);
    _decode(json);
    final now = DateTime.now().toUtc();
    await _records.put(
      _key,
      json,
      expiresAt: now.add(const Duration(days: 30)),
      staleUntil: now.add(const Duration(days: 30)),
    );
    // Only a successfully remembered explicit location replaces the skip choice.
    await _records.delete(_choiceKey);
  });

  @override
  Future<bool> readSkipChoice() => _serial(() async {
    if (_closed) return false;
    await _prepare?.call();
    if (_closed) return false;
    final result = await _records.get<bool>(_choiceKey, (value) {
      if (value is! Map<String, Object?> ||
          value.length != 2 ||
          value['version'] is! int ||
          value['version'] != 1 ||
          value['skip'] is! bool) {
        throw const FormatException('Saved location choice is invalid.');
      }
      return value['skip']! as bool;
    }, retainUnreadable: true);
    if (_closed) return false;
    if (result.freshness == CacheFreshness.missing) return false;
    if (result.freshness != CacheFreshness.fresh) {
      // An unknown preference must not be treated as permission to restore an
      // older precise fix. Both startup callers catch this and request a new
      // explicit choice while retaining unreadable bytes for a later purge.
      throw const FormatException('Saved location choice is unavailable.');
    }
    return result.value == true;
  });

  @override
  Future<void> writeSkipChoice(bool skip) => _serial(() async {
    if (_closed) return;
    await _prepare?.call();
    if (_closed) return;
    if (!skip) {
      await _records.delete(_choiceKey);
      return;
    }
    // This account-local preference lasts until changed or purged on logout.
    // It contains no coordinates and never grants purpose or OS permission.
    await _records.put(
      _choiceKey,
      {'version': 1, 'skip': true},
      expiresAt: DateTime.utc(9999),
      staleUntil: DateTime.utc(9999),
    );
    await _records.delete(_key);
  });
  void close() {
    _closed = true;
  }

  Future<void> purge() {
    close();
    return _serial(() async {
      try {
        await _prepare?.call();
      } finally {
        await _records.purge(destroyKey: true);
      }
    });
  }

  static Map<String, Object> _json(ServiceLocation value) => {
    'latitude': value.latitude,
    'longitude': value.longitude,
    'accuracy_metres': value.accuracyMetres,
    'captured_at': value.capturedAt.toUtc().toIso8601String(),
    'label': value.label,
    if (value.postalCode != null) 'postal_code': value.postalCode!,
  };
  static ServiceLocation _decode(Object? value) {
    if (value is! Map<String, Object?> ||
        value['latitude'] is! num ||
        value['longitude'] is! num ||
        value['accuracy_metres'] is! num ||
        value['captured_at'] is! String ||
        value['label'] is! String ||
        (value['postal_code'] != null && value['postal_code'] is! String)) {
      throw const FormatException('Saved account location is invalid.');
    }
    final latitude = (value['latitude']! as num).toDouble(),
        longitude = (value['longitude']! as num).toDouble(),
        accuracy = (value['accuracy_metres']! as num).toDouble();
    final time = DateTime.tryParse(value['captured_at']! as String);
    if (!latitude.isFinite ||
        latitude.abs() > 90 ||
        !longitude.isFinite ||
        longitude.abs() > 180 ||
        !accuracy.isFinite ||
        accuracy < 0 ||
        time == null ||
        !time.isUtc ||
        (value['label']! as String).length > 1000) {
      throw const FormatException('Saved account location is invalid.');
    }
    return ServiceLocation(
      latitude: latitude,
      longitude: longitude,
      accuracyMetres: accuracy,
      capturedAt: time,
      label: value['label']! as String,
      postalCode: value['postal_code'] as String?,
    );
  }
}

/// A migration eraser deliberately has no read/adoption API.
final class LegacyLocationCacheEraser {
  const LegacyLocationCacheEraser(this._records);
  final EncryptedRecordStore _records;
  Future<void> erase() => _records.purge(destroyKey: true);
}
