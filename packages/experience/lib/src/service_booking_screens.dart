import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'service_booking.dart';
import 'customer_advertising.dart';
import 'booking_balance_card.dart';
import 'localization.dart';
import 'transaction_screens.dart';
import 'transactions.dart';
import 'service_location_widgets.dart';

final class ServiceBookingScreen extends StatefulWidget {
  const ServiceBookingScreen({
    required this.controller,
    required this.postalCode,
    this.initialViewerAddressId,
    this.advertisementBuilder,
    this.paymentLauncher = const UnavailablePaymentProviderLauncher(),
    super.key,
  });

  final CustomerAdvertisementBuilder? advertisementBuilder;
  final ServiceBookingController controller;
  final String postalCode;
  final String? initialViewerAddressId;
  final PaymentProviderLauncher paymentLauncher;

  @override
  State<ServiceBookingScreen> createState() => _ServiceBookingScreenState();
}

final class _ServiceBookingScreenState extends State<ServiceBookingScreen> {
  int _directoryGeneration = 0;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    unawaited(_loadDirectory());
    widget.controller.loadBookings();
    widget.controller.restorePending();
  }

  Future<void> _loadDirectory() async {
    final generation = ++_directoryGeneration;
    final controller = widget.controller;
    final addressId = widget.initialViewerAddressId;
    final postalCode = widget.postalCode;
    bool current() =>
        mounted &&
        generation == _directoryGeneration &&
        identical(controller, widget.controller) &&
        addressId == widget.initialViewerAddressId &&
        postalCode == widget.postalCode &&
        !controller.isDisposed;
    if (addressId != null) {
      if (!await controller.loadServiceLocations() || !current()) return;
      while (controller.requiresServiceLocation &&
          controller.hasMoreServiceLocations &&
          !controller.serviceLocations.any(
            (value) => value.addressId == addressId,
          )) {
        if (!await controller.loadServiceLocations(more: true) || !current()) {
          return;
        }
      }
      if (controller.requiresServiceLocation) {
        controller.clearServiceLocation();
        if (controller.serviceLocations.any(
          (value) => value.addressId == addressId,
        )) {
          await controller.selectServiceLocation(addressId);
          return;
        }
      }
    }
    if (current()) await controller.loadOfferings(postalCode: postalCode);
  }

  @override
  void didUpdateWidget(ServiceBookingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      unawaited(widget.controller.loadBookings());
      unawaited(widget.controller.restorePending());
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.postalCode != widget.postalCode ||
        oldWidget.initialViewerAddressId != widget.initialViewerAddressId) {
      widget.controller.clearServiceLocation();
      unawaited(_loadDirectory());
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

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Local services'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Discover'),
              Tab(text: 'Bookings'),
            ],
          ),
        ),
        body: Planext4uReadingPane(
          maxWidth: 760,
          child: Column(
            children: [
              if (widget.controller.recoveringTender)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.sync),
                    title: const Text('Booking confirmation pending'),
                    subtitle: Text(
                      state.message ??
                          'Recover the original appointment before starting another booking.',
                    ),
                    trailing: TextButton(
                      onPressed:
                          (widget.controller.purchaseBusy ||
                              state.status == ServiceBookingStatus.submitting)
                          ? null
                          : _recoverBooking,
                      child: const Text('Recover'),
                    ),
                  ),
                ),
              Expanded(
                child: TabBarView(
                  children: [_offerings(state), _bookings(state)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _offerings(ServiceBookingState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.controller.requiresServiceLocation)
          ServiceLocationControl(controller: widget.controller),
        Expanded(child: _directory(state)),
      ],
    );
  }

  Widget _directory(ServiceBookingState state) {
    if (widget.controller.requiresServiceLocation &&
        widget.controller.directoryLocation == null) {
      final strings = Planext4uLocalizations.of(context);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Text(strings.serviceLocation(ServiceLocationText.instruction)),
      );
    }
    if (state.status == ServiceBookingStatus.loading &&
        state.offerings.isEmpty) {
      return const Planext4uStatePanel(
        state: Planext4uViewState.loading,
        title: 'Finding trusted professionals',
        message: 'Checking live services for your location.',
      );
    }
    if (state.offerings.isEmpty) {
      return Planext4uStatePanel(
        state: state.status == ServiceBookingStatus.failure
            ? Planext4uViewState.error
            : Planext4uViewState.empty,
        title: state.status == ServiceBookingStatus.failure
            ? 'Couldn’t load services'
            : 'No services nearby',
        message: state.message ?? 'Try another serviceable location.',
        actionLabel: 'Refresh',
        onAction: () =>
            widget.controller.loadOfferings(postalCode: widget.postalCode),
      );
    }
    return RefreshIndicator(
      onRefresh: () =>
          widget.controller.loadOfferings(postalCode: widget.postalCode),
      child: ListView(
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        children: [
          const Planext4uPageLead(
            title: 'Verified local professionals',
            icon: Icons.home_repair_service_outlined,
            illustrationTile: 2,
            description: 'Find a provider and choose an available time.',
          ),
          const SizedBox(height: Planext4uSpacing.x2),
          if (widget.advertisementBuilder != null)
            widget.advertisementBuilder!(
              context,
              CustomerAdvertisingPlacement.serviceDirectory,
            ),
          for (final offering in state.offerings)
            _OfferingCard(
              offering: offering,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ServiceOfferingScreen(
                    controller: widget.controller,
                    offering: offering,
                    paymentLauncher: widget.paymentLauncher,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bookings(ServiceBookingState state) {
    final controller = widget.controller;
    if (state.status == ServiceBookingStatus.loading &&
        state.bookings.isEmpty) {
      return const Planext4uStatePanel(
        state: Planext4uViewState.loading,
        title: 'Loading bookings',
        message: 'Checking your latest service activity.',
      );
    }
    if (state.bookings.isEmpty) {
      return Planext4uStatePanel(
        state: state.status == ServiceBookingStatus.failure
            ? Planext4uViewState.error
            : Planext4uViewState.empty,
        title: 'No service bookings yet',
        message: state.message ?? 'Your appointments will appear here.',
        actionLabel: 'Refresh',
        onAction: widget.controller.loadBookings,
      );
    }
    return RefreshIndicator(
      onRefresh: widget.controller.loadBookings,
      child: ListView.builder(
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        itemCount: state.bookings.length,
        itemBuilder: (context, index) {
          final booking = state.bookings[index];
          final stackAmount = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
          final amount = booking.amountDue.display();
          return Card(
            child: ListTile(
              key: ValueKey('service-booking-${booking.id}'),
              leading: const CircleAvatar(child: Icon(Icons.handyman_outlined)),
              title: Text(booking.offering.name),
              subtitle: Text(
                '${_statusLabel(context, booking.status)}\n'
                '${_slotLabel(context, booking.slot)}'
                '${stackAmount ? '\n$amount' : ''}',
              ),
              isThreeLine: true,
              trailing: stackAmount ? null : Text(amount),
              onTap: () => _openBooking(controller, booking),
            ),
          );
        },
      ),
    );
  }

  Future<void> _recoverBooking() async {
    final controller = widget.controller;
    final launcher = widget.paymentLauncher;
    final booking = await controller.recoverPendingBooking();
    if (!mounted ||
        booking == null ||
        !identical(widget.paymentLauncher, launcher)) {
      return;
    }
    _openBooking(controller, booking);
  }

  void _openBooking(
    ServiceBookingController controller,
    ServiceBooking booking,
  ) {
    if (!identical(widget.controller, controller) ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final launcher = widget.paymentLauncher;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ServiceBookingDetailScreen(
          controller: controller,
          initialBooking: booking,
          paymentLauncher: launcher,
        ),
      ),
    );
  }
}

final class _OfferingCard extends StatelessWidget {
  const _OfferingCard({
    required this.offering,
    this.onPressed,
    this.priceQuote,
  });

  final ServiceOffering offering;
  final VoidCallback? onPressed;
  final ServiceHoldPriceQuote? priceQuote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: Planext4uSpacing.x3),
      child: InkWell(
        onTap: offering.active ? onPressed : null,
        child: Padding(
          padding: const EdgeInsets.all(Planext4uSpacing.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Planext4uIconTile(Icons.home_repair_service_outlined),
                  const SizedBox(width: Planext4uSpacing.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          offering.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          offering.providerName,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  if (onPressed != null && offering.active)
                    const ExcludeSemantics(
                      child: Icon(Icons.chevron_right_rounded),
                    ),
                ],
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              if (offering.summary.isNotEmpty) ...[
                Text(
                  offering.summary,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Planext4uSpacing.x3),
              ],
              Wrap(
                spacing: Planext4uSpacing.x2,
                runSpacing: Planext4uSpacing.x2,
                children: [
                  if (offering.verifiedProvider)
                    const _ServiceBadge(
                      icon: Icons.verified,
                      label: Text('Verified provider'),
                    ),
                  _ServiceBadge(
                    icon: Icons.star_outline,
                    label: Text(offering.ratingAverage.toStringAsFixed(1)),
                  ),
                  _ServiceBadge(
                    icon: Icons.task_alt,
                    label: Text('${offering.completedBookings} completed'),
                  ),
                ],
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              Text('${offering.liveEngagements} active jobs'),
              const Divider(height: 24),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Planext4uSpacing.x3,
                runSpacing: Planext4uSpacing.x1,
                children: [
                  Text(
                    (priceQuote?.price ?? offering.price).display(),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: colors.primary,
                      fontFeatures: Planext4uTextStyles.identifier.fontFeatures,
                    ),
                  ),
                  Text('${offering.durationMinutes} min'),
                ],
              ),
              if ((priceQuote?.paymentMode ?? offering.paymentMode) ==
                  'ADVANCE')
                Text(
                  'Advance today: ${(priceQuote?.advance ?? offering.advance).display()}',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _ServiceBadge extends StatelessWidget {
  const _ServiceBadge({required this.icon, required this.label});
  final IconData icon;
  final Widget label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 6),
        Flexible(child: label),
      ],
    ),
  );
}

final class ServiceOfferingScreen extends StatefulWidget {
  const ServiceOfferingScreen({
    required this.controller,
    required this.offering,
    this.paymentLauncher = const UnavailablePaymentProviderLauncher(),
    super.key,
  });

  final ServiceBookingController controller;
  final ServiceOffering offering;
  final PaymentProviderLauncher paymentLauncher;

  @override
  State<ServiceOfferingScreen> createState() => _ServiceOfferingScreenState();
}

final class _ServiceOfferingScreenState extends State<ServiceOfferingScreen> {
  Timer? _timer;
  ServicePaymentMethod _method = ServicePaymentMethod.wallet;
  final _points = TextEditingController(text: '0');
  final _cash = TextEditingController(text: '0.00');
  String? _reviewMessage;
  Future<void> _reviewTender() async {
    final points = int.tryParse(_points.text.trim());
    final cash = parseServiceWalletMinor(_cash.text);
    if (points == null ||
        points < 0 ||
        points > 9007199254740991 ||
        cash == null) {
      setState(
        () => _reviewMessage =
            'Enter whole reward points and a money amount with up to two decimals.',
      );
      return;
    }
    setState(() => _reviewMessage = null);
    await widget.controller.reviewTender(
      walletPoints: points,
      cashWalletMinor: cash,
    );
  }

  @override
  void initState() {
    super.initState();
    _method = widget.offering.price.currency == 'NGN'
        ? ServicePaymentMethod.paystack
        : ServicePaymentMethod.razorpay;
    widget.controller.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.selectOffering(widget.offering);
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.controller.state.hold != null) setState(() {});
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _timer?.cancel();
    _points.dispose();
    _cash.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _book() async {
    final controller = widget.controller;
    final launcher = widget.paymentLauncher;
    final offeringId = widget.offering.id;
    if (ModalRoute.of(context)?.isCurrent == false ||
        controller.state.hold?.offeringId != offeringId) {
      return;
    }
    final booking = await controller.create(_method);
    if (!mounted ||
        booking == null ||
        !identical(widget.controller, controller) ||
        !identical(widget.paymentLauncher, launcher) ||
        widget.offering.id != offeringId ||
        booking.offering.id != offeringId ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ServiceBookingDetailScreen(
          controller: controller,
          initialBooking: booking,
          paymentLauncher: launcher,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    final hold = state.hold;
    final offering = state.offering?.id == widget.offering.id
        ? state.offering!
        : widget.offering;
    final loading = state.status == ServiceBookingStatus.loading;
    final noTimes = state.slots.isEmpty;
    final failedToLoadTimes =
        noTimes && state.status == ServiceBookingStatus.failure;
    final remaining = hold?.remainingAt(DateTime.now()) ?? Duration.zero;
    final due =
        hold?.priceQuote?.due ??
        (offering.paymentMode == 'FULL' ? offering.price : offering.advance);
    return Scaffold(
      appBar: AppBar(title: Text(widget.offering.name)),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              _OfferingCard(offering: offering, priceQuote: hold?.priceQuote),
              const SizedBox(height: Planext4uSpacing.x3),
              if (!loading && !noTimes)
                Planext4uSectionCard(
                  title: 'Service address',
                  icon: Icons.location_on_outlined,
                  child: state.addresses.isEmpty
                      ? const Text(
                          'Add a complete saved address for this location in your address book before booking.',
                        )
                      : RadioGroup<String>(
                          groupValue: state.selectedAddressId,
                          onChanged: (id) {
                            if (id != null) widget.controller.selectAddress(id);
                          },
                          child: Column(
                            children: [
                              for (final address in state.addresses)
                                RadioListTile<String>(
                                  key: ValueKey(
                                    'service-address-${address.id}',
                                  ),
                                  contentPadding: EdgeInsets.zero,
                                  value: address.id,
                                  title: Text(address.label),
                                  subtitle: Text(
                                    [
                                      address.line1,
                                      if (address.line2.isNotEmpty)
                                        address.line2,
                                      '${address.locality} ${address.postalCode}',
                                    ].join('\n'),
                                  ),
                                  enabled:
                                      state.status !=
                                      ServiceBookingStatus.submitting,
                                ),
                            ],
                          ),
                        ),
                ),
              const SizedBox(height: Planext4uSpacing.x3),
              Planext4uSectionHeader(
                title: 'Choose an appointment',
                subtitle: noTimes
                    ? null
                    : 'Your selected time is held briefly during checkout.',
              ),
              const SizedBox(height: Planext4uSpacing.x2),
              if (loading && noTimes)
                const LinearProgressIndicator(
                  semanticsLabel: 'Loading appointment times',
                )
              else if (noTimes)
                Planext4uStatePanel(
                  state: failedToLoadTimes
                      ? Planext4uViewState.error
                      : Planext4uViewState.empty,
                  title: failedToLoadTimes
                      ? 'Appointment times unavailable'
                      : 'No appointments available',
                  message: failedToLoadTimes
                      ? state.message ?? 'Refresh to check live availability.'
                      : 'Check again later.',
                  actionLabel: 'Refresh',
                  onAction: () =>
                      widget.controller.selectOffering(widget.offering),
                )
              else
                RadioGroup<String>(
                  groupValue: hold?.slotId,
                  onChanged: (id) {
                    if (id == null) return;
                    final slot = state.slots.firstWhere(
                      (value) => value.id == id,
                    );
                    if (slot.canHold) widget.controller.hold(slot);
                  },
                  child: Column(
                    children: [
                      for (final slot in state.slots)
                        Card(
                          child: RadioListTile<String>(
                            key: ValueKey('service-slot-${slot.id}'),
                            value: slot.id,
                            enabled: slot.canHold,
                            title: Text(_slotLabel(context, slot)),
                            subtitle: Text(
                              slot.remaining == 0
                                  ? 'Fully booked'
                                  : '${slot.remaining} of ${slot.capacity} appointments left',
                            ),
                            secondary: Text(slot.price.display()),
                          ),
                        ),
                    ],
                  ),
                ),
              if (hold != null) ...[
                const SizedBox(height: Planext4uSpacing.x3),
                Semantics(
                  liveRegion: true,
                  child: Card(
                    color: remaining == Duration.zero
                        ? Theme.of(context).colorScheme.errorContainer
                        : Theme.of(context).colorScheme.secondaryContainer,
                    child: ListTile(
                      leading: const Icon(Icons.timer_outlined),
                      title: Text(
                        remaining == Duration.zero
                            ? 'Appointment hold expired'
                            : 'Time held for ${_durationLabel(remaining)}',
                      ),
                      subtitle: const Text(
                        'Complete your booking before this reserved time expires.',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                Text(
                  'Due today: ${due.display()}',
                  key: const ValueKey('reviewed-booking-due'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: Planext4uSpacing.x2),
                Text('Payment', style: Theme.of(context).textTheme.titleLarge),
                if (widget.controller.supportsReviewedTender) ...[
                  const Text(
                    'Choose the points and wallet money to use now. The provider limit applies to this payment, including an advance deposit.',
                  ),
                  TextField(
                    key: const ValueKey('service-tender-points'),
                    controller: _points,
                    enabled:
                        !widget.controller.recoveringTender &&
                        state.status != ServiceBookingStatus.submitting,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Planext reward points',
                    ),
                    onChanged: (_) => widget.controller.clearTenderReview(),
                  ),
                  const SizedBox(height: Planext4uSpacing.x4),
                  TextField(
                    key: const ValueKey('service-tender-cash'),
                    controller: _cash,
                    enabled:
                        !widget.controller.recoveringTender &&
                        state.status != ServiceBookingStatus.submitting,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Wallet money (${due.currency})',
                      helperText: 'Enter the full amount, for example 25.50',
                      helperMaxLines: 3,
                    ),
                    onChanged: (_) => widget.controller.clearTenderReview(),
                  ),
                  const SizedBox(height: Planext4uSpacing.x2),
                  OutlinedButton(
                    key: const ValueKey('review-service-tender'),
                    onPressed:
                        widget.controller.recoveringTender ||
                            (widget.controller.purchaseBusy ||
                                state.status == ServiceBookingStatus.submitting)
                        ? null
                        : _reviewTender,
                    child: const Text('Review payment breakdown'),
                  ),
                  if (widget.controller.tenderQuote case final q?) ...[
                    ListTile(
                      title: const Text('Reward points'),
                      subtitle: Text(
                        '${q.summary.walletPoints} points · ${q.summary.walletApplied.display()}',
                      ),
                    ),
                    ListTile(
                      title: const Text('Wallet money'),
                      subtitle: Text(q.summary.cashWalletApplied.display()),
                    ),
                    ListTile(
                      title: Text(
                        q.summary.externalDue.amountMinor == 0
                            ? 'Online payment not needed'
                            : 'Pay securely online',
                      ),
                      subtitle: Text(q.summary.externalDue.display()),
                    ),
                    const Text(
                      'Confirming uses exactly this breakdown. Any remaining service balance is paid separately after your original advance.',
                    ),
                  ],
                  if (_reviewMessage != null) Text(_reviewMessage!),
                ],
                if (!widget.controller.supportsReviewedTender)
                  RadioGroup<ServicePaymentMethod>(
                    groupValue: _method,
                    onChanged: (value) {
                      if (value != null) setState(() => _method = value);
                    },
                    child: Column(
                      children: [
                        for (final method in ServicePaymentMethod.values.where(
                          (method) =>
                              method == ServicePaymentMethod.wallet ||
                              (due.currency == 'INR' &&
                                  method == ServicePaymentMethod.razorpay) ||
                              (due.currency == 'NGN' &&
                                  method == ServicePaymentMethod.paystack),
                        ))
                          RadioListTile<ServicePaymentMethod>(
                            value: method,
                            title: Text(method.label),
                            subtitle: Text(
                              method == ServicePaymentMethod.wallet
                                  ? 'Use your available Planext reward points'
                                  : 'Pay securely online to confirm your appointment',
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: Planext4uSpacing.x2),
                FilledButton.icon(
                  key: const ValueKey('create-service-booking'),
                  onPressed:
                      remaining == Duration.zero ||
                          (widget.controller.supportsReviewedTender &&
                              widget.controller.tenderQuote == null) ||
                          state.selectedAddressId == null ||
                          (widget.controller.purchaseBusy ||
                              state.status == ServiceBookingStatus.submitting)
                      ? null
                      : _book,
                  icon: const Icon(Icons.lock_outline),
                  label: Text(
                    widget.controller.recoveringTender
                        ? 'Recover original booking'
                        : widget.controller.supportsReviewedTender
                        ? 'Confirm ${due.display()} due now'
                        : 'Book with ${due.display()} due now',
                  ),
                ),
              ],
              if (state.message != null && !failedToLoadTimes) ...[
                const SizedBox(height: Planext4uSpacing.x2),
                Semantics(liveRegion: true, child: Text(state.message!)),
              ],
              if (state.status == ServiceBookingStatus.holding ||
                  (widget.controller.purchaseBusy ||
                      state.status == ServiceBookingStatus.submitting))
                const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
    );
  }
}

final class ServiceBookingDetailScreen extends StatefulWidget {
  const ServiceBookingDetailScreen({
    required this.controller,
    required this.initialBooking,
    this.paymentLauncher = const UnavailablePaymentProviderLauncher(),
    super.key,
  });

  final ServiceBookingController controller;
  final ServiceBooking initialBooking;
  final PaymentProviderLauncher paymentLauncher;

  @override
  State<ServiceBookingDetailScreen> createState() =>
      _ServiceBookingDetailScreenState();
}

final class _ServiceBookingDetailScreenState
    extends State<ServiceBookingDetailScreen> {
  int _scope = 0;
  ServiceInitialPaymentView? _initialPayment;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    final scope = _scope;
    final controller = widget.controller;
    final initial = widget.initialBooking;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scope == _scope) unawaited(controller.refresh(initial));
    });
  }

  @override
  void didUpdateWidget(ServiceBookingDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.controller, oldWidget.controller)) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
    if (!identical(widget.controller, oldWidget.controller) ||
        !identical(widget.paymentLauncher, oldWidget.paymentLauncher) ||
        widget.initialBooking.id != oldWidget.initialBooking.id ||
        widget.initialBooking.revision != oldWidget.initialBooking.revision) {
      _scope++;
      _initialPayment = null;
      _scheduleRefresh();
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

  ServiceBooking get _booking {
    final initial = widget.initialBooking;
    final current = widget.controller.bookingFor(initial.id);
    return current != null && current.revision >= initial.revision
        ? current
        : initial;
  }

  bool _foreground(int scope) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return mounted &&
        scope == _scope &&
        ModalRoute.of(context)?.isCurrent != false &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
  }

  Future<void> _initialPaymentAction(
    ServiceBooking booking,
    int scope,
    bool confirmCaptured,
  ) async {
    if (!_foreground(scope) || _booking.revision != booking.revision) return;
    final controller = widget.controller;
    final launcher = widget.paymentLauncher;
    final result = await controller.checkInitialPayment(
      booking,
      routeCurrent: () => _foreground(scope),
      launch: confirmCaptured ? null : launcher.launch,
      confirmCaptured: confirmCaptured,
    );
    if (_foreground(scope) && result != null) {
      setState(() => _initialPayment = result);
    }
  }

  Widget _initialPaymentCard(ServiceBooking booking) {
    final text = Planext4uLocalizations.of(context).serviceBookingPayment;
    final last = _initialPayment;
    final captured =
        last?.booking.id == booking.id &&
        last?.booking.revision == booking.revision &&
        last?.payment?.id == booking.payment.id &&
        last?.payment?.successful == true;
    final busy =
        widget.controller.initialPaymentBusy || widget.controller.purchaseBusy;
    final scope = _scope;
    final message = switch (last?.message) {
      ServiceInitialPaymentMessage.bookingChanged =>
        ServiceBookingPaymentText.bookingChanged,
      ServiceInitialPaymentMessage.bookingUnverified =>
        ServiceBookingPaymentText.bookingUnverified,
      ServiceInitialPaymentMessage.paymentUnverified =>
        ServiceBookingPaymentText.paymentUnverified,
      ServiceInitialPaymentMessage.paymentUnavailable =>
        ServiceBookingPaymentText.paymentUnavailable,
      ServiceInitialPaymentMessage.windowIncomplete =>
        ServiceBookingPaymentText.windowIncomplete,
      ServiceInitialPaymentMessage.confirmationPending =>
        ServiceBookingPaymentText.confirmationPending,
      null => null,
    };
    return Card(
      key: const ValueKey('service-booking-initial-payment'),
      child: Padding(
        padding: const EdgeInsets.all(Planext4uSpacing.x3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text(
                ServiceBookingPaymentText.amount,
                amount: booking.payment.amount.display(),
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                text(
                  captured
                      ? ServiceBookingPaymentText.capturedGuidance
                      : ServiceBookingPaymentText.pendingGuidance,
                ),
              ),
            ),
            if (message != null)
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(text(message)),
              ),
            FilledButton.icon(
              key: ValueKey(
                captured
                    ? 'confirm-captured-service-booking-payment'
                    : 'continue-service-booking-payment',
              ),
              onPressed: busy
                  ? null
                  : () => _initialPaymentAction(booking, scope, captured),
              icon: Icon(
                captured ? Icons.event_available_outlined : Icons.lock_outline,
              ),
              label: Text(
                text(
                  captured
                      ? ServiceBookingPaymentText.confirmPayment
                      : ServiceBookingPaymentText.continuePayment,
                ),
              ),
            ),
            if (busy)
              Semantics(
                container: true,
                liveRegion: true,
                child: LinearProgressIndicator(
                  semanticsLabel: text(ServiceBookingPaymentText.checking),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _reasonAction({required bool dispute}) async {
    final controller = widget.controller;
    final booking = _booking;
    final scope = _scope;
    final reason = await _reasonDialog(
      context,
      title: dispute ? 'Raise a dispute' : 'Cancel booking',
      action: dispute ? 'Submit dispute' : 'Cancel booking',
    );
    if (reason == null ||
        !_foreground(scope) ||
        _booking.revision != booking.revision) {
      return;
    }
    if (dispute) {
      await controller.dispute(booking, reason);
    } else {
      await controller.cancel(booking, reason);
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = _booking;
    final state = widget.controller.state;
    final l10n = Planext4uLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Service booking'),
        actions: [
          IconButton(
            tooltip: 'Refresh booking',
            onPressed: () => widget.controller.refresh(booking),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Planext4uReadingPane(
        maxWidth: 760,
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async => widget.controller.refresh(booking),
            child: ListView(
              padding: const EdgeInsets.all(Planext4uSpacing.x4),
              children: [
                Planext4uSummaryHeader(
                  title: booking.offering.name,
                  label: _statusLabel(context, booking.status),
                  icon: Icons.event_available_outlined,
                  description: _slotLabel(context, booking.slot),
                ),
                const SizedBox(height: Planext4uSpacing.x4),
                if (booking.hasPendingHostedPayment &&
                    widget.controller.supportsInitialPayment)
                  _initialPaymentCard(booking),
                Planext4uDetailGroup(
                  title: 'Appointment details',
                  children: [
                    _DetailRow(
                      label: 'Professional',
                      value: booking.offering.providerName,
                    ),
                    _DetailRow(
                      label: 'Service address',
                      value:
                          booking.serviceAddress?.displayLines.join('\n') ??
                          'Destination unavailable. Contact support before the appointment.',
                    ),
                    _DetailRow(
                      label: 'Free reschedules left',
                      value: '${booking.freeReschedulesLeft}',
                    ),
                    _DetailRow(label: 'Booking', value: booking.id),
                  ],
                ),
                const SizedBox(height: Planext4uSpacing.x4),
                Planext4uDetailGroup(
                  title: 'Price and charges',
                  children: [
                    _DetailRow(
                      label: 'Service price',
                      value: booking.price.display(),
                    ),
                    _DetailRow(
                      label: 'Paid / due now',
                      value: booking.amountDue.display(),
                    ),
                    _DetailRow(
                      label: l10n.payment,
                      value:
                          '${_fundingLabel(context, booking)} • ${_statusLabel(context, booking.payment.status)}',
                    ),
                  ],
                ),
                if (widget.controller.supportsBalance &&
                    booking.offering.paymentMode == 'ADVANCE')
                  BookingBalanceCard(
                    bookingId: booking.id,
                    controller: widget.controller,
                    paymentLauncher: widget.paymentLauncher,
                  ),
                if (booking.startOtp != null) ...[
                  const SizedBox(height: Planext4uSpacing.x3),
                  Semantics(
                    label: 'Six digit service start code',
                    child: Card(
                      color: Theme.of(context).colorScheme.tertiaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(Planext4uSpacing.x4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Share only when the professional arrives',
                            ),
                            SelectableText(
                              booking.startOtp!,
                              key: const ValueKey('service-start-otp'),
                              style: Theme.of(context).textTheme.displaySmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 8,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                if (booking.completionEvidence != null) ...[
                  const SizedBox(height: Planext4uSpacing.x3),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.photo_camera_outlined),
                      title: const Text('Completion evidence received'),
                      subtitle: Text(
                        'Asset ${booking.completionEvidence!.photoAssetId}\nSubmitted by ${booking.completionEvidence!.submittedBy}',
                      ),
                      isThreeLine: true,
                    ),
                  ),
                ],
                const SizedBox(height: Planext4uSpacing.x3),
                Planext4uTimeline(
                  title: 'Booking timeline',
                  events: [
                    for (final event in booking.timeline)
                      (
                        title: _statusLabel(context, event.status),
                        detail:
                            '${event.actor} · ${_timeLabel(context, event.createdAt)}${event.reason.isEmpty ? '' : '\n${event.reason}'}',
                      ),
                  ],
                ),
                const SizedBox(height: Planext4uSpacing.x3),
                Wrap(
                  spacing: Planext4uSpacing.x2,
                  runSpacing: Planext4uSpacing.x2,
                  children: [
                    if (booking.allows('RESCHEDULE'))
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ServiceRescheduleScreen(
                              controller: widget.controller,
                              booking: booking,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.event_repeat_outlined),
                        label: const Text('Reschedule'),
                      ),
                    if (booking.allows('CANCEL'))
                      OutlinedButton.icon(
                        onPressed: () => _reasonAction(dispute: false),
                        icon: const Icon(Icons.cancel_outlined),
                        label: const Text('Cancel'),
                      ),
                    if (booking.allows('CONFIRM_COMPLETION'))
                      FilledButton.icon(
                        key: const ValueKey('confirm-service-completion'),
                        onPressed: () =>
                            widget.controller.confirmCompletion(booking),
                        icon: const Icon(Icons.task_alt),
                        label: const Text('Confirm completion'),
                      ),
                    if (booking.allows('DISPUTE'))
                      OutlinedButton.icon(
                        onPressed: () => _reasonAction(dispute: true),
                        icon: const Icon(Icons.report_problem_outlined),
                        label: const Text('Raise dispute'),
                      ),
                  ],
                ),
                if (state.message != null) ...[
                  const SizedBox(height: Planext4uSpacing.x3),
                  Semantics(liveRegion: true, child: Text(state.message!)),
                ],
                if ((widget.controller.purchaseBusy ||
                    state.status == ServiceBookingStatus.submitting))
                  const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class ServiceRescheduleScreen extends StatefulWidget {
  const ServiceRescheduleScreen({
    required this.controller,
    required this.booking,
    super.key,
  });

  final ServiceBookingController controller;
  final ServiceBooking booking;

  @override
  State<ServiceRescheduleScreen> createState() =>
      _ServiceRescheduleScreenState();
}

final class _ServiceRescheduleScreenState
    extends State<ServiceRescheduleScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.controller.selectOffering(
          widget.booking.offering,
          booking: widget.booking,
        );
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

  Future<void> _select(ServiceSlot slot) async {
    final reason = await _reasonDialog(
      context,
      title: 'Reason for rescheduling',
      action: 'Confirm new time',
    );
    if (reason == null) return;
    final value = await widget.controller.reschedule(
      widget.booking,
      slot,
      reason,
    );
    if (mounted && value != null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    return Scaffold(
      appBar: AppBar(title: const Text('Choose a new time')),
      body: Planext4uReadingPane(
        maxWidth: 760,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              Text(
                '${widget.booking.freeReschedulesLeft} free reschedule available',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Your current appointment stays reserved until you confirm a new time.',
              ),
              const SizedBox(height: Planext4uSpacing.x3),
              if (state.status == ServiceBookingStatus.loading)
                const LinearProgressIndicator(),
              for (final slot in state.slots)
                Card(
                  child: ListTile(
                    key: ValueKey('reschedule-slot-${slot.id}'),
                    title: Text(_slotLabel(context, slot)),
                    subtitle: Text('${slot.remaining} appointments left'),
                    trailing: const Icon(Icons.chevron_right),
                    enabled: slot.canHold && slot.id != widget.booking.slot.id,
                    onTap: () => _select(slot),
                  ),
                ),
              if (state.message != null)
                Semantics(liveRegion: true, child: Text(state.message!)),
            ],
          ),
        ),
      ),
    );
  }
}

final class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stacked = _stackServiceDetails(context, constraints.maxWidth);
      final description = Text(label);
      final content = Text(
        value,
        textAlign: stacked ? TextAlign.start : TextAlign.end,
        style: const TextStyle(fontWeight: FontWeight.w700),
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Planext4uSpacing.x1),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  description,
                  const SizedBox(height: Planext4uSpacing.x1),
                  content,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: description),
                  const SizedBox(width: Planext4uSpacing.x3),
                  Expanded(child: content),
                ],
              ),
      );
    },
  );
}

bool _stackServiceDetails(BuildContext context, double width) =>
    width < 480 && MediaQuery.textScalerOf(context).scale(16) >= 24;

Future<String?> _reasonDialog(
  BuildContext context, {
  required String title,
  required String action,
}) async {
  final controller = TextEditingController();
  final value = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        minLines: 2,
        maxLines: 4,
        maxLength: 500,
        decoration: const InputDecoration(
          labelText: 'Reason',
          helperText: 'At least 3 characters',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Back'),
        ),
        FilledButton(
          onPressed: () {
            final reason = controller.text.trim();
            if (reason.length >= 3) Navigator.of(context).pop(reason);
          },
          child: Text(action),
        ),
      ],
    ),
  );
  controller.dispose();
  return value;
}

String _slotLabel(BuildContext context, ServiceSlot slot) =>
    formatIndiaAppointment(context, slot.startsAt, slot.endsAt);

String _timeLabel(BuildContext context, DateTime value) =>
    formatIndiaTime(context, value);

String _fundingLabel(BuildContext context, ServiceBooking booking) {
  final tender = booking.tender;
  if (tender == null) return booking.payment.method.label;
  final strings = Planext4uLocalizations.of(context);
  return [
    if (tender.walletPoints > 0) strings.walletRewardPoints,
    if (tender.cashWalletApplied.amountMinor > 0)
      strings.serviceBookingPayment(ServiceBookingPaymentText.walletMoney),
    if (tender.externalDue.amountMinor > 0) booking.payment.method.label,
  ].join(' + ');
}

String _durationLabel(Duration value) {
  final minutes = value.inMinutes;
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

String _statusLabel(BuildContext context, String value) {
  final recoveryText = switch (value) {
    'PENDING_PAYMENT' => ServiceBookingPaymentText.pending,
    'PROVIDER_ORDER_CREATED' => ServiceBookingPaymentText.providerOrderCreated,
    'AUTHORISATION_PENDING' => ServiceBookingPaymentText.authorisationPending,
    'AUTHORISED' => ServiceBookingPaymentText.authorised,
    'CAPTURED' => ServiceBookingPaymentText.captured,
    'RECONCILED' => ServiceBookingPaymentText.reconciled,
    'REQUESTED' => ServiceBookingPaymentText.requested,
    _ => null,
  };
  if (recoveryText != null) {
    return Planext4uLocalizations.of(
      context,
    ).serviceBookingPayment(recoveryText);
  }
  final words = value.toLowerCase().split('_');
  return words
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');
}
