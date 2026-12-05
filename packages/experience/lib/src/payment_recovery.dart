import 'dart:async';

import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

import 'transactions.dart';
import 'payment_command_journal.dart';

/// Account-owned recovery hints, not payment or ownership authority. Actual
/// payment results must always be fetched through the authenticated backend.
final class ScopedEncryptedPaymentRecoveryStore
    implements PaymentRecoveryDiscoveryStore, PaymentCommandJournalStore {
  ScopedEncryptedPaymentRecoveryStore(
    this._records, {
    required this.tenantId,
    required this.country,
    required this.customerId,
    required bool Function() isScopeActive,
    Future<bool> Function()? hasLegacyUnscopedRecovery,
  }) : _isScopeActive = isScopeActive,
       _hasLegacy = hasLegacyUnscopedRecovery,
       _namespace = namespaceFor(tenantId, country, customerId);

  factory ScopedEncryptedPaymentRecoveryStore.platform({
    required String tenantId,
    required String country,
    required String customerId,
    required bool Function() isScopeActive,
  }) {
    final namespace = namespaceFor(tenantId, country, customerId);
    return ScopedEncryptedPaymentRecoveryStore(
      EncryptedRecordStore(
        records: FileBinaryRecordStore(namespace: namespace),
        keyProvider: PlatformCacheKeyProvider(namespace: namespace),
        namespace: namespace,
        maxPlaintextBytes: 128 << 10,
      ),
      tenantId: tenantId,
      country: country,
      customerId: customerId,
      isScopeActive: isScopeActive,
      hasLegacyUnscopedRecovery: () async =>
          await FileBinaryRecordStore(
            namespace: 'customer-payment-recovery',
          ).read('pending.payment') !=
          null,
    );
  }

  static String namespaceFor(
    String tenantId,
    String country,
    String customerId,
  ) {
    if (!_uuid.hasMatch(tenantId) ||
        !_uuid.hasMatch(customerId) ||
        !const {'IN', 'NG'}.contains(country)) {
      throw const FormatException('Payment recovery scope is invalid.');
    }
    return 'customer.payment.v2.$tenantId.${country.toLowerCase()}.$customerId';
  }

  static const recordKey = 'pending.payments';
  static const maxPending = 1024;
  static final _queues = <String, Future<void>>{};
  final EncryptedRecordStore _records;
  final String tenantId, country, customerId, _namespace;
  final bool Function() _isScopeActive;
  final Future<bool> Function()? _hasLegacy;
  bool _closed = false, _ownedDiscoveryCompleted = false;

  void _check() {
    var active = false;
    try {
      active = !_closed && _isScopeActive();
    } catch (_) {}
    if (!active) {
      throw const ApiAuthenticationFailure(
        code: 'SESSION_CHANGED',
        message: 'Your session changed. Sign in again to continue.',
        correlationId: 'payment-recovery',
      );
    }
  }

  Future<T> _ordered<T>(Future<T> Function() operation) {
    final previous = _queues[_namespace] ?? Future<void>.value();
    final next = previous.then((_) {
      _check();
      return operation();
    });
    final tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _queues[_namespace] = tail;
    unawaited(
      tail.whenComplete(() {
        if (identical(_queues[_namespace], tail)) _queues.remove(_namespace);
      }),
    );
    return next;
  }

  Future<List<String>> _owned() async {
    try {
      return await _readOwned();
    } catch (_) {
      _check();
      throw const PaymentRecoveryUnavailable();
    }
  }

  Future<List<String>> _readOwned() async {
    final result = await _records.get<List<String>>(recordKey, (value) {
      if (value is! Map<String, Object?> ||
          value.length != 5 ||
          value['schema'] != 1 ||
          value['tenant_id'] != tenantId ||
          value['country'] != country ||
          value['customer_id'] != customerId ||
          value['payment_ids'] is! List<Object?>) {
        throw const FormatException(
          'Payment recovery ownership is unavailable.',
        );
      }
      final ids = value['payment_ids']! as List<Object?>;
      if (ids.length > maxPending ||
          ids.any((id) => id is! String || !_uuid.hasMatch(id)) ||
          ids.toSet().length != ids.length) {
        throw const FormatException('Payment recovery references are invalid.');
      }
      return ids.cast<String>().toList();
    }, retainUnreadable: true);
    _check();
    if (result.freshness == CacheFreshness.missing) return [];
    if (result.freshness != CacheFreshness.fresh || result.value == null) {
      throw const PaymentRecoveryUnavailable();
    }
    return result.value!;
  }

  Future<void> _write(List<String> ids) async {
    try {
      await _persist(ids);
    } catch (_) {
      _check();
      throw const PaymentRecoveryUnavailable();
    }
  }

  Future<void> _persist(List<String> ids) async {
    _check();
    final retention = DateTime.utc(9999);
    await _records.put(
      recordKey,
      {
        'schema': 1,
        'tenant_id': tenantId,
        'country': country,
        'customer_id': customerId,
        'payment_ids': ids,
      },
      expiresAt: retention,
      staleUntil: retention,
    );
    _check();
  }

  @override
  Future<String?> read() => _ordered(() async {
    final ids = await _owned();
    if (ids.isNotEmpty) return ids.first;
    if (_ownedDiscoveryCompleted) return null;
    bool legacy;
    try {
      legacy = await _hasLegacy?.call() ?? false;
    } catch (_) {
      _check();
      throw const PaymentRecoveryUnavailable();
    }
    _check();
    // The old record is only an unattributable String. Preserve its encrypted
    // bytes and key in the original isolated namespace; never query that ID as
    // the current user, adopt it, or silently erase uncertain financial hints.
    if (legacy && !_ownedDiscoveryCompleted) {
      throw const PaymentRecoveryQuarantined();
    }
    return null;
  });

  @override
  Future<void> save(String paymentId) {
    _validatePaymentId(paymentId);
    return _ordered(() async {
      final ids = await _owned();
      if (ids.contains(paymentId)) return;
      if (ids.length >= maxPending) {
        // No existing hint is discarded to make room. Backend payment history
        // remains canonical; surface recovery failure for explicit review.
        throw const PaymentRecoveryUnavailable();
      }
      await _write([...ids, paymentId]);
    });
  }

  @override
  Future<void> clearPayment(String paymentId) {
    _validatePaymentId(paymentId);
    return _ordered(() async {
      final ids = await _owned();
      if (!ids.contains(paymentId)) return;
      await _write(ids.where((id) => id != paymentId).toList());
    });
  }

  /// Unqualified clearing could remove another purchase's unknown result.
  /// Production callers must acknowledge the exact backend-confirmed reference.
  @override
  Future<void> clear() async {
    _check();
    throw const PaymentRecoveryUnavailable();
  }

  @override
  Future<void> acknowledgeOwnedDiscovery({
    Set<String> confirmedCodIds = const {},
  }) => _ordered(() async {
    if (confirmedCodIds.isNotEmpty) {
      final ids = await _owned();
      final remaining = ids
          .where((id) => !confirmedCodIds.contains(id))
          .toList();
      if (remaining.length != ids.length) await _write(remaining);
    }
    _ownedDiscoveryCompleted = true;
  });

  @override
  Future<void> invalidateOwnedDiscovery() => _ordered(() async {
    _ownedDiscoveryCompleted = false;
  });

  static const commandRecordKey = 'pending.command';

  Future<PaymentCommandAttempt?> _readCommand() async {
    try {
      final value = await _records.get<PaymentCommandAttempt>(
        commandRecordKey,
        (raw) {
          if (raw is! Map<String, Object?> ||
              raw.length != 5 ||
              raw['schema'] != 1 ||
              raw['tenant_id'] != tenantId ||
              raw['country'] != country ||
              raw['customer_id'] != customerId) {
            throw const FormatException(
              'Payment command ownership is unavailable.',
            );
          }
          return PaymentCommandAttempt.fromJson(raw['attempt']);
        },
        retainUnreadable: true,
      );
      _check();
      if (value.freshness == CacheFreshness.missing) return null;
      if (value.freshness != CacheFreshness.fresh || value.value == null) {
        throw const PaymentRecoveryUnavailable();
      }
      return value.value;
    } catch (_) {
      _check();
      throw const PaymentRecoveryUnavailable();
    }
  }

  @override
  Future<PaymentCommandAttempt?> readCommand() => _ordered(_readCommand);

  @override
  Future<void> saveCommand(PaymentCommandAttempt attempt) => _ordered(() async {
    final old = await _readCommand();
    if (old != null) {
      if (!old.sameAs(attempt)) throw const PaymentCommandConflict();
      return;
    }
    _check();
    try {
      await _records.put(
        commandRecordKey,
        {
          'schema': 1,
          'tenant_id': tenantId,
          'country': country,
          'customer_id': customerId,
          'attempt': attempt.toJson(),
        },
        expiresAt: DateTime.utc(9999),
        staleUntil: DateTime.utc(9999),
      );
      _check();
    } catch (_) {
      _check();
      throw const PaymentRecoveryUnavailable();
    }
  });

  @override
  Future<void> clearCommand(String exactKey) => _ordered(() async {
    final old = await _readCommand();
    if (old == null) return;
    if (old.key != exactKey) throw const PaymentCommandConflict();
    _check();
    await _records.delete(commandRecordKey);
    _check();
  });

  @override
  void close() => _closed = true;
}

void _validatePaymentId(String id) {
  if (!_uuid.hasMatch(id)) {
    throw const FormatException('Payment reference is invalid.');
  }
}

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);
