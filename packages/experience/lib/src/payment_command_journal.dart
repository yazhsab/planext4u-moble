import 'dart:convert';

/// The original client command, retained until its authenticated response is
/// known. This is a recovery hint and never evidence that money was transferred.
final class PaymentCommandAttempt {
  PaymentCommandAttempt({
    required this.kind,
    required this.key,
    required Map<String, Object?> terms,
  }) : terms = Map.unmodifiable(_canonical(terms)) {
    if (!kinds.contains(kind) ||
        key.isEmpty ||
        key.length > 128 ||
        key.contains(RegExp(r'[\x00-\x20]')) ||
        jsonEncode(this.terms).length > 8192) {
      throw const FormatException('Payment recovery command is invalid.');
    }
  }

  factory PaymentCommandAttempt.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value.length != 3 ||
        value['kind'] is! String ||
        value['key'] is! String ||
        value['terms'] is! Map<String, Object?>) {
      throw const FormatException('Payment recovery command is invalid.');
    }
    return PaymentCommandAttempt(
      kind: value['kind']! as String,
      key: value['key']! as String,
      terms: value['terms']! as Map<String, Object?>,
    );
  }

  static const kinds = {
    'CATALOG_ORDER',
    'POINTS_REFILL',
    'CASH_TOPUP',
    'BOOKING_BALANCE',
  };
  final String kind, key;
  final Map<String, Object?> terms;
  Map<String, Object?> toJson() => {'kind': kind, 'key': key, 'terms': terms};
  bool sameAs(PaymentCommandAttempt other) =>
      kind == other.kind &&
      key == other.key &&
      jsonEncode(terms) == jsonEncode(other.terms);
}

Map<String, Object?> _canonical(Map<String, Object?> value) {
  if (value.length > 24) throw const FormatException('Too many payment terms.');
  final result = <String, Object?>{};
  for (final key in value.keys.toList()..sort()) {
    final item = value[key];
    if (!RegExp(r'^[a-z][a-z0-9_]{0,63}$').hasMatch(key) ||
        !(item == null || item is bool || item is int || item is String) ||
        item is int && (item.abs() > 9007199254740991) ||
        item is String &&
            (item.length > 1024 || item.contains(RegExp(r'[\x00-\x1f]')))) {
      throw const FormatException('Payment recovery terms are invalid.');
    }
    result[key] = item;
  }
  return result;
}

abstract interface class PaymentCommandJournalStore {
  Future<PaymentCommandAttempt?> readCommand();
  Future<void> saveCommand(PaymentCommandAttempt attempt);
  Future<void> clearCommand(String exactKey);
}

final class PaymentCommandConflict implements Exception {
  const PaymentCommandConflict();
}

/// Explicit process-local fallback for legacy constructors and unit fixtures.
/// Authenticated production runtimes supply the scoped encrypted store.
final class MemoryPaymentCommandJournalStore
    implements PaymentCommandJournalStore {
  PaymentCommandAttempt? _current;
  @override
  Future<PaymentCommandAttempt?> readCommand() async => _current;
  @override
  Future<void> saveCommand(PaymentCommandAttempt attempt) async {
    if (_current != null && !_current!.sameAs(attempt)) {
      throw const PaymentCommandConflict();
    }
    _current = attempt;
  }

  @override
  Future<void> clearCommand(String exactKey) async {
    if (_current != null && _current!.key != exactKey) {
      throw const PaymentCommandConflict();
    }
    _current = null;
  }
}
