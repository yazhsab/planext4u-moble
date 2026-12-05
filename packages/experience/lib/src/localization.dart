import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show MaterialLocalizations, TimeOfDay;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

part 'account_deletion_translations.dart';
part 'account_export_translations.dart';
part 'account_export_dataset_labels.dart';
part 'account_privacy_translations.dart';
part 'account_controls_translations.dart';
part 'registration_reward_translations.dart';
part 'creator_reward_translations.dart';
part 'location_onboarding_translations.dart';
part 'service_booking_payment_translations.dart';
part 'service_location_translations.dart';
part 'catalog_location_translations.dart';
part 'vendor_carrier_translations.dart';
part 'carrier_delivery_translations.dart';
part 'shipment_chat_translations.dart';
part 'emergency_translations.dart';
part 'vendor_promotion_translations.dart';
part 'checkout_delivery_translations.dart';

// These values are wall-clock fields for presentation only. Network commands
// keep the original instant; device timezone changes cannot move an appointment.
DateTime _indiaWallTime(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 5, minutes: 30));

String formatIndiaAppointment(
  BuildContext context,
  DateTime startsAt,
  DateTime endsAt,
) {
  final labels = MaterialLocalizations.of(context);
  final start = _indiaWallTime(startsAt), end = _indiaWallTime(endsAt);
  String time(DateTime value) => labels.formatTimeOfDay(
    TimeOfDay(hour: value.hour, minute: value.minute),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final crossesDate =
      start.year != end.year ||
      start.month != end.month ||
      start.day != end.day;
  return '${labels.formatShortDate(start)} • ${time(start)}–'
      '${crossesDate ? '${labels.formatShortDate(end)} • ' : ''}'
      '${time(end)} IST';
}

String formatIndiaTime(BuildContext context, DateTime instant) {
  final value = _indiaWallTime(instant);
  return '${MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: value.hour, minute: value.minute),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  )} IST';
}

String formatIndiaInstant(BuildContext context, DateTime instant) =>
    '${MaterialLocalizations.of(context).formatFullDate(_indiaWallTime(instant))} · '
    '${formatIndiaTime(context, instant)}';

String formatLocalInstant(
  BuildContext context,
  DateTime instant, {
  bool includeSubseconds = false,
}) {
  final local = instant.toLocal();
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  final offset = local.timeZoneOffset;
  final minutes = offset.inMinutes.abs();
  final utcOffset =
      'UTC${offset.isNegative ? '−' : '+'}${twoDigits(minutes ~/ 60)}:${twoDigits(minutes % 60)}';
  final date = MaterialLocalizations.of(context).formatFullDate(local);
  final micros = local.millisecond * 1000 + local.microsecond;
  final fraction = includeSubseconds && micros != 0
      ? '.${micros.toString().padLeft(6, '0').replaceFirst(RegExp(r'0+$'), '')}'
      : '';
  final time =
      '${twoDigits(local.hour)}:${twoDigits(local.minute)}:${twoDigits(local.second)}$fraction';
  return '$date · $time $utcOffset';
}

final class Planext4uLocalizations {
  const Planext4uLocalizations(this.locale);
  final Locale locale;

  static const supportedLocales = [
    Locale('en'),
    Locale('ta'),
    Locale('hi'),
    Locale('te'),
    Locale('kn'),
    Locale('ml'),
    Locale('mr'),
    Locale('bn'),
    Locale('gu'),
  ];
  static const LocalizationsDelegate<Planext4uLocalizations> delegate =
      _Planext4uLocalizationsDelegate();
  static const localizationsDelegates = <LocalizationsDelegate<Object>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  static Planext4uLocalizations of(BuildContext context) =>
      Localizations.of<Planext4uLocalizations>(
        context,
        Planext4uLocalizations,
      ) ??
      const Planext4uLocalizations(Locale('en'));

  Map<String, String> get _values =>
      _translations[locale.languageCode] ?? _translations['en']!;
  String get updateRequired => _values['update_required']!;
  String get updateRequiredMessage => _values['update_required_message']!;
  String get maintenanceTitle => _values['maintenance_title']!;
  String get maintenanceMessage => _values['maintenance_message']!;
  String get retry => _values['retry']!;
  String get secureCallingUnavailable =>
      const {
        'hi': 'सुरक्षित कॉल अभी उपलब्ध नहीं हैं।',
        'ta': 'பாதுகாப்பான அழைப்புகள் தற்போது கிடைக்கவில்லை.',
        'te': 'సురక్షిత కాల్‌లు ప్రస్తుతం అందుబాటులో లేవు.',
        'kn': 'ಸುರಕ್ಷಿತ ಕರೆಗಳು ಸದ್ಯಕ್ಕೆ ಲಭ್ಯವಿಲ್ಲ.',
        'ml': 'സുരക്ഷിത കോളുകൾ ഇപ്പോൾ ലഭ്യമല്ല.',
        'mr': 'सुरक्षित कॉल सध्या उपलब्ध नाहीत.',
        'bn': 'নিরাপদ কল এখন উপলভ্য নয়।',
        'gu': 'સુરક્ષિત કૉલિંગ અત્યારે ઉપલબ્ધ નથી.',
      }[locale.languageCode] ??
      'Secure calling is unavailable right now.';

  String get locationTitle => _values['location_title']!;
  String get allowLocation => _values['allow_location']!;
  String get chooseManually => _values['choose_manually']!;
  String get homeTitle => _values['home_title']!;
  String get exploreNearby => _values['explore_nearby']!;
  String get shopEssentials => _values['shop_essentials']!;
  String get foodTitle => _values['food_title']!;
  String get homesTitle => _values['homes_title']!;
  String get classifiedsTitle => _values['classifieds_title']!;
  String get emergencyTitle => _values['emergency_title']!;
  String emergency(EmergencyText key, {String value = ''}) {
    final table = _emergencyTranslations[key]!;
    return (table[locale.languageCode] ?? table['en']!).replaceAll(
      '{value}',
      value,
    );
  }

  String emergencyCategory(String category) => emergency(switch (category) {
    'MEDICAL' => EmergencyText.medical,
    'SAFETY' => EmergencyText.safety,
    'FIRE' => EmergencyText.fire,
    'ACCIDENT' => EmergencyText.accident,
    _ => EmergencyText.other,
  });

  String emergencyStatus(String status) => switch (status) {
    'OPEN' => emergency(EmergencyText.open),
    'ASSIGNED' => emergency(EmergencyText.assigned),
    'EN_ROUTE' => emergency(EmergencyText.enRoute),
    'ON_SCENE' => emergency(EmergencyText.onScene),
    'RESOLVED' => emergency(EmergencyText.resolved),
    _ => status,
  };
  String get categories => _values['categories']!;
  String get shopTitle => _values['shop_title']!;
  String get servicesTitle => _values['services_title']!;
  String get featured => _values['featured']!;
  String get offlineData => _values['offline_data']!;
  String get exploreTitle => _values['explore_title']!;
  String get activityTitle => _values['activity_title']!;
  String get profileTitle => _values['profile_title']!;
  String get socioTitle => _values['socio_title']!;
  String get accountTitle => _values['account_title']!;
  String get cartTitle => _values['cart_title']!;
  String get secureCheckout => _values['secure_checkout']!;
  String get deliveryAddress => _values['delivery_address']!;
  String get orderReview => _values['order_review']!;
  String get orders => _values['orders']!;
  String get points => _values['points']!;
  String get walletTitle => _values['wallet_title']!;
  String get walletRewardsTitle => _values['wallet_rewards_title']!;
  String get walletRewardsSummary => _values['wallet_rewards_summary']!;
  String get walletMoneyTitle => _values['wallet_money_title']!;
  String get walletAvailableMoney => _values['wallet_available_money']!;
  String get walletMoneyExplanation => _values['wallet_money_explanation']!;
  String get walletRewardPoints => _values['wallet_reward_points']!;
  String get walletRewardExplanation => _values['wallet_reward_explanation']!;
  String get walletAddMoney => _values['wallet_add_money']!;
  String get walletPendingTopup => _values['wallet_pending_topup']!;
  String get orderTracking => _values['order_tracking']!;
  String get payment => _values['payment']!;
  String get total => _values['total']!;
  String get cashOnDelivery => _values['cash_on_delivery']!;
  String get searchLocal => _values['search_local']!;
  String get allCategories => _values['all_categories']!;
  String get signIn => _values['sign_in']!;
  String get signOut => _values['sign_out']!;
  String get workspace => _values['workspace']!;
  String get appLanguage => _values['app_language']!;
  String get deviceLanguage => _values['device_language']!;
  String get accountLanguagePreference =>
      _values['account_language_preference']!;
  String get useAccountLanguageInApp => _values['use_account_language_in_app']!;
  String get languageScopeMessage => _values['language_scope_message']!;
  String get accountLanguageScopeMessage =>
      _values['account_language_scope_message']!;
  String get languageSavedOnDevice => _values['language_saved_on_device']!;
  String get languageSaveFailed => _values['language_save_failed']!;
  String get checkStatus => _values['check_status']!;
  String get riderPickupPending => _values['rider_pickup_pending']!;
  String riderPickupRecoveryTitle(int count) => count == 1
      ? _values['rider_pickup_recovery_one']!
      : _values['rider_pickup_recovery_many']!.replaceAll('{count}', '$count');
  String get riderPickupRecoveryHint => _values['rider_pickup_recovery_hint']!;
  String retryRiderPickup(int count) => count == 1
      ? _values['rider_pickup_retry_one']!
      : _values['rider_pickup_retry_many']!;
  String get showDataSections => _values['show_data_sections']!;
  String get hideDataSections => _values['hide_data_sections']!;
  String get draftSaved => _values['draft_saved']!;
  String get proposedBudget => _values['proposed_budget']!;
  String get prepareDraft => _values['prepare_draft']!;
  String get saveDraftToAccount => _values['save_draft_to_account']!;
  String get draftReference => _values['draft_reference']!;
  String sectionsComplete(int completed, int total) =>
      _values['sections_complete']!
          .replaceAll('{completed}', '$completed')
          .replaceAll('{total}', '$total');
  String roleLabel(String role) => _values['role_$role'] ?? role;
  String destinationLabel(String destination) =>
      _values['destination_$destination'] ?? destination;
  String homeSectionTitle(String titleKey, {required String fallback}) =>
      switch (titleKey) {
        'home.hero' => _values['home_hero']!,
        'home.trust_benefits' => _values['home_trust_benefits']!,
        'home.categories' => categories,
        'home.featured' => featured,
        'home.recommendations' => _values['home_recommendations']!,
        'home.services' => _values['home_services']!,
        'home.leaderboard' => _values['home_leaderboard']!,
        'home.help' => _values['home_help']!,
        _ => fallback,
      };
  String availablePoints(int points) =>
      _values['available_points']!.replaceAll('{points}', '$points');

  String accountDeletion(AccountDeletionText key, {String time = ''}) {
    final translations = _accountDeletionTranslations[locale.languageCode];
    final text =
        translations?[key] ?? _accountDeletionTranslations['en']![key]!;
    return text.replaceAll('{time}', time);
  }

  String accountExport(AccountExportText key, {String value = ''}) {
    final translations = _accountExportTranslations[key]!;
    final text = translations[locale.languageCode] ?? translations['en']!;
    return text.replaceAll('{value}', value);
  }

  /// The archive keeps its machine-readable ID. The screen displays a name
  /// supplied by the app, including for a dataset from a newer server.
  String accountExportDatasetLabel(String id, {required int sectionNumber}) {
    final labels = _accountExportDatasetLabels[id];
    return labels?[locale.languageCode] ??
        labels?['en'] ??
        accountExport(
          AccountExportText.additionalSection,
          value: '$sectionNumber',
        );
  }

  String accountPrivacy(AccountPrivacyText key, {String value = ''}) {
    final translations = _accountPrivacyTranslations[key]!;
    final text = translations[locale.languageCode] ?? translations['en']!;
    return text.replaceAll('{value}', value);
  }

  String appearance(AppearanceText key) {
    final translations = _appearanceTranslations[key]!;
    return translations[locale.languageCode] ?? translations['en']!;
  }

  String walletReferral(WalletReferralText key, {String value = ''}) {
    final translations = _walletReferralTranslations[key]!;
    final text = translations[locale.languageCode] ?? translations['en']!;
    return text.replaceAll('{value}', value);
  }

  String serviceBookingPayment(
    ServiceBookingPaymentText key, {
    String amount = '',
  }) {
    final translations = _serviceBookingPaymentTranslations[key]!;
    final text = translations[locale.languageCode] ?? translations['en']!;
    return text.replaceAll('{amount}', amount);
  }

  String vendorCarrier(VendorCarrierText key) =>
      (_vendorCarrierTranslations[locale.languageCode] ??
      _vendorCarrierTranslations['en']!)[key]!;

  String carrierDelivery(CarrierDeliveryText key) {
    final labels = _carrierDeliveryTranslations[key]!;
    return labels[locale.languageCode] ?? labels['en']!;
  }

  String shipmentChat(ShipmentChatText key) {
    final labels = _shipmentChatTranslations[key]!;
    return labels[locale.languageCode] ?? labels['en']!;
  }

  String catalogLocation(CatalogLocationText key) =>
      (_catalogLocationTranslations[locale.languageCode] ??
      _catalogLocationTranslations['en']!)[key]!;

  String serviceLocation(ServiceLocationText key) =>
      (_serviceLocationTranslations[locale.languageCode] ??
      _serviceLocationTranslations['en']!)[key]!;

  String vendorPromotion(
    VendorPromotionText key, {
    Map<String, String> values = const {},
  }) {
    final phrases = _vendorPromotionTranslations[key]!;
    final text = phrases[locale.languageCode] ?? phrases['en']!;
    return text.replaceAllMapped(
      _vendorPromotionPlaceholder,
      (match) => values[match[1]] ?? match[0]!,
    );
  }

  String vendorPromotionStatus(String status) =>
      vendorPromotion(switch (status) {
        'DRAFT' => VendorPromotionText.draft,
        'PENDING_REVIEW' => VendorPromotionText.pendingReview,
        'REVIEW_APPROVED' => VendorPromotionText.reviewApproved,
        'REVIEW_REJECTED' => VendorPromotionText.reviewDeclined,
        _ => VendorPromotionText.statusUnavailable,
      });

  String registrationReward(
    RegistrationRewardText key, {
    Map<String, String> values = const {},
  }) =>
      (_registrationRewardTranslations[locale.languageCode] ??
              _registrationRewardTranslations['en']!)[key]!
          .replaceAllMapped(
            _vendorPromotionPlaceholder,
            (match) => values[match[1]] ?? match[0]!,
          );

  String locationOnboarding(LocationOnboardingText key) =>
      _locationOnboardingTranslations[key]?[locale.languageCode] ??
      _locationOnboardingTranslations[key]!['en']!;

  String creatorReward(
    CreatorRewardText key, {
    Map<String, String> values = const {},
  }) =>
      (_creatorRewardTranslations[locale.languageCode] ??
              _creatorRewardTranslations['en']!)[key]!
          .replaceAllMapped(
            _vendorPromotionPlaceholder,
            (match) => values[match[1]] ?? match[0]!,
          );

  String vendorPromotionReviewReason(String reason) =>
      vendorPromotion(switch (reason) {
        'PLANNING_APPROVED' => VendorPromotionText.approvedOnly,
        'NEEDS_CHANGES' => VendorPromotionText.needsChanges,
        'POLICY_CONCERN' => VendorPromotionText.policyConcern,
        'INELIGIBLE_TERMS' => VendorPromotionText.ineligibleTerms,
        _ => VendorPromotionText.reviewCompleted,
      });

  String checkoutDelivery(CheckoutDeliveryText key, {String value = ''}) =>
      (_checkoutDeliveryTranslations[locale.languageCode]?[key] ??
              _checkoutDeliveryTranslations['en']![key]!)
          .replaceAll('{value}', value);

  @visibleForTesting
  static bool hasCompleteTranslation(Locale locale) {
    final english = _translations['en']!.keys.toSet();
    final translated = _translations[locale.languageCode];
    final deletion = _accountDeletionTranslations[locale.languageCode];
    return translated != null &&
        translated.keys.toSet().containsAll(english) &&
        deletion != null &&
        AccountDeletionText.values.every(
          (key) => deletion[key]?.isNotEmpty == true,
        ) &&
        AccountExportText.values.every((key) {
          final phrases = _accountExportTranslations[key];
          final translation = phrases?[locale.languageCode];
          return translation != null &&
              translation.isNotEmpty &&
              translation.contains('{value}') ==
                  phrases!['en']!.contains('{value}');
        }) &&
        _accountExportDatasetLabels.values.every(
          (labels) => labels[locale.languageCode]?.trim().isNotEmpty == true,
        ) &&
        ShipmentChatText.values.every(
          (key) =>
              _shipmentChatTranslations[key]?[locale.languageCode]
                  ?.isNotEmpty ==
              true,
        ) &&
        AccountPrivacyText.values.every((key) {
          final phrases = _accountPrivacyTranslations[key];
          final translation = phrases?[locale.languageCode];
          return translation != null &&
              translation.isNotEmpty &&
              translation.contains('{value}') ==
                  phrases!['en']!.contains('{value}');
        }) &&
        AppearanceText.values.every(
          (key) =>
              _appearanceTranslations[key]?[locale.languageCode]?.isNotEmpty ==
              true,
        ) &&
        WalletReferralText.values.every((key) {
          final phrases = _walletReferralTranslations[key];
          final translation = phrases?[locale.languageCode];
          return translation != null &&
              translation.isNotEmpty &&
              translation.contains('{value}') ==
                  phrases!['en']!.contains('{value}');
        }) &&
        RegistrationRewardText.values.every((key) {
          final text =
              _registrationRewardTranslations[locale.languageCode]?[key];
          final english = _registrationRewardTranslations['en']?[key];
          return text != null &&
              text.isNotEmpty &&
              english != null &&
              setEquals(
                _vendorPromotionArguments(text),
                _vendorPromotionArguments(english),
              );
        }) &&
        CreatorRewardText.values.every((key) {
          final text = _creatorRewardTranslations[locale.languageCode]?[key];
          final english = _creatorRewardTranslations['en']?[key];
          return text != null &&
              text.isNotEmpty &&
              english != null &&
              setEquals(
                _vendorPromotionArguments(text),
                _vendorPromotionArguments(english),
              );
        }) &&
        LocationOnboardingText.values.every(
          (key) =>
              _locationOnboardingTranslations[key]?[locale.languageCode]
                  ?.isNotEmpty ==
              true,
        ) &&
        CatalogLocationText.values.every(
          (key) =>
              _catalogLocationTranslations[locale.languageCode]?[key]
                  ?.isNotEmpty ==
              true,
        ) &&
        ServiceLocationText.values.every(
          (key) =>
              _serviceLocationTranslations[locale.languageCode]?[key]
                  ?.isNotEmpty ==
              true,
        ) &&
        VendorCarrierText.values.every(
          (key) =>
              _vendorCarrierTranslations[locale.languageCode]?[key]
                  ?.isNotEmpty ==
              true,
        ) &&
        CarrierDeliveryText.values.every(
          (key) =>
              _carrierDeliveryTranslations[key]?[locale.languageCode]
                  ?.isNotEmpty ==
              true,
        ) &&
        CheckoutDeliveryText.values.every((key) {
          final text = _checkoutDeliveryTranslations[locale.languageCode]?[key];
          final english = _checkoutDeliveryTranslations['en']![key]!;
          return text != null &&
              text.isNotEmpty &&
              setEquals(
                _vendorPromotionArguments(text),
                _vendorPromotionArguments(english),
              );
        }) &&
        VendorPromotionText.values.every((key) {
          final phrases = _vendorPromotionTranslations[key];
          final text = phrases?[locale.languageCode];
          return text != null &&
              text.isNotEmpty &&
              setEquals(
                _vendorPromotionArguments(text),
                _vendorPromotionArguments(phrases!['en']!),
              );
        });
  }
}

final _vendorPromotionPlaceholder = RegExp(r'\{([a-z]+)\}');

Set<String> _vendorPromotionArguments(String text) =>
    _vendorPromotionPlaceholder
        .allMatches(text)
        .map((match) => match[1]!)
        .toSet();

final class _Planext4uLocalizationsDelegate
    extends LocalizationsDelegate<Planext4uLocalizations> {
  const _Planext4uLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => Planext4uLocalizations.supportedLocales
      .any((value) => value.languageCode == locale.languageCode);
  @override
  Future<Planext4uLocalizations> load(Locale locale) =>
      SynchronousFuture(Planext4uLocalizations(locale));
  @override
  bool shouldReload(_Planext4uLocalizationsDelegate old) => false;
}

const _translations = <String, Map<String, String>>{
  'en': {
    'update_required': 'Update required',
    'update_required_message':
        'Install the latest Planext4u version to continue safely.',
    'maintenance_title': 'We’ll be back shortly',
    'maintenance_message': 'Planext4u is undergoing scheduled maintenance.',
    'retry': 'Try again',
    'location_title': 'Find services near you',
    'allow_location': 'Use my location',
    'choose_manually': 'Choose location manually',
    'explore_nearby': 'Explore nearby',
    'shop_essentials': 'Groceries and daily essentials',
    'food_title': 'Food',
    'homes_title': 'Homes',
    'classifieds_title': 'Classifieds',
    'emergency_title': 'Emergency',
    'home_title': 'Home',
    'shop_title': 'Shop',
    'services_title': 'Services',
    'categories': 'Categories',
    'featured': 'Featured near you',
    'offline_data': 'Showing saved information',
    'explore_title': 'Explore',
    'activity_title': 'Activity',
    'profile_title': 'Profile',
    'socio_title': 'Socio',
    'account_title': 'Account',
    'cart_title': 'Cart',
    'secure_checkout': 'Secure checkout',
    'delivery_address': 'Delivery address',
    'order_review': 'Order review',
    'orders': 'Orders',
    'points': 'Points',
    'wallet_title': 'Wallet',
    'wallet_rewards_title': 'Wallet and rewards',
    'wallet_rewards_summary': 'Money balance, points and referrals',
    'wallet_money_title': 'Money',
    'wallet_available_money': 'Available to spend',
    'wallet_money_explanation':
        'Added money and purchase refunds. Reward points are separate.',
    'wallet_reward_points': 'Reward points',
    'wallet_reward_explanation':
        'Earn through purchases, referrals and eligible rewards.',
    'wallet_add_money': 'Add money',
    'wallet_pending_topup': 'View pending top-up',
    'order_tracking': 'Order tracking',
    'payment': 'Payment',
    'total': 'Total',
    'cash_on_delivery': 'Cash on delivery',
    'available_points': 'Available: {points} points',
    'search_local': 'Search local products and services',
    'all_categories': 'All categories',
    'sign_in': 'Sign in',
    'sign_out': 'Sign out',
    'workspace': 'Workspace',
    'role_customer': 'Customer',
    'role_vendor': 'Vendor',
    'role_rider': 'Rider',
    'destination_overview': 'Overview',
    'destination_catalog': 'Catalog',
    'destination_bookings': 'Bookings',
    'destination_promotions': 'Promotions',
    'destination_earnings': 'Earnings',
    'destination_duty': 'Duty',
    'rider_pickup_pending': 'Pickup confirmation pending for this task',
    'rider_pickup_recovery_one': 'Pickup awaiting confirmation',
    'rider_pickup_recovery_many': '{count} pickups awaiting confirmation',
    'rider_pickup_recovery_hint': 'Reconnect to confirm saved pickups.',
    'rider_pickup_retry_one': 'Retry pickup',
    'rider_pickup_retry_many': 'Retry pickups',
    'destination_assignments': 'Tasks',
    'destination_emergency': 'Emergency',
    'destination_profile': 'Profile',
    'destination_orders': 'Orders',
    'home_hero': 'Smart shopping, everyday',
    'home_trust_benefits': 'Why Planext4u',
    'home_recommendations': 'Recommended for you',
    'home_leaderboard': 'Top local sellers',
    'home_help': 'Quick help',
    'home_services': 'Popular services',
    'app_language': 'App language',
    'device_language': 'Device language',
    'account_language_preference': 'Account language preference',
    'use_account_language_in_app': 'Use account language in app',
    'language_scope_message':
        'Applies to navigation and selected screens. Other content may use a different language.',
    'account_language_scope_message':
        'This is your saved account preference. The app language is chosen separately on this device.',
    'language_saved_on_device': 'App language saved on this device.',
    'language_save_failed': 'Language could not be saved. Try again.',
    'check_status': 'Check status',
    'show_data_sections': 'Show data sections',
    'hide_data_sections': 'Hide data sections',
    'sections_complete': 'Sections complete: {completed} of {total}',
    'draft_saved': 'Draft saved',
    'proposed_budget': 'Proposed budget',
    'prepare_draft': 'Prepare draft',
    'save_draft_to_account': 'Save draft to account',
    'draft_reference': 'Draft reference',
  },
  'ta': {
    'update_required': 'புதுப்பிப்பு தேவை',
    'update_required_message':
        'பாதுகாப்பாகத் தொடர Planext4u-வின் புதிய பதிப்பை நிறுவவும்.',
    'maintenance_title': 'விரைவில் மீண்டும் வருகிறோம்',
    'maintenance_message': 'Planext4u திட்டமிட்ட பராமரிப்பில் உள்ளது.',
    'retry': 'மீண்டும் முயற்சி',
    'location_title': 'அருகிலுள்ள சேவைகளைக் கண்டறியுங்கள்',
    'allow_location': 'என் இருப்பிடத்தைப் பயன்படுத்து',
    'choose_manually': 'இருப்பிடத்தைத் தேர்ந்தெடு',
    'explore_nearby': 'அருகில் உள்ளவற்றைக் கண்டறியுங்கள்',
    'shop_essentials': 'மளிகை மற்றும் அன்றாடப் பொருட்கள்',
    'food_title': 'உணவு',
    'homes_title': 'வீடுகள்',
    'classifieds_title': 'விளம்பரங்கள்',
    'emergency_title': 'அவசர உதவி',
    'home_title': 'முகப்பு',
    'shop_title': 'கடை',
    'services_title': 'சேவைகள்',
    'categories': 'வகைகள்',
    'featured': 'உங்களுக்கு அருகிலுள்ள சிறப்புகள்',
    'offline_data': 'சேமித்த தகவல் காட்டப்படுகிறது',
    'explore_title': 'தேடுங்கள்',
    'activity_title': 'செயல்பாடு',
    'profile_title': 'சுயவிவரம்',
    'socio_title': 'சொசியோ',
    'account_title': 'கணக்கு',
    'cart_title': 'கார்ட்',
    'secure_checkout': 'பாதுகாப்பான செக்அவுட்',
    'delivery_address': 'டெலிவரி முகவரி',
    'order_review': 'ஆர்டர் மதிப்பாய்வு',
    'orders': 'ஆர்டர்கள்',
    'points': 'புள்ளிகள்',
    'wallet_title': 'வாலட்',
    'wallet_rewards_title': 'வாலட் மற்றும் வெகுமதிகள்',
    'wallet_rewards_summary': 'பண இருப்பு, புள்ளிகள் மற்றும் பரிந்துரைகள்',
    'wallet_money_title': 'பணம்',
    'wallet_available_money': 'செலவிடக்கூடிய தொகை',
    'wallet_money_explanation':
        'நீங்கள் சேர்த்த பணமும் வாங்குதலுக்குத் திரும்பப்பெற்ற பணமும் இங்கு காட்டப்படும். வெகுமதிப் புள்ளிகள் தனியாக இருக்கும்.',
    'wallet_reward_points': 'வெகுமதிப் புள்ளிகள்',
    'wallet_reward_explanation':
        'வாங்குதல்கள், பரிந்துரைகள் மற்றும் தகுதியான வெகுமதிகள் மூலம் புள்ளிகளைப் பெறுங்கள்.',
    'wallet_add_money': 'பணம் சேர்க்க',
    'wallet_pending_topup': 'நிலுவையிலுள்ள பணச் சேர்ப்பைப் பார்க்க',
    'order_tracking': 'ஆர்டர் கண்காணிப்பு',
    'payment': 'கட்டணம்',
    'total': 'மொத்தம்',
    'cash_on_delivery': 'டெலிவரியின் போது பணம்',
    'available_points': 'கிடைக்கும்: {points} புள்ளிகள்',
    'search_local': 'உள்ளூர் பொருட்கள் மற்றும் சேவைகளைத் தேடுங்கள்',
    'all_categories': 'அனைத்து வகைகள்',
    'sign_in': 'உள்நுழையவும்',
    'sign_out': 'வெளியேறு',
    'workspace': 'பணியிடம்',
    'role_customer': 'வாடிக்கையாளர்',
    'role_vendor': 'விற்பனையாளர்',
    'role_rider': 'டெலிவரி கூட்டாளர்',
    'destination_overview': 'மேலோட்டம்',
    'destination_catalog': 'பட்டியல்',
    'destination_bookings': 'முன்பதிவுகள்',
    'destination_promotions': 'சலுகைகள்',
    'destination_earnings': 'வருமானம்',
    'destination_duty': 'பணி',
    'rider_pickup_pending':
        'இந்தப் பணியில் பொருளைப் பெற்றதை உறுதிப்படுத்த வேண்டும்',
    'rider_pickup_recovery_one': 'பொருளைப் பெற்றதை உறுதிப்படுத்த வேண்டும்',
    'rider_pickup_recovery_many':
        '{count} பணிகளில் பொருளைப் பெற்றதை உறுதிப்படுத்த வேண்டும்',
    'rider_pickup_recovery_hint':
        'சேமித்த பொருள் பெறுதல் பதிவுகளை உறுதிப்படுத்த இணையத்துடன் மீண்டும் இணையுங்கள்.',
    'rider_pickup_retry_one':
        'பொருள் பெறுதலை உறுதிப்படுத்த மீண்டும் முயலுங்கள்',
    'rider_pickup_retry_many':
        'பொருள் பெறுதல் பதிவுகளை உறுதிப்படுத்த மீண்டும் முயலுங்கள்',
    'destination_assignments': 'பணிகள்',
    'destination_emergency': 'அவசரம்',
    'destination_profile': 'சுயவிவரம்',
    'destination_orders': 'ஆர்டர்கள்',
    'home_hero': 'புத்திசாலியான ஷாப்பிங், தினமும்',
    'home_trust_benefits': 'ஏன் Planext4u',
    'home_recommendations': 'உங்களுக்கான பரிந்துரைகள்',
    'home_leaderboard': 'சிறந்த உள்ளூர் விற்பனையாளர்கள்',
    'home_help': 'விரைவு உதவி',
    'home_services': 'பிரபலமான சேவைகள்',
    'app_language': 'செயலி மொழி',
    'device_language': 'சாதனத்தின் மொழி',
    'account_language_preference': 'கணக்கின் மொழி விருப்பம்',
    'use_account_language_in_app': 'கணக்கின் மொழியைச் செயலியில் பயன்படுத்து',
    'language_scope_message':
        'வழிசெலுத்தல் மற்றும் சில திரைகளுக்கு இந்த மொழி பொருந்தும். பிற உள்ளடக்கம் வேறொரு மொழியில் இருக்கலாம்.',
    'account_language_scope_message':
        'இது உங்கள் கணக்கில் சேமித்த மொழி விருப்பம். இந்தச் சாதனத்தில் செயலியின் மொழியைத் தனியாகத் தேர்ந்தெடுக்கலாம்.',
    'language_saved_on_device':
        'இந்தச் சாதனத்தில் செயலியின் மொழி சேமிக்கப்பட்டது.',
    'language_save_failed':
        'மொழியைச் சேமிக்க முடியவில்லை. மீண்டும் முயற்சிக்கவும்.',
    'check_status': 'நிலையைப் பார்',
    'show_data_sections': 'தரவுப் பகுதிகளைக் காட்டு',
    'hide_data_sections': 'தரவுப் பகுதிகளை மறை',
    'sections_complete': 'முடிந்த பகுதிகள்: {total}-இல் {completed}',
    'draft_saved': 'வரைவு சேமிக்கப்பட்டது',
    'proposed_budget': 'முன்மொழிந்த செலவுத்திட்டம்',
    'prepare_draft': 'வரைவைத் தயார் செய்',
    'save_draft_to_account': 'வரைவைக் கணக்கில் சேமி',
    'draft_reference': 'வரைவு குறிப்பு எண்',
  },
  'hi': {
    'update_required': 'अपडेट आवश्यक है',
    'update_required_message':
        'सुरक्षित रूप से जारी रखने के लिए Planext4u का नवीनतम संस्करण इंस्टॉल करें।',
    'maintenance_title': 'हम शीघ्र वापस आएँगे',
    'maintenance_message': 'Planext4u पर निर्धारित रखरखाव चल रहा है।',
    'retry': 'फिर से प्रयास करें',
    'location_title': 'अपने पास की सेवाएँ खोजें',
    'allow_location': 'मेरे स्थान का उपयोग करें',
    'choose_manually': 'स्थान स्वयं चुनें',
    'explore_nearby': 'आस-पास खोजें',
    'shop_essentials': 'किराना और रोज़मर्रा का सामान',
    'food_title': 'खाना',
    'homes_title': 'घर',
    'classifieds_title': 'वर्गीकृत विज्ञापन',
    'emergency_title': 'आपातकालीन मदद',
    'home_title': 'होम',
    'shop_title': 'खरीदारी',
    'services_title': 'सेवाएँ',
    'categories': 'श्रेणियाँ',
    'featured': 'आपके पास चुनिंदा विकल्प',
    'offline_data': 'सहेजी गई जानकारी दिखाई जा रही है',
    'explore_title': 'खोजें',
    'activity_title': 'गतिविधि',
    'profile_title': 'प्रोफ़ाइल',
    'socio_title': 'सोशियो',
    'account_title': 'खाता',
    'cart_title': 'कार्ट',
    'secure_checkout': 'सुरक्षित चेकआउट',
    'delivery_address': 'डिलीवरी का पता',
    'order_review': 'ऑर्डर की समीक्षा',
    'orders': 'ऑर्डर',
    'points': 'पॉइंट्स',
    'wallet_title': 'वॉलेट',
    'wallet_rewards_title': 'वॉलेट और रिवॉर्ड',
    'wallet_rewards_summary': 'शेष राशि, पॉइंट्स और रेफ़रल',
    'wallet_money_title': 'पैसे',
    'wallet_available_money': 'खर्च के लिए उपलब्ध',
    'wallet_money_explanation':
        'जोड़े गए पैसे और खरीदारी के रिफ़ंड यहाँ दिखते हैं। रिवॉर्ड पॉइंट्स अलग हैं।',
    'wallet_reward_points': 'रिवॉर्ड पॉइंट्स',
    'wallet_reward_explanation':
        'खरीदारी, रेफ़रल और पात्र रिवॉर्ड से पॉइंट्स कमाएँ।',
    'wallet_add_money': 'पैसे जोड़ें',
    'wallet_pending_topup': 'लंबित टॉप-अप देखें',
    'order_tracking': 'ऑर्डर ट्रैकिंग',
    'payment': 'भुगतान',
    'total': 'कुल',
    'cash_on_delivery': 'डिलीवरी पर नकद',
    'available_points': 'उपलब्ध: {points} पॉइंट्स',
    'search_local': 'स्थानीय उत्पाद और सेवाएँ खोजें',
    'all_categories': 'सभी श्रेणियाँ',
    'sign_in': 'साइन इन करें',
    'sign_out': 'साइन आउट',
    'workspace': 'कार्यस्थान',
    'role_customer': 'ग्राहक',
    'role_vendor': 'विक्रेता',
    'role_rider': 'डिलीवरी सहयोगी',
    'destination_overview': 'अवलोकन',
    'destination_catalog': 'कैटलॉग',
    'destination_bookings': 'बुकिंग',
    'destination_promotions': 'प्रचार',
    'destination_earnings': 'कमाई',
    'destination_duty': 'ड्यूटी',
    'rider_pickup_pending': 'इस काम के लिए सामान लेने की पुष्टि बाकी है',
    'rider_pickup_recovery_one': 'सामान लेने की पुष्टि बाकी है',
    'rider_pickup_recovery_many': '{count} पिकअप की पुष्टि बाकी है',
    'rider_pickup_recovery_hint':
        'सेव किए गए पिकअप की पुष्टि करने के लिए फिर से कनेक्ट करें।',
    'rider_pickup_retry_one': 'पिकअप की पुष्टि फिर से आज़माएँ',
    'rider_pickup_retry_many': 'पिकअप की पुष्टि फिर से आज़माएँ',
    'destination_assignments': 'कार्य',
    'destination_emergency': 'आपातकाल',
    'destination_profile': 'प्रोफ़ाइल',
    'destination_orders': 'ऑर्डर',
    'home_hero': 'स्मार्ट खरीदारी, हर दिन',
    'home_trust_benefits': 'Planext4u क्यों',
    'home_recommendations': 'आपके लिए सुझाव',
    'home_leaderboard': 'शीर्ष स्थानीय विक्रेता',
    'home_help': 'त्वरित सहायता',
    'home_services': 'लोकप्रिय सेवाएँ',
    'app_language': 'ऐप की भाषा',
    'device_language': 'डिवाइस की भाषा',
    'account_language_preference': 'खाते की पसंदीदा भाषा',
    'use_account_language_in_app': 'ऐप में खाते की भाषा इस्तेमाल करें',
    'language_scope_message':
        'यह भाषा नेविगेशन और कुछ स्क्रीन पर लागू होती है। बाकी सामग्री किसी दूसरी भाषा में हो सकती है।',
    'account_language_scope_message':
        'यह आपके खाते में सहेजी गई पसंद है। इस डिवाइस पर ऐप की भाषा अलग से चुनी जाती है।',
    'language_saved_on_device': 'इस डिवाइस पर ऐप की भाषा सहेज दी गई है।',
    'language_save_failed': 'भाषा सहेजी नहीं जा सकी। फिर से कोशिश करें।',
    'check_status': 'स्थिति देखें',
    'show_data_sections': 'डेटा अनुभाग दिखाएँ',
    'hide_data_sections': 'डेटा अनुभाग छिपाएँ',
    'sections_complete': 'पूरे हुए अनुभाग: {total} में से {completed}',
    'draft_saved': 'ड्राफ़्ट सहेजा गया',
    'proposed_budget': 'प्रस्तावित बजट',
    'prepare_draft': 'ड्राफ़्ट तैयार करें',
    'save_draft_to_account': 'खाते में ड्राफ़्ट सहेजें',
    'draft_reference': 'ड्राफ़्ट संदर्भ',
  },
  'te': {
    'update_required': 'అప్‌డేట్ అవసరం',
    'update_required_message':
        'సురక్షితంగా కొనసాగడానికి తాజా Planext4u సంస్కరణను ఇన్‌స్టాల్ చేయండి.',
    'maintenance_title': 'త్వరలో తిరిగి వస్తాము',
    'maintenance_message': 'Planext4u నిర్దేశిత నిర్వహణలో ఉంది.',
    'retry': 'మళ్లీ ప్రయత్నించండి',
    'location_title': 'మీ సమీపంలోని సేవలను కనుగొనండి',
    'allow_location': 'నా స్థానాన్ని ఉపయోగించండి',
    'choose_manually': 'స్థానాన్ని స్వయంగా ఎంచుకోండి',
    'explore_nearby': 'సమీపంలో అన్వేషించండి',
    'shop_essentials': 'కిరాణా మరియు రోజువారీ సరుకులు',
    'food_title': 'ఆహారం',
    'homes_title': 'ఇళ్లు',
    'classifieds_title': 'క్లాసిఫైడ్స్',
    'emergency_title': 'అత్యవసర సహాయం',
    'home_title': 'హోమ్',
    'shop_title': 'షాప్',
    'services_title': 'సేవలు',
    'categories': 'వర్గాలు',
    'featured': 'మీ సమీపంలోని ప్రత్యేక ఎంపికలు',
    'offline_data': 'సేవ్ చేసిన సమాచారం చూపబడుతోంది',
    'explore_title': 'అన్వేషించండి',
    'activity_title': 'కార్యాచరణ',
    'profile_title': 'ప్రొఫైల్',
    'socio_title': 'సోషియో',
    'account_title': 'ఖాతా',
    'cart_title': 'కార్ట్',
    'secure_checkout': 'సురక్షిత చెక్అవుట్',
    'delivery_address': 'డెలివరీ చిరునామా',
    'order_review': 'ఆర్డర్ సమీక్ష',
    'orders': 'ఆర్డర్లు',
    'points': 'పాయింట్లు',
    'wallet_title': 'వాలెట్',
    'wallet_rewards_title': 'వాలెట్ మరియు రివార్డులు',
    'wallet_rewards_summary': 'నగదు నిల్వ, పాయింట్లు మరియు రిఫరల్స్',
    'wallet_money_title': 'డబ్బు',
    'wallet_available_money': 'ఖర్చు చేయడానికి అందుబాటులో',
    'wallet_money_explanation':
        'మీరు జోడించిన డబ్బు, కొనుగోళ్ల రీఫండ్‌లు ఇక్కడ కనిపిస్తాయి. రివార్డ్ పాయింట్లు వేరు.',
    'wallet_reward_points': 'రివార్డ్ పాయింట్లు',
    'wallet_reward_explanation':
        'కొనుగోళ్లు, రిఫరల్స్ మరియు అర్హమైన రివార్డుల ద్వారా పాయింట్లు సంపాదించండి.',
    'wallet_add_money': 'డబ్బు జోడించండి',
    'wallet_pending_topup': 'పెండింగ్ టాప్-అప్ చూడండి',
    'order_tracking': 'ఆర్డర్ ట్రాకింగ్',
    'payment': 'చెల్లింపు',
    'total': 'మొత్తం',
    'cash_on_delivery': 'డెలివరీ సమయంలో నగదు',
    'available_points': 'అందుబాటులో: {points} పాయింట్లు',
    'search_local': 'స్థానిక ఉత్పత్తులు మరియు సేవలను వెతకండి',
    'all_categories': 'అన్ని వర్గాలు',
    'sign_in': 'సైన్ ఇన్ చేయండి',
    'sign_out': 'సైన్ అవుట్',
    'workspace': 'పని ప్రదేశం',
    'role_customer': 'వినియోగదారు',
    'role_vendor': 'విక్రేత',
    'role_rider': 'డెలివరీ భాగస్వామి',
    'destination_overview': 'అవలోకనం',
    'destination_catalog': 'కేటలాగ్',
    'destination_bookings': 'బుకింగ్‌లు',
    'destination_promotions': 'ప్రమోషన్‌లు',
    'destination_earnings': 'ఆదాయం',
    'destination_duty': 'డ్యూటీ',
    'rider_pickup_pending': 'ఈ పనికి పికప్ నిర్ధారణ పెండింగ్‌లో ఉంది',
    'rider_pickup_recovery_one': 'పికప్ నిర్ధారణ పెండింగ్‌లో ఉంది',
    'rider_pickup_recovery_many': '{count} పికప్‌ల నిర్ధారణ పెండింగ్‌లో ఉంది',
    'rider_pickup_recovery_hint':
        'సేవ్ చేసిన పికప్‌లను నిర్ధారించడానికి మళ్లీ కనెక్ట్ అవ్వండి.',
    'rider_pickup_retry_one': 'పికప్ నిర్ధారణకు మళ్లీ ప్రయత్నించండి',
    'rider_pickup_retry_many': 'పికప్‌ల నిర్ధారణకు మళ్లీ ప్రయత్నించండి',
    'destination_assignments': 'పనులు',
    'destination_emergency': 'అత్యవసరం',
    'destination_profile': 'ప్రొఫైల్',
    'destination_orders': 'ఆర్డర్లు',
    'home_hero': 'స్మార్ట్ షాపింగ్, ప్రతిరోజూ',
    'home_trust_benefits': 'Planext4u ఎందుకు',
    'home_recommendations': 'మీ కోసం సిఫార్సులు',
    'home_leaderboard': 'అగ్ర స్థానిక విక్రేతలు',
    'home_help': 'త్వరిత సహాయం',
    'home_services': 'ప్రసిద్ధ సేవలు',
    'app_language': 'యాప్ భాష',
    'device_language': 'పరికరం భాష',
    'account_language_preference': 'ఖాతా భాష ప్రాధాన్యత',
    'use_account_language_in_app': 'యాప్‌లో ఖాతా భాషను ఉపయోగించండి',
    'language_scope_message':
        'ఈ భాష నావిగేషన్‌కు, కొన్ని స్క్రీన్‌లకు వర్తిస్తుంది. ఇతర కంటెంట్ వేరే భాషలో ఉండవచ్చు.',
    'account_language_scope_message':
        'ఇది మీ ఖాతాలో సేవ్ చేసిన భాష ప్రాధాన్యత. ఈ పరికరంలో యాప్ భాషను విడిగా ఎంచుకోవచ్చు.',
    'language_saved_on_device': 'ఈ పరికరంలో యాప్ భాష సేవ్ అయింది.',
    'language_save_failed': 'భాషను సేవ్ చేయలేకపోయాం. మళ్లీ ప్రయత్నించండి.',
    'check_status': 'స్థితి చూడండి',
    'show_data_sections': 'డేటా విభాగాలను చూపించండి',
    'hide_data_sections': 'డేటా విభాగాలను దాచండి',
    'sections_complete': 'పూర్తయిన విభాగాలు: {total}లో {completed}',
    'draft_saved': 'ముసాయిదా సేవ్ అయింది',
    'proposed_budget': 'ప్రతిపాదిత బడ్జెట్',
    'prepare_draft': 'ముసాయిదా సిద్ధం చేయండి',
    'save_draft_to_account': 'ఖాతాలో ముసాయిదాను సేవ్ చేయండి',
    'draft_reference': 'ముసాయిదా సూచన',
  },
  'kn': {
    'update_required': 'ನವೀಕರಣ ಅಗತ್ಯವಿದೆ',
    'update_required_message':
        'ಸುರಕ್ಷಿತವಾಗಿ ಮುಂದುವರಿಯಲು ಇತ್ತೀಚಿನ Planext4u ಆವೃತ್ತಿಯನ್ನು ಸ್ಥಾಪಿಸಿ.',
    'maintenance_title': 'ಶೀಘ್ರದಲ್ಲೇ ಮರಳುತ್ತೇವೆ',
    'maintenance_message': 'Planext4u ನಿಗದಿತ ನಿರ್ವಹಣೆಯಲ್ಲಿದೆ.',
    'retry': 'ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ',
    'location_title': 'ನಿಮ್ಮ ಹತ್ತಿರದ ಸೇವೆಗಳನ್ನು ಹುಡುಕಿ',
    'allow_location': 'ನನ್ನ ಸ್ಥಳವನ್ನು ಬಳಸಿ',
    'choose_manually': 'ಸ್ಥಳವನ್ನು ಕೈಯಾರೆ ಆಯ್ಕೆಮಾಡಿ',
    'explore_nearby': 'ಹತ್ತಿರದಲ್ಲಿರುವುದನ್ನು ಹುಡುಕಿ',
    'shop_essentials': 'ದಿನಸಿ ಮತ್ತು ದಿನನಿತ್ಯದ ಅಗತ್ಯ ವಸ್ತುಗಳು',
    'food_title': 'ಆಹಾರ',
    'homes_title': 'ಮನೆಗಳು',
    'classifieds_title': 'ವರ್ಗೀಕೃತ ಜಾಹೀರಾತುಗಳು',
    'emergency_title': 'ತುರ್ತು ನೆರವು',
    'home_title': 'ಮುಖಪುಟ',
    'shop_title': 'ಅಂಗಡಿ',
    'services_title': 'ಸೇವೆಗಳು',
    'categories': 'ವರ್ಗಗಳು',
    'featured': 'ನಿಮ್ಮ ಹತ್ತಿರದ ವಿಶೇಷ ಆಯ್ಕೆಗಳು',
    'offline_data': 'ಉಳಿಸಿದ ಮಾಹಿತಿಯನ್ನು ತೋರಿಸಲಾಗುತ್ತಿದೆ',
    'explore_title': 'ಅನ್ವೇಷಿಸಿ',
    'activity_title': 'ಚಟುವಟಿಕೆ',
    'profile_title': 'ಪ್ರೊಫೈಲ್',
    'socio_title': 'ಸೋಶಿಯೊ',
    'account_title': 'ಖಾತೆ',
    'cart_title': 'ಕಾರ್ಟ್',
    'secure_checkout': 'ಸುರಕ್ಷಿತ ಚೆಕ್ಔಟ್',
    'delivery_address': 'ವಿತರಣಾ ವಿಳಾಸ',
    'order_review': 'ಆರ್ಡರ್ ಪರಿಶೀಲನೆ',
    'orders': 'ಆರ್ಡರ್‌ಗಳು',
    'points': 'ಪಾಯಿಂಟ್‌ಗಳು',
    'wallet_title': 'ವಾಲೆಟ್',
    'wallet_rewards_title': 'ವಾಲೆಟ್ ಮತ್ತು ಬಹುಮಾನಗಳು',
    'wallet_rewards_summary': 'ಹಣದ ಶಿಲ್ಕು, ಪಾಯಿಂಟ್‌ಗಳು ಮತ್ತು ರೆಫರಲ್‌ಗಳು',
    'wallet_money_title': 'ಹಣ',
    'wallet_available_money': 'ಖರ್ಚು ಮಾಡಲು ಲಭ್ಯ',
    'wallet_money_explanation':
        'ನೀವು ಸೇರಿಸಿದ ಹಣ ಮತ್ತು ಖರೀದಿಗಳ ಮರುಪಾವತಿ ಇಲ್ಲಿ ಕಾಣಿಸುತ್ತವೆ. ಬಹುಮಾನ ಪಾಯಿಂಟ್‌ಗಳು ಪ್ರತ್ಯೇಕವಾಗಿವೆ.',
    'wallet_reward_points': 'ಬಹುಮಾನ ಪಾಯಿಂಟ್‌ಗಳು',
    'wallet_reward_explanation':
        'ಖರೀದಿಗಳು, ರೆಫರಲ್‌ಗಳು ಮತ್ತು ಅರ್ಹ ಬಹುಮಾನಗಳ ಮೂಲಕ ಪಾಯಿಂಟ್‌ಗಳನ್ನು ಗಳಿಸಿ.',
    'wallet_add_money': 'ಹಣ ಸೇರಿಸಿ',
    'wallet_pending_topup': 'ಬಾಕಿ ಇರುವ ಟಾಪ್-ಅಪ್ ವೀಕ್ಷಿಸಿ',
    'order_tracking': 'ಆರ್ಡರ್ ಟ್ರ್ಯಾಕಿಂಗ್',
    'payment': 'ಪಾವತಿ',
    'total': 'ಒಟ್ಟು',
    'cash_on_delivery': 'ವಿತರಣೆಯ ವೇಳೆ ನಗದು',
    'available_points': 'ಲಭ್ಯ: {points} ಪಾಯಿಂಟ್‌ಗಳು',
    'search_local': 'ಸ್ಥಳೀಯ ಉತ್ಪನ್ನಗಳು ಮತ್ತು ಸೇವೆಗಳನ್ನು ಹುಡುಕಿ',
    'all_categories': 'ಎಲ್ಲಾ ವರ್ಗಗಳು',
    'sign_in': 'ಸೈನ್ ಇನ್ ಮಾಡಿ',
    'sign_out': 'ಸೈನ್ ಔಟ್',
    'workspace': 'ಕಾರ್ಯಕ್ಷೇತ್ರ',
    'role_customer': 'ಗ್ರಾಹಕ',
    'role_vendor': 'ಮಾರಾಟಗಾರ',
    'role_rider': 'ವಿತರಣಾ ಪಾಲುದಾರ',
    'destination_overview': 'ಅವಲೋಕನ',
    'destination_catalog': 'ಕ್ಯಾಟಲಾಗ್',
    'destination_bookings': 'ಬುಕಿಂಗ್‌ಗಳು',
    'destination_promotions': 'ಪ್ರಚಾರಗಳು',
    'destination_earnings': 'ಗಳಿಕೆ',
    'destination_duty': 'ಕರ್ತವ್ಯ',
    'rider_pickup_pending': 'ಈ ಕೆಲಸದ ಪಿಕಪ್ ದೃಢೀಕರಣ ಬಾಕಿಯಿದೆ',
    'rider_pickup_recovery_one': 'ಪಿಕಪ್ ದೃಢೀಕರಣ ಬಾಕಿಯಿದೆ',
    'rider_pickup_recovery_many': '{count} ಪಿಕಪ್‌ಗಳ ದೃಢೀಕರಣ ಬಾಕಿಯಿದೆ',
    'rider_pickup_recovery_hint':
        'ಉಳಿಸಿದ ಪಿಕಪ್‌ಗಳನ್ನು ದೃಢೀಕರಿಸಲು ಮತ್ತೆ ಸಂಪರ್ಕಿಸಿ.',
    'rider_pickup_retry_one': 'ಪಿಕಪ್ ದೃಢೀಕರಣಕ್ಕೆ ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ',
    'rider_pickup_retry_many': 'ಪಿಕಪ್‌ಗಳ ದೃಢೀಕರಣಕ್ಕೆ ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ',
    'destination_assignments': 'ಕಾರ್ಯಗಳು',
    'destination_emergency': 'ತುರ್ತು',
    'destination_profile': 'ಪ್ರೊಫೈಲ್',
    'destination_orders': 'ಆರ್ಡರ್‌ಗಳು',
    'home_hero': 'ಸ್ಮಾರ್ಟ್ ಶಾಪಿಂಗ್, ಪ್ರತಿದಿನ',
    'home_trust_benefits': 'Planext4u ಏಕೆ',
    'home_recommendations': 'ನಿಮಗಾಗಿ ಶಿಫಾರಸುಗಳು',
    'home_leaderboard': 'ಅಗ್ರ ಸ್ಥಳೀಯ ಮಾರಾಟಗಾರರು',
    'home_help': 'ತ್ವರಿತ ಸಹಾಯ',
    'home_services': 'ಜನಪ್ರಿಯ ಸೇವೆಗಳು',
    'app_language': 'ಆ್ಯಪ್ ಭಾಷೆ',
    'device_language': 'ಸಾಧನದ ಭಾಷೆ',
    'account_language_preference': 'ಖಾತೆಯ ಭಾಷೆಯ ಆದ್ಯತೆ',
    'use_account_language_in_app': 'ಆ್ಯಪ್‌ನಲ್ಲಿ ಖಾತೆಯ ಭಾಷೆಯನ್ನು ಬಳಸಿ',
    'language_scope_message':
        'ಈ ಭಾಷೆ ನ್ಯಾವಿಗೇಶನ್ ಮತ್ತು ಕೆಲವು ಪರದೆಗಳಿಗೆ ಅನ್ವಯಿಸುತ್ತದೆ. ಇತರ ವಿಷಯ ಬೇರೆ ಭಾಷೆಯಲ್ಲಿರಬಹುದು.',
    'account_language_scope_message':
        'ಇದು ನಿಮ್ಮ ಖಾತೆಯಲ್ಲಿ ಉಳಿಸಿದ ಭಾಷೆಯ ಆದ್ಯತೆ. ಈ ಸಾಧನದಲ್ಲಿ ಆ್ಯಪ್ ಭಾಷೆಯನ್ನು ಪ್ರತ್ಯೇಕವಾಗಿ ಆಯ್ಕೆಮಾಡಬಹುದು.',
    'language_saved_on_device': 'ಈ ಸಾಧನದಲ್ಲಿ ಆ್ಯಪ್ ಭಾಷೆಯನ್ನು ಉಳಿಸಲಾಗಿದೆ.',
    'language_save_failed': 'ಭಾಷೆಯನ್ನು ಉಳಿಸಲಾಗಲಿಲ್ಲ. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.',
    'check_status': 'ಸ್ಥಿತಿಯನ್ನು ನೋಡಿ',
    'show_data_sections': 'ಡೇಟಾ ವಿಭಾಗಗಳನ್ನು ತೋರಿಸಿ',
    'hide_data_sections': 'ಡೇಟಾ ವಿಭಾಗಗಳನ್ನು ಮರೆಮಾಡಿ',
    'sections_complete': 'ಪೂರ್ಣಗೊಂಡ ವಿಭಾಗಗಳು: {total}ರಲ್ಲಿ {completed}',
    'draft_saved': 'ಕರಡು ಉಳಿಸಲಾಗಿದೆ',
    'proposed_budget': 'ಪ್ರಸ್ತಾವಿತ ಬಜೆಟ್',
    'prepare_draft': 'ಕರಡು ಸಿದ್ಧಪಡಿಸಿ',
    'save_draft_to_account': 'ಖಾತೆಯಲ್ಲಿ ಕರಡು ಉಳಿಸಿ',
    'draft_reference': 'ಕರಡು ಉಲ್ಲೇಖ',
  },
  'ml': {
    'update_required': 'അപ്‌ഡേറ്റ് ആവശ്യമാണ്',
    'update_required_message':
        'സുരക്ഷിതമായി തുടരാൻ ഏറ്റവും പുതിയ Planext4u പതിപ്പ് ഇൻസ്റ്റാൾ ചെയ്യുക.',
    'maintenance_title': 'ഞങ്ങൾ ഉടൻ മടങ്ങിവരും',
    'maintenance_message': 'Planext4u നിശ്ചിത പരിപാലനത്തിലാണ്.',
    'retry': 'വീണ്ടും ശ്രമിക്കുക',
    'location_title': 'സമീപത്തെ സേവനങ്ങൾ കണ്ടെത്തുക',
    'allow_location': 'എന്റെ സ്ഥാനം ഉപയോഗിക്കുക',
    'choose_manually': 'സ്ഥലം സ്വയം തിരഞ്ഞെടുക്കുക',
    'explore_nearby': 'സമീപത്തുള്ളവ കണ്ടെത്തൂ',
    'shop_essentials': 'പലചരക്കും നിത്യോപയോഗ സാധനങ്ങളും',
    'food_title': 'ഭക്ഷണം',
    'homes_title': 'വീടുകൾ',
    'classifieds_title': 'ക്ലാസിഫൈഡുകൾ',
    'emergency_title': 'അടിയന്തര സഹായം',
    'home_title': 'ഹോം',
    'shop_title': 'കട',
    'services_title': 'സേവനങ്ങൾ',
    'categories': 'വിഭാഗങ്ങൾ',
    'featured': 'സമീപത്തെ തിരഞ്ഞെടുത്തവ',
    'offline_data': 'സംരക്ഷിച്ച വിവരങ്ങൾ കാണിക്കുന്നു',
    'explore_title': 'കണ്ടെത്തുക',
    'activity_title': 'പ്രവർത്തനം',
    'profile_title': 'പ്രൊഫൈൽ',
    'socio_title': 'സോഷ്യോ',
    'account_title': 'അക്കൗണ്ട്',
    'cart_title': 'കാർട്ട്',
    'secure_checkout': 'സുരക്ഷിത ചെക്ക്ഔട്ട്',
    'delivery_address': 'ഡെലിവറി വിലാസം',
    'order_review': 'ഓർഡർ അവലോകനം',
    'orders': 'ഓർഡറുകൾ',
    'points': 'പോയിന്റുകൾ',
    'wallet_title': 'വാലറ്റ്',
    'wallet_rewards_title': 'വാലറ്റും റിവാർഡുകളും',
    'wallet_rewards_summary': 'പണത്തിന്റെ ബാലൻസ്, പോയിന്റുകൾ, റഫറലുകൾ',
    'wallet_money_title': 'പണം',
    'wallet_available_money': 'ചെലവാക്കാൻ ലഭ്യമായ തുക',
    'wallet_money_explanation':
        'നിങ്ങൾ ചേർത്ത പണവും വാങ്ങലുകളുടെ റീഫണ്ടും ഇവിടെ കാണാം. റിവാർഡ് പോയിന്റുകൾ വേറെയാണ്.',
    'wallet_reward_points': 'റിവാർഡ് പോയിന്റുകൾ',
    'wallet_reward_explanation':
        'വാങ്ങലുകൾ, റഫറലുകൾ, അർഹമായ റിവാർഡുകൾ എന്നിവയിലൂടെ പോയിന്റുകൾ നേടൂ.',
    'wallet_add_money': 'പണം ചേർക്കുക',
    'wallet_pending_topup': 'തീർപ്പാകാത്ത ടോപ്പ്-അപ്പ് കാണുക',
    'order_tracking': 'ഓർഡർ ട്രാക്കിംഗ്',
    'payment': 'പേയ്മെന്റ്',
    'total': 'ആകെ',
    'cash_on_delivery': 'ഡെലിവറിയിൽ പണം',
    'available_points': 'ലഭ്യം: {points} പോയിന്റുകൾ',
    'search_local': 'പ്രാദേശിക ഉൽപ്പന്നങ്ങളും സേവനങ്ങളും തിരയുക',
    'all_categories': 'എല്ലാ വിഭാഗങ്ങളും',
    'sign_in': 'സൈൻ ഇൻ ചെയ്യുക',
    'sign_out': 'സൈൻ ഔട്ട്',
    'workspace': 'പ്രവർത്തന സ്ഥലം',
    'role_customer': 'ഉപഭോക്താവ്',
    'role_vendor': 'വിൽപ്പനക്കാരൻ',
    'role_rider': 'ഡെലിവറി പങ്കാളി',
    'destination_overview': 'അവലോകനം',
    'destination_catalog': 'കാറ്റലോഗ്',
    'destination_bookings': 'ബുക്കിംഗുകൾ',
    'destination_promotions': 'പ്രമോഷനുകൾ',
    'destination_earnings': 'വരുമാനം',
    'destination_duty': 'ഡ്യൂട്ടി',
    'rider_pickup_pending': 'ഈ ജോലിയുടെ പിക്കപ്പ് സ്ഥിരീകരണം ബാക്കിയുണ്ട്',
    'rider_pickup_recovery_one': 'പിക്കപ്പ് സ്ഥിരീകരണം ബാക്കിയുണ്ട്',
    'rider_pickup_recovery_many':
        '{count} പിക്കപ്പുകളുടെ സ്ഥിരീകരണം ബാക്കിയുണ്ട്',
    'rider_pickup_recovery_hint':
        'സേവ് ചെയ്ത പിക്കപ്പുകൾ സ്ഥിരീകരിക്കാൻ വീണ്ടും കണക്റ്റ് ചെയ്യുക.',
    'rider_pickup_retry_one': 'പിക്കപ്പ് സ്ഥിരീകരിക്കാൻ വീണ്ടും ശ്രമിക്കുക',
    'rider_pickup_retry_many': 'പിക്കപ്പുകൾ സ്ഥിരീകരിക്കാൻ വീണ്ടും ശ്രമിക്കുക',
    'destination_assignments': 'ജോലികൾ',
    'destination_emergency': 'അടിയന്തരാവസ്ഥ',
    'destination_profile': 'പ്രൊഫൈൽ',
    'destination_orders': 'ഓർഡറുകൾ',
    'home_hero': 'സ്മാർട്ട് ഷോപ്പിംഗ്, എല്ലാ ദിവസവും',
    'home_trust_benefits': 'എന്തുകൊണ്ട് Planext4u',
    'home_recommendations': 'നിങ്ങൾക്കായുള്ള ശുപാർശകൾ',
    'home_leaderboard': 'മികച്ച പ്രാദേശിക വിൽപ്പനക്കാർ',
    'home_help': 'ദ്രുത സഹായം',
    'home_services': 'ജനപ്രിയ സേവനങ്ങൾ',
    'app_language': 'ആപ്പിന്റെ ഭാഷ',
    'device_language': 'ഉപകരണത്തിന്റെ ഭാഷ',
    'account_language_preference': 'അക്കൗണ്ടിലെ ഭാഷാ മുൻഗണന',
    'use_account_language_in_app': 'ആപ്പിൽ അക്കൗണ്ടിലെ ഭാഷ ഉപയോഗിക്കുക',
    'language_scope_message':
        'ഈ ഭാഷ നാവിഗേഷനും ചില സ്‌ക്രീനുകൾക്കും ബാധകമാണ്. മറ്റ് ഉള്ളടക്കം വേറൊരു ഭാഷയിലായിരിക്കാം.',
    'account_language_scope_message':
        'ഇത് അക്കൗണ്ടിൽ സംരക്ഷിച്ച ഭാഷാ മുൻഗണനയാണ്. ഈ ഉപകരണത്തിലെ ആപ്പിന്റെ ഭാഷ പ്രത്യേകം തിരഞ്ഞെടുക്കാം.',
    'language_saved_on_device': 'ഈ ഉപകരണത്തിൽ ആപ്പിന്റെ ഭാഷ സംരക്ഷിച്ചു.',
    'language_save_failed': 'ഭാഷ സംരക്ഷിക്കാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
    'check_status': 'സ്ഥിതി പരിശോധിക്കുക',
    'show_data_sections': 'ഡാറ്റാ വിഭാഗങ്ങൾ കാണിക്കുക',
    'hide_data_sections': 'ഡാറ്റാ വിഭാഗങ്ങൾ മറയ്‌ക്കുക',
    'sections_complete': 'പൂർത്തിയായ വിഭാഗങ്ങൾ: {total}-ൽ {completed}',
    'draft_saved': 'കരട് സംരക്ഷിച്ചു',
    'proposed_budget': 'നിർദേശിച്ച ബജറ്റ്',
    'prepare_draft': 'കരട് തയ്യാറാക്കുക',
    'save_draft_to_account': 'അക്കൗണ്ടിൽ കരട് സംരക്ഷിക്കുക',
    'draft_reference': 'കരടിന്റെ റഫറൻസ്',
  },
  'mr': {
    'update_required': 'अपडेट आवश्यक आहे',
    'update_required_message':
        'सुरक्षितपणे पुढे जाण्यासाठी Planext4u ची नवीनतम आवृत्ती स्थापित करा.',
    'maintenance_title': 'आम्ही लवकरच परत येऊ',
    'maintenance_message': 'Planext4u चे नियोजित देखभाल कार्य सुरू आहे.',
    'retry': 'पुन्हा प्रयत्न करा',
    'location_title': 'तुमच्या जवळच्या सेवा शोधा',
    'allow_location': 'माझे स्थान वापरा',
    'choose_manually': 'स्थान स्वतः निवडा',
    'explore_nearby': 'जवळपास शोधा',
    'shop_essentials': 'किराणा आणि दैनंदिन वस्तू',
    'food_title': 'खाद्यपदार्थ',
    'homes_title': 'घरे',
    'classifieds_title': 'वर्गीकृत जाहिराती',
    'emergency_title': 'आपत्कालीन मदत',
    'home_title': 'होम',
    'shop_title': 'खरेदी',
    'services_title': 'सेवा',
    'categories': 'श्रेणी',
    'featured': 'तुमच्या जवळील वैशिष्ट्यपूर्ण पर्याय',
    'offline_data': 'जतन केलेली माहिती दाखवत आहे',
    'explore_title': 'शोधा',
    'activity_title': 'क्रियाकलाप',
    'profile_title': 'प्रोफाइल',
    'socio_title': 'सोशिओ',
    'account_title': 'खाते',
    'cart_title': 'कार्ट',
    'secure_checkout': 'सुरक्षित चेकआउट',
    'delivery_address': 'वितरण पत्ता',
    'order_review': 'ऑर्डरचा आढावा',
    'orders': 'ऑर्डर',
    'points': 'पॉइंट्स',
    'wallet_title': 'वॉलेट',
    'wallet_rewards_title': 'वॉलेट आणि रिवॉर्ड्स',
    'wallet_rewards_summary': 'शिल्लक रक्कम, पॉइंट्स आणि रेफरल',
    'wallet_money_title': 'पैसे',
    'wallet_available_money': 'खर्चासाठी उपलब्ध',
    'wallet_money_explanation':
        'जोडलेले पैसे आणि खरेदीचे परतावे येथे दिसतात. रिवॉर्ड पॉइंट्स वेगळे आहेत.',
    'wallet_reward_points': 'रिवॉर्ड पॉइंट्स',
    'wallet_reward_explanation':
        'खरेदी, रेफरल आणि पात्र रिवॉर्डमधून पॉइंट्स मिळवा.',
    'wallet_add_money': 'पैसे जोडा',
    'wallet_pending_topup': 'प्रलंबित टॉप-अप पहा',
    'order_tracking': 'ऑर्डर ट्रॅकिंग',
    'payment': 'पेमेंट',
    'total': 'एकूण',
    'cash_on_delivery': 'वितरणावेळी रोख',
    'available_points': 'उपलब्ध: {points} पॉइंट्स',
    'search_local': 'स्थानिक उत्पादने आणि सेवा शोधा',
    'all_categories': 'सर्व श्रेणी',
    'sign_in': 'साइन इन करा',
    'sign_out': 'साइन आउट',
    'workspace': 'कार्यस्थान',
    'role_customer': 'ग्राहक',
    'role_vendor': 'विक्रेता',
    'role_rider': 'वितरण भागीदार',
    'destination_overview': 'आढावा',
    'destination_catalog': 'कॅटलॉग',
    'destination_bookings': 'बुकिंग',
    'destination_promotions': 'प्रचार',
    'destination_earnings': 'कमाई',
    'destination_duty': 'ड्युटी',
    'rider_pickup_pending': 'या कामाच्या पिकअपची पुष्टी बाकी आहे',
    'rider_pickup_recovery_one': 'पिकअपची पुष्टी बाकी आहे',
    'rider_pickup_recovery_many': '{count} पिकअपची पुष्टी बाकी आहे',
    'rider_pickup_recovery_hint':
        'जतन केलेल्या पिकअपची पुष्टी करण्यासाठी पुन्हा कनेक्ट करा.',
    'rider_pickup_retry_one': 'पिकअपच्या पुष्टीसाठी पुन्हा प्रयत्न करा',
    'rider_pickup_retry_many': 'पिकअपच्या पुष्टीसाठी पुन्हा प्रयत्न करा',
    'destination_assignments': 'कामे',
    'destination_emergency': 'आपत्कालीन',
    'destination_profile': 'प्रोफाइल',
    'destination_orders': 'ऑर्डर',
    'home_hero': 'स्मार्ट खरेदी, दररोज',
    'home_trust_benefits': 'Planext4u का',
    'home_recommendations': 'तुमच्यासाठी शिफारसी',
    'home_leaderboard': 'आघाडीचे स्थानिक विक्रेते',
    'home_help': 'त्वरित मदत',
    'home_services': 'लोकप्रिय सेवा',
    'app_language': 'ॲपची भाषा',
    'device_language': 'डिव्हाइसची भाषा',
    'account_language_preference': 'खात्याची पसंतीची भाषा',
    'use_account_language_in_app': 'ॲपमध्ये खात्याची भाषा वापरा',
    'language_scope_message':
        'ही भाषा नेव्हिगेशन आणि काही स्क्रीनसाठी लागू होते. इतर मजकूर वेगळ्या भाषेत असू शकतो.',
    'account_language_scope_message':
        'ही तुमच्या खात्यात जतन केलेली पसंती आहे. या डिव्हाइसवर ॲपची भाषा स्वतंत्रपणे निवडली जाते.',
    'language_saved_on_device': 'या डिव्हाइसवर ॲपची भाषा जतन केली.',
    'language_save_failed': 'भाषा जतन करता आली नाही. पुन्हा प्रयत्न करा.',
    'check_status': 'स्थिती तपासा',
    'show_data_sections': 'डेटा विभाग दाखवा',
    'hide_data_sections': 'डेटा विभाग लपवा',
    'sections_complete': 'पूर्ण झालेले विभाग: {total} पैकी {completed}',
    'draft_saved': 'मसुदा जतन केला',
    'proposed_budget': 'प्रस्तावित अंदाजपत्रक',
    'prepare_draft': 'मसुदा तयार करा',
    'save_draft_to_account': 'खात्यात मसुदा जतन करा',
    'draft_reference': 'मसुद्याचा संदर्भ',
  },
  'bn': {
    'update_required': 'আপডেট প্রয়োজন',
    'update_required_message':
        'নিরাপদে চালিয়ে যেতে Planext4u-এর সর্বশেষ সংস্করণ ইনস্টল করুন।',
    'maintenance_title': 'আমরা শীঘ্রই ফিরে আসব',
    'maintenance_message': 'Planext4u-তে নির্ধারিত রক্ষণাবেক্ষণ চলছে।',
    'retry': 'আবার চেষ্টা করুন',
    'location_title': 'আপনার কাছাকাছি পরিষেবা খুঁজুন',
    'allow_location': 'আমার অবস্থান ব্যবহার করুন',
    'choose_manually': 'নিজে অবস্থান বেছে নিন',
    'explore_nearby': 'কাছাকাছি খুঁজুন',
    'shop_essentials': 'মুদি ও নিত্যপ্রয়োজনীয় সামগ্রী',
    'food_title': 'খাবার',
    'homes_title': 'বাড়ি',
    'classifieds_title': 'শ্রেণিবদ্ধ বিজ্ঞাপন',
    'emergency_title': 'জরুরি সহায়তা',
    'home_title': 'হোম',
    'shop_title': 'দোকান',
    'services_title': 'পরিষেবা',
    'categories': 'বিভাগ',
    'featured': 'আপনার কাছাকাছি নির্বাচিত বিকল্প',
    'offline_data': 'সংরক্ষিত তথ্য দেখানো হচ্ছে',
    'explore_title': 'অন্বেষণ',
    'activity_title': 'কার্যকলাপ',
    'profile_title': 'প্রোফাইল',
    'socio_title': 'সোসিও',
    'account_title': 'অ্যাকাউন্ট',
    'cart_title': 'কার্ট',
    'secure_checkout': 'নিরাপদ চেকআউট',
    'delivery_address': 'ডেলিভারির ঠিকানা',
    'order_review': 'অর্ডার পর্যালোচনা',
    'orders': 'অর্ডার',
    'points': 'পয়েন্ট',
    'wallet_title': 'ওয়ালেট',
    'wallet_rewards_title': 'ওয়ালেট ও রিওয়ার্ড',
    'wallet_rewards_summary': 'টাকার ব্যালেন্স, পয়েন্ট ও রেফারেল',
    'wallet_money_title': 'টাকা',
    'wallet_available_money': 'খরচের জন্য উপলভ্য',
    'wallet_money_explanation':
        'যোগ করা টাকা ও কেনাকাটার রিফান্ড এখানে দেখা যায়। রিওয়ার্ড পয়েন্ট আলাদা।',
    'wallet_reward_points': 'রিওয়ার্ড পয়েন্ট',
    'wallet_reward_explanation':
        'কেনাকাটা, রেফারেল ও যোগ্য রিওয়ার্ড থেকে পয়েন্ট অর্জন করুন।',
    'wallet_add_money': 'টাকা যোগ করুন',
    'wallet_pending_topup': 'অপেক্ষমাণ টপ-আপ দেখুন',
    'order_tracking': 'অর্ডার ট্র্যাকিং',
    'payment': 'পেমেন্ট',
    'total': 'মোট',
    'cash_on_delivery': 'ডেলিভারির সময় নগদ',
    'available_points': 'উপলভ্য: {points} পয়েন্ট',
    'search_local': 'স্থানীয় পণ্য ও পরিষেবা খুঁজুন',
    'all_categories': 'সব বিভাগ',
    'sign_in': 'সাইন ইন করুন',
    'sign_out': 'সাইন আউট',
    'workspace': 'কর্মক্ষেত্র',
    'role_customer': 'গ্রাহক',
    'role_vendor': 'বিক্রেতা',
    'role_rider': 'ডেলিভারি সহযোগী',
    'destination_overview': 'সারসংক্ষেপ',
    'destination_catalog': 'ক্যাটালগ',
    'destination_bookings': 'বুকিং',
    'destination_promotions': 'প্রচার',
    'destination_earnings': 'আয়',
    'destination_duty': 'ডিউটি',
    'rider_pickup_pending': 'এই কাজের পিকআপ নিশ্চিত করা বাকি আছে',
    'rider_pickup_recovery_one': 'পিকআপ নিশ্চিত করা বাকি আছে',
    'rider_pickup_recovery_many': '{count}টি পিকআপ নিশ্চিত করা বাকি আছে',
    'rider_pickup_recovery_hint':
        'সংরক্ষিত পিকআপ নিশ্চিত করতে আবার সংযোগ করুন।',
    'rider_pickup_retry_one': 'পিকআপ নিশ্চিত করতে আবার চেষ্টা করুন',
    'rider_pickup_retry_many': 'পিকআপগুলো নিশ্চিত করতে আবার চেষ্টা করুন',
    'destination_assignments': 'কাজ',
    'destination_emergency': 'জরুরি',
    'destination_profile': 'প্রোফাইল',
    'destination_orders': 'অর্ডার',
    'home_hero': 'স্মার্ট কেনাকাটা, প্রতিদিন',
    'home_trust_benefits': 'কেন Planext4u',
    'home_recommendations': 'আপনার জন্য প্রস্তাবিত',
    'home_leaderboard': 'শীর্ষ স্থানীয় বিক্রেতা',
    'home_help': 'দ্রুত সহায়তা',
    'home_services': 'জনপ্রিয় পরিষেবা',
    'app_language': 'অ্যাপের ভাষা',
    'device_language': 'ডিভাইসের ভাষা',
    'account_language_preference': 'অ্যাকাউন্টের পছন্দের ভাষা',
    'use_account_language_in_app': 'অ্যাপে অ্যাকাউন্টের ভাষা ব্যবহার করুন',
    'language_scope_message':
        'এই ভাষা নেভিগেশন ও কিছু স্ক্রিনে প্রযোজ্য। অন্য বিষয়বস্তু ভিন্ন ভাষায় থাকতে পারে।',
    'account_language_scope_message':
        'এটি আপনার অ্যাকাউন্টে সংরক্ষিত পছন্দ। এই ডিভাইসে অ্যাপের ভাষা আলাদাভাবে বেছে নেওয়া যায়।',
    'language_saved_on_device': 'এই ডিভাইসে অ্যাপের ভাষা সংরক্ষিত হয়েছে।',
    'language_save_failed': 'ভাষা সংরক্ষণ করা যায়নি। আবার চেষ্টা করুন।',
    'check_status': 'অবস্থা দেখুন',
    'show_data_sections': 'ডেটা বিভাগগুলি দেখান',
    'hide_data_sections': 'ডেটা বিভাগগুলি লুকান',
    'sections_complete': 'সম্পূর্ণ বিভাগ: {total}টির মধ্যে {completed}টি',
    'draft_saved': 'খসড়া সংরক্ষিত হয়েছে',
    'proposed_budget': 'প্রস্তাবিত বাজেট',
    'prepare_draft': 'খসড়া তৈরি করুন',
    'save_draft_to_account': 'অ্যাকাউন্টে খসড়া সংরক্ষণ করুন',
    'draft_reference': 'খসড়ার রেফারেন্স',
  },
  'gu': {
    'update_required': 'અપડેટ જરૂરી છે',
    'update_required_message':
        'સુરક્ષિત રીતે ચાલુ રાખવા માટે Planext4u નું નવીનતમ સંસ્કરણ ઇન્સ્ટોલ કરો.',
    'maintenance_title': 'અમે ટૂંક સમયમાં પાછા આવીશું',
    'maintenance_message': 'Planext4u પર નિર્ધારિત જાળવણી ચાલી રહી છે.',
    'retry': 'ફરી પ્રયાસ કરો',
    'location_title': 'તમારી નજીકની સેવાઓ શોધો',
    'allow_location': 'મારા સ્થાનનો ઉપયોગ કરો',
    'choose_manually': 'સ્થાન જાતે પસંદ કરો',
    'explore_nearby': 'નજીકમાં શોધો',
    'shop_essentials': 'કરિયાણું અને રોજિંદી જરૂરિયાતો',
    'food_title': 'ખોરાક',
    'homes_title': 'ઘરો',
    'classifieds_title': 'વર્ગીકૃત જાહેરાતો',
    'emergency_title': 'કટોકટી સહાય',
    'home_title': 'હોમ',
    'shop_title': 'દુકાન',
    'services_title': 'સેવાઓ',
    'categories': 'શ્રેણીઓ',
    'featured': 'તમારી નજીકના પસંદગીના વિકલ્પો',
    'offline_data': 'સાચવેલી માહિતી બતાવવામાં આવી રહી છે',
    'explore_title': 'શોધો',
    'activity_title': 'પ્રવૃત્તિ',
    'profile_title': 'પ્રોફાઇલ',
    'socio_title': 'સોસિયો',
    'account_title': 'ખાતું',
    'cart_title': 'કાર્ટ',
    'secure_checkout': 'સુરક્ષિત ચેકઆઉટ',
    'delivery_address': 'ડિલિવરી સરનામું',
    'order_review': 'ઓર્ડર સમીક્ષા',
    'orders': 'ઓર્ડર',
    'points': 'પોઇન્ટ્સ',
    'wallet_title': 'વૉલેટ',
    'wallet_rewards_title': 'વૉલેટ અને રિવૉર્ડ',
    'wallet_rewards_summary': 'પૈસાની બાકી રકમ, પોઇન્ટ્સ અને રેફરલ',
    'wallet_money_title': 'પૈસા',
    'wallet_available_money': 'ખર્ચ કરવા માટે ઉપલબ્ધ',
    'wallet_money_explanation':
        'ઉમેરેલા પૈસા અને ખરીદીના રિફંડ અહીં દેખાય છે. રિવૉર્ડ પોઇન્ટ્સ અલગ છે.',
    'wallet_reward_points': 'રિવૉર્ડ પોઇન્ટ્સ',
    'wallet_reward_explanation':
        'ખરીદી, રેફરલ અને પાત્ર રિવૉર્ડથી પોઇન્ટ્સ મેળવો.',
    'wallet_add_money': 'પૈસા ઉમેરો',
    'wallet_pending_topup': 'બાકી ટોપ-અપ જુઓ',
    'order_tracking': 'ઓર્ડર ટ્રેકિંગ',
    'payment': 'ચુકવણી',
    'total': 'કુલ',
    'cash_on_delivery': 'ડિલિવરી સમયે રોકડ',
    'available_points': 'ઉપલબ્ધ: {points} પોઇન્ટ્સ',
    'search_local': 'સ્થાનિક ઉત્પાદનો અને સેવાઓ શોધો',
    'all_categories': 'બધી શ્રેણીઓ',
    'sign_in': 'સાઇન ઇન કરો',
    'sign_out': 'સાઇન આઉટ',
    'workspace': 'કાર્યસ્થળ',
    'role_customer': 'ગ્રાહક',
    'role_vendor': 'વિક્રેતા',
    'role_rider': 'ડિલિવરી ભાગીદાર',
    'destination_overview': 'ઝાંખી',
    'destination_catalog': 'કેટલોગ',
    'destination_bookings': 'બુકિંગ',
    'destination_promotions': 'પ્રમોશન',
    'destination_earnings': 'કમાણી',
    'destination_duty': 'ડ્યુટી',
    'rider_pickup_pending': 'આ કામના પિકઅપની પુષ્ટિ બાકી છે',
    'rider_pickup_recovery_one': 'પિકઅપની પુષ્ટિ બાકી છે',
    'rider_pickup_recovery_many': '{count} પિકઅપની પુષ્ટિ બાકી છે',
    'rider_pickup_recovery_hint':
        'સાચવેલા પિકઅપની પુષ્ટિ કરવા ફરીથી કનેક્ટ કરો.',
    'rider_pickup_retry_one': 'પિકઅપની પુષ્ટિ કરવા ફરી પ્રયાસ કરો',
    'rider_pickup_retry_many': 'પિકઅપની પુષ્ટિ કરવા ફરી પ્રયાસ કરો',
    'destination_assignments': 'કાર્યો',
    'destination_emergency': 'કટોકટી',
    'destination_profile': 'પ્રોફાઇલ',
    'destination_orders': 'ઓર્ડર',
    'home_hero': 'સ્માર્ટ ખરીદી, દરરોજ',
    'home_trust_benefits': 'Planext4u શા માટે',
    'home_recommendations': 'તમારા માટે ભલામણો',
    'home_leaderboard': 'ટોચના સ્થાનિક વેચાણકર્તાઓ',
    'home_help': 'ઝડપી મદદ',
    'home_services': 'લોકપ્રિય સેવાઓ',
    'app_language': 'ઍપની ભાષા',
    'device_language': 'ઉપકરણની ભાષા',
    'account_language_preference': 'ખાતાની પસંદગીની ભાષા',
    'use_account_language_in_app': 'ઍપમાં ખાતાની ભાષાનો ઉપયોગ કરો',
    'language_scope_message':
        'આ ભાષા નેવિગેશન અને કેટલીક સ્ક્રીનને લાગુ પડે છે. અન્ય સામગ્રી બીજી ભાષામાં હોઈ શકે છે.',
    'account_language_scope_message':
        'આ તમારા ખાતામાં સાચવેલી પસંદગી છે. આ ઉપકરણ પર ઍપની ભાષા અલગથી પસંદ કરી શકાય છે.',
    'language_saved_on_device': 'આ ઉપકરણ પર ઍપની ભાષા સાચવવામાં આવી છે.',
    'language_save_failed': 'ભાષા સાચવી શકાઈ નથી. ફરી પ્રયાસ કરો.',
    'check_status': 'સ્થિતિ તપાસો',
    'show_data_sections': 'ડેટા વિભાગો બતાવો',
    'hide_data_sections': 'ડેટા વિભાગો છુપાવો',
    'sections_complete': 'પૂર્ણ થયેલા વિભાગો: {total}માંથી {completed}',
    'draft_saved': 'ડ્રાફ્ટ સાચવવામાં આવ્યો',
    'proposed_budget': 'પ્રસ્તાવિત બજેટ',
    'prepare_draft': 'ડ્રાફ્ટ તૈયાર કરો',
    'save_draft_to_account': 'ખાતામાં ડ્રાફ્ટ સાચવો',
    'draft_reference': 'ડ્રાફ્ટ સંદર્ભ',
  },
};
