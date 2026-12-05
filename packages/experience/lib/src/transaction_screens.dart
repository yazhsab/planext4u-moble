import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'commerce.dart';
import 'localization.dart';
import 'transactions.dart';
import 'facility_checkout.dart';
import 'delivery_codes.dart';
import 'delivery_codes_panel.dart';
import 'wallet_cash_screens.dart';
import 'shipment_fulfillment.dart';
import 'shipment_fulfillment_screens.dart';
import 'registration_rewards.dart';
import 'registration_rewards_screen.dart';

abstract interface class PaymentProviderLauncher {
  Future<void> launch(CustomerPayment payment);
}

final class PaymentHandoffUnavailable implements Exception {
  const PaymentHandoffUnavailable();
}

final class UnavailablePaymentProviderLauncher
    implements PaymentProviderLauncher {
  const UnavailablePaymentProviderLauncher();

  @override
  Future<void> launch(CustomerPayment payment) async {
    throw const PaymentHandoffUnavailable();
  }
}

final class CheckoutReviewScreen extends StatefulWidget {
  const CheckoutReviewScreen({
    required this.cart,
    required this.controller,
    this.paymentLauncher = const UnavailablePaymentProviderLauncher(),
    super.key,
  });
  final CustomerCart cart;
  final TransactionController controller;
  final PaymentProviderLauncher paymentLauncher;
  @override
  State<CheckoutReviewScreen> createState() => _CheckoutReviewScreenState();
}

final class _CheckoutReviewScreenState extends State<CheckoutReviewScreen> {
  final _promotion = TextEditingController();
  String? _addressId;
  String? _slotId;
  int _walletPoints = 0;
  CustomerPaymentMethod? _method;
  bool _initialQuoteStarted = false;
  bool _useMoney = false;
  bool _moneyQuoting = false;
  CustomerFulfillmentMode _fulfillmentMode = CustomerFulfillmentMode.standard;
  int _quoteAttempt = 0;
  String? _providerMessage;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    widget.controller.cashWallet?.addListener(_changed);
    final controller = widget.controller;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(widget.controller, controller)) {
        unawaited(controller.loadCheckout());
      }
    });
  }

  @override
  void didUpdateWidget(covariant CheckoutReviewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      ++_quoteAttempt;
      _addressId = null;
      _slotId = null;
      _method = null;
      _walletPoints = 0;
      _useMoney = false;
      _moneyQuoting = false;
      _fulfillmentMode = CustomerFulfillmentMode.standard;
      _initialQuoteStarted = false;
      _providerMessage = null;
      _promotion.clear();
      oldWidget.controller.cashWallet?.removeListener(_changed);
      widget.controller.cashWallet?.addListener(_changed);
      final controller = widget.controller;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(widget.controller, controller)) {
          unawaited(controller.loadCheckout());
        }
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    widget.controller.cashWallet?.removeListener(_changed);
    _promotion.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    final state = widget.controller.state;
    if (state.status == TransactionStatus.ready &&
        !widget.controller.paymentRecoveryBlocked &&
        _slotId != null &&
        !state.slots.any((slot) => slot.id == _slotId)) {
      _slotId = null;
    }
    if (!_initialQuoteStarted &&
        state.addresses.isNotEmpty &&
        state.slots.isNotEmpty) {
      _initialQuoteStarted = true;
      final serviceable = state.addresses.where((value) => value.serviceable);
      _addressId = serviceable.isEmpty ? null : serviceable.first.id;
      _slotId = state.slots.first.id;
      if (_addressId != null) {
        final controller = widget.controller;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && identical(widget.controller, controller)) {
            unawaited(_quote());
          }
        });
      }
    }
    setState(() {});
  }

  Future<void> _quote() async {
    if (_addressId == null || _slotId == null) return;
    final controller = widget.controller;
    final cartRevision = widget.cart.revision;
    final attempt = ++_quoteAttempt;
    setState(() => _moneyQuoting = true);
    final useMoney = _useMoney;
    final points = _walletPoints;
    final address = _addressId!;
    final slot = _slotId!;
    final promotion = _promotion.text.trim().toUpperCase();
    var ok = await controller.createQuote(
      cartRevision: cartRevision,
      addressId: address,
      slotId: slot,
      promotionCode: promotion,
      walletPoints: points,
      fulfillmentMode: _fulfillmentMode,
    );
    if (!mounted ||
        !identical(widget.controller, controller) ||
        attempt != _quoteAttempt ||
        widget.cart.revision != cartRevision) {
      return;
    }
    final base = controller.state.quote;
    final account = controller.cashWallet?.account;
    if (ok &&
        useMoney &&
        base != null &&
        account != null &&
        !account.requiresReconciliation &&
        account.currency == base.total.currency) {
      final cash = account.availableMinor < base.total.amountMinor
          ? account.availableMinor
          : base.total.amountMinor;
      if (cash > 0) {
        ok = await controller.createQuote(
          cartRevision: cartRevision,
          addressId: address,
          slotId: slot,
          promotionCode: promotion,
          walletPoints: points,
          cashWalletMinor: cash,
          fulfillmentMode: _fulfillmentMode,
        );
      }
    }
    if (!mounted ||
        !identical(widget.controller, controller) ||
        attempt != _quoteAttempt ||
        widget.cart.revision != cartRevision) {
      return;
    }
    setState(() {
      _moneyQuoting = false;
      if (ok) {
        final methods = controller.state.quote!.paymentMethods;
        if (!methods.contains(_method)) _method = methods.firstOrNull;
      }
    });
  }

  Future<void> _chooseDeliveryTime() async {
    final owner = widget.controller;
    final cartRevision = widget.cart.revision;
    final quoteAttempt = _quoteAttempt;
    final slots = owner.state.slots;
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          _CheckoutDeliveryPicker(slots: slots, selectedId: _slotId),
    );
    if (!mounted ||
        selected == null ||
        selected == _slotId ||
        !identical(widget.controller, owner) ||
        widget.cart.revision != cartRevision ||
        _quoteAttempt != quoteAttempt ||
        owner.paymentRecoveryBlocked ||
        !owner.state.slots.any((slot) => slot.id == selected)) {
      return;
    }
    setState(() => _slotId = selected);
    await _quote();
  }

  Future<void> _addDeliveryAddress() async {
    final owner = widget.controller;
    final draft = await Navigator.of(context).push<CustomerAddressDraft>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const _AddressEditor(),
      ),
    );
    if (!mounted ||
        draft == null ||
        !identical(widget.controller, owner) ||
        owner.paymentRecoveryBlocked) {
      return;
    }
    final saved = await owner.saveAddress(draft: draft);
    if (!mounted || !identical(widget.controller, owner) || !saved) return;
    if (_addressId == null && _slotId != null) {
      final address = owner.state.addresses
          .where((value) => value.serviceable)
          .firstOrNull;
      if (address != null) {
        setState(() => _addressId = address.id);
        await _quote();
      }
    }
  }

  Future<void> _removePromotion() async {
    if (_moneyQuoting || widget.controller.paymentRecoveryBlocked) return;
    setState(_promotion.clear);
    await _quote();
  }

  Future<void> _place() async {
    if (_moneyQuoting) return;
    final controller = widget.controller, launcher = widget.paymentLauncher;
    bool current() =>
        mounted &&
        identical(widget.controller, controller) &&
        identical(widget.paymentLauncher, launcher);
    final method = _method;
    if (method == null) return;
    final result = await controller.place(method);
    if (!current() || result == null) return;
    if (result.payment.canContinuePayment &&
        method != CustomerPaymentMethod.cod) {
      try {
        await launcher.launch(result.payment);
      } catch (_) {
        if (mounted && current()) {
          setState(() {
            _providerMessage =
                'Payment setup is temporarily unavailable. Your order is '
                'safe; check its payment status to continue.';
          });
        }
      }
      if (!current()) return;
      await controller.recoverPayment();
    }
  }

  Future<void> _retryPayment() async {
    final controller = widget.controller, launcher = widget.paymentLauncher;
    bool current() =>
        mounted &&
        identical(widget.controller, controller) &&
        identical(widget.paymentLauncher, launcher);
    final payment = await controller.retryPayment();
    if (!current() || payment == null) return;
    if (!payment.canContinuePayment) {
      if (!current()) return;
      await controller.recoverPayment();
      return;
    }
    try {
      await launcher.launch(payment);
    } catch (_) {
      if (mounted && current()) {
        setState(() {
          _providerMessage =
              'The payment window did not complete. Your order remains safe; '
              'you can retry or check status.';
        });
      }
    }
    if (!current()) return;
    await controller.recoverPayment();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final quote = state.quote;
    final promotionBusy =
        _moneyQuoting ||
        state.status == TransactionStatus.quoting ||
        state.status == TransactionStatus.placing ||
        widget.controller.paymentRecoveryBlocked;
    final quoteFailed =
        state.status == TransactionStatus.conflict ||
        state.status == TransactionStatus.failure;
    final recoveryBlocked = widget.controller.paymentRecoveryBlocked;
    final editedPromotion = _promotion.text.trim().toUpperCase();
    final strings = Planext4uLocalizations.of(context);
    final deliveryCopy = strings.checkoutDelivery;
    final selectedSlot =
        quote != null && (recoveryBlocked || quote.delivery.id == _slotId)
        ? quote.delivery
        : state.slots.where((slot) => slot.id == _slotId).firstOrNull;
    final placed = state.order;
    if (state.status == TransactionStatus.success && placed != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Order placed')),
        body: Planext4uReadingPane(
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(Planext4uSpacing.x4),
              children: [
                Planext4uSummaryHeader(
                  title: 'Your order is confirmed',
                  label: 'Order ${placed.id}',
                  icon: Icons.task_alt_rounded,
                  description: 'Total ${placed.reviewTotal.display()}',
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                Text(
                  placed.paymentMethod == CustomerPaymentMethod.cod
                      ? 'Cash on delivery. Payment will be collected at delivery.'
                      : 'Your payment has been confirmed.',
                ),
                const SizedBox(height: Planext4uSpacing.x4),
                FilledButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => OrderDetailScreen(
                        order: placed,
                        controller: widget.controller,
                      ),
                    ),
                  ),
                  child: const Text('View order'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (state.status == TransactionStatus.loading && state.addresses.isEmpty) {
      return const Scaffold(
        appBar: _CheckoutAppBar(),
        body: Planext4uReadingPane(
          child: Planext4uStatePanel(
            state: Planext4uViewState.loading,
            title: 'Preparing checkout',
            message: 'Loading your addresses, delivery times and points.',
          ),
        ),
      );
    }
    if (state.status == TransactionStatus.failure &&
        state.addresses.isEmpty &&
        state.slots.isEmpty) {
      return Scaffold(
        appBar: const _CheckoutAppBar(),
        body: Planext4uReadingPane(
          child: Planext4uStatePanel(
            state: Planext4uViewState.error,
            title: 'Checkout is unavailable',
            message: state.message ?? 'Try again.',
            actionLabel: 'Try again',
            onAction: widget.controller.loadCheckout,
          ),
        ),
      );
    }
    return Scaffold(
      appBar: const _CheckoutAppBar(),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              if (_providerMessage != null)
                MaterialBanner(
                  content: Text(_providerMessage!),
                  actions: [
                    TextButton(
                      onPressed: widget.controller.recoverPayment,
                      child: const Text('Check payment status'),
                    ),
                  ],
                ),
              if (state.message != null && (!recoveryBlocked || quote != null))
                MaterialBanner(
                  content: Text(state.message!),
                  actions: [
                    TextButton(onPressed: _quote, child: const Text('Refresh')),
                  ],
                ),
              if (recoveryBlocked && quote == null) ...[
                Planext4uStatePanel(
                  state: Planext4uViewState.error,
                  title: 'Review payment',
                  message:
                      '${state.message ?? 'Check the status of your earlier payment before starting checkout.'} For a wallet top-up or booking payment, open its original wallet or booking.',
                  actionLabel: 'Check payment status',
                  onAction: widget.controller.recoverPayment,
                ),
                const SizedBox(height: Planext4uSpacing.x4),
              ],
              Planext4uSectionCard(
                title: strings.deliveryAddress,
                icon: Icons.location_on_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (state.addresses.isNotEmpty)
                      RadioGroup<String>(
                        groupValue: _addressId,
                        onChanged: (value) {
                          setState(() => _addressId = value);
                          _quote();
                        },
                        child: Column(
                          children: [
                            for (final address in state.addresses)
                              RadioListTile<String>(
                                value: address.id,
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(12),
                                  ),
                                ),
                                enabled: address.serviceable && !promotionBusy,
                                contentPadding: EdgeInsets.zero,
                                title: Text(address.label),
                                selected: _addressId == address.id,
                                selectedTileColor: Theme.of(
                                  context,
                                ).colorScheme.surfaceContainerLow,
                                subtitle: Text(
                                  '${address.locality} • ${address.postalCode}'
                                  '${address.serviceable ? '' : ' • Not serviceable'}',
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (!recoveryBlocked)
                      OutlinedButton.icon(
                        key: const ValueKey('checkout-add-address'),
                        onPressed: promotionBusy ? null : _addDeliveryAddress,
                        icon: const Icon(Icons.add_location_alt_outlined),
                        label: const Text('Add address'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              Planext4uSectionCard(
                title: deliveryCopy(CheckoutDeliveryText.time),
                icon: Icons.schedule_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.controller.supportsFacilityCheckout) ...[
                      RadioGroup<CustomerFulfillmentMode>(
                        groupValue: _fulfillmentMode,
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _fulfillmentMode = value);
                          _quote();
                        },
                        child: Column(
                          children: [
                            RadioListTile<CustomerFulfillmentMode>(
                              value: CustomerFulfillmentMode.standard,
                              enabled: !promotionBusy,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                deliveryCopy(CheckoutDeliveryText.standard),
                              ),
                              subtitle: Text(
                                deliveryCopy(CheckoutDeliveryText.standardHint),
                              ),
                            ),
                            RadioListTile<CustomerFulfillmentMode>(
                              value: CustomerFulfillmentMode.facility,
                              enabled: !promotionBusy,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                deliveryCopy(CheckoutDeliveryText.warehouse),
                              ),
                              subtitle: Text(
                                deliveryCopy(
                                  CheckoutDeliveryText.warehouseHint,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (quote?.fulfillment.facilityLabel
                          case final String facility)
                        Text(
                          deliveryCopy(
                            CheckoutDeliveryText.fulfilledBy,
                            value: facility,
                          ),
                        ),
                      const Divider(),
                    ],
                    if (selectedSlot case final slot?) ...[
                      Text(
                        formatIndiaAppointment(
                          context,
                          slot.windowStart,
                          slot.windowEnd,
                        ),
                        key: const ValueKey('checkout-selected-delivery'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        deliveryCopy(
                          CheckoutDeliveryText.fee,
                          value: slot.fee.display(),
                        ),
                      ),
                    ],
                    if (state.slots.isEmpty &&
                        selectedSlot == null &&
                        !recoveryBlocked) ...[
                      Text(deliveryCopy(CheckoutDeliveryText.unavailable)),
                      TextButton(
                        onPressed:
                            promotionBusy ||
                                state.status == TransactionStatus.loading
                            ? null
                            : widget.controller.loadCheckout,
                        child: Text(strings.retry),
                      ),
                    ] else if (state.slots.length > 1 ||
                        (state.slots.isNotEmpty && selectedSlot == null)) ...[
                      const SizedBox(height: Planext4uSpacing.x2),
                      OutlinedButton.icon(
                        key: const ValueKey('checkout-change-delivery'),
                        onPressed: promotionBusy ? null : _chooseDeliveryTime,
                        icon: const Icon(Icons.edit_calendar_outlined),
                        label: Text(
                          deliveryCopy(
                            selectedSlot == null
                                ? CheckoutDeliveryText.chooseTime
                                : CheckoutDeliveryText.changeTime,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              TextField(
                key: const ValueKey('checkout-promotion-code'),
                controller: _promotion,
                enabled: !promotionBusy,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Promotion code',
                  prefixIcon: const Icon(Icons.local_offer_outlined),
                  suffixIcon: IconButton(
                    tooltip: 'Apply promotion',
                    onPressed: promotionBusy ? null : _quote,
                    icon: const Icon(Icons.arrow_forward),
                  ),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _quote(),
              ),
              if (quote != null && quote.promotionCode.isNotEmpty)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'Applied code: ${quote.promotionCode}',
                    key: const ValueKey('checkout-applied-promotion'),
                  ),
                ),
              if (editedPromotion.isNotEmpty &&
                  editedPromotion != (quote?.promotionCode ?? ''))
                const Text('This edited code has not been applied.'),
              if (editedPromotion.isNotEmpty ||
                  quote?.promotionCode.isNotEmpty == true)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: promotionBusy ? null : _removePromotion,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Remove promotion'),
                  ),
                ),
              if (state.wallet != null && state.wallet!.balance > 0) ...[
                const SizedBox(height: Planext4uSpacing.x3),
                Semantics(
                  label: 'Use Planext points',
                  value: '$_walletPoints points',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Use Planext points',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text('Available: ${state.wallet!.balance} points'),
                      Slider(
                        value: _walletPoints.toDouble(),
                        max: state.wallet!.balance.toDouble(),
                        divisions: state.wallet!.balance.clamp(1, 100),
                        label: '$_walletPoints',
                        onChanged: (value) =>
                            setState(() => _walletPoints = value.round()),
                        onChangeEnd: (_) => _quote(),
                      ),
                    ],
                  ),
                ),
              ],
              if (widget.controller.cashWallet?.account case final account?
                  when account.availableMinor > 0 &&
                      !account.requiresReconciliation) ...[
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _useMoney,
                  onChanged: _moneyQuoting
                      ? null
                      : (value) {
                          setState(() => _useMoney = value ?? false);
                          _quote();
                        },
                  title: const Text('Use money balance'),
                  subtitle: Text(
                    'Available ${account.available.display()} · separate from reward points',
                  ),
                ),
              ],
              const SizedBox(height: Planext4uSpacing.x4),
              if (quote == null &&
                  !recoveryBlocked &&
                  !quoteFailed &&
                  (_addressId == null || _slotId == null))
                Planext4uStatePanel(
                  state: Planext4uViewState.empty,
                  title: _addressId == null
                      ? 'Choose a delivery address'
                      : deliveryCopy(CheckoutDeliveryText.chooseTime),
                  message: _addressId == null
                      ? 'Add or choose an address that can receive this order.'
                      : 'Choose an available delivery time to see your total.',
                )
              else if (quote == null && !recoveryBlocked)
                Planext4uStatePanel(
                  state: quoteFailed
                      ? Planext4uViewState.error
                      : Planext4uViewState.loading,
                  title: quoteFailed ? 'Review checkout' : 'Calculating total',
                  message: quoteFailed
                      ? 'Review your promotion, delivery details and cart, then refresh checkout.'
                      : 'Prices, tax and fees come directly from Planext4u.',
                )
              else if (quote != null) ...[
                Planext4uSectionCard(
                  title: strings.orderReview,
                  icon: Icons.receipt_long_outlined,
                  child: Column(
                    children: [
                      for (final item in quote.items)
                        _CheckoutReviewItem(item: item),
                      const Divider(),
                      _AmountRow('Subtotal', quote.subtotal.display()),
                      _AmountRow('Promotion', '- ${quote.discount.display()}'),
                      _AmountRow('Tax', quote.tax.display()),
                      _AmountRow('Delivery & fees', quote.fees.display()),
                      _AmountRow(
                        'Reward points',
                        '- ${quote.walletApplied.display()}',
                      ),
                      if (quote.cashWalletApplied != null)
                        _AmountRow(
                          'Money balance',
                          '- ${quote.cashWalletApplied!.display()}',
                        ),
                      const Divider(height: 24),
                      _AmountRow(
                        quote.cashWalletApplied == null
                            ? strings.total
                            : 'Remaining payment',
                        quote.total.display(),
                        strong: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Planext4uSpacing.x4),
                Planext4uSectionCard(
                  title: strings.payment,
                  icon: Icons.payments_outlined,
                  child: RadioGroup<CustomerPaymentMethod>(
                    groupValue: _method,
                    onChanged: (method) => setState(() => _method = method),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final method in quote.paymentMethods)
                          RadioListTile<CustomerPaymentMethod>(
                            value: method,
                            enabled: !promotionBusy,
                            selected: _method == method,
                            selectedTileColor: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerLow,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                Planext4uRadii.control,
                              ),
                            ),
                            title: Text(
                              method == CustomerPaymentMethod.cod
                                  ? strings.cashOnDelivery
                                  : method == CustomerPaymentMethod.wallet &&
                                        quote.cashWalletApplied != null
                                  ? 'Money balance'
                                  : method.label,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: quote == null
          ? null
          : Planext4uActionBar(
              child: Builder(
                builder: (context) {
                  final placeOrder = FilledButton.icon(
                    onPressed:
                        _moneyQuoting ||
                            state.status == TransactionStatus.loading ||
                            state.status == TransactionStatus.placing ||
                            state.status == TransactionStatus.quoting
                        ? null
                        : state.payment?.canRetryPayment == true
                        ? _retryPayment
                        : state.paymentConfirmationPending
                        ? widget.controller.recoverPayment
                        : _method != null
                        ? _place
                        : null,
                    icon: state.status == TransactionStatus.placing
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.lock_outline),
                    label: Text(
                      state.payment?.canRetryPayment == true
                          ? 'Retry payment • ${quote.total.display()}'
                          : state.paymentConfirmationPending
                          ? 'Check payment status'
                          : quote.total.amountMinor == 0 &&
                                quote.cashWalletApplied != null
                          ? 'Place order with money balance'
                          : 'Place order',
                    ),
                  );
                  if (state.paymentConfirmationPending ||
                      state.payment?.canRetryPayment == true) {
                    return placeOrder;
                  }
                  return Planext4uPriceAction(
                    label: 'Order total',
                    amount: quote.total.display(),
                    action: placeOrder,
                  );
                },
              ),
            ),
    );
  }
}

final class _CheckoutDeliveryPicker extends StatelessWidget {
  const _CheckoutDeliveryPicker({
    required this.slots,
    required this.selectedId,
  });

  final List<CustomerDeliverySlot> slots;
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    final copy = Planext4uLocalizations.of(context).checkoutDelivery;
    return FractionallySizedBox(
      heightFactor: .84,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Planext4uSpacing.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        copy(CheckoutDeliveryText.chooseTime),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Expanded(
                child: RadioGroup<String>(
                  groupValue: selectedId,
                  onChanged: (id) {
                    if (id != null) Navigator.of(context).pop(id);
                  },
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: Planext4uSpacing.x4),
                    itemCount: slots.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final slot = slots[index];
                      return RadioListTile<String>(
                        key: ValueKey('checkout-delivery-slot-${slot.id}'),
                        value: slot.id,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          formatIndiaAppointment(
                            context,
                            slot.windowStart,
                            slot.windowEnd,
                          ),
                        ),
                        subtitle: Text(
                          copy(
                            CheckoutDeliveryText.fee,
                            value: slot.fee.display(),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _CheckoutReviewItem extends StatelessWidget {
  const _CheckoutReviewItem({required this.item});

  final CartLine item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amount = item.lineTotal.display();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final names = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.itemName, style: theme.textTheme.titleSmall),
              Text('${item.variantName} × ${item.quantity}'),
            ],
          );
          final price = Text(
            amount,
            style: theme.textTheme.labelLarge?.copyWith(
              fontFeatures: Planext4uTextStyles.identifier.fontFeatures,
            ),
          );
          if (constraints.maxWidth < 240 ||
              MediaQuery.textScalerOf(context).scale(1) >= 1.5) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [names, const SizedBox(height: 4), price],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: names),
              const SizedBox(width: 12),
              Flexible(child: price),
            ],
          );
        },
      ),
    );
  }
}

class _CheckoutAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _CheckoutAppBar();
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
  @override
  Widget build(BuildContext context) => AppBar(
    toolbarHeight: kToolbarHeight,
    title: Text(Planext4uLocalizations.of(context).secureCheckout),
  );
}

final class _AmountRow extends StatelessWidget {
  const _AmountRow(this.label, this.value, {this.strong = false});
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
          style: strong
              ? Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)
              : null,
        ),
      ],
    ),
  );
}

final class CustomerAddressesScreen extends StatefulWidget {
  const CustomerAddressesScreen({required this.controller, super.key});
  final TransactionController controller;

  @override
  State<CustomerAddressesScreen> createState() =>
      _CustomerAddressesScreenState();
}

final class _CustomerAddressesScreenState
    extends State<CustomerAddressesScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    if (widget.controller.state.addresses.isEmpty) {
      widget.controller.loadCheckout();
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

  Future<void> _edit([CustomerAddress? current]) async {
    final draft = await Navigator.of(context).push<CustomerAddressDraft>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _AddressEditor(current: current),
      ),
    );
    if (draft == null) return;
    final saved = await widget.controller.saveAddress(
      current: current,
      draft: draft,
    );
    if (!saved || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(current == null ? 'Address added' : 'Address updated'),
      ),
    );
  }

  Future<void> _delete(CustomerAddress value) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove address?'),
        content: Text(
          '${value.label} will no longer be available at checkout.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true) await widget.controller.deleteAddress(value);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    return Scaffold(
      appBar: AppBar(title: const Text('Saved addresses')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text('Add address'),
      ),
      body: Planext4uReadingPane(
        child: SafeArea(
          child:
              state.status == TransactionStatus.loading &&
                  state.addresses.isEmpty
              ? const Planext4uStatePanel(
                  state: Planext4uViewState.loading,
                  title: 'Loading addresses',
                  message: 'Checking saved delivery locations.',
                )
              : state.addresses.isEmpty
              ? Planext4uStatePanel(
                  state: state.status == TransactionStatus.failure
                      ? Planext4uViewState.error
                      : Planext4uViewState.empty,
                  title: state.status == TransactionStatus.failure
                      ? 'Couldn’t load addresses'
                      : 'No saved addresses',
                  message:
                      state.message ??
                      'Add a serviceable address for checkout.',
                  actionLabel: 'Try again',
                  onAction: widget.controller.loadCheckout,
                )
              : RefreshIndicator(
                  onRefresh: widget.controller.loadCheckout,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      Planext4uSpacing.x4,
                      Planext4uSpacing.x4,
                      Planext4uSpacing.x4,
                      96,
                    ),
                    itemCount: state.addresses.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: Planext4uSpacing.x2),
                    itemBuilder: (context, index) {
                      final address = state.addresses[index];
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            address.serviceable
                                ? Icons.location_on_outlined
                                : Icons.location_off_outlined,
                          ),
                          title: Row(
                            children: [
                              Expanded(child: Text(address.label)),
                              if (address.isDefault)
                                const Chip(label: Text('Default')),
                            ],
                          ),
                          subtitle: Text(
                            [
                              if (address.line1.isNotEmpty) address.line1,
                              address.locality,
                              address.postalCode,
                              address.serviceable
                                  ? 'Serviceable'
                                  : 'Outside current service area',
                            ].join(' • '),
                          ),
                          isThreeLine: true,
                          onTap: () => _edit(address),
                          trailing: IconButton(
                            tooltip: 'Remove ${address.label}',
                            onPressed: state.addresses.length == 1
                                ? null
                                : () => _delete(address),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ),
    );
  }
}

final class _AddressEditor extends StatefulWidget {
  const _AddressEditor({this.current});
  final CustomerAddress? current;
  @override
  State<_AddressEditor> createState() => _AddressEditorState();
}

final class _AddressEditorState extends State<_AddressEditor> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.current?.label);
  late final _line1 = TextEditingController(text: widget.current?.line1);
  late final _line2 = TextEditingController(text: widget.current?.line2);
  late final _locality = TextEditingController(text: widget.current?.locality);
  late final _postal = TextEditingController(text: widget.current?.postalCode);
  late bool _default = widget.current?.isDefault ?? false;

  @override
  void dispose() {
    _label.dispose();
    _line1.dispose();
    _line2.dispose();
    _locality.dispose();
    _postal.dispose();
    super.dispose();
  }

  String? _required(String? value, String label, {int minimum = 2}) {
    final normalized = value?.trim() ?? '';
    if (normalized.length < minimum) return '$label is required.';
    return null;
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      CustomerAddressDraft(
        label: _label.text,
        line1: _line1.text,
        line2: _line2.text,
        locality: _locality.text,
        postalCode: _postal.text,
        latitude: widget.current?.latitude,
        longitude: widget.current?.longitude,
        isDefault: _default,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.current == null ? 'Add address' : 'Edit address'),
      actions: [TextButton(onPressed: _submit, child: const Text('Save'))],
    ),
    body: Planext4uReadingPane(
      child: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              TextFormField(
                controller: _label,
                textInputAction: TextInputAction.next,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Label'),
                validator: (value) => _required(value, 'Label', minimum: 1),
              ),
              TextFormField(
                controller: _line1,
                textInputAction: TextInputAction.next,
                maxLength: 240,
                autofillHints: const [AutofillHints.streetAddressLine1],
                decoration: const InputDecoration(labelText: 'Address line 1'),
                validator: (value) =>
                    _required(value, 'Address line 1', minimum: 3),
              ),
              TextFormField(
                controller: _line2,
                textInputAction: TextInputAction.next,
                maxLength: 240,
                autofillHints: const [AutofillHints.streetAddressLine2],
                decoration: const InputDecoration(
                  labelText: 'Address line 2 (optional)',
                ),
              ),
              TextFormField(
                controller: _locality,
                textInputAction: TextInputAction.next,
                maxLength: 100,
                autofillHints: const [AutofillHints.addressCity],
                decoration: const InputDecoration(
                  labelText: 'Locality or city',
                ),
                validator: (value) => _required(value, 'Locality'),
              ),
              TextFormField(
                controller: _postal,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                maxLength: 12,
                autofillHints: const [AutofillHints.postalCode],
                decoration: const InputDecoration(
                  labelText: 'Postal or PIN code',
                ),
                validator: (value) =>
                    _required(value, 'Postal code', minimum: 3),
                onFieldSubmitted: (_) => _submit(),
              ),
              SwitchListTile(
                value: _default,
                onChanged: (value) => setState(() => _default = value),
                title: const Text('Use as default address'),
              ),
              const SizedBox(height: Planext4uSpacing.x4),
              FilledButton(
                onPressed: _submit,
                child: const Text('Save address'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

enum CustomerActivityTab { orders, wallet }

final class CustomerActivityScreen extends StatefulWidget {
  const CustomerActivityScreen({
    required this.controller,
    this.initialTab = CustomerActivityTab.orders,
    this.paymentLauncher = const UnavailablePaymentProviderLauncher(),
    this.registrationRewards,
    super.key,
  });
  final TransactionController controller;
  final CustomerActivityTab initialTab;
  final PaymentProviderLauncher paymentLauncher;
  final RegistrationRewardRemote? registrationRewards;
  @override
  State<CustomerActivityScreen> createState() => _CustomerActivityScreenState();
}

final class _CustomerActivityScreenState extends State<CustomerActivityScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 2,
    initialIndex: widget.initialTab.index,
    vsync: this,
  );
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _loadAfterBuild();
  }

  @override
  void didUpdateWidget(covariant CustomerActivityScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _loadAfterBuild();
    }
  }

  void _loadAfterBuild() {
    // The underlying customer route also listens to this controller.
    final controller = widget.controller;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(widget.controller, controller)) {
        unawaited(controller.loadActivity());
      }
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _tabs.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _copyReferral(ReferralProfile referral) async {
    final owner = widget.controller;
    final value = referral.shareUrl.isEmpty ? referral.code : referral.shareUrl;
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted && identical(widget.controller, owner)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            Planext4uLocalizations.of(
              context,
            ).walletReferral(WalletReferralText.copied),
          ),
        ),
      );
    }
  }

  Future<void> _applyReferral() async {
    final owner = widget.controller;
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _ReferralCodeDialog(),
    );
    if (code == null || !mounted || !identical(widget.controller, owner)) {
      return;
    }
    final applied = await owner.applyReferral(code);
    if (applied && mounted && identical(widget.controller, owner)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            Planext4uLocalizations.of(
              context,
            ).walletReferral(WalletReferralText.applied),
          ),
        ),
      );
    }
  }

  Future<void> _refill(WalletRefillOffer offer) async {
    final controller = widget.controller, launcher = widget.paymentLauncher;
    bool current() =>
        mounted &&
        identical(widget.controller, controller) &&
        identical(widget.paymentLauncher, launcher);
    final method = offer.paymentMethods.isEmpty
        ? null
        : offer.paymentMethods.first;
    if (method == null) return;
    final payment = await controller.createWalletRefill(offer, method);
    if (!current() || payment == null || !payment.canContinuePayment) return;
    try {
      await launcher.launch(payment);
    } catch (_) {
      if (mounted && current()) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'The payment window did not complete. You can check or retry it safely.',
            ),
          ),
        );
      }
    }
    if (!current()) return;
    await controller.recoverPayment();
    if (!current()) return;
    await controller.loadActivity();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final strings = Planext4uLocalizations.of(context);
    return Column(
      children: [
        TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: strings.orders),
            Tab(
              text: widget.controller.cashWallet == null
                  ? strings.points
                  : strings.walletTitle,
            ),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [_orders(state), _wallet(state, strings)],
          ),
        ),
      ],
    );
  }

  Widget _orders(TransactionState state) {
    if (state.status == TransactionStatus.loading && state.orders.isEmpty) {
      return const Planext4uStatePanel(
        state: Planext4uViewState.loading,
        title: 'Loading orders',
        message: 'Checking your latest activity.',
      );
    }
    if (state.orders.isEmpty) {
      return Planext4uStatePanel(
        state: state.status == TransactionStatus.failure
            ? Planext4uViewState.error
            : Planext4uViewState.empty,
        title: state.status == TransactionStatus.failure
            ? 'Couldn’t load orders'
            : 'No orders yet',
        message: state.message ?? 'Your marketplace orders will appear here.',
        actionLabel: 'Refresh',
        onAction: widget.controller.loadActivity,
      );
    }
    return RefreshIndicator(
      onRefresh: widget.controller.loadActivity,
      child: ListView.builder(
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        itemCount: state.orders.length,
        itemBuilder: (context, index) {
          final order = state.orders[index];
          return Card(
            child: ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.local_shipping_outlined),
              ),
              title: Text(
                'Order #${order.id.length > 8 ? order.id.substring(0, 8).toUpperCase() : order.id}',
              ),
              subtitle: Text(
                '${order.status.replaceAll('_', ' ')} · ${MaterialLocalizations.of(context).formatMediumDate(order.createdAt.toLocal())}\n${order.paymentLabel}',
              ),
              isThreeLine: true,
              trailing: Text(order.reviewTotal.display()),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => OrderDetailScreen(
                    order: order,
                    controller: widget.controller,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _wallet(TransactionState state, Planext4uLocalizations strings) {
    final wallet = state.wallet;
    final experience = widget.controller.walletExperience;
    if (wallet == null) {
      return const Planext4uStatePanel(
        state: Planext4uViewState.loading,
        title: 'Loading points',
        message: 'Reconciling your points ledger.',
      );
    }
    return RefreshIndicator(
      onRefresh: widget.controller.loadActivity,
      child: ListView(
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        children: [
          if (widget.controller.cashWallet case final money?) ...[
            CashWalletPanel(
              controller: money,
              paymentLauncher: widget.paymentLauncher,
            ),
            const SizedBox(height: 16),
          ],
          Planext4uSummaryHeader(
            title: '${wallet.balance}',
            label: strings.walletRewardPoints,
            description: strings.walletRewardExplanation,
            icon: Icons.stars_outlined,
          ),
          const SizedBox(height: Planext4uSpacing.x3),
          if (experience != null) ...[
            Card(
              key: const ValueKey('wallet-referral'),
              child: Padding(
                padding: const EdgeInsets.all(Planext4uSpacing.x4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.walletReferral(WalletReferralText.invite),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: Planext4uSpacing.x1),
                    Text(
                      strings.walletReferral(WalletReferralText.explanation),
                    ),
                    const SizedBox(height: Planext4uSpacing.x2),
                    SelectableText(
                      experience.referral.code,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Wrap(
                      spacing: Planext4uSpacing.x2,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _copyReferral(experience.referral),
                          icon: const Icon(Icons.copy_outlined),
                          label: Text(
                            strings.walletReferral(WalletReferralText.copy),
                          ),
                        ),
                        if (experience.referral.pendingCode.isEmpty &&
                            !experience.referral.rewarded)
                          TextButton(
                            onPressed: _applyReferral,
                            child: Text(
                              strings.walletReferral(
                                WalletReferralText.haveCode,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (experience.referral.pendingCode.isNotEmpty)
                      Text(
                        strings.walletReferral(
                          WalletReferralText.savedCode,
                          value: experience.referral.pendingCode,
                        ),
                      ),
                    if (widget.registrationRewards case final rewards?)
                      TextButton.icon(
                        key: const ValueKey('wallet-registration-rewards'),
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                RegistrationRewardsScreen(remote: rewards),
                          ),
                        ),
                        icon: const Icon(Icons.card_giftcard_outlined),
                        label: Text(
                          strings.walletReferral(WalletReferralText.status),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (experience.refills.isNotEmpty) ...[
              const SizedBox(height: Planext4uSpacing.x3),
              Text(
                'Refill points',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              for (final offer in experience.refills)
                Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.add_card_outlined),
                    ),
                    title: Text('${offer.totalPoints} points'),
                    subtitle: Text(
                      offer.bonusPoints == 0
                          ? offer.price.display()
                          : '${offer.price.display()} • includes ${offer.bonusPoints} bonus points',
                    ),
                    trailing: FilledButton(
                      onPressed: () => _refill(offer),
                      child: const Text('Refill'),
                    ),
                  ),
                ),
            ],
            if (experience.campaigns.isNotEmpty) ...[
              const SizedBox(height: Planext4uSpacing.x3),
              Text(
                'Ways to earn',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final campaign in experience.campaigns)
                ListTile(
                  leading: const Icon(Icons.stars_outlined),
                  title: Text(campaign.title),
                  subtitle: Text(campaign.description),
                  trailing: Text('+${campaign.points}'),
                ),
            ],
            const SizedBox(height: Planext4uSpacing.x3),
            Text(
              'Points history',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ],
          for (final entry in wallet.entries.reversed)
            ListTile(
              leading: Icon(
                entry.deltaPoints >= 0
                    ? Icons.add_circle_outline
                    : Icons.remove_circle_outline,
              ),
              title: Text(entry.category.replaceAll('_', ' ')),
              subtitle: Text(
                entry.originalExpiryAt == null
                    ? entry.sourceReference
                    : '${entry.sourceReference} • expires ${entry.originalExpiryAt!.toLocal().toString().split(' ').first}',
              ),
              trailing: Text(
                '${entry.deltaPoints >= 0 ? '+' : ''}${entry.deltaPoints}',
                style: TextStyle(
                  color: entry.deltaPoints >= 0
                      ? Colors.green.shade700
                      : Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

final class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({
    required this.order,
    required this.controller,
    super.key,
  });
  final CustomerOrder order;
  final TransactionController controller;
  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

final class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late CustomerOrder _order;
  CustomerDeliveryCodesController? _deliveryCodes;
  int _scope = 0, _refreshRequest = 0;
  bool _refreshing = false;
  bool _reviewingAction = false;
  String? _refreshError, _actionNotice;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _order = widget.order;
    _deliveryCodes = widget.controller.deliveryCodesFor(_order);
  }

  @override
  void didUpdateWidget(OrderDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changedOwner = !identical(widget.controller, oldWidget.controller);
    if (changedOwner) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
    if (changedOwner || widget.order.id != oldWidget.order.id) {
      _scope++;
      _deliveryCodes?.dispose();
      _order = widget.order;
      _deliveryCodes = widget.controller.deliveryCodesFor(_order);
      _refreshing = false;
      _reviewingAction = false;
      _refreshError = _actionNotice = null;
    } else if (widget.order.revision > _order.revision) {
      _order = widget.order;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _deliveryCodes?.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  bool _current(int scope) =>
      mounted && scope == _scope && !widget.controller.isDisposed;

  bool _foreground(int scope) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return _current(scope) &&
        ModalRoute.of(context)?.isCurrent != false &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
  }

  bool get _actionBusy =>
      _reviewingAction || widget.controller.orderActionPending(_order.id);

  Future<void> _refresh({bool afterUnconfirmed = false}) async {
    if (_refreshing && !afterUnconfirmed) return;
    final scope = _scope, request = ++_refreshRequest;
    final reviewed = _order;
    final controller = widget.controller;
    bool current() => _current(scope) && request == _refreshRequest;
    setState(() {
      _refreshing = true;
      _refreshError = null;
    });
    try {
      final order = await controller.refreshOrder(reviewed.id);
      if (!current()) return;
      if (order.id != reviewed.id || order.revision < reviewed.revision) {
        throw const FormatException('Order status could not be verified.');
      }
      if (order.revision >= _order.revision) setState(() => _order = order);
    } catch (_) {
      if (current()) {
        setState(
          () => _refreshError = 'Could not refresh this order. Try again.',
        );
      }
    } finally {
      if (current()) setState(() => _refreshing = false);
    }
  }

  Future<void> _openShipment(CustomerOrderShipment shipment) async {
    final scope = _scope, order = _order;
    final controller = widget.controller;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CustomerShipmentScreen(
          orderId: order.id,
          shipment: shipment,
          controller: controller,
        ),
      ),
    );
    if (_foreground(scope)) await _refresh();
  }

  Future<void> _cancel() => _runOrderAction<String>(
    'REQUEST_CANCELLATION',
    (_) => _cancelDialog(),
    (controller, order, reason) => controller.cancel(order, reason),
  );

  Future<void> _return() => _runOrderAction<_ReturnRequest>(
    'REQUEST_RETURN',
    (order) => showDialog<_ReturnRequest>(
      context: context,
      builder: (_) => _ReturnRequestDialog(lines: order.lines),
    ),
    (controller, order, request) =>
        controller.requestReturn(order, request.lines, request.reason),
  );

  Future<void> _rate() => _runOrderAction<_RatingRequest>(
    'RATE_ORDER',
    (_) => showDialog<_RatingRequest>(
      context: context,
      builder: (_) => const _RatingDialog(),
    ),
    (controller, order, rating) =>
        controller.rate(order, rating.score, rating.comment),
  );

  Future<void> _confirmDelivery() => _runOrderAction<bool>(
    'CONFIRM_DELIVERY',
    (_) => true,
    (controller, order, _) => controller.confirmDelivery(order),
  );

  Future<void> _runOrderAction<T extends Object>(
    String capability,
    FutureOr<T?> Function(CustomerOrder order) review,
    Future<CustomerOrder?> Function(
      TransactionController controller,
      CustomerOrder order,
      T input,
    )
    submit,
  ) async {
    final scope = _scope, reviewed = _order;
    final controller = widget.controller;
    if (_actionBusy ||
        !_foreground(scope) ||
        !reviewed.allowedActions.contains(capability)) {
      return;
    }
    setState(() {
      _reviewingAction = true;
      _actionNotice = null;
    });
    try {
      final input = await review(reviewed);
      if (input == null || !_foreground(scope)) return;
      if (_order.revision != reviewed.revision) {
        setState(
          () => _actionNotice =
              'Order details changed. Review them before trying again.',
        );
        return;
      }
      final value = await submit(controller, reviewed, input);
      if (!_current(scope)) return;
      if (value == null) {
        setState(
          () => _actionNotice =
              'This action could not be confirmed. Check the latest order status before trying again.',
        );
        await _refresh(afterUnconfirmed: true);
      } else if (value.revision >= _order.revision) {
        setState(() => _order = value);
      }
    } finally {
      if (_current(scope)) setState(() => _reviewingAction = false);
    }
  }

  Future<String?> _cancelDialog() {
    var reason = '';
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Request cancellation'),
        content: TextField(
          onChanged: (value) => reason = value.trim(),
          decoration: const InputDecoration(labelText: 'Reason'),
          maxLength: 500,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () {
              if (reason.isNotEmpty) Navigator.pop(context, reason);
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(Planext4uLocalizations.of(context).orderTracking),
      actions: [
        IconButton(
          tooltip: 'Refresh order',
          onPressed: _refreshing ? null : _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    bottomNavigationBar: _order.allowedActions.contains('CONFIRM_DELIVERY')
        ? Planext4uActionBar(
            child: FilledButton(
              onPressed: _actionBusy ? null : _confirmDelivery,
              child: const Text('Confirm delivery'),
            ),
          )
        : null,
    body: Planext4uReadingPane(
      maxWidth: 820,
      child: ListView(
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        children: [
          Planext4uSummaryHeader(
            title: _order.status.replaceAll('_', ' '),
            label:
                'Order #${_order.id.length > 8 ? _order.id.substring(0, 8).toUpperCase() : _order.id}',
            icon: Icons.local_shipping_outlined,
            description:
                '${Planext4uLocalizations.of(context).checkoutDelivery(CheckoutDeliveryText.time)} · '
                '${formatIndiaAppointment(context, _order.deliveryWindowStart, _order.deliveryWindowEnd)}',
          ),
          const SizedBox(height: Planext4uSpacing.x3),
          if (_order.fulfillment.facilityLabel case final String facility)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.warehouse_outlined),
              title: const Text('Warehouse delivery'),
              subtitle: Text(facility),
            ),
          if (_deliveryCodes case final CustomerDeliveryCodesController codes)
            CustomerDeliveryCodesPanel(
              key: ObjectKey(codes),
              controller: codes,
            ),
          if (_refreshing) const LinearProgressIndicator(),
          if (_refreshError != null) Text(_refreshError!),
          if (_order.shipments.isNotEmpty) ...[
            const SizedBox(height: Planext4uSpacing.x4),
            Text('Shipments', style: Theme.of(context).textTheme.titleLarge),
            const Text(
              'Each merchant prepares and delivers its own shipment. Check each shipment for delivery proof and updates.',
            ),
            for (var index = 0; index < _order.shipments.length; index++)
              Card(
                child: ListTile(
                  key: ValueKey(
                    'customer-shipment-${_order.shipments[index].id}',
                  ),
                  title: Text(
                    'Shipment ${index + 1} • ${_order.shipments[index].status.replaceAll('_', ' ')}',
                  ),
                  subtitle: Text(
                    _order.shipments[index].lines
                        .map((line) => '${line.quantity} × ${line.itemName}')
                        .join('\n'),
                  ),
                  isThreeLine: false,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: widget.controller.shipmentFulfillmentAvailable
                      ? () => _openShipment(_order.shipments[index])
                      : null,
                ),
              ),
          ],
          const SizedBox(height: Planext4uSpacing.x4),
          Planext4uDetailGroup(
            title: 'Items',
            children: [
              for (final line in _order.lines)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(line.itemName),
                  subtitle: Text('${line.variantName} × ${line.quantity}'),
                  trailing: Text(line.lineTotal.display()),
                ),
              _AmountRow(
                Planext4uLocalizations.of(context).total,
                _order.reviewTotal.display(),
                strong: true,
              ),
            ],
          ),
          if (_verifiedCarrierDelivery(_order.timeline) case final event?
              when _order.shipments.isEmpty)
            _CarrierDeliveryEvidence(event: event)
          else if (_order.shipments.isEmpty && _order.proof != null) ...[
            const SizedBox(height: Planext4uSpacing.x3),
            Card(
              child: ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: const Text('Proof of delivery verified'),
                subtitle: Text(
                  _order.proof!.otpVerified
                      ? 'Recipient OTP verified'
                      : _order.proof!.recipientName?.isNotEmpty == true
                      ? 'Received by ${_order.proof!.recipientName}'
                      : 'Delivery evidence recorded',
                ),
              ),
            ),
          ],
          const SizedBox(height: Planext4uSpacing.x4),
          Planext4uTimeline(
            title: 'Timeline',
            events: [
              for (final event in _order.timeline)
                (
                  title: event.status.replaceAll('_', ' '),
                  detail:
                      '${event.actor == 'PLATFORM'
                          ? 'Planext4u'
                          : event.actor == 'VENDOR'
                          ? 'Seller'
                          : event.actor} · ${MaterialLocalizations.of(context).formatMediumDate(event.createdAt.toLocal())}, ${_time(event.createdAt)}${event.reason.isEmpty || event.actor == 'PLATFORM' ? '' : '\n${event.reason}'}',
                ),
            ],
          ),
          const SizedBox(height: Planext4uSpacing.x4),
          if (_actionNotice case final notice?)
            Semantics(liveRegion: true, child: Text(notice)),
          Wrap(
            spacing: Planext4uSpacing.x2,
            runSpacing: Planext4uSpacing.x2,
            children: [
              if (_order.allowedActions.contains('REQUEST_CANCELLATION'))
                OutlinedButton(
                  onPressed: _actionBusy ? null : _cancel,
                  child: const Text('Cancel order'),
                ),
              if (_order.allowedActions.contains('REQUEST_RETURN'))
                OutlinedButton(
                  onPressed: _actionBusy ? null : _return,
                  child: const Text('Request return'),
                ),
              if (_order.allowedActions.contains('RATE_ORDER'))
                FilledButton(
                  onPressed: _actionBusy ? null : _rate,
                  child: const Text('Rate order'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

final class CustomerShipmentScreen extends StatefulWidget {
  const CustomerShipmentScreen({
    required this.orderId,
    required this.shipment,
    required this.controller,
    super.key,
  });
  final String orderId;
  final CustomerOrderShipment shipment;
  final TransactionController controller;

  @override
  State<CustomerShipmentScreen> createState() => _CustomerShipmentScreenState();
}

OrderTimelineEvent? _verifiedCarrierDelivery(
  List<OrderTimelineEvent> timeline,
) => timeline
    .where(
      (event) =>
          event.actor == 'CARRIER' &&
          event.status == 'DELIVERED_PENDING_CONFIRMATION',
    )
    .lastOrNull;

final class _CarrierDeliveryEvidence extends StatelessWidget {
  const _CarrierDeliveryEvidence({required this.event});

  final OrderTimelineEvent event;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.verified_user_outlined),
      title: Text(
        Planext4uLocalizations.of(
          context,
        ).carrierDelivery(CarrierDeliveryText.verified),
      ),
      subtitle: Text(formatIndiaInstant(context, event.createdAt)),
    ),
  );
}

final class _CustomerShipmentScreenState extends State<CustomerShipmentScreen>
    with WidgetsBindingObserver {
  late CustomerOrderShipment _shipment = widget.shipment;
  ShipmentTracking? _tracking;
  final _confirmKeys = <String, String>{};
  Timer? _timer;
  int _request = 0, _scope = 0, _chatRefresh = 0;
  bool _foreground = true, _loading = false, _confirming = false;
  CarrierDeliveryText? _trackingError;
  String? _orderError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (_foreground) {
      unawaited(_refresh());
      _startTimer();
    }
  }

  @override
  void didUpdateWidget(covariant CustomerShipmentScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderId == widget.orderId &&
        oldWidget.shipment.id == widget.shipment.id &&
        identical(oldWidget.controller, widget.controller)) {
      return;
    }
    _scope++;
    _request++;
    _shipment = widget.shipment;
    _tracking = null;
    _trackingError = null;
    _orderError = null;
    _loading = false;
    _confirming = false;
    _confirmKeys.clear();
    unawaited(_refresh());
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!_confirming) unawaited(_refresh());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (foreground) {
      _startTimer();
      unawaited(_refresh());
    } else {
      _timer?.cancel();
      _request++;
      if (mounted) {
        setState(() {
          _tracking = null;
          _loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _request++;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _confirmKeys.clear();
    super.dispose();
  }

  Future<void> _refreshAll() {
    setState(() => _chatRefresh++);
    return _refresh();
  }

  Future<void> _refresh() async {
    final owner = widget.controller;
    if (_loading || !_foreground || !mounted || owner.isDisposed) return;
    final request = ++_request;
    final orderId = widget.orderId, shipmentId = widget.shipment.id;
    bool current() => mounted && request == _request && !owner.isDisposed;
    setState(() {
      _loading = true;
      _orderError = null;
    });
    Future<void> loadOrder() async {
      try {
        final order = await owner.refreshOrder(orderId);
        if (!current()) return;
        final shipment = order.shipments
            .where((value) => value.id == shipmentId)
            .single;
        if (order.id != orderId) {
          throw const FormatException('Order reference changed.');
        }
        if (shipment.revision >= _shipment.revision) {
          setState(() => _shipment = shipment);
        }
      } catch (_) {
        if (current()) {
          setState(
            () => _orderError = 'Shipment status could not be refreshed.',
          );
        }
      }
    }

    Future<void> loadTracking() async {
      if (_verifiedCarrierDelivery(_shipment.timeline) != null) return;
      try {
        final value = await owner.shipmentTracking(orderId, shipmentId);
        if (value.orderId != orderId || value.shipmentId != shipmentId) {
          throw const FormatException('Shipment tracking reference changed.');
        }
        if (current()) {
          setState(() {
            _tracking = value;
            _trackingError = null;
          });
        }
      } catch (error) {
        if (current()) {
          setState(() {
            _tracking = null;
            _trackingError = error is ApiFailure && error.statusCode == 404
                ? CarrierDeliveryText.trackingUnavailable
                : CarrierDeliveryText.trackingFailed;
          });
        }
      }
    }

    await Future.wait([loadOrder(), loadTracking()]);
    if (current()) setState(() => _loading = false);
  }

  Future<void> _confirm() async {
    final owner = widget.controller, scope = _scope;
    final orderId = widget.orderId, shipmentId = _shipment.id;
    if (!_foreground ||
        owner.isDisposed ||
        _confirming ||
        !_shipment.allowedActions.contains('CONFIRM_DELIVERY')) {
      return;
    }
    bool current() => mounted && scope == _scope && !owner.isDisposed;
    final key = _confirmKeys.putIfAbsent(
      '${_shipment.id}:${_shipment.revision}',
      IdempotencyKey.generate,
    );
    setState(() {
      _confirming = true;
      _orderError = null;
    });
    try {
      final order = await owner.confirmShipment(
        orderId,
        _shipment,
        idempotencyKey: key,
      );
      final shipment = order.shipments
          .where((value) => value.id == shipmentId)
          .single;
      if (order.id != orderId) {
        throw const FormatException('Order reference changed.');
      }
      if (current()) setState(() => _shipment = shipment);
    } catch (_) {
      if (current()) {
        setState(
          () => _orderError =
              'Delivery confirmation was not completed. Refresh before retrying.',
        );
      }
    } finally {
      if (current()) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final carrierDelivery = _verifiedCarrierDelivery(_shipment.timeline);
    final location = _tracking?.location;
    final freshLocation = location != null && location.freshAt(DateTime.now());
    final owner = widget.controller;
    final orderId = widget.orderId, shipmentId = widget.shipment.id;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shipment details'),
        actions: [
          IconButton(
            tooltip: 'Refresh shipment',
            onPressed: _loading ? null : _refreshAll,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      bottomNavigationBar: _shipment.allowedActions.contains('CONFIRM_DELIVERY')
          ? Planext4uActionBar(
              child: FilledButton(
                onPressed: _confirming ? null : _confirm,
                child: const Text('Confirm this shipment delivery'),
              ),
            )
          : null,
      body: Planext4uReadingPane(
        maxWidth: 820,
        child: RefreshIndicator(
          onRefresh: _refreshAll,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              if (_loading) const LinearProgressIndicator(),
              Planext4uSummaryHeader(
                title: _shipment.status.replaceAll('_', ' '),
                label: 'Shipment',
                icon: Icons.inventory_2_outlined,
                description: 'Shipment ${_shipment.id}',
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              if (_shipment.refundState.isNotEmpty)
                Text(
                  'Refund status: ${_shipment.refundState.replaceAll('_', ' ')}',
                ),
              if (_shipment.amountDue != null)
                Text(
                  'Amount for this shipment ${_shipment.amountDue!.display()}',
                ),
              if (_orderError != null)
                Text(
                  _orderError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (carrierDelivery != null)
                _CarrierDeliveryEvidence(event: carrierDelivery)
              else if (_shipment.proof case final proof?)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.verified_user_outlined),
                    title: const Text('Shipment delivery evidence verified'),
                    subtitle: Text(
                      proof.otpVerified
                          ? 'Recipient OTP verified'
                          : 'Delivery evidence recorded',
                    ),
                  ),
                ),
              if (carrierDelivery == null) ...[
                const SizedBox(height: Planext4uSpacing.x4),
                Text('Tracking', style: Theme.of(context).textTheme.titleLarge),
                if (_trackingError case final issue?)
                  Text(
                    Planext4uLocalizations.of(context).carrierDelivery(issue),
                  ),
                if (_tracking != null) ...[
                  Text(_tracking!.status.replaceAll('_', ' ')),
                  Text(
                    'Updated ${_activityDateTime(context, _tracking!.updatedAt)}',
                  ),
                  if (freshLocation)
                    Text(
                      'Rider ${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)} • accuracy ${location.accuracyMeters.toStringAsFixed(0)} m',
                    )
                  else
                    const Text(
                      'A fresh rider location is not currently available.',
                    ),
                ],
              ],
              const SizedBox(height: Planext4uSpacing.x4),
              Planext4uDetailGroup(
                title: 'Shipment items',
                children: [
                  for (final line in _shipment.lines)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(line.itemName),
                      subtitle: Text('${line.variantName} × ${line.quantity}'),
                      trailing: Text(line.lineTotal.display()),
                    ),
                  _AmountRow(
                    'Shipment total',
                    _shipment.total.display(),
                    strong: true,
                  ),
                ],
              ),
              const SizedBox(height: Planext4uSpacing.x4),
              Planext4uTimeline(
                title: 'Shipment timeline',
                events: [
                  for (final event in _shipment.timeline)
                    (
                      title: event.status.replaceAll('_', ' '),
                      detail: _activityDateTime(context, event.createdAt),
                    ),
                ],
              ),
              if (carrierDelivery == null) ...[
                const SizedBox(height: Planext4uSpacing.x4),
                ShipmentConversationScreen(
                  key: const ValueKey('customer-shipment-chat'),
                  orderId: orderId,
                  shipmentId: shipmentId,
                  scope: owner,
                  isScopeActive: () =>
                      mounted &&
                      identical(widget.controller, owner) &&
                      !owner.isDisposed,
                  embedded: true,
                  refreshRevision: _chatRefresh,
                  messageFieldKey: const ValueKey('shipment-chat-message'),
                  load: () => owner.shipmentConversation(orderId, shipmentId),
                  send: (conversation, body, key) => owner.sendShipmentMessage(
                    conversation,
                    body,
                    idempotencyKey: key,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _activityDateTime(BuildContext context, DateTime time) {
  final local = time.toLocal();
  final formats = MaterialLocalizations.of(context);
  return '${formats.formatMediumDate(local)} · ${TimeOfDay.fromDateTime(local).format(context)}';
}

final class _ReturnRequest {
  const _ReturnRequest(this.lines, this.reason);
  final List<Map<String, Object?>> lines;
  final String reason;
}

final class _ReturnRequestDialog extends StatefulWidget {
  const _ReturnRequestDialog({required this.lines});
  final List<CustomerOrderLine> lines;
  @override
  State<_ReturnRequestDialog> createState() => _ReturnRequestDialogState();
}

final class _ReturnRequestDialogState extends State<_ReturnRequestDialog> {
  final _reason = TextEditingController();
  late final Map<String, int> _quantities = {
    for (final line in widget.lines) line.variantId: 0,
  };

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _reason.text.trim();
    final lines = <Map<String, Object?>>[
      for (final line in widget.lines)
        if ((_quantities[line.variantId] ?? 0) > 0)
          {
            'variant_id': line.variantId,
            'quantity': _quantities[line.variantId],
          },
    ];
    if (reason.isEmpty || lines.isEmpty) return;
    Navigator.pop(context, _ReturnRequest(lines, reason));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Request return'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in widget.lines)
            DropdownButtonFormField<int>(
              initialValue: _quantities[line.variantId],
              decoration: InputDecoration(
                labelText: '${line.itemName} • ${line.variantName}',
              ),
              items: [
                for (var quantity = 0; quantity <= line.quantity; quantity++)
                  DropdownMenuItem(
                    value: quantity,
                    child: Text(quantity == 0 ? 'Do not return' : '$quantity'),
                  ),
              ],
              onChanged: (value) =>
                  setState(() => _quantities[line.variantId] = value ?? 0),
            ),
          TextField(
            controller: _reason,
            decoration: const InputDecoration(labelText: 'What went wrong?'),
            maxLength: 500,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Back'),
      ),
      FilledButton(
        onPressed:
            _reason.text.trim().isNotEmpty &&
                _quantities.values.any((value) => value > 0)
            ? _submit
            : null,
        child: const Text('Submit return'),
      ),
    ],
  );
}

final class _RatingRequest {
  const _RatingRequest(this.score, this.comment);
  final int score;
  final String comment;
}

final class _RatingDialog extends StatefulWidget {
  const _RatingDialog();
  @override
  State<_RatingDialog> createState() => _RatingDialogState();
}

final class _RatingDialogState extends State<_RatingDialog> {
  final _comment = TextEditingController();
  int _score = 5;
  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rate order'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: 'Rating',
          value: '$_score out of 5',
          child: Slider(
            value: _score.toDouble(),
            min: 1,
            max: 5,
            divisions: 4,
            label: '$_score',
            onChanged: (value) => setState(() => _score = value.round()),
          ),
        ),
        TextField(
          controller: _comment,
          maxLength: 1000,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Comment (optional)'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Back'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          _RatingRequest(_score, _comment.text.trim()),
        ),
        child: const Text('Submit rating'),
      ),
    ],
  );
}

String _time(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  return '$hour:${local.minute.toString().padLeft(2, '0')} ${local.hour < 12 ? 'AM' : 'PM'}';
}

final class _ReferralCodeDialog extends StatefulWidget {
  const _ReferralCodeDialog();

  @override
  State<_ReferralCodeDialog> createState() => _ReferralCodeDialogState();
}

final class _ReferralCodeDialogState extends State<_ReferralCodeDialog> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final copy = Planext4uLocalizations.of(context).walletReferral;
    return AlertDialog(
      scrollable: true,
      title: Text(copy(WalletReferralText.useCode)),
      content: TextField(
        controller: _code,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.characters,
        autofocus: true,
        decoration: InputDecoration(labelText: copy(WalletReferralText.code)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_code.text.trim()),
          child: Text(copy(WalletReferralText.apply)),
        ),
      ],
    );
  }
}
