import 'package:flutter/material.dart';

import 'adaptive_experience.dart';
import 'components.dart';
import 'marketplace_visuals.dart';
import 'tokens.dart';

/// Keeps forms and settings readable on wide devices without changing the
/// scroll, focus, or navigation ownership of the page passed in.
class Planext4uReadingPane extends StatelessWidget {
  const Planext4uReadingPane({
    required this.child,
    this.maxWidth = 640,
    super.key,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Anchors the current step's primary controls while the page scrolls.
class Planext4uActionBar extends StatelessWidget {
  const Planext4uActionBar({
    required this.child,
    this.maxWidth = 640,
    super.key,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      ),
    );
  }
}

/// Separates the payable amount from the next step in a transaction footer.
class Planext4uPriceAction extends StatelessWidget {
  const Planext4uPriceAction({
    required this.label,
    required this.amount,
    required this.action,
    super.key,
  });

  final String label;
  final String amount;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelMedium),
        Text(
          amount,
          style: theme.textTheme.titleLarge?.copyWith(
            fontFeatures: Planext4uTextStyles.identifier.fontFeatures,
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 310 ||
            MediaQuery.textScalerOf(context).scale(1) >= 1.45) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [total, const SizedBox(height: 8), action],
          );
        }
        return Row(
          children: [
            Flexible(child: total),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: action),
          ],
        );
      },
    );
  }
}

/// A decorative supporting glyph. The surrounding content labels its purpose.
class Planext4uIconTile extends StatelessWidget {
  const Planext4uIconTile(
    this.icon, {
    this.size = 40,
    this.background,
    this.foreground,
    super.key,
  });

  final IconData icon;
  final double size;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background ?? colors.primaryContainer,
          borderRadius: BorderRadius.circular(size * .3),
        ),
        child: Icon(
          icon,
          color: foreground ?? colors.onPrimaryContainer,
          size: size * .52,
        ),
      ),
    );
  }
}

/// A content introduction. Use illustration for discovery, and an icon for
/// confirmations or settings that need a more compact treatment.
class Planext4uPageLead extends StatelessWidget {
  const Planext4uPageLead({
    required this.title,
    required this.icon,
    this.description,
    this.illustrationTile,
    this.imageAsset,
    super.key,
  });

  final String title;
  final IconData icon;
  final String? description;
  final int? illustrationTile;
  final String? imageAsset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: theme.textTheme.headlineMedium),
        ),
        if (description case final detail?) ...[
          const SizedBox(height: Planext4uSpacing.x2),
          Text(
            detail,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final tile = illustrationTile;
        final showImage =
            (tile != null || imageAsset != null) &&
            constraints.maxWidth >= 270 &&
            !Planext4uExperiencePolicy.dataSaverOf(context) &&
            MediaQuery.textScalerOf(context).scale(1) < 1.6;
        if (showImage) {
          return Material(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    20,
                    20,
                    constraints.maxWidth * .34 + 14,
                    20,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 92),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      heightFactor: 1,
                      child: titleBlock,
                    ),
                  ),
                ),
                PositionedDirectional(
                  top: 0,
                  bottom: 0,
                  end: 0,
                  width: constraints.maxWidth * .34,
                  child: ExcludeSemantics(
                    child: switch (imageAsset) {
                      final asset? => Image.asset(
                        'assets/images/$asset',
                        package: 'planext4u_design_system',
                        fit: BoxFit.cover,
                      ),
                      null => Planext4uEditorialImage(tile: tile!),
                    },
                  ),
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: Planext4uSpacing.x2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Planext4uIconTile(icon, size: 46),
              const SizedBox(width: Planext4uSpacing.x3),
              Expanded(child: titleBlock),
            ],
          ),
        );
      },
    );
  }
}

/// A full-width action that keeps its title and supporting detail visible
/// when a device uses narrow layout constraints or larger text.
class Planext4uActionTile extends StatelessWidget {
  const Planext4uActionTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.detail,
    this.prominent = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback onTap;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      color: prominent ? colors.primary : colors.surface,
      shape: prominent
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Planext4uRadii.card),
            )
          : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 14, 12, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Planext4uIconTile(
                icon,
                background: prominent
                    ? colors.onPrimary.withValues(alpha: .15)
                    : colors.surfaceContainerLow,
                foreground: prominent ? colors.onPrimary : colors.primary,
              ),
              const SizedBox(width: Planext4uSpacing.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: prominent ? colors.onPrimary : null,
                      ),
                    ),
                    if (detail case final subtitle?) ...[
                      const SizedBox(height: Planext4uSpacing.x1),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: prominent
                              ? colors.onPrimary
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: Planext4uSpacing.x2),
              ExcludeSemantics(
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: prominent ? colors.onPrimary : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Switches between related views without making the selector look like a filter.
class Planext4uSectionPicker<T> extends StatelessWidget {
  const Planext4uSectionPicker({
    required this.choices,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<({T value, String label, IconData icon})> choices;
  final T selected;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final stacked =
            constraints.maxWidth < choices.length * 96 || scale >= 1.45;
        final buttons = [
          for (final choice in choices)
            Semantics(
              selected: choice.value == selected,
              child: TextButton(
                onPressed: onChanged == null
                    ? null
                    : () => onChanged!(choice.value),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 7,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Planext4uRadii.control),
                  ),
                  backgroundColor: choice.value == selected
                      ? colors.primary
                      : Colors.transparent,
                  foregroundColor: choice.value == selected
                      ? colors.onPrimary
                      : colors.onSurfaceVariant,
                  disabledBackgroundColor: choice.value == selected
                      ? colors.primaryContainer
                      : Colors.transparent,
                  disabledForegroundColor: colors.onSurfaceVariant,
                ),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ExcludeSemantics(child: Icon(choice.icon, size: 17)),
                    Text(choice.label, textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
        ];
        return DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: buttons,
                  )
                : Row(
                    children: [
                      for (final button in buttons) Expanded(child: button),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// Preserves platform navigation semantics and provides room for large labels.
class Planext4uNavigationBar extends StatelessWidget {
  const Planext4uNavigationBar({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
    super.key,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationDestination> destinations;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final width = MediaQuery.sizeOf(context).width;
    final compactLabels =
        scale >= 1.6 ||
        (width < 360 && scale > 1.15) ||
        (width < 480 && destinations.length >= 5 && scale >= 1.4);
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 1),
        child: NavigationBar(
          animationDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : Planext4uMotion.fast,
          height: switch (scale) {
            >= 1.8 => 100,
            > 1.15 => 80,
            _ => 64,
          },
          labelBehavior: compactLabels
              ? NavigationDestinationLabelBehavior.onlyShowSelected
              : NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: selectedIndex,
          onDestinationSelected: onDestinationSelected,
          destinations: destinations,
        ),
      ),
    );
  }
}

/// A single focal area for a status, a balance, or a sign-in page.
class Planext4uSummaryHeader extends StatelessWidget {
  const Planext4uSummaryHeader({
    required this.title,
    required this.icon,
    this.label,
    this.description,
    this.emphasized = false,
    super.key,
  });

  final String title;
  final IconData icon;
  final String? label;
  final String? description;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = emphasized
        ? colors.onPrimary
        : colors.onPrimaryContainer;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Planext4uSpacing.x5),
      decoration: BoxDecoration(
        color: emphasized ? colors.primary : colors.primaryContainer,
        borderRadius: BorderRadius.circular(Planext4uRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (label case final text?) ...[
                      Text(
                        text,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: foreground,
                        ),
                      ),
                      const SizedBox(height: Planext4uSpacing.x2),
                    ],
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: foreground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Planext4uSpacing.x3),
              Planext4uIconTile(
                icon,
                size: 40,
                background: foreground.withValues(alpha: .12),
                foreground: foreground,
              ),
            ],
          ),
          if (description case final text?) ...[
            const SizedBox(height: Planext4uSpacing.x2),
            Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
            ),
          ],
        ],
      ),
    );
  }
}

/// A group of related facts that can be scanned as a single section.
class Planext4uDetailGroup extends StatelessWidget {
  const Planext4uDetailGroup({
    required this.title,
    required this.children,
    super.key,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Planext4uSectionHeader(title: title),
      const SizedBox(height: Planext4uSpacing.x3),
      const Divider(height: 1),
      for (final child in children) ...[child, const Divider(height: 1)],
    ],
  );
}

/// Connects real activity events in the order supplied by the feature.
class Planext4uTimeline extends StatelessWidget {
  const Planext4uTimeline({
    required this.title,
    required this.events,
    super.key,
  });

  final String title;
  final List<({String title, String? detail})> events;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Planext4uSectionHeader(title: title),
        const SizedBox(height: Planext4uSpacing.x2),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < events.length; index++)
                  Stack(
                    children: [
                      PositionedDirectional(
                        start: 9,
                        top: index == 0 ? 20 : 0,
                        bottom: index == events.length - 1 ? null : 0,
                        height: index == events.length - 1
                            ? (index == 0 ? 0 : 20)
                            : null,
                        width: 2,
                        child: ColoredBox(color: colors.outlineVariant),
                      ),
                      PositionedDirectional(
                        start: 2,
                        top: 12,
                        child: ExcludeSemantics(
                          child: Icon(
                            Icons.check_circle,
                            size: 16,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          32,
                          10,
                          0,
                          10,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              events[index].title,
                              style: theme.textTheme.titleSmall,
                            ),
                            if (events[index].detail case final detail?)
                              Text(
                                detail,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
