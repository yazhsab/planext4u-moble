import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:planext4u_experience/planext4u_experience.dart';
import 'package:planext4u_identity/planext4u_identity.dart';

final class _ProfileRemote implements IdentityProfileRemote {
  _ProfileRemote(this.locale);
  final String locale;
  int writes = 0;

  @override
  Future<CurrentIdentityProfile> current() async => CurrentIdentityProfile(
    identityId: 'synthetic-viewport-owner',
    tenantId: 'synthetic-viewport-tenant',
    country: 'IN',
    roles: const {AppRole.customer},
    profile: IdentityProfile(
      displayName: 'Synthetic profile',
      locale: locale,
      timeZone: 'Asia/Kolkata',
      version: 1,
      updatedAt: DateTime.utc(2026, 11, 5),
    ),
  );

  @override
  Future<IdentityProfile> update({
    required IdentityProfile current,
    required String displayName,
    required String locale,
    required String timeZone,
  }) async {
    writes++;
    throw StateError('Viewport language adoption must not update the profile.');
  }
}

final class _Preferences implements AppearancePreferencesStore {
  _Preferences(String locale)
    : value = AppearancePreferences.defaults().copyWith(localeCode: locale);
  AppearancePreferences value;

  @override
  Future<AppearancePreferences?> read() async => value;
  @override
  Future<void> write(AppearancePreferences next) async {
    value = next;
  }
}

void phoneAt200Percent(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Widget app(Locale locale, Widget child) => MaterialApp(
  locale: locale,
  localeListResolutionCallback: appLocaleListResolution,
  theme: Planext4uTheme.light,
  supportedLocales: Planext4uLocalizations.supportedLocales,
  localizationsDelegates: Planext4uLocalizations.localizationsDelegates,
  home: child,
);

Future<void> bringControlIntoPhone(
  WidgetTester tester,
  Finder control,
  Finder list,
) async {
  final verticalScroll = find.descendant(
    of: list,
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable &&
          (widget.axisDirection == AxisDirection.down ||
              widget.axisDirection == AxisDirection.up),
    ),
  );
  expect(verticalScroll, findsOneWidget);
  await tester.scrollUntilVisible(control, 180, scrollable: verticalScroll);
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
  expect(control.hitTestable(), findsOneWidget);
  final bounds = tester.getRect(control);
  expect(bounds.left, greaterThanOrEqualTo(-0.1));
  expect(bounds.right, lessThanOrEqualTo(390.1));
  expect(bounds.top, greaterThanOrEqualTo(-0.1));
  expect(bounds.bottom, lessThanOrEqualTo(844.1));
  expect(
    MediaQuery.textScalerOf(tester.element(control)).scale(10),
    20,
    reason: 'The viewport must actually use 200% text.',
  );
  expect(tester.takeException(), isNull);
}

void expectFullGuidance(WidgetTester tester, String message) {
  final text = find.text(message);
  expect(text, findsOneWidget);
  final paragraph = tester.renderObject<RenderParagraph>(text);
  expect(
    paragraph.didExceedMaxLines,
    isFalse,
    reason: 'Scope or action guidance must remain readable at 200% text.',
  );
}

Future<void> openAndSelectCurrentLanguage(
  WidgetTester tester,
  Finder field,
  String locale,
) async {
  final dropdown = find.descendant(
    of: field,
    matching: find.byType(DropdownButton<String>),
  );
  expect(dropdown, findsOneWidget);
  await tester.tap(dropdown);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  final selected = find.text(appLocaleLabels[locale]!).last;
  expect(selected.hitTestable(), findsOneWidget);
  await tester.tap(selected);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  for (final locale in Planext4uLocalizations.supportedLocales) {
    final code = locale.languageCode;
    testWidgets('$code appearance language control fits390px at200% text', (
      tester,
    ) async {
      phoneAt200Percent(tester);
      final controller = AppearancePreferencesController(_Preferences(code));
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        app(locale, AppearancePreferencesScreen(controller: controller)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final field = find.byKey(ValueKey('appearance-language-$code'));
      final dropdown = find.descendant(
        of: field,
        matching: find.byType(DropdownButton<String>),
      );
      await bringControlIntoPhone(
        tester,
        dropdown,
        find.byKey(const ValueKey('appearance-preferences-list')),
      );
      expectFullGuidance(
        tester,
        Planext4uLocalizations(locale).languageScopeMessage,
      );
      await openAndSelectCurrentLanguage(tester, field, code);
      expect(controller.state.preferences.localeCode, code);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('$code account language controls fit390px at200% text', (
      tester,
    ) async {
      phoneAt200Percent(tester);
      final remote = _ProfileRemote(code);
      final applied = <String>[];
      final controller = IdentityProfileController(
        expectedRole: AppRole.customer,
        remote: remote,
        applyAppLocale: (locale) async {
          applied.add(locale);
          return true;
        },
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        app(locale, IdentityProfileScreen(controller: controller)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final list = find.byKey(const ValueKey('identity-profile-form'));
      final field = find.byKey(const ValueKey('identity-profile-locale-1'));
      await bringControlIntoPhone(
        tester,
        find.descendant(
          of: field,
          matching: find.byType(DropdownButton<String>),
        ),
        list,
      );
      expectFullGuidance(
        tester,
        Planext4uLocalizations(locale).accountLanguageScopeMessage,
      );
      await openAndSelectCurrentLanguage(tester, field, code);
      final action = find.byKey(const ValueKey('use-account-language-in-app'));
      await bringControlIntoPhone(tester, action, list);
      expectFullGuidance(
        tester,
        Planext4uLocalizations(locale).useAccountLanguageInApp,
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(applied, [code]);
      expect(remote.writes, 0);
      expect(
        find.text(Planext4uLocalizations(locale).languageSavedOnDevice),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
