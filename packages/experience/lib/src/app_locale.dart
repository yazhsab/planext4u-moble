import 'package:flutter/widgets.dart';
import 'package:planext4u_core/planext4u_core.dart';

/// These are app-declared UI locales, not a claim that all authored content
/// or every journey has been translated. Account preference never silently
/// replaces an explicit device choice.
const appLocaleLabels = <String, String>{
  'en': 'English',
  'ta': 'தமிழ் — Tamil',
  'hi': 'हिन्दी — Hindi',
  'te': 'తెలుగు — Telugu',
  'kn': 'ಕನ್ನಡ — Kannada',
  'ml': 'മലയാളം — Malayalam',
  'mr': 'मराठी — Marathi',
  'bn': 'বাংলা — Bengali',
  'gu': 'ગુજરાતી — Gujarati',
};

Locale resolveAppLocale({
  String? preferredLanguageCode,
  required Iterable<Locale> deviceLocales,
}) {
  if (preferredLanguageCode != null &&
      isPlanext4uLocaleCode(preferredLanguageCode)) {
    return Locale(preferredLanguageCode);
  }
  for (final locale in deviceLocales) {
    final code = locale.languageCode.toLowerCase();
    if (isPlanext4uLocaleCode(code)) return Locale(code);
  }
  return const Locale(planext4uDefaultLocaleCode);
}

Locale appLocaleListResolution(
  List<Locale>? preferredLocales,
  Iterable<Locale> supportedLocales,
) => resolveAppLocale(deviceLocales: preferredLocales ?? const []);
