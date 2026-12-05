import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'food.dart';
import 'localization.dart';
import 'transaction_screens.dart';

final class CustomerFoodScreen extends StatefulWidget {
  const CustomerFoodScreen({
    required this.controller,
    this.paymentLauncher = const UnavailablePaymentProviderLauncher(),
    this.deliveryPostalCode,
    this.onChangeLocation,
    super.key,
  });
  final FoodController controller;
  final PaymentProviderLauncher paymentLauncher;
  final String? deliveryPostalCode;
  final VoidCallback? onChangeLocation;

  @override
  State<CustomerFoodScreen> createState() => _CustomerFoodScreenState();
}

class _CustomerFoodScreenState extends State<CustomerFoodScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    // Re-entering Food must refresh discovery for the selected delivery location.
    unawaited(_refresh());
  }

  @override
  void didUpdateWidget(CustomerFoodScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      unawaited(_refresh());
    } else if (oldWidget.deliveryPostalCode != widget.deliveryPostalCode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(widget.controller.loadRestaurants());
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _refresh() async {
    final controller = widget.controller;
    await Future.wait([controller.loadRestaurants(), controller.loadOrders()]);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final state = controller.state;
    final strings = Planext4uLocalizations.of(context);
    final needsLocation =
        controller.postalCode.isEmpty && widget.onChangeLocation != null;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        key: const ValueKey('food-restaurant-list'),
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (widget.controller.pendingPurchaseCart case final pending?)
            Card(
              key: const ValueKey('food-pending-recovery'),
              child: ListTile(
                leading: const Icon(Icons.sync_outlined),
                title: const Text('Check your pending food order'),
                subtitle: const Text(
                  'Keep the original payment details while we confirm the result.',
                ),
                trailing: TextButton(
                  key: const ValueKey('recover-food-purchase'),
                  onPressed: () => _openRecovery(controller, pending),
                  child: const Text('Recover'),
                ),
              ),
            ),
          const Planext4uPageLead(
            title: 'Nearby kitchens',
            icon: Icons.restaurant_menu_rounded,
            imageAsset: 'nearby-kitchens-v1.jpg',
          ),
          const SizedBox(height: Planext4uSpacing.x3),
          if (state.status == FoodExperienceStatus.loading &&
              state.restaurants.isEmpty)
            const LinearProgressIndicator(
              semanticsLabel: 'Finding restaurants',
            ),
          if (needsLocation)
            Padding(
              padding: const EdgeInsets.only(top: Planext4uSpacing.x4),
              child: Planext4uStatePanel(
                state: Planext4uViewState.empty,
                title: strings.deliveryAddress,
                message: 'Choose where to deliver to see nearby restaurants.',
                actionLabel: strings.chooseManually,
                onAction: widget.onChangeLocation,
              ),
            )
          else if (state.message != null)
            Padding(
              padding: const EdgeInsets.only(top: Planext4uSpacing.x3),
              child: MaterialBanner(
                content: Text(state.message!),
                actions: [
                  TextButton(
                    onPressed: widget.controller.loadRestaurants,
                    child: Text(strings.retry),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Planext4uSpacing.x4),
          for (final restaurant
              in needsLocation ? const <FoodRestaurant>[] : state.restaurants)
            _RestaurantListing(
              restaurant: restaurant,
              onOpen: restaurant.open
                  ? () => _openRestaurant(controller, restaurant)
                  : null,
            ),
          const SizedBox(height: Planext4uSpacing.x4),
          if (state.orders.isNotEmpty ||
              controller.loadingOrderHistory ||
              controller.orderHistoryMessage != null)
            const Planext4uSectionHeader(title: 'Your food orders'),
          if (controller.loadingOrderHistory)
            const LinearProgressIndicator(
              semanticsLabel: 'Loading food orders',
            ),
          if (controller.orderHistoryMessage case final message?)
            Card(
              child: ListTile(
                title: Text(message),
                trailing: TextButton(
                  onPressed: controller.loadOrders,
                  child: const Text('Retry orders'),
                ),
              ),
            ),
          for (final order in state.orders)
            Card(
              child: ListTile(
                leading: const Icon(Icons.delivery_dining_outlined),
                title: Text(
                  '${order.paymentPending ? 'Resume' : 'Track'} order ${order.id}',
                ),
                subtitle: Text(
                  '${order.total.display()} • ${order.status.replaceAll('_', ' ')}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openOrder(controller, order),
              ),
            ),
          if (state.orders.isNotEmpty || controller.orderHistoryMessage != null)
            const SizedBox(height: Planext4uSpacing.x4),
        ],
      ),
    );
  }

  Future<void> _openRestaurant(
    FoodController controller,
    FoodRestaurant restaurant,
  ) async {
    final launcher = widget.paymentLauncher;
    if (!identical(widget.controller, controller) ||
        controller.submitting ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final menu = await controller.openRestaurant(restaurant);
    if (!mounted ||
        !identical(widget.controller, controller) ||
        !identical(widget.paymentLauncher, launcher) ||
        controller.submitting ||
        ModalRoute.of(context)?.isCurrent == false ||
        menu == null ||
        menu.isEmpty) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FoodMenuScreen(
          restaurant: restaurant,
          menu: menu,
          controller: controller,
          paymentLauncher: launcher,
        ),
      ),
    );
  }

  void _openOrder(FoodController controller, FoodOrder order) {
    final launcher = widget.paymentLauncher;
    if (!identical(widget.controller, controller) ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FoodOrderTrackingScreen(
          controller: controller,
          paymentLauncher: launcher,
          order: order,
        ),
      ),
    );
  }

  void _openRecovery(FoodController controller, FoodCart cart) {
    final launcher = widget.paymentLauncher;
    if (!identical(widget.controller, controller) ||
        !controller.isCurrentCart(cart) ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FoodCheckoutScreen(
          controller: controller,
          paymentLauncher: launcher,
          cart: cart,
        ),
      ),
    );
  }
}

class _RestaurantListing extends StatelessWidget {
  const _RestaurantListing({required this.restaurant, this.onOpen});

  final FoodRestaurant restaurant;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            restaurant.name,
                            style: theme.textTheme.titleLarge,
                          ),
                          if (restaurant.cuisine.isNotEmpty)
                            Text(
                              restaurant.cuisine.join(' · '),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (onOpen != null)
                      const ExcludeSemantics(
                        child: Icon(Icons.arrow_forward_rounded, size: 20),
                      ),
                  ],
                ),
                const Divider(height: 22),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${restaurant.rating.toStringAsFixed(1)} ★',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                    Text('${restaurant.preparationMinutes} min prep'),
                    Text('${restaurant.deliveryFee.display()} delivery'),
                  ],
                ),
                if (!restaurant.open || restaurant.verified) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (!restaurant.open)
                        const Planext4uStatusPill(
                          label: 'Closed',
                          tone: Planext4uStatusTone.neutral,
                        ),
                      if (restaurant.verified)
                        const Planext4uStatusPill(
                          label: 'Verified kitchen',
                          tone: Planext4uStatusTone.success,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class FoodMenuScreen extends StatefulWidget {
  const FoodMenuScreen({
    required this.restaurant,
    required this.menu,
    required this.controller,
    this.paymentLauncher = const UnavailablePaymentProviderLauncher(),
    super.key,
  });
  final FoodRestaurant restaurant;
  final List<FoodMenuItem> menu;
  final FoodController controller;
  final PaymentProviderLauncher paymentLauncher;

  @override
  State<FoodMenuScreen> createState() => _FoodMenuScreenState();
}

class _FoodMenuScreenState extends State<FoodMenuScreen> {
  final Map<String, int> _quantity = {};
  final Map<String, Set<String>> _options = {};

  List<FoodCartLineRequest> get _lines => [
    for (final item in widget.menu)
      if ((_quantity[item.id] ?? 0) > 0)
        FoodCartLineRequest(
          menuItemId: item.id,
          quantity: _quantity[item.id]!,
          optionIds: _options[item.id]?.toList() ?? const [],
        ),
  ];

  bool get _selectionValid {
    for (final item in widget.menu) {
      if ((_quantity[item.id] ?? 0) == 0) continue;
      final selected = _options[item.id] ?? const <String>{};
      for (final group in item.optionGroups) {
        final count = group.options
            .where((option) => selected.contains(option.id))
            .length;
        if (count < group.minimum || count > group.maximum) return false;
      }
    }
    return true;
  }

  void _selectOption(
    FoodMenuItem item,
    FoodOptionGroup group,
    FoodOption option,
    bool selected,
  ) {
    final options = _options.putIfAbsent(item.id, () => <String>{});
    if (!selected) {
      setState(() => options.remove(option.id));
      return;
    }
    final count = group.options
        .where((entry) => options.contains(entry.id))
        .length;
    if (count >= group.maximum) return;
    setState(() => options.add(option.id));
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final quantity = _lines.fold<int>(
      0,
      (total, line) => total + line.quantity,
    );
    return Scaffold(
      appBar: AppBar(title: Text(widget.restaurant.name)),
      body: Planext4uReadingPane(
        maxWidth: 760,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              Planext4uPageLead(
                title: 'Menu',
                icon: Icons.restaurant_menu_rounded,
                description:
                    '${widget.restaurant.preparationMinutes} min prep · '
                    '${widget.restaurant.deliveryFee.display()} delivery',
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              for (final item in widget.menu)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(Planext4uSpacing.x4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              item.vegetarian
                                  ? Icons.eco_outlined
                                  : Icons.restaurant_menu,
                              semanticLabel: item.vegetarian
                                  ? 'Vegetarian'
                                  : 'Non vegetarian',
                            ),
                            const SizedBox(width: Planext4uSpacing.x2),
                            Expanded(
                              child: Text(
                                item.name,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            Text(item.basePrice.display()),
                          ],
                        ),
                        const SizedBox(height: Planext4uSpacing.x2),
                        Text(item.description),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            IconButton(
                              tooltip: 'Remove one ${item.name}',
                              onPressed: (_quantity[item.id] ?? 0) == 0
                                  ? null
                                  : () => setState(
                                      () => _quantity[item.id] =
                                          (_quantity[item.id] ?? 1) - 1,
                                    ),
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                            Semantics(
                              label: '${item.name} quantity',
                              child: Text('${_quantity[item.id] ?? 0}'),
                            ),
                            IconButton(
                              tooltip: 'Add one ${item.name}',
                              onPressed: item.available
                                  ? () => setState(
                                      () => _quantity[item.id] =
                                          (_quantity[item.id] ?? 0) + 1,
                                    )
                                  : null,
                              icon: const Icon(Icons.add_circle_outline),
                            ),
                          ],
                        ),
                        if ((_quantity[item.id] ?? 0) > 0)
                          for (final group in item.optionGroups) ...[
                            const SizedBox(height: Planext4uSpacing.x3),
                            Text(
                              '${group.name} (${group.minimum == 0 ? 'optional' : 'choose ${group.minimum}'})',
                            ),
                            for (final option in group.options)
                              CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                value:
                                    _options[item.id]?.contains(option.id) ??
                                    false,
                                title: Text(option.name),
                                subtitle: option.priceDelta.amountMinor == 0
                                    ? null
                                    : Text('+${option.priceDelta.display()}'),
                                onChanged: option.available
                                    ? (selected) => _selectOption(
                                        item,
                                        group,
                                        option,
                                        selected == true,
                                      )
                                    : null,
                              ),
                          ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Planext4uActionBar(
        child: FilledButton(
          key: const ValueKey('review-food-cart'),
          onPressed:
              _lines.isEmpty ||
                  !_selectionValid ||
                  state.status == FoodExperienceStatus.submitting
              ? null
              : _review,
          child: state.status == FoodExperienceStatus.submitting
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text('Review $quantity item${quantity == 1 ? '' : 's'}'),
        ),
      ),
    );
  }

  Future<void> _review() async {
    final controller = widget.controller;
    final restaurant = widget.restaurant;
    final menu = widget.menu;
    final launcher = widget.paymentLauncher;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final cart = await controller.quote(restaurant, _lines);
    if (!mounted ||
        !identical(widget.controller, controller) ||
        widget.restaurant.id != restaurant.id ||
        !identical(widget.menu, menu) ||
        !identical(widget.paymentLauncher, launcher) ||
        ModalRoute.of(context)?.isCurrent == false ||
        cart == null ||
        !controller.isCurrentCart(cart)) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FoodCheckoutScreen(
          controller: controller,
          cart: cart,
          paymentLauncher: launcher,
        ),
      ),
    );
  }
}

final class FoodCheckoutScreen extends StatefulWidget {
  const FoodCheckoutScreen({
    required this.controller,
    this.paymentLauncher = const UnavailablePaymentProviderLauncher(),
    required this.cart,
    super.key,
  });
  final FoodController controller;
  final PaymentProviderLauncher paymentLauncher;
  final FoodCart cart;

  @override
  State<FoodCheckoutScreen> createState() => _FoodCheckoutScreenState();
}

class _FoodCheckoutScreenState extends State<FoodCheckoutScreen> {
  final _points = TextEditingController(text: '0');
  final _cash = TextEditingController(text: '0.00');
  bool _placing = false;
  String? _message;
  int _scope = 0;

  String get _paymentMethod =>
      widget.cart.total.currency == 'NGN' ? 'PAYSTACK' : 'RAZORPAY';

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _resetSelection();
  }

  @override
  void didUpdateWidget(FoodCheckoutScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
    if (!identical(oldWidget.controller, widget.controller) ||
        !identical(oldWidget.cart, widget.cart) ||
        !identical(oldWidget.paymentLauncher, widget.paymentLauncher)) {
      _scope++;
      _placing = false;
      _message = null;
      _resetSelection();
    }
  }

  void _resetSelection() {
    final controller = widget.controller;
    final review = controller.isCurrentCart(widget.cart)
        ? controller.tenderQuote
        : null;
    _points.text = '${review?.summary.walletPoints ?? 0}';
    final minor = review?.summary.cashWalletApplied.amountMinor ?? 0;
    _cash.text = '${minor ~/ 100}.${(minor % 100).toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _points.dispose();
    _cash.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  bool get _canAct =>
      !_placing &&
      !widget.controller.submitting &&
      widget.controller.isCurrentCart(widget.cart) &&
      ModalRoute.of(context)?.isCurrent != false;

  void _selectionChanged(String _) {
    if (!_canAct) return;
    widget.controller.clearTenderReview();
    setState(() => _message = null);
  }

  String _expiry(BuildContext context) {
    final time = widget.cart.expiresAt.toLocal();
    final clock = TimeOfDay.fromDateTime(time).format(context);
    final now = DateTime.now();
    if (time.year == now.year &&
        time.month == now.month &&
        time.day == now.day) {
      return clock;
    }
    return '${MaterialLocalizations.of(context).formatShortDate(time)}, $clock';
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final currentCart = controller.isCurrentCart(widget.cart);
    final busy = _placing || controller.submitting;
    final recovering = controller.recoveringTender;
    final review = currentCart ? controller.tenderQuote : null;
    final placeOrder = FilledButton.icon(
      key: const ValueKey('place-food-order'),
      onPressed:
          busy ||
              !currentCart ||
              (controller.supportsReviewedTender && review == null)
          ? null
          : _place,
      icon: const Icon(Icons.lock_outline),
      label: Text(recovering ? 'Recover pending order' : 'Place order'),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Review food order')),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              Planext4uSectionCard(
                title: widget.cart.restaurant.name,
                subtitle: 'Price valid until ${_expiry(context)}',
                child: Column(
                  children: [
                    _amount('Subtotal', widget.cart.subtotal.display()),
                    _amount('Delivery', widget.cart.deliveryFee.display()),
                    _amount('Tax', widget.cart.tax.display()),
                    const Divider(),
                    _amount('Total', widget.cart.total.display()),
                  ],
                ),
              ),
              const SizedBox(height: Planext4uSpacing.x4),
              if (!currentCart)
                const Text(
                  'This cart has changed. Return to Food and review the current cart.',
                )
              else if (controller.supportsReviewedTender) ...[
                Text(
                  'Choose your payment',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                TextField(
                  key: const ValueKey('food-reward-points'),
                  controller: _points,
                  enabled: !busy && !recovering,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Reward points to use',
                    helperText: 'Your restaurant’s redemption limit applies.',
                  ),
                  onChanged: _selectionChanged,
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                TextField(
                  key: const ValueKey('food-money-wallet'),
                  controller: _cash,
                  enabled: !busy && !recovering,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Money wallet (${widget.cart.total.currency})',
                    helperText: 'Use currency from your money wallet balance.',
                  ),
                  onChanged: _selectionChanged,
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                OutlinedButton(
                  key: const ValueKey('review-food-tender'),
                  onPressed: busy || recovering ? null : _review,
                  child: const Text('Review payment'),
                ),
                if (review case final quote?) ...[
                  const SizedBox(height: Planext4uSpacing.x3),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(Planext4uSpacing.x4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Payment breakdown',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          _amount(
                            'Reward points (${quote.summary.walletPoints})',
                            quote.summary.walletApplied.display(),
                          ),
                          _amount(
                            'Money wallet',
                            quote.summary.cashWalletApplied.display(),
                          ),
                          const Divider(),
                          _amount(
                            'Pay online',
                            quote.summary.externalDue.display(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ] else
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.credit_card_outlined),
                    title: Text('Pay online'),
                    subtitle: Text(
                      'Review your total, then continue to secure payment.',
                    ),
                  ),
                ),
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.only(top: Planext4uSpacing.x3),
                  child: Text(_message!),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Planext4uActionBar(
        child: recovering || review == null
            ? placeOrder
            : Planext4uPriceAction(
                label: 'Due at checkout',
                amount: review.summary.externalDue.display(),
                action: placeOrder,
              ),
      ),
    );
  }

  Future<void> _review() async {
    if (!_canAct) return;
    final pointText = _points.text.trim();
    final cashText = _cash.text.trim();
    final parts = cashText.split('.');
    final pointValue = int.tryParse(pointText);
    if (!RegExp(r'^\d+$').hasMatch(pointText) ||
        pointValue == null ||
        pointValue > 9007199254740991 ||
        !RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(cashText)) {
      setState(
        () => _message =
            'Enter whole reward points and a money amount with up to two decimal places.',
      );
      return;
    }
    final cashValue = int.tryParse(
      '${parts[0]}${parts.length == 1 ? '00' : parts[1].padRight(2, '0')}',
    );
    if (cashValue == null || cashValue > 9007199254740991) {
      setState(() => _message = 'Enter a valid money wallet amount.');
      return;
    }
    setState(() {
      _placing = true;
      _message = null;
    });
    final scope = _scope;
    final controller = widget.controller;
    final cart = widget.cart;
    final quote = await controller.reviewTender(
      walletPoints: pointValue,
      cashWalletMinor: cashValue,
      expectedCart: cart,
    );
    if (!mounted || scope != _scope) return;
    setState(() {
      _placing = false;
      _message = quote == null && controller.isCurrentCart(cart)
          ? controller.state.message ??
                'Payment breakdown is unavailable. Try again.'
          : null;
    });
  }

  Widget _amount(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Planext4uSpacing.x1),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(value),
      ],
    ),
  );

  Future<void> _place() async {
    if (!_canAct) return;
    final scope = _scope;
    final controller = widget.controller;
    final launcher = widget.paymentLauncher;
    final cart = widget.cart;
    setState(() {
      _placing = true;
      _message = null;
    });
    final order = await controller.place(
      paymentMethod: _paymentMethod,
      expectedCart: cart,
    );
    if (!mounted || scope != _scope) return;
    if (!controller.isCurrentCart(cart) ||
        ModalRoute.of(context)?.isCurrent == false) {
      setState(() => _placing = false);
      return;
    }
    if (order == null) {
      setState(() {
        _placing = false;
        _message =
            controller.state.message ??
            'The order could not be placed. Retry to recover the same request.';
      });
      return;
    }
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => FoodOrderTrackingScreen(
          controller: controller,
          paymentLauncher: launcher,
          order: order,
        ),
      ),
    );
  }
}

final class FoodOrderTrackingScreen extends StatefulWidget {
  const FoodOrderTrackingScreen({
    required this.controller,
    this.paymentLauncher = const UnavailablePaymentProviderLauncher(),
    required this.order,
    super.key,
  });
  final FoodController controller;
  final PaymentProviderLauncher paymentLauncher;
  final FoodOrder order;

  @override
  State<FoodOrderTrackingScreen> createState() =>
      _FoodOrderTrackingScreenState();
}

class _FoodOrderTrackingScreenState extends State<FoodOrderTrackingScreen>
    with WidgetsBindingObserver {
  bool _paymentBusy = false;
  String? _paymentMessage;
  String? _refreshMessage;
  FoodOrder? _verifiedOrder;
  FoodOrder? _latestExactOrder;
  int _scope = 0;
  int _refreshGeneration = 0;

  FoodOrder get _order {
    final initial = widget.order;
    final exact = _latestExactOrder;
    final known = exact != null && exact.revision >= initial.revision
        ? exact
        : initial;
    final current = widget.controller.orderById(initial.id);
    return current != null && current.revision >= known.revision
        ? current
        : known;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_changed);
    unawaited(_refreshOrder());
  }

  @override
  void didUpdateWidget(FoodOrderTrackingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
    if (!identical(oldWidget.controller, widget.controller) ||
        !identical(oldWidget.paymentLauncher, widget.paymentLauncher) ||
        oldWidget.order.id != widget.order.id ||
        oldWidget.order.revision != widget.order.revision) {
      _scope++;
      _verifiedOrder = null;
      _latestExactOrder = null;
      _paymentBusy = false;
      _paymentMessage = null;
      _refreshMessage = null;
      unawaited(_refreshOrder());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_paymentBusy) {
      unawaited(_refreshOrder());
    }
  }

  Future<FoodOrder?> _refreshOrder() async {
    final scope = _scope;
    final generation = ++_refreshGeneration;
    final order = _order;
    final exact = await widget.controller.refreshOrder(
      order.id,
      minimumRevision: order.revision,
    );
    if (!mounted || scope != _scope || generation != _refreshGeneration) {
      return null;
    }
    setState(() {
      _verifiedOrder = exact;
      if (exact != null) _latestExactOrder = exact;
      _refreshMessage = exact == null
          ? 'Could not refresh this food order.'
          : null;
    });
    return exact;
  }

  Future<void> _continuePayment() async {
    if (_paymentBusy || ModalRoute.of(context)?.isCurrent == false) return;
    final scope = _scope;
    final launcher = widget.paymentLauncher;
    var launchAttempted = false;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
    });
    try {
      final exact = await _refreshOrder();
      if (!mounted ||
          scope != _scope ||
          ModalRoute.of(context)?.isCurrent == false ||
          exact == null ||
          !identical(exact, _order)) {
        return;
      }
      final payment = exact.providerPayment;
      if (payment == null) return;
      launchAttempted = true;
      await launcher.launch(payment);
    } catch (_) {
      if (mounted && scope == _scope) {
        setState(
          () => _paymentMessage =
              'The payment window did not complete. Check the status before trying again.',
        );
      }
    } finally {
      if (mounted && scope == _scope) {
        if (launchAttempted && ModalRoute.of(context)?.isCurrent != false) {
          await _refreshOrder();
        }
        if (mounted && scope == _scope) setState(() => _paymentBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    return Scaffold(
      appBar: AppBar(title: const Text('Food order tracking')),
      body: Planext4uReadingPane(
        maxWidth: 760,
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _refreshOrder,
            child: ListView(
              padding: const EdgeInsets.all(Planext4uSpacing.x4),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Semantics(
                  liveRegion: true,
                  child: Planext4uSummaryHeader(
                    title: order.status.replaceAll('_', ' '),
                    label: 'Order ${order.id}',
                    icon: Icons.delivery_dining_outlined,
                    description:
                        '${order.total.display()} • ${order.paymentStatus.replaceAll('_', ' ')}',
                  ),
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                if (order.paymentPending) ...[
                  const Text(
                    'Payment is awaiting confirmation. The restaurant receives this order after payment is confirmed.',
                  ),
                  if (identical(order, _verifiedOrder) &&
                      order.providerPayment != null)
                    FilledButton.icon(
                      key: const ValueKey('continue-food-payment'),
                      onPressed: _paymentBusy
                          ? null
                          : () => unawaited(_continuePayment()),
                      icon: const Icon(Icons.lock_outline),
                      label: const Text('Continue payment'),
                    )
                  else
                    const Text(
                      'Payment setup is unavailable. Refresh the order to check its status.',
                    ),
                ],
                if (_paymentMessage != null) Text(_paymentMessage!),
                if (_refreshMessage != null) Text(_refreshMessage!),
                if (order.refundState == 'WALLET_REVERSED')
                  const Text('Wallet points returned.'),
                if (const {
                  'PENDING',
                  'SUBMITTED',
                  'RECONCILIATION_REQUIRED',
                }.contains(order.refundState))
                  const Text('Refund processing is pending confirmation.'),
                if (order.isRefunded)
                  const ListTile(
                    leading: Icon(Icons.currency_exchange),
                    title: Text('Refund completed'),
                    subtitle: Text(
                      'The captured amount was returned after the restaurant could not accept the order.',
                    ),
                  ),
                if (order.refundState == 'INTERNAL_TENDER_RETURNED')
                  const Text(
                    'Your money wallet payment and any reward points used have been returned.',
                  ),
                const SizedBox(height: Planext4uSpacing.x4),
                Planext4uTimeline(
                  title: 'Order updates',
                  events: [
                    for (final event
                        in order.timeline.whereType<Map<String, Object?>>())
                      (
                        title: (event['status'] as String? ?? 'UPDATE')
                            .replaceAll('_', ' '),
                        detail: _foodUpdateTime(context, event['created_at']),
                      ),
                  ],
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                OutlinedButton.icon(
                  onPressed: _refreshOrder,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh order'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? _foodUpdateTime(BuildContext context, Object? value) {
  if (value is! String || value.isEmpty) return null;
  final time = DateTime.tryParse(value)?.toLocal();
  if (time == null) return value;
  final formats = MaterialLocalizations.of(context);
  return '${formats.formatMediumDate(time)} · ${TimeOfDay.fromDateTime(time).format(context)}';
}
