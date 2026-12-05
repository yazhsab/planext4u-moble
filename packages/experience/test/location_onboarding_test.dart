import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  const english = Planext4uLocalizations(Locale('en'));
  for (final locale in Planext4uLocalizations.supportedLocales) {
    final strings = Planext4uLocalizations(locale);
    test(
      '${locale.languageCode} provides all location onboarding resources',
      () {
        expect(Planext4uLocalizations.hasCompleteTranslation(locale), isTrue);
        for (final key in LocationOnboardingText.values) {
          final text = strings.locationOnboarding(key);
          expect(text.trim(), isNotEmpty);
          if (locale.languageCode != 'en') {
            expect(text, isNot(english.locationOnboarding(key)));
          }
        }
      },
    );

    for (final status in [
      LocationStatus.education,
      LocationStatus.permissionDenied,
      LocationStatus.permissionDeniedForever,
      LocationStatus.serviceDisabled,
      LocationStatus.offline,
      LocationStatus.unserviceable,
      LocationStatus.failure,
    ]) {
      testWidgets(
        '${locale.languageCode} $status keeps manual choice usable at 320px and 200 percent text',
        (tester) async {
          _smallViewport(tester);
          var manual = 0, gps = 0, settings = 0, retries = 0;
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              supportedLocales: Planext4uLocalizations.supportedLocales,
              localizationsDelegates:
                  Planext4uLocalizations.localizationsDelegates,
              home: Scaffold(
                body: LocationGateView(
                  state: LocationState(status: status),
                  onUseCurrent: () => gps++,
                  onChooseManual: () => manual++,
                  onRetry: () => retries++,
                  onOpenSettings: () => settings++,
                  child: const Text('selected-content'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.scrollUntilVisible(
            find.text(strings.chooseManually).hitTestable(),
            200,
            scrollable: find.byType(Scrollable).first,
            maxScrolls: 100,
          );
          await tester.tap(find.text(strings.chooseManually).hitTestable());
          await tester.pumpAndSettle();
          expect(manual, 1);
          expect(gps + settings + retries, 0);
          expect(find.text('selected-content'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      '${locale.languageCode} pending location states fit large text without extra actions',
      (tester) async {
        _smallViewport(tester);
        for (final status in [
          LocationStatus.requestingPermission,
          LocationStatus.locating,
          LocationStatus.checkingServiceability,
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              supportedLocales: Planext4uLocalizations.supportedLocales,
              localizationsDelegates:
                  Planext4uLocalizations.localizationsDelegates,
              home: Scaffold(
                body: LocationGateView(
                  state: LocationState(status: status),
                  onUseCurrent: () => fail('unexpected GPS request'),
                  onChooseManual: () => fail('unexpected manual selection'),
                  onRetry: () => fail('unexpected retry'),
                  onOpenSettings: () => fail('unexpected settings change'),
                  child: const Text('selected-content'),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));
          expect(
            find.text(
              strings.locationOnboarding(LocationOnboardingText.checkingArea),
            ),
            findsOneWidget,
          );
          expect(find.text(strings.chooseManually), findsNothing);
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}

void _smallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}
