import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'catalog.dart';
import 'catalog_location_widgets.dart';
import 'customer_advertising.dart';
import 'commerce.dart';
import 'marketplace.dart';
import 'localization.dart';
import 'storefront_cards.dart';

final class MarketplaceExploreScreen extends StatefulWidget {
  const MarketplaceExploreScreen({
    required this.controller,
    required this.onItemSelected,
    this.advertisementBuilder,
    this.autofocusSearch = false,
    super.key,
  });

  final CustomerAdvertisementBuilder? advertisementBuilder;
  final MarketplaceController controller;
  final ValueChanged<String> onItemSelected;
  final bool autofocusSearch;

  @override
  State<MarketplaceExploreScreen> createState() =>
      _MarketplaceExploreScreenState();
}

final class _MarketplaceExploreScreenState
    extends State<MarketplaceExploreScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _suggestionTimer;
  bool _showSuggestions = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _search.text = widget.controller.state.query;
    _searchFocus.addListener(_focusChanged);
    if (widget.controller.state.status == MarketplaceStatus.idle) {
      widget.controller.discover();
    }
  }

  @override
  void didUpdateWidget(MarketplaceExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _search.text = widget.controller.state.query;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _searchFocus.removeListener(_focusChanged);
    _searchFocus.dispose();
    _suggestionTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _focusChanged() {
    if (!mounted) return;
    setState(() => _showSuggestions = _searchFocus.hasFocus);
    if (_searchFocus.hasFocus) {
      unawaited(widget.controller.suggest(_search.text));
    }
  }

  void _suggest(String value) {
    _suggestionTimer?.cancel();
    _suggestionTimer = Timer(
      const Duration(milliseconds: 250),
      () => widget.controller.suggest(value),
    );
  }

  void _submit(String value) {
    _suggestionTimer?.cancel();
    _searchFocus.unfocus();
    setState(() => _showSuggestions = false);
    widget.controller.discover(value);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final strings = Planext4uLocalizations.of(context);
    final locations = widget.controller.locations;
    final colors = Theme.of(context).colorScheme;
    return Planext4uReadingPane(
      maxWidth: 1060,
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(
            child: Column(
              children: [
                if (locations != null &&
                    (locations.scope.requiresLocation || locations.failed))
                  CatalogLocationControl(controller: locations),
                Padding(
                  padding: const EdgeInsets.all(Planext4uSpacing.x4),
                  child: SearchBar(
                    key: const ValueKey('marketplace-search-field'),
                    controller: _search,
                    focusNode: _searchFocus,
                    autoFocus: widget.autofocusSearch,
                    hintText: strings.searchLocal,
                    leading: Icon(Icons.search_rounded, color: colors.primary),
                    trailing: [
                      ValueListenableBuilder(
                        valueListenable: _search,
                        builder: (context, entry, _) => entry.text.isEmpty
                            ? const SizedBox.shrink()
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _search.clear();
                                  _submit('');
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ],
                    onChanged: _suggest,
                    onSubmitted: _submit,
                  ),
                ),
                if (_showSuggestions) _suggestions(state),
                if (state.categories.isNotEmpty)
                  SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(1) >= 1.6
                        ? 60
                        : 48,
                    child: ListView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Planext4uSpacing.x4,
                      ),
                      scrollDirection: Axis.horizontal,
                      children: [
                        ChoiceChip(
                          label: Text(strings.allCategories),
                          selected: state.selectedCategoryId == null,
                          onSelected: (_) =>
                              widget.controller.selectCategory(null),
                        ),
                        const SizedBox(width: Planext4uSpacing.x2),
                        for (final category in state.categories) ...[
                          ChoiceChip(
                            label: Text(category.name),
                            selected: state.selectedCategoryId == category.id,
                            onSelected: (_) =>
                                widget.controller.selectCategory(category.id),
                          ),
                          const SizedBox(width: Planext4uSpacing.x2),
                        ],
                      ],
                    ),
                  ),
                if (state.categories.isNotEmpty)
                  const SizedBox(height: Planext4uSpacing.x2),
              ],
            ),
          ),
        ],
        body: _results(state),
      ),
    );
  }

  Widget _suggestions(MarketplaceState state) {
    final recent = widget.controller.recentQueries;
    if (state.suggesting && state.suggestions.isEmpty) {
      return const LinearProgressIndicator();
    }
    if (state.suggestions.isEmpty && recent.isEmpty) {
      return const SizedBox.shrink();
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 280),
      child: Card(
        margin: const EdgeInsets.fromLTRB(
          Planext4uSpacing.x4,
          0,
          Planext4uSpacing.x4,
          Planext4uSpacing.x2,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            if (_search.text.trim().isEmpty && recent.isNotEmpty) ...[
              ListTile(
                title: const Text('Recent searches'),
                trailing: TextButton(
                  onPressed: widget.controller.clearRecentQueries,
                  child: const Text('Clear'),
                ),
              ),
              for (final query in recent)
                ListTile(
                  leading: const Icon(Icons.history),
                  title: Text(query),
                  onTap: () {
                    _search.text = query;
                    _submit(query);
                  },
                ),
            ],
            for (final suggestion in state.suggestions)
              ListTile(
                leading: Icon(switch (suggestion.type) {
                  DiscoverySuggestionType.trending => Icons.trending_up,
                  DiscoverySuggestionType.product =>
                    Icons.shopping_bag_outlined,
                  DiscoverySuggestionType.vendor => Icons.storefront_outlined,
                  DiscoverySuggestionType.tag => Icons.tag,
                }),
                title: Text(suggestion.label),
                subtitle: suggestion.subtitle == null
                    ? null
                    : Text(suggestion.subtitle!),
                onTap: () {
                  if (suggestion.itemId != null) {
                    _searchFocus.unfocus();
                    widget.onItemSelected(suggestion.itemId!);
                  } else {
                    _search.text = suggestion.label;
                    _submit(suggestion.label);
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _results(MarketplaceState state) {
    if (state.status == MarketplaceStatus.loading && state.results.isEmpty) {
      return const Planext4uStatePanel(
        state: Planext4uViewState.loading,
        title: 'Finding nearby products',
        message: 'Checking local availability and current prices.',
      );
    }
    if (state.status == MarketplaceStatus.failure && state.results.isEmpty) {
      return Planext4uStatePanel(
        state: Planext4uViewState.error,
        title: 'Search is unavailable',
        message: 'Try again without losing your query.',
        actionLabel: 'Try again',
        onAction: () => widget.controller.discover(_search.text),
      );
    }
    if (state.status == MarketplaceStatus.empty) {
      return Planext4uStatePanel(
        state: Planext4uViewState.empty,
        title: 'No matching products',
        message: 'Check the spelling or browse all nearby products.',
        actionLabel: 'Browse all',
        onAction: () {
          _search.clear();
          widget.controller.selectCategory(null, query: '');
        },
      );
    }
    final selectedCategory = state.categories
        .where((category) => category.id == state.selectedCategoryId)
        .firstOrNull;
    final searchSummary = [
      if (state.query.trim().isNotEmpty) '“${state.query.trim()}”',
      if (selectedCategory != null) selectedCategory.name,
    ].join(' · ');
    return RefreshIndicator(
      onRefresh: () => widget.controller.discover(state.query),
      child: CustomScrollView(
        key: const PageStorageKey('shop-results'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Planext4uSectionHeader(
                title: state.query.trim().isEmpty
                    ? 'Nearby products'
                    : 'Search results',
                subtitle: searchSummary.isEmpty ? null : searchSummary,
              ),
            ),
          ),
          if (widget.advertisementBuilder case final advertisement?)
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: Planext4uSpacing.x4,
              ),
              sliver: SliverToBoxAdapter(
                child: advertisement(
                  context,
                  CustomerAdvertisingPlacement.catalog,
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            sliver: StorefrontProductGrid(
              items: state.results,
              buildCard: (item) => StorefrontProductCard(
                item: item,
                onOpen: () => widget.onItemSelected(item.id),
              ),
            ),
          ),
          if (state.hasMore)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: Planext4uSpacing.x6),
                child: Center(
                  child: state.loadingMore
                      ? const CircularProgressIndicator()
                      : OutlinedButton.icon(
                          onPressed: widget.controller.loadMore,
                          icon: const Icon(Icons.expand_more),
                          label: const Text('Load more'),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

final class ProductDetailScreen extends StatefulWidget {
  const ProductDetailScreen({
    required this.itemId,
    required this.marketplace,
    required this.cart,
    required this.onViewCart,
    super.key,
  });

  final String itemId;
  final MarketplaceController marketplace;
  final CartController cart;
  final VoidCallback onViewCart;

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

final class _ProductDetailScreenState extends State<ProductDetailScreen> {
  String? _variantId;
  var _section = _ProductSection.description;

  @override
  void initState() {
    super.initState();
    widget.marketplace.addListener(_changed);
    widget.cart.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.marketplace.openItem(widget.itemId);
    });
  }

  @override
  void didUpdateWidget(ProductDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.marketplace, widget.marketplace)) {
      oldWidget.marketplace.removeListener(_changed);
      widget.marketplace.addListener(_changed);
    }
    if (!identical(oldWidget.cart, widget.cart)) {
      oldWidget.cart.removeListener(_changed);
      widget.cart.addListener(_changed);
    }
    if (!identical(oldWidget.marketplace, widget.marketplace) ||
        oldWidget.itemId != widget.itemId) {
      _variantId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(widget.marketplace.openItem(widget.itemId));
      });
    }
  }

  @override
  void dispose() {
    widget.marketplace.removeListener(_changed);
    widget.cart.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  CatalogVariant? _selected(CatalogItem item) {
    if (item.variants.isEmpty) return null;
    return item.variants.firstWhere(
      (variant) => variant.id == _variantId,
      orElse: () => item.variants.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.marketplace.state;
    final item = state.selectedItem?.id == widget.itemId
        ? state.selectedItem
        : null;
    final selected = item == null ? null : _selected(item);
    return Scaffold(
      appBar: AppBar(title: const Text('Product details')),
      body: Planext4uReadingPane(
        maxWidth: 900,
        child: item == null ? _productState(state) : _product(item, selected),
      ),
      bottomNavigationBar: item == null
          ? null
          : Planext4uActionBar(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stack =
                      constraints.maxWidth < 290 ||
                      MediaQuery.textScalerOf(context).scale(1) >= 1.6;
                  final width = stack
                      ? constraints.maxWidth
                      : (constraints.maxWidth - Planext4uSpacing.x3) / 2;
                  return Wrap(
                    spacing: Planext4uSpacing.x3,
                    runSpacing: Planext4uSpacing.x2,
                    children: [
                      SizedBox(
                        width: width,
                        child: OutlinedButton.icon(
                          onPressed: selected?.available == true
                              ? () => _add(selected!)
                              : null,
                          icon: const Icon(Icons.add_shopping_cart_rounded),
                          label: const Text('Add to cart'),
                        ),
                      ),
                      SizedBox(
                        width: width,
                        child: FilledButton(
                          onPressed: selected?.available == true
                              ? () async {
                                  if (await _add(selected!)) {
                                    widget.onViewCart();
                                  }
                                }
                              : null,
                          child: const Text('Buy now'),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
    );
  }

  Widget _productState(MarketplaceState state) {
    if (state.status != MarketplaceStatus.loading) {
      return Planext4uStatePanel(
        state: Planext4uViewState.error,
        title: 'Product unavailable',
        message: 'Refresh to check this product again.',
        actionLabel: 'Try again',
        onAction: () => widget.marketplace.openItem(widget.itemId),
      );
    }
    return const Planext4uStatePanel(
      state: Planext4uViewState.loading,
      title: 'Loading product',
      message: 'Checking current variants, price and availability.',
    );
  }

  Widget _product(CatalogItem item, CatalogVariant? selected) {
    final price = selected?.price ?? item.price;
    final originalPrice = selected?.compareAtPrice;
    final compare =
        originalPrice != null &&
            originalPrice.amountMinor > price.amountMinor &&
            originalPrice.amountMinor > 0
        ? originalPrice
        : null;
    final theme = Theme.of(context);
    final details = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Planext4uSpacing.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: Planext4uSpacing.x3),
          Semantics(
            header: true,
            child: Text(item.name, style: theme.textTheme.headlineMedium),
          ),
          if (item.sellerName case final name? when name.isNotEmpty) ...[
            const SizedBox(height: Planext4uSpacing.x1),
            Text(
              name,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: Planext4uSpacing.x2),
          Wrap(
            spacing: Planext4uSpacing.x2,
            runSpacing: Planext4uSpacing.x2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (item.ratingAverage case final rating?)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        Icons.star_rounded,
                        size: 19,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${rating.toStringAsFixed(1)} · ${item.reviewCount} reviews',
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                  ],
                ),
              if (item.verifiedLocalSeller)
                const Planext4uStatusPill(
                  label: 'Verified local seller',
                  tone: Planext4uStatusTone.success,
                ),
            ],
          ),
          const SizedBox(height: Planext4uSpacing.x3),
          Wrap(
            spacing: Planext4uSpacing.x2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                price.display(),
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontFeatures: Planext4uTextStyles.identifier.fontFeatures,
                ),
              ),
              if (compare != null)
                Text(
                  compare.display(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              if (compare != null)
                Planext4uStatusPill(
                  label:
                      '${(((compare.amountMinor - price.amountMinor) * 100) / compare.amountMinor).round()}% off',
                  tone: Planext4uStatusTone.success,
                ),
            ],
          ),
          if (item.variants.isNotEmpty) ...[
            const SizedBox(height: Planext4uSpacing.x4),
            Text('Size', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: Planext4uSpacing.x2),
            Wrap(
              spacing: Planext4uSpacing.x2,
              children: [
                for (final variant in item.variants)
                  ChoiceChip(
                    label: Text(variant.label),
                    selected: selected?.id == variant.id,
                    onSelected: variant.available
                        ? (_) => setState(() => _variantId = variant.id)
                        : null,
                  ),
              ],
            ),
          ],
          const SizedBox(height: Planext4uSpacing.x4),
          Material(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(Planext4uRadii.control),
            child: ListTile(
              leading: const Planext4uIconTile(
                Icons.local_shipping_outlined,
                size: 34,
              ),
              title: const Text('Delivery estimate'),
              subtitle: Text(
                selected?.available == false
                    ? 'Currently unavailable'
                    : item.deliveryEstimate ??
                          'Available delivery times appear at checkout.',
              ),
            ),
          ),
          const SizedBox(height: Planext4uSpacing.x4),
        ],
      ),
    );
    final media = _ProductMedia(key: ValueKey(item.id), item: item);
    return ListView(
      padding: const EdgeInsets.only(bottom: Planext4uSpacing.x6),
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final split =
                constraints.maxWidth >= 720 &&
                MediaQuery.textScalerOf(context).scale(1) < 1.45;
            if (!split) return Column(children: [media, details]);
            return Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 0, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(Planext4uRadii.card),
                      child: media,
                    ),
                  ),
                  Expanded(child: details),
                ],
              ),
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Planext4uSpacing.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Planext4uSectionHeader(title: 'About this product'),
              const SizedBox(height: Planext4uSpacing.x2),
              Wrap(
                spacing: Planext4uSpacing.x2,
                children: [
                  for (final section in _ProductSection.values)
                    ChoiceChip(
                      label: Text(section.label),
                      selected: _section == section,
                      onSelected: (_) => setState(() => _section = section),
                    ),
                ],
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              switch (_section) {
                _ProductSection.description => Text(
                  item.description ?? item.summary,
                ),
                _ProductSection.specifications => _Specifications(
                  item.specifications,
                ),
                _ProductSection.reviews => _Reviews(item.reviews),
                _ProductSection.questions => _Questions(
                  item.questions,
                  onAsk: () => _askQuestion(item),
                ),
              },
            ],
          ),
        ),
        if (item.relatedItemIds.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Related local products',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: Planext4uSpacing.x2),
                Wrap(
                  spacing: Planext4uSpacing.x2,
                  children: [
                    for (final relatedId in item.relatedItemIds)
                      ActionChip(
                        avatar: const Icon(
                          Icons.local_offer_outlined,
                          size: 18,
                        ),
                        label: const Text('View related item'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ProductDetailScreen(
                              itemId: relatedId,
                              marketplace: widget.marketplace,
                              cart: widget.cart,
                              onViewCart: widget.onViewCart,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<bool> _add(CatalogVariant variant) async {
    final marketplace = widget.marketplace;
    final cart = widget.cart;
    final revision = marketplace.locationRevision;
    if (marketplace.state.selectedItem?.id != widget.itemId ||
        !marketplace.state.selectedItem!.variants.any(
          (v) => identical(v, variant),
        )) {
      return false;
    }
    final added = await cart.setItem(variant.id, 1);
    if (!mounted ||
        !identical(marketplace, widget.marketplace) ||
        !identical(cart, widget.cart) ||
        revision != marketplace.locationRevision) {
      return false;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added
              ? '${variant.label} added to your cart.'
              : widget.cart.state.message ?? 'Couldn’t update the cart.',
        ),
        action: added
            ? SnackBarAction(label: 'View cart', onPressed: widget.onViewCart)
            : null,
      ),
    );
    return added;
  }

  Future<void> _askQuestion(CatalogItem item) async {
    final marketplace = widget.marketplace;
    final revision = marketplace.locationRevision;
    var draft = '';
    final question = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ask the seller'),
        content: TextField(
          onChanged: (value) => draft = value,
          autofocus: true,
          maxLength: 500,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Your question',
            hintText: 'What would you like to know?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = draft.trim();
              if (value.length >= 5) Navigator.pop(dialogContext, value);
            },
            child: const Text('Submit question'),
          ),
        ],
      ),
    );
    if (question == null ||
        !mounted ||
        !identical(marketplace, widget.marketplace) ||
        revision != marketplace.locationRevision ||
        marketplace.state.selectedItem?.id != item.id) {
      return;
    }
    try {
      await marketplace.askQuestion(
        item.id,
        question,
        expectedLocationRevision: revision,
      );
      if (!mounted ||
          !identical(marketplace, widget.marketplace) ||
          revision != marketplace.locationRevision) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your question was sent to the seller.')),
      );
    } catch (_) {
      if (!mounted ||
          !identical(marketplace, widget.marketplace) ||
          revision != marketplace.locationRevision) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Couldn’t send the question. Please try again.'),
        ),
      );
    }
  }
}

final class _ProductMedia extends StatefulWidget {
  const _ProductMedia({required this.item, super.key});
  final CatalogItem item;

  @override
  State<_ProductMedia> createState() => _ProductMediaState();
}

class _ProductMediaState extends State<_ProductMedia> {
  int _visiblePage = 0;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final colors = Theme.of(context).colorScheme;
    final now = DateTime.now().toUtc();
    final candidates = <_ProductImageCandidate>[
      for (final presentation in item.media)
        if (!presentation.isExpiredAt(now) && _safeImageUrl(presentation.url))
          _ProductImageCandidate(
            url: presentation.url,
            label: presentation.altText,
            expiresAt: presentation.expiresAt,
            variants: [
              for (final variant in presentation.variants)
                Planext4uNetworkImageVariant(
                  url: variant.url,
                  width: variant.width,
                  height: variant.height,
                ),
            ],
          ),
      for (final url in {
        if (item.mediaRef != null) item.mediaRef!,
        ...item.mediaRefs,
      }.where(_safeImageUrl))
        _ProductImageCandidate(url: url, label: '${item.name} product image'),
    ];
    return LayoutBuilder(
      builder: (context, constraints) => Container(
        height: (constraints.maxWidth * .72).clamp(208.0, 400.0),
        margin: const EdgeInsets.all(Planext4uSpacing.x4),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(Planext4uRadii.card),
        ),
        child: candidates.isEmpty
            ? const Planext4uIllustratedProductFallback()
            : Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    itemCount: candidates.length,
                    onPageChanged: (index) =>
                        setState(() => _visiblePage = index),
                    itemBuilder: (context, index) {
                      final candidate = candidates[index];
                      return Semantics(
                        button: true,
                        child: InkWell(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => _ZoomedProductImage(
                                candidate: candidate,
                                title: item.name,
                              ),
                            ),
                          ),
                          child: Planext4uNetworkImage(
                            url: candidate.url,
                            semanticLabel: candidate.label,
                            variants: candidate.variants,
                            expiresAt: candidate.expiresAt,
                            fit: BoxFit.contain,
                          ),
                        ),
                      );
                    },
                  ),
                  if (candidates.length > 1)
                    PositionedDirectional(
                      bottom: 12,
                      end: 12,
                      child: IgnorePointer(
                        child: Planext4uStatusPill(
                          label:
                              '${(_visiblePage + 1).clamp(1, candidates.length)} / ${candidates.length}',
                          tone: Planext4uStatusTone.neutral,
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

final class _ZoomedProductImage extends StatelessWidget {
  const _ZoomedProductImage({required this.candidate, required this.title});
  final _ProductImageCandidate candidate;
  final String title;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Planext4uReadingPane(
      maxWidth: 760,
      child: InteractiveViewer(
        minScale: 0.8,
        maxScale: 5,
        child: Center(
          child: Planext4uNetworkImage(
            url: candidate.url,
            semanticLabel: '${candidate.label}, zoomed',
            variants: candidate.variants,
            expiresAt: candidate.expiresAt,
            fit: BoxFit.contain,
          ),
        ),
      ),
    ),
  );
}

final class _ProductImageCandidate {
  const _ProductImageCandidate({
    required this.url,
    required this.label,
    this.variants = const [],
    this.expiresAt,
  });

  final String url;
  final String label;
  final List<Planext4uNetworkImageVariant> variants;
  final DateTime? expiresAt;
}

bool _safeImageUrl(String value) {
  return planext4uSafeNetworkImageUrl(value);
}

enum _ProductSection {
  description('Description'),
  specifications('Specs'),
  reviews('Reviews'),
  questions('Q&A');

  const _ProductSection(this.label);
  final String label;
}

final class _Specifications extends StatelessWidget {
  const _Specifications(this.values);
  final Map<String, String> values;

  @override
  Widget build(BuildContext context) => values.isEmpty
      ? const Text('Specifications will be provided by the seller.')
      : Column(
          children: [
            for (final entry in values.entries)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(entry.key),
                subtitle: Text(entry.value),
              ),
          ],
        );
}

final class _Reviews extends StatelessWidget {
  const _Reviews(this.values);
  final List<CatalogReview> values;

  @override
  Widget build(BuildContext context) => values.isEmpty
      ? const Text('No customer reviews yet.')
      : Column(
          children: [
            for (final review in values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text('${review.score}★')),
                title: Text(review.authorDisplayName),
                subtitle: Text(
                  '${review.verifiedPurchase ? 'Verified purchase • ' : ''}'
                  '${review.body}',
                ),
              ),
          ],
        );
}

final class _Questions extends StatelessWidget {
  const _Questions(this.values, {required this.onAsk});
  final List<CatalogQuestion> values;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        onPressed: onAsk,
        icon: const Icon(Icons.help_outline),
        label: const Text('Ask a question'),
      ),
      if (values.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: Planext4uSpacing.x2),
          child: Text('No customer questions yet.'),
        )
      else
        for (final question in values)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Q: ${question.question}'),
            subtitle: Text(
              question.answer == null
                  ? 'Waiting for the seller’s answer'
                  : 'A: ${question.answer}',
            ),
          ),
    ],
  );
}

final class CustomerCartScreen extends StatefulWidget {
  const CustomerCartScreen({
    required this.controller,
    this.onCheckout,
    super.key,
  });
  final CartController controller;
  final ValueChanged<CustomerCart>? onCheckout;

  @override
  State<CustomerCartScreen> createState() => _CustomerCartScreenState();
}

final class _CustomerCartScreenState extends State<CustomerCartScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.controller.state.cart == null) {
        unawaited(widget.controller.load());
      }
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final cart = state.cart;
    return Scaffold(
      appBar: AppBar(title: const Text('Your cart')),
      body: Planext4uReadingPane(
        maxWidth: 760,
        child: cart == null
            ? Planext4uStatePanel(
                state: state.status == CartStatus.failure
                    ? Planext4uViewState.error
                    : Planext4uViewState.loading,
                title: state.status == CartStatus.failure
                    ? 'Couldn’t load cart'
                    : 'Loading cart',
                message: 'Checking current prices and availability.',
                actionLabel: state.status == CartStatus.failure
                    ? 'Try again'
                    : null,
                onAction: state.status == CartStatus.failure
                    ? widget.controller.load
                    : null,
              )
            : _cart(cart, state),
      ),
      bottomNavigationBar: cart == null || cart.items.isEmpty
          ? null
          : Planext4uActionBar(
              child: Planext4uPriceAction(
                label: Planext4uLocalizations.of(context).total,
                amount: cart.total.display(),
                action: FilledButton.icon(
                  onPressed:
                      cart.canCheckout &&
                          state.status != CartStatus.updating &&
                          widget.onCheckout != null
                      ? () => widget.onCheckout!(cart)
                      : null,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Checkout'),
                ),
              ),
            ),
    );
  }

  Widget _cart(CustomerCart cart, CartState state) {
    if (cart.items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Planext4uStatePanel(
          state: Planext4uViewState.empty,
          title: 'Your cart is empty',
          message: 'Browse nearby products to start an order.',
          actionLabel: 'Continue shopping',
          onAction: () => Navigator.of(context).maybePop(),
        ),
      );
    }
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(Planext4uSpacing.x4),
      children: [
        if (state.message != null ||
            cart.pricingStatus == CartPricingStatus.repriced)
          MaterialBanner(
            content: Text(
              state.message ?? 'Prices changed. Review the refreshed totals.',
            ),
            actions: [
              TextButton(
                onPressed: widget.controller.load,
                child: const Text('Refresh'),
              ),
            ],
          ),
        for (final line in cart.items)
          Card(
            margin: const EdgeInsets.only(bottom: Planext4uSpacing.x2),
            child: Padding(
              padding: const EdgeInsets.all(Planext4uSpacing.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    line.itemName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${line.variantName} · ${line.unitPrice.display()}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (!line.available)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Planext4uStatusPill(
                        label: 'Unavailable',
                        tone: Planext4uStatusTone.warning,
                      ),
                    ),
                  const SizedBox(height: Planext4uSpacing.x2),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final quantity = Material(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Decrease ${line.itemName}',
                              onPressed: state.status == CartStatus.updating
                                  ? null
                                  : () => line.quantity == 1
                                        ? widget.controller.removeItem(
                                            line.variantId,
                                          )
                                        : widget.controller.setItem(
                                            line.variantId,
                                            line.quantity - 1,
                                          ),
                              icon: const Icon(Icons.remove_rounded),
                            ),
                            Semantics(
                              label: 'Quantity ${line.quantity}',
                              child: Text('${line.quantity}'),
                            ),
                            IconButton(
                              tooltip: 'Increase ${line.itemName}',
                              onPressed: state.status == CartStatus.updating
                                  ? null
                                  : () => widget.controller.setItem(
                                      line.variantId,
                                      line.quantity + 1,
                                    ),
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ],
                        ),
                      );
                      final total = Text(
                        line.lineTotal.display(),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontFeatures:
                              Planext4uTextStyles.identifier.fontFeatures,
                        ),
                      );
                      if (constraints.maxWidth < 230 ||
                          MediaQuery.textScalerOf(context).scale(1) >= 1.5) {
                        return Wrap(
                          spacing: Planext4uSpacing.x3,
                          runSpacing: Planext4uSpacing.x2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [quantity, total],
                        );
                      }
                      return Row(
                        children: [
                          quantity,
                          const SizedBox(width: Planext4uSpacing.x3),
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: total,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: Planext4uSpacing.x3),
        Planext4uSectionCard(
          title: 'Order summary',
          icon: Icons.receipt_long_outlined,
          child: Column(
            children: [
              _TotalRow(label: 'Subtotal', value: cart.subtotal.display()),
              _TotalRow(label: 'Discount', value: cart.discount.display()),
              _TotalRow(label: 'Tax', value: cart.tax.display()),
              _TotalRow(label: 'Fees', value: cart.fees.display()),
              const Divider(),
              _TotalRow(
                label: 'Total',
                value: cart.total.display(),
                strong: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

final class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.value,
    this.strong = false,
  });
  final String label;
  final String value;
  final bool strong;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Planext4uSpacing.x1),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          value,
          style: strong ? const TextStyle(fontWeight: FontWeight.w800) : null,
        ),
      ],
    ),
  );
}
