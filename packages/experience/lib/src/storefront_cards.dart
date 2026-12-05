import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'catalog.dart';

class StorefrontCategoryTile extends StatelessWidget {
  const StorefrontCategoryTile({required this.category, this.onTap, super.key});

  final CatalogCategory category;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final icon = category.icon;
    final placeholder = Icon(Icons.grid_view_rounded, color: colors.primary);
    return SizedBox(
      width: MediaQuery.textScalerOf(context).scale(1) >= 1.6 ? 116 : 90,
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox.square(
                  dimension: 34,
                  child:
                      icon != null && !icon.isExpiredAt(DateTime.now().toUtc())
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Planext4uNetworkImage(
                            url: icon.url,
                            semanticLabel: icon.altText,
                            expiresAt: icon.expiresAt,
                            placeholder: placeholder,
                          ),
                        )
                      : placeholder,
                ),
                const SizedBox(height: 5),
                Flexible(
                  child: Text(
                    category.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium,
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

class StorefrontProductCard extends StatelessWidget {
  const StorefrontProductCard({
    required this.item,
    required this.onOpen,
    this.onAdd,
    super.key,
  });

  final CatalogItem item;
  final VoidCallback onOpen;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final seller = item.sellerName ?? item.summary;
    final now = DateTime.now().toUtc();
    final media = item.media
        .where((value) => !value.isExpiredAt(now))
        .firstOrNull;
    final canAdd = item.available && onAdd != null;
    final placeholder = ColoredBox(
      color: colors.surfaceContainerLow,
      child: Icon(
        Icons.shopping_bag_outlined,
        size: 32,
        color: colors.onSurfaceVariant,
      ),
    );
    final photo = Padding(
      padding: const EdgeInsets.all(6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: AspectRatio(
          aspectRatio: 1.32,
          child: media == null
              ? placeholder
              : Planext4uNetworkImage(
                  url: media.url,
                  semanticLabel: media.altText,
                  expiresAt: media.expiresAt,
                  variants: [
                    for (final variant in media.variants)
                      Planext4uNetworkImageVariant(
                        url: variant.url,
                        width: variant.width,
                        height: variant.height,
                      ),
                  ],
                  placeholder: placeholder,
                ),
        ),
      ),
    );
    final details = Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall,
          ),
          if (seller.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              seller,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            item.price.display(),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (!item.available)
            Text(
              'Unavailable',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: item.available ? onOpen : null,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(1);
                if (constraints.maxWidth >= 300 && scale < 1.6) {
                  return Row(
                    children: [
                      SizedBox(width: 124, child: photo),
                      Expanded(child: details),
                      if (item.available)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [photo, details],
                );
              },
            ),
          ),
          if (canAdd)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: Semantics(
                label: 'Add ${item.name} to cart',
                child: FilledButton.tonalIcon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: const Text('Add to cart'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Items in a row size to their content so prices and buttons remain reachable
/// at large font sizes and when product names wrap.
class StorefrontProductGrid extends StatelessWidget {
  const StorefrontProductGrid({
    required this.items,
    required this.buildCard,
    super.key,
  });

  final List<CatalogItem> items;
  final Widget Function(CatalogItem) buildCard;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final largeText = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
      final columns = switch (constraints.crossAxisExtent) {
        _ when largeText || items.length == 1 => 1,
        >= 920 => 4,
        >= 620 => 3,
        >= 280 => 2,
        _ => 1,
      };
      const gap = 12.0;
      final width =
          (constraints.crossAxisExtent - gap * (columns - 1)) / columns;
      return SliverList.builder(
        itemCount: (items.length + columns - 1) ~/ columns,
        itemBuilder: (context, row) => Padding(
          padding: const EdgeInsets.only(bottom: gap),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (
                var index = row * columns;
                index < (row + 1) * columns && index < items.length;
                index++
              ) ...[
                if (index % columns != 0) const SizedBox(width: gap),
                SizedBox(
                  key: ValueKey(items[index].id),
                  width: width,
                  child: buildCard(items[index]),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
