import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/src/localization.dart';

Map<String, String> controls(Planext4uLocalizations strings) => {
  'app_language': strings.appLanguage,
  'device_language': strings.deviceLanguage,
  'account_language_preference': strings.accountLanguagePreference,
  'use_account_language_in_app': strings.useAccountLanguageInApp,
  'language_scope_message': strings.languageScopeMessage,
  'account_language_scope_message': strings.accountLanguageScopeMessage,
  'language_saved_on_device': strings.languageSavedOnDevice,
  'language_save_failed': strings.languageSaveFailed,
  'check_status': strings.checkStatus,
  'show_data_sections': strings.showDataSections,
  'hide_data_sections': strings.hideDataSections,
  'draft_saved': strings.draftSaved,
  'proposed_budget': strings.proposedBudget,
  'prepare_draft': strings.prepareDraft,
  'save_draft_to_account': strings.saveDraftToAccount,
  'draft_reference': strings.draftReference,
};

void main() {
  const english = Planext4uLocalizations(Locale('en'));
  for (final locale in Planext4uLocalizations.supportedLocales) {
    final code = locale.languageCode;
    test('$code provides complete app-control resources without fallback', () {
      final strings = Planext4uLocalizations(locale);
      expect(Planext4uLocalizations.hasCompleteTranslation(locale), isTrue);
      final translated = controls(strings);
      expect(translated, hasLength(16));
      for (final entry in translated.entries) {
        expect(entry.value.trim(), isNotEmpty, reason: '$code ${entry.key}');
        expect(entry.value, isNot(contains('{')), reason: '$code ${entry.key}');
        if (code != 'en') {
          expect(
            entry.value,
            isNot(controls(english)[entry.key]),
            reason: '$code ${entry.key} unexpectedly uses English',
          );
        }
      }
      expect(strings.prepareDraft, isNot(strings.saveDraftToAccount));
      expect(strings.appLanguage, isNot(strings.accountLanguagePreference));
    });

    test(
      '$code inserts exact progress counts and resolves both placeholders',
      () {
        final strings = Planext4uLocalizations(locale);
        for (final completed in [0, 7, 120]) {
          final text = strings.sectionsComplete(completed, 120);
          expect(text, contains('$completed'));
          expect(text, contains('120'));
          expect(text, isNot(contains('{')));
          expect(text, isNot(contains('}')));
        }
        if (code != 'en') {
          expect(
            strings.sectionsComplete(7, 120),
            isNot(english.sectionsComplete(7, 120)),
          );
        }
        // Existing points rendering remains literal; no amount parsing is added.
        expect(strings.availablePoints(1234567), contains('1234567'));
      },
    );

    test('$code localizes emergency guidance and request controls', () {
      final strings = Planext4uLocalizations(locale);
      final guidance = strings.emergency(EmergencyText.publicGuidance);
      expect(guidance, contains('112'));
      for (final key in [
        EmergencyText.publicGuidance,
        EmergencyText.locationUse,
        EmergencyText.request,
        EmergencyText.requestsUnavailable,
        EmergencyText.unconfirmed,
        EmergencyText.confirmAction,
        EmergencyText.stopSharing,
      ]) {
        final text = strings.emergency(key);
        expect(text, isNotEmpty, reason: '$code $key');
        if (code != 'en') {
          expect(text, isNot(english.emergency(key)), reason: '$code $key');
        }
      }
      expect(
        strings.emergency(EmergencyText.escalation, value: '3'),
        contains('3'),
      );
    });

    test('$code localizes the Rider pickup recovery status and actions', () {
      final strings = Planext4uLocalizations(locale);
      final messages = [
        strings.riderPickupPending,
        strings.riderPickupRecoveryTitle(1),
        strings.riderPickupRecoveryTitle(3),
        strings.riderPickupRecoveryHint,
        strings.retryRiderPickup(1),
        strings.retryRiderPickup(3),
      ];
      expect(messages, everyElement(isNotEmpty));
      expect(messages, everyElement(isNot(contains('{'))));
      expect(messages[2], contains('3'));
      if (code != 'en') {
        final englishMessages = [
          english.riderPickupPending,
          english.riderPickupRecoveryTitle(1),
          english.riderPickupRecoveryTitle(3),
          english.riderPickupRecoveryHint,
          english.retryRiderPickup(1),
          english.retryRiderPickup(3),
        ];
        for (var i = 0; i < messages.length; i++) {
          expect(messages[i], isNot(englishMessages[i]));
        }
      }
    });

    test('$code localizes privacy controls and preserves account values', () {
      final strings = Planext4uLocalizations(locale);
      for (final key in AccountPrivacyText.values) {
        final text = strings.accountPrivacy(key, value: 'reference-123');
        expect(text, isNotEmpty);
        expect(text, isNot(contains('{')));
        if (code != 'en') {
          expect(
            text,
            isNot(english.accountPrivacy(key, value: 'reference-123')),
          );
        }
      }
      for (final key in [
        AccountPrivacyText.accountReference,
        AccountPrivacyText.sessions,
        AccountPrivacyText.consents,
        AccountPrivacyText.generated,
      ]) {
        expect(
          strings.accountPrivacy(key, value: 'reference-123'),
          contains('reference-123'),
        );
      }
    });

    test('$code covers appearance and referral controls without fallback', () {
      final strings = Planext4uLocalizations(locale);
      for (final key in AppearanceText.values) {
        expect(strings.appearance(key), isNotEmpty);
        if (code != 'en') {
          expect(strings.appearance(key), isNot(english.appearance(key)));
        }
      }
      for (final key in WalletReferralText.values) {
        final text = strings.walletReferral(key, value: 'P4U123');
        expect(text, isNotEmpty);
        expect(text, isNot(contains('{')));
        if (code != 'en') {
          expect(text, isNot(english.walletReferral(key, value: 'P4U123')));
        }
      }
      expect(
        strings.walletReferral(WalletReferralText.savedCode, value: 'P4U123'),
        contains('P4U123'),
      );
      expect(
        strings.appearance(AppearanceText.largeTextSize),
        contains('130%'),
      );
      expect(
        strings.appearance(AppearanceText.extraLargeTextSize),
        contains('200%'),
      );
    });

    testWidgets('$code delegates load the selected app-control language', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: Planext4uLocalizations.supportedLocales,
          localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) {
              final strings = Planext4uLocalizations.of(context);
              expect(strings.locale.languageCode, code);
              return Text(strings.appLanguage);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(Planext4uLocalizations(locale).appLanguage),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  test('unknown locales retain English fallback and literal server copy', () {
    const strings = Planext4uLocalizations(Locale('zz'));
    expect(
      Planext4uLocalizations.hasCompleteTranslation(const Locale('zz')),
      false,
    );
    expect(controls(strings), controls(english));
    expect(strings.sectionsComplete(7, 120), english.sectionsComplete(7, 120));
    expect(strings.roleLabel('SERVER_DEFINED_ROLE'), 'SERVER_DEFINED_ROLE');
    expect(
      strings.destinationLabel('server.destination'),
      'server.destination',
    );
    const serverContent = 'Literal server content — ₹1,234.50 / NGN 9,000.00';
    expect(
      strings.homeSectionTitle(
        'server.custom_section',
        fallback: serverContent,
      ),
      serverContent,
    );
  });
}
