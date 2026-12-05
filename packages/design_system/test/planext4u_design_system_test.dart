import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_core/planext4u_core.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

void main() {
  test('role themes share typography and meet text contrast requirements', () {
    const fontPrefix = 'packages/${Planext4uTextStyles.fontPackage}/';
    const tamilFallback =
        '$fontPrefix${Planext4uTypography.tamilFallbackFamily}';
    for (final brightness in Brightness.values) {
      final accents = <Color>{};
      for (final role in AppRole.values) {
        final scheme = Planext4uTheme.forRole(
          role,
          brightness: brightness,
        ).colorScheme;
        accents.add(scheme.primary);
        for (final (foreground, background) in [
          (scheme.onPrimary, scheme.primary),
          (scheme.onSurfaceVariant, scheme.surface),
          (scheme.onPrimaryContainer, scheme.primaryContainer),
          (scheme.onSecondaryContainer, scheme.secondaryContainer),
          (scheme.onInverseSurface, scheme.inverseSurface),
          (scheme.inversePrimary, scheme.inverseSurface),
          (scheme.onErrorContainer, scheme.errorContainer),
        ]) {
          final luminances = [
            foreground.computeLuminance(),
            background.computeLuminance(),
          ]..sort();
          expect(
            (luminances.last + .05) / (luminances.first + .05),
            greaterThanOrEqualTo(4.5),
            reason:
                '${role.name} ${brightness.name} $foreground on $background',
          );
        }
      }
      expect(accents, hasLength(AppRole.values.length));
    }
    expect(Planext4uTheme.dark.brightness, Brightness.dark);
    expect(
      Planext4uTheme.light.textTheme.headlineMedium?.fontFamily,
      '$fontPrefix${Planext4uTypography.displayFamily}',
    );
    expect(
      Planext4uTheme.light.textTheme.bodyMedium?.fontFamily,
      '$fontPrefix${Planext4uTypography.bodyFamily}',
    );
    expect(
      Planext4uTheme.light.textTheme.bodyMedium?.fontFamilyFallback,
      contains(tamilFallback),
    );
    for (final theme in [Planext4uTheme.light, Planext4uTheme.dark]) {
      expect(
        theme.textButtonTheme.style?.textStyle?.resolve({})?.fontFamilyFallback,
        contains(tamilFallback),
      );
      expect(
        theme.filledButtonTheme.style?.textStyle
            ?.resolve({})
            ?.fontFamilyFallback,
        contains(tamilFallback),
      );
      expect(
        theme.outlinedButtonTheme.style?.textStyle
            ?.resolve({})
            ?.fontFamilyFallback,
        contains(tamilFallback),
      );
    }
    expect(
      Planext4uTextStyles.identifier.fontFamily,
      '$fontPrefix${Planext4uTypography.identifierFamily}',
    );
  });

  testWidgets('section picker keeps long labels operable on compact screens', (
    tester,
  ) async {
    String? selection;
    await tester.pumpWidget(
      MaterialApp(
        theme: Planext4uTheme.dark,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SizedBox(
                width: 280,
                child: Planext4uSectionPicker<String>(
                  choices: const [
                    (
                      value: 'offers',
                      label: 'Available offers',
                      icon: Icons.sensors_outlined,
                    ),
                    (
                      value: 'active',
                      label: 'Active delivery jobs',
                      icon: Icons.route_outlined,
                    ),
                    (
                      value: 'history',
                      label: 'Delivery history',
                      icon: Icons.history_rounded,
                    ),
                  ],
                  selected: 'offers',
                  onChanged: (value) => selection = value,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(find.text('Active delivery jobs')).dy,
      greaterThan(tester.getTopLeft(find.text('Available offers')).dy),
    );
    await tester.tap(find.text('Active delivery jobs'));
    expect(selection, 'active');
  });

  test('generated foundations preserve the approved scale', () {
    expect(Planext4uSpacing.x4, 16);
    expect(Planext4uRadii.control, 16);
    expect(Planext4uRadii.card, 20);
    expect(Planext4uMotion.fast, const Duration(milliseconds: 200));
    expect(Planext4uBreakpoints.tablet, 768);
  });

  testWidgets('foundation shell exposes role and environment semantics', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Planext4uFoundationApp(
        role: AppRole.customer,
        environmentLabel: 'staging',
      ),
    );

    expect(find.text('Customer application'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Build environment: staging',
      ),
      findsOneWidget,
    );
    expect(find.text('Customer shell ready'), findsOneWidget);
  });

  testWidgets('buttons meet the 48 pixel interaction target', (tester) async {
    await tester.pumpWidget(
      _testApp(
        const Center(
          child: Planext4uButton(label: 'Continue', onPressed: _noop),
        ),
      ),
    );

    final size = tester.getSize(find.byType(FilledButton));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
  });

  testWidgets('status conveys its meaning without colour alone', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _testApp(
          const Planext4uStatusPill(
            label: 'Verified',
            tone: Planext4uStatusTone.success,
          ),
        ),
      );

      expect(find.bySemanticsLabel('Status: Verified'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('status remains readable in a compact product card', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testApp(
        const SizedBox(
          width: 72,
          child: Planext4uStatusPill(
            label: 'Available',
            tone: Planext4uStatusTone.success,
          ),
        ),
      ),
    );

    expect(find.text('Available'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('campaign and benefit components fit narrow large-text layouts', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _testApp(
          SizedBox(
            width: 390,
            height: 500,
            child: ListView(
              children: const [
                Planext4uCampaignHero(
                  title: 'Smart shopping, everyday.',
                  subtitle: 'Everything you need from trusted local sellers.',
                  actionLabel: 'Start shopping',
                  onAction: _noop,
                ),
                SizedBox(height: Planext4uSpacing.x3),
                Planext4uBenefitStrip(
                  items: [
                    Planext4uBenefitItem(
                      title: 'Secure shopping',
                      subtitle: 'Protected payments and privacy',
                      icon: Icons.verified_user_outlined,
                    ),
                    Planext4uBenefitItem(
                      title: 'Fast delivery',
                      subtitle: 'Live fulfilment updates',
                      icon: Icons.local_shipping_outlined,
                    ),
                  ],
                ),
              ],
            ),
          ),
          textScale: 1.3,
        ),
      );

      expect(
        find.bySemanticsLabel(
          RegExp(
            r'^Smart shopping, everyday\. Everything you need from trusted local sellers\.',
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('Secure shopping'), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('discovery and commerce components fit at 200% text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testApp(
        SizedBox(
          width: 390,
          height: 760,
          child: ListView(
            key: const ValueKey('a11y-discovery-list'),
            children: const [
              Planext4uCampaignHero(
                title: 'Smart shopping, everyday.',
                subtitle: 'Everything you need from trusted local sellers.',
                actionLabel: 'Start shopping',
                onAction: _noop,
              ),
              SizedBox(height: Planext4uSpacing.x3),
              Planext4uBenefitStrip(
                items: [
                  Planext4uBenefitItem(
                    title: 'Secure shopping',
                    subtitle: 'Protected payments and privacy',
                    icon: Icons.verified_user_outlined,
                  ),
                ],
              ),
              SizedBox(height: Planext4uSpacing.x3),
              SizedBox(
                height: 520,
                child: Planext4uProductCard(
                  name: 'Synthetic neighbourhood essentials basket',
                  vendor: 'Verified local seller',
                  price: '₹1,249.00',
                  status: 'Available',
                  onPressed: _noop,
                  onFavorite: _noop,
                  onAddToCart: _noop,
                ),
              ),
            ],
          ),
        ),
        textScale: 2,
      ),
    );

    for (var index = 0; index < 4; index++) {
      await tester.drag(
        find.byKey(const ValueKey('a11y-discovery-list')),
        const Offset(0, -360),
      );
      await tester.pumpAndSettle();
    }
    expect(
      find.byTooltip('Add Synthetic neighbourhood essentials basket to cart'),
      findsOneWidget,
    );
    expect(
      find.byTooltip(
        'Add Synthetic neighbourhood essentials basket to favourites',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final state in Planext4uViewState.values) {
    testWidgets('$state keeps its action reachable in a short large-text panel', (
      tester,
    ) async {
      var actions = 0;
      await tester.pumpWidget(
        _testApp(
          SizedBox(
            width: 320,
            height: 200,
            child: Planext4uStatePanel(
              state: state,
              title: 'இருப்பிடச் சரிபார்ப்பு',
              message:
                  'A long explanation remains readable when the available height is reduced by navigation or a keyboard.',
              actionLabel: 'Continue manually',
              onAction: () => actions++,
            ),
          ),
          textScale: 2,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      if (state == Planext4uViewState.loading) {
        expect(
          tester
              .widget<CircularProgressIndicator>(
                find.byType(CircularProgressIndicator),
              )
              .semanticsLabel,
          'இருப்பிடச் சரிபார்ப்பு',
        );
      }
      await tester.scrollUntilVisible(
        find.text('Continue manually').hitTestable(),
        100,
        scrollable: find.byType(Scrollable),
      );
      await tester.tap(find.text('Continue manually').hitTestable());
      await tester.pump();
      expect(actions, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$state has a stable accessible rendering at 130% text', (
      tester,
    ) async {
      await tester.pumpWidget(
        _testApp(
          Planext4uStatePanel(
            state: state,
            title: 'Synthetic state',
            message:
                'The application explains this state and the next safe action.',
            actionLabel: 'Try again',
            onAction: _noop,
          ),
          textScale: 1.3,
        ),
      );
      await tester.pump();

      expect(find.text('Synthetic state'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('visible catalogue meets automated accessibility guidelines', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _catalogueApp(brightness: Brightness.light, textScale: 1.3),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester, meetsGuideline(androidTapTargetGuideline));
      expect(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(tester, meetsGuideline(textContrastGuideline));
    } finally {
      semantics.dispose();
    }
  });
}

Widget _testApp(Widget child, {double textScale = 1}) => MaterialApp(
  theme: Planext4uTheme.light,
  builder: (context, renderedChild) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: renderedChild!,
  ),
  home: Scaffold(body: Center(child: child)),
);

Widget _catalogueApp({
  required Brightness brightness,
  required double textScale,
}) => MaterialApp(
  theme: Planext4uTheme.light,
  darkTheme: Planext4uTheme.dark,
  themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: const Planext4uWidgetCatalogue(),
);

void _noop() {}
