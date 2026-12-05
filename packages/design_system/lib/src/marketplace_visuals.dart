import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'adaptive_experience.dart';
import 'tokens.dart';

/// Original editorial category photography. It never substitutes for a seller's
/// uploaded product photograph without an explicit illustration label.
class Planext4uEditorialImage extends StatelessWidget {
  const Planext4uEditorialImage({required this.tile, this.label, super.key});
  final int tile;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final index = tile.clamp(0, 3);
    return Semantics(
      image: true,
      label: label ?? 'Category illustration',
      child: ExcludeSemantics(
        child: ClipRect(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final side = math.max(
                constraints.maxWidth,
                constraints.maxHeight,
              );
              return Stack(
                children: [
                  Positioned(
                    left:
                        -(index % 2 * side + (side - constraints.maxWidth) / 2),
                    top:
                        -(index ~/ 2 * side +
                            (side - constraints.maxHeight) / 2),
                    width: side * 2,
                    height: side * 2,
                    child: Image.asset(
                      'assets/images/marketplace_atlas_v1.png',
                      package: 'planext4u_design_system',
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class Planext4uIllustratedProductFallback extends StatelessWidget {
  const Planext4uIllustratedProductFallback({this.tile = 0, super.key});
  final int tile;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Planext4uEditorialImage(
        tile: tile,
        label: 'Category illustration. Product photograph not supplied.',
      ),
      Positioned(
        bottom: 8,
        right: 8,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .92),
            borderRadius: BorderRadius.circular(5),
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: Text(
              'Illustration',
              style: TextStyle(fontSize: 9, color: Color(0xFF33443D)),
            ),
          ),
        ),
      ),
    ],
  );
}

class Planext4uCompactBenefits extends StatelessWidget {
  const Planext4uCompactBenefits({required this.items, super.key});
  final List<
    ({String title, String subtitle, IconData icon, VoidCallback? onTap})
  >
  items;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 16,
    runSpacing: 8,
    children: [
      for (final item in items)
        Semantics(
          label: '${item.title}. ${item.subtitle}',
          button: item.onTap != null,
          child: InkWell(
            onTap: item.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item.icon,
                    size: 15,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    item.title,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

class Planext4uCategoryTile extends StatelessWidget {
  const Planext4uCategoryTile({
    required this.label,
    required this.tile,
    this.onTap,
    this.compact = false,
    super.key,
  });
  final String label;
  final int tile;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: label,
    child: Opacity(
      opacity: onTap == null ? .45 : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: compact ? 1.2 : 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Planext4uEditorialImage(
                  tile: tile,
                  label: '$label category',
                ),
              ),
            ),
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class Planext4uDiscoverySearch extends StatelessWidget {
  const Planext4uDiscoverySearch({
    this.onTap,
    this.label = 'Search products and local stores',
    this.inHeader = false,
    super.key,
  });
  final VoidCallback? onTap;
  final String label;
  final bool inHeader;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(Planext4uRadii.control);
    return Material(
      color: inHeader ? colors.surfaceContainerLow : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: inHeader ? 8 : 12,
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded, color: colors.primary, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The storefront's lead image. Text stays native, including at large sizes.
class Planext4uNeighbourhoodHero extends StatelessWidget {
  const Planext4uNeighbourhoodHero({
    required this.title,
    required this.actionLabel,
    required this.onAction,
    this.actionKey,
    this.description,
    super.key,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;
  final Key? actionKey;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final showImage =
            !Planext4uExperiencePolicy.dataSaverOf(context) &&
            constraints.maxWidth >= 270 &&
            MediaQuery.textScalerOf(context).scale(1) < 1.45;
        return ClipRRect(
          borderRadius: BorderRadius.circular(Planext4uRadii.hero),
          child: ColoredBox(
            color: const Color(0xFF0D3024),
            child: Stack(
              children: [
                if (showImage)
                  Positioned.fill(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          'assets/images/neighbourhood-market-v1.jpg',
                          package: 'planext4u_design_system',
                          fit: BoxFit.cover,
                          alignment: Alignment.centerRight,
                          excludeFromSemantics: true,
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: AlignmentDirectional.centerStart,
                              end: AlignmentDirectional.centerEnd,
                              colors: [Color(0xEB0B251C), Color(0x000B251C)],
                              stops: [.16, .87],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 22, 16, 18),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: showImage ? 124 : 0,
                      maxWidth: showImage ? constraints.maxWidth * .57 : 480,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: Colors.white,
                              letterSpacing: -.9,
                            ),
                          ),
                        ),
                        if (description case final detail?) ...[
                          const SizedBox(height: 6),
                          Text(
                            detail,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: const Color(0xFFE3F0E8),
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        FilledButton(
                          key: actionKey,
                          onPressed: onAction,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFE5F4D6),
                            foregroundColor: const Color(0xFF163423),
                          ),
                          child: Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(actionLabel),
                              const ExcludeSemantics(
                                child: Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class Planext4uEditorialCampaign extends StatelessWidget {
  const Planext4uEditorialCampaign({
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.compact = false,
    super.key,
  });
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final large =
        MediaQuery.textScalerOf(context).scale(1) >= (compact ? 1.5 : 1.6);
    final copy = Padding(
      padding: EdgeInsets.all(compact ? 14 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: compact ? 20 : 22,
              height: 1.15,
              letterSpacing: -.8,
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: compact ? 4 : 8),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
          ),
          if (actionLabel?.isNotEmpty == true) ...[
            SizedBox(height: compact ? 2 : 12),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
              ),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  Text(
                    actionLabel!,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    final art = SizedBox(
      height: compact ? 148 : 190,
      child: const Planext4uEditorialImage(
        tile: 0,
        label: 'Fresh grocery category illustration',
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: ColoredBox(
        color: dark
            ? theme.colorScheme.surfaceContainerLow
            : const Color(0xFFF6EDDE),
        child: large
            ? Column(children: [art, copy])
            : Row(
                children: [
                  Expanded(flex: 3, child: copy),
                  Expanded(flex: 2, child: art),
                ],
              ),
      ),
    );
  }
}
