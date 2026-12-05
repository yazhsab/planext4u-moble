import 'catalog.dart';

const _safeMinor = 9007199254740991;

Map<String, Object?> _object(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const FormatException('Service payment breakdown is invalid.');
  }
  return value;
}

int _integer(Map<String, Object?> value, String key) {
  final number = value[key];
  if (number is! int || number < 0 || number > _safeMinor) {
    throw const FormatException('Service payment amount is invalid.');
  }
  return number;
}

CatalogMoney _money(Map<String, Object?> json, String key) {
  final value = _object(json[key]);
  final amount = _integer(value, 'amount_minor');
  final currency = value['currency'];
  if (!{'INR', 'NGN'}.contains(currency)) {
    throw const FormatException('Service payment currency is invalid.');
  }
  return CatalogMoney(amountMinor: amount, currency: currency! as String);
}

final class ServiceTenderSummary {
  const ServiceTenderSummary({
    required this.gross,
    required this.walletPoints,
    required this.walletApplied,
    required this.cashWalletApplied,
    required this.externalDue,
  });

  factory ServiceTenderSummary.fromJson(Object? value, CatalogMoney gross) {
    final json = _object(value);
    final points = _integer(json, 'wallet_points');
    final wallet = _money(json, 'wallet_applied');
    final cash = _money(json, 'cash_wallet_applied');
    final external = _money(json, 'external_due');
    if (gross.amountMinor <= 0 ||
        gross.amountMinor > _safeMinor ||
        !{'INR', 'NGN'}.contains(gross.currency) ||
        [wallet, cash, external].any((m) => m.currency != gross.currency) ||
        wallet.amountMinor + cash.amountMinor + external.amountMinor !=
            gross.amountMinor ||
        (points == 0) != (wallet.amountMinor == 0) ||
        (points > 0 &&
            (wallet.amountMinor < points ||
                wallet.amountMinor % points != 0))) {
      throw const FormatException(
        'Service payment breakdown does not balance.',
      );
    }
    return ServiceTenderSummary(
      gross: gross,
      walletPoints: points,
      walletApplied: wallet,
      cashWalletApplied: cash,
      externalDue: external,
    );
  }

  final CatalogMoney gross;
  final int walletPoints;
  final CatalogMoney walletApplied;
  final CatalogMoney cashWalletApplied;
  final CatalogMoney externalDue;

  bool sameAmounts(ServiceTenderSummary other) =>
      gross.amountMinor == other.gross.amountMinor &&
      gross.currency == other.gross.currency &&
      walletPoints == other.walletPoints &&
      walletApplied.amountMinor == other.walletApplied.amountMinor &&
      walletApplied.currency == other.walletApplied.currency &&
      cashWalletApplied.amountMinor == other.cashWalletApplied.amountMinor &&
      cashWalletApplied.currency == other.cashWalletApplied.currency &&
      externalDue.amountMinor == other.externalDue.amountMinor &&
      externalDue.currency == other.externalDue.currency;
}

final class ServiceTenderQuote {
  const ServiceTenderQuote({
    required this.fingerprint,
    required this.sourceRevision,
    required this.summary,
    required this.paymentMethod,
    required this.expiresAt,
  });

  factory ServiceTenderQuote.fromJson(Object? value) {
    final json = _object(value);
    final fingerprint = json['fingerprint'];
    final revision = _integer(json, 'source_revision');
    final gross = _money(json, 'gross');
    final summary = ServiceTenderSummary.fromJson(json, gross);
    final method = json['payment_method'];
    final expires = json['expires_at'];
    final time = expires is String ? DateTime.tryParse(expires) : null;
    final expectedMethod = summary.externalDue.amountMinor == 0
        ? 'WALLET'
        : gross.currency == 'INR'
        ? 'RAZORPAY'
        : 'PAYSTACK';
    if (fingerprint is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(fingerprint) ||
        revision < 1 ||
        time == null ||
        method != expectedMethod) {
      throw const FormatException(
        'Service payment review authority is invalid.',
      );
    }
    return ServiceTenderQuote(
      fingerprint: fingerprint,
      sourceRevision: revision,
      summary: summary,
      paymentMethod: method! as String,
      expiresAt: time.toUtc(),
    );
  }

  final String fingerprint;
  final int sourceRevision;
  final ServiceTenderSummary summary;
  final String paymentMethod;
  final DateTime expiresAt;

  bool expiredAt(DateTime now) => !now.toUtc().isBefore(expiresAt);
}

int? parseServiceWalletMinor(String input) {
  final text = input.trim();
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(text)) return null;
  final parts = text.split('.');
  final amount = int.tryParse(
    '${parts[0]}${parts.length == 1 ? '00' : parts[1].padRight(2, '0')}',
  );
  return amount != null && amount <= _safeMinor ? amount : null;
}
