import 'package:flutter/material.dart';
import 'package:planext4u_core/planext4u_core.dart';

import 'tokens.dart';

abstract final class Planext4uTheme {
  static ThemeData get light => forRole(AppRole.customer);
  static ThemeData get dark =>
      forRole(AppRole.customer, brightness: Brightness.dark);

  static ThemeData forRole(
    AppRole role, {
    Brightness brightness = Brightness.light,
  }) {
    final isDark = brightness == Brightness.dark;
    final (
      accent,
      lightCanvas,
      lightPanel,
      lightAccentPanel,
      darkCanvas,
      lightInk,
    ) = switch (role) {
      AppRole.customer => (
        const Color(0xFF164F3B),
        const Color(0xFFFAFAF5),
        const Color(0xFFF0F3E8),
        const Color(0xFFDBEEBC),
        const Color(0xFF14201A),
        const Color(0xFF192721),
      ),
      AppRole.vendor => (
        const Color(0xFF3042A1),
        const Color(0xFFF6F7FC),
        const Color(0xFFEFF1FA),
        const Color(0xFFE2E7FF),
        const Color(0xFF161B2C),
        const Color(0xFF171E35),
      ),
      AppRole.rider => (
        const Color(0xFF135049),
        const Color(0xFFF4F8F6),
        const Color(0xFFE7F1EE),
        const Color(0xFFCAEBDA),
        const Color(0xFF111D1C),
        const Color(0xFF182825),
      ),
    };
    final paper = isDark ? darkCanvas : lightCanvas;
    final seedScheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    final scheme = seedScheme.copyWith(
      primary: isDark ? seedScheme.primary : accent,
      onPrimary: isDark ? seedScheme.onPrimary : Colors.white,
      primaryContainer: isDark ? seedScheme.primaryContainer : lightAccentPanel,
      onPrimaryContainer: isDark ? seedScheme.onPrimaryContainer : accent,
      tertiaryContainer: !isDark && role == AppRole.customer
          ? const Color(0xFFFBEAD6)
          : seedScheme.tertiaryContainer,
      onTertiaryContainer: !isDark && role == AppRole.customer
          ? const Color(0xFF743A19)
          : seedScheme.onTertiaryContainer,
      onSurface: isDark ? seedScheme.onSurface : lightInk,
      onSurfaceVariant: isDark
          ? seedScheme.onSurfaceVariant
          : Color.lerp(lightInk, Colors.white, .25),
      surface: isDark
          ? Color.alphaBlend(seedScheme.primary.withValues(alpha: .06), paper)
          : Colors.white,
      outlineVariant: isDark
          ? seedScheme.outlineVariant
          : Color.alphaBlend(lightInk.withValues(alpha: .12), Colors.white),
      surfaceContainerLow: isDark ? seedScheme.surfaceContainerLow : lightPanel,
      surfaceContainer: Color.alphaBlend(
        seedScheme.primary.withValues(alpha: .08),
        paper,
      ),
      surfaceContainerHigh: Color.alphaBlend(
        seedScheme.primary.withValues(alpha: .12),
        paper,
      ),
      surfaceContainerHighest: Color.alphaBlend(
        seedScheme.primary.withValues(alpha: .16),
        paper,
      ),
    );
    final baseTextTheme = ThemeData.from(colorScheme: scheme).textTheme.apply(
      fontFamily: Planext4uTypography.bodyFamily,
      fontFamilyFallback: const [Planext4uTypography.tamilFallbackFamily],
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
      package: Planext4uTextStyles.fontPackage,
    );
    final textTheme = baseTextTheme.copyWith(
      displayLarge: baseTextTheme.displayLarge?.copyWith(
        fontFamily: Planext4uTypography.displayFamily,
        fontWeight: FontWeight.w800,
        letterSpacing: -1.8,
      ),
      displayMedium: baseTextTheme.displayMedium?.copyWith(
        fontFamily: Planext4uTypography.displayFamily,
        fontWeight: FontWeight.w800,
      ),
      displaySmall: baseTextTheme.displaySmall?.copyWith(
        fontFamily: Planext4uTypography.displayFamily,
        fontWeight: FontWeight.w800,
      ),
      headlineLarge: baseTextTheme.headlineLarge?.copyWith(
        fontFamily: Planext4uTypography.displayFamily,
        fontWeight: FontWeight.w800,
      ),
      headlineMedium: baseTextTheme.headlineMedium?.copyWith(
        fontFamily: Planext4uTypography.displayFamily,
        fontWeight: FontWeight.w800,
        letterSpacing: -.85,
        height: 1.15,
      ),
      headlineSmall: baseTextTheme.headlineSmall?.copyWith(
        fontFamily: Planext4uTypography.displayFamily,
        fontWeight: FontWeight.w800,
        letterSpacing: -.65,
        height: 1.2,
      ),
      titleLarge: baseTextTheme.titleLarge?.copyWith(
        fontFamily: Planext4uTypography.displayFamily,
        fontWeight: FontWeight.w800,
        letterSpacing: -.4,
      ),
      titleMedium: baseTextTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -.15,
      ),
      titleSmall: baseTextTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: baseTextTheme.bodyLarge?.copyWith(
        letterSpacing: 0,
        height: 1.45,
      ),
      bodyMedium: baseTextTheme.bodyMedium?.copyWith(
        letterSpacing: 0,
        height: 1.4,
      ),
      labelLarge: baseTextTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
      ),
      labelMedium: baseTextTheme.labelMedium?.copyWith(letterSpacing: 0),
      labelSmall: baseTextTheme.labelSmall?.copyWith(letterSpacing: .1),
    );
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Planext4uRadii.control),
    );
    final fieldRadius = BorderRadius.circular(16);
    final fieldBorder = OutlineInputBorder(
      borderRadius: fieldRadius,
      borderSide: BorderSide(color: scheme.outline),
    );

    return ThemeData(
      useMaterial3: true,
      splashFactory: InkRipple.splashFactory,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: Planext4uTypography.bodyFamily,
      fontFamilyFallback: const [Planext4uTypography.tamilFallbackFamily],
      package: Planext4uTextStyles.fontPackage,
      textTheme: textTheme,
      scaffoldBackgroundColor: paper,
      focusColor: scheme.primary.withValues(alpha: .18),
      appBarTheme: AppBarTheme(
        backgroundColor: paper,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        toolbarHeight: 58,
        titleSpacing: Planext4uSpacing.x4,
        actionsPadding: const EdgeInsets.only(right: 4),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontSize: 22,
          letterSpacing: -.5,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Planext4uRadii.card),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
      ),
      listTileTheme: ListTileThemeData(
        minTileHeight: 56,
        minLeadingWidth: 24,
        horizontalTitleGap: 12,
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          color: scheme.onSurface,
        ),
        subtitleTextStyle: textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      bannerTheme: MaterialBannerThemeData(
        backgroundColor: scheme.secondaryContainer,
        dividerColor: Colors.transparent,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSecondaryContainer,
        ),
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: const StadiumBorder(),
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 23,
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => textTheme.labelSmall?.copyWith(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w600,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        useIndicator: true,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        labelStyle: textTheme.labelLarge,
        indicatorColor: scheme.primary,
        dividerColor: scheme.outlineVariant,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          padding: const EdgeInsets.symmetric(
            horizontal: Planext4uSpacing.x5,
            vertical: Planext4uSpacing.x3,
          ),
          shape: controlShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(
            horizontal: Planext4uSpacing.x5,
            vertical: Planext4uSpacing.x3,
          ),
          shape: controlShape,
          side: BorderSide(color: scheme.outlineVariant),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: controlShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Planext4uSpacing.x4,
          vertical: Planext4uSpacing.x4,
        ),
        border: fieldBorder,
        enabledBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        prefixIconColor: scheme.primary,
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerLow),
        elevation: const WidgetStatePropertyAll(0),
        constraints: const BoxConstraints(minHeight: 52),
        shape: WidgetStatePropertyAll(controlShape),
        side: WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: controlShape,
          backgroundColor: scheme.surface,
          side: BorderSide(color: scheme.outlineVariant),
          minimumSize: const Size(48, 48),
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
          textStyle: textTheme.labelLarge,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        shape: controlShape,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surface,
        selectedColor: scheme.primaryContainer,
        side: BorderSide(color: scheme.outlineVariant),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Planext4uRadii.pill),
        ),
        labelStyle: textTheme.labelMedium,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(4),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: 640),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Planext4uRadii.sheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Planext4uRadii.hero),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: controlShape,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _Planext4uPageTransitionsBuilder(
            PredictiveBackPageTransitionsBuilder(),
          ),
          TargetPlatform.iOS: _Planext4uPageTransitionsBuilder(
            CupertinoPageTransitionsBuilder(),
          ),
          TargetPlatform.macOS: _Planext4uPageTransitionsBuilder(),
          TargetPlatform.linux: _Planext4uPageTransitionsBuilder(),
          TargetPlatform.windows: _Planext4uPageTransitionsBuilder(),
          TargetPlatform.fuchsia: _Planext4uPageTransitionsBuilder(),
        },
      ),
    );
  }
}

final class _Planext4uPageTransitionsBuilder extends PageTransitionsBuilder {
  const _Planext4uPageTransitionsBuilder([
    this.delegate = const FadeForwardsPageTransitionsBuilder(),
  ]);

  final PageTransitionsBuilder delegate;

  @override
  Duration get transitionDuration => delegate.transitionDuration;

  @override
  Duration get reverseTransitionDuration => delegate.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition {
    final transition = delegate.delegatedTransition;
    if (transition == null) return null;
    return (context, animation, secondaryAnimation, allowSnapshotting, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      return transition(
        context,
        animation,
        secondaryAnimation,
        allowSnapshotting,
        child,
      );
    };
  }

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return delegate.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
