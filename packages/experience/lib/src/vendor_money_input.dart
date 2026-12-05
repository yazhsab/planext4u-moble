/// Exact two-decimal input for the supported vendor currencies.
abstract final class VendorMoneyInput {
  static const maximumMinor = 9007199254740991;

  static String currency(String value) {
    final normalized = value.trim().toUpperCase();
    if (!{'INR', 'NGN'}.contains(normalized)) {
      throw const FormatException('Unsupported catalog currency.');
    }
    return normalized;
  }

  static int parse(String input, {bool allowZero = false}) {
    final text = input.trim();
    if (!RegExp(r'^\d{1,14}(\.\d{1,2})?$').hasMatch(text)) {
      throw const FormatException('Enter a price with up to two decimals.');
    }
    final parts = text.split('.');
    final minor =
        BigInt.parse(parts[0]) * BigInt.from(100) +
        (parts.length == 1
            ? BigInt.zero
            : BigInt.parse(parts[1].padRight(2, '0')));
    if (minor < BigInt.from(allowZero ? 0 : 1) ||
        minor > BigInt.from(maximumMinor)) {
      throw const FormatException('Price is outside the supported range.');
    }
    return minor.toInt();
  }

  static String format(int minor) {
    if (minor < 0 || minor > maximumMinor) {
      throw const FormatException('Price is outside the supported range.');
    }
    return '${minor ~/ 100}.${(minor % 100).toString().padLeft(2, '0')}';
  }
}
