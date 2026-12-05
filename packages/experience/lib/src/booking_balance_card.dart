import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'booking_balance.dart';
import 'service_booking.dart';
import 'transaction_screens.dart';
import 'transactions.dart';

final class BookingBalanceCard extends StatefulWidget {
  const BookingBalanceCard({
    required this.bookingId,
    required this.controller,
    required this.paymentLauncher,
    super.key,
  });
  final String bookingId;
  final ServiceBookingController controller;
  final PaymentProviderLauncher paymentLauncher;
  @override
  State<BookingBalanceCard> createState() => _BookingBalanceCardState();
}

final class _BookingBalanceCardState extends State<BookingBalanceCard> {
  bool _consented = false;
  bool _launching = false, _actionBusy = false;
  int _epoch = 0;
  CustomerPaymentMethod? _method;
  String? _displayedTerms;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    final controller = widget.controller, id = widget.bookingId;
    final epoch = _epoch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          epoch == _epoch &&
          identical(widget.controller, controller) &&
          widget.bookingId == id) {
        unawaited(controller.refreshBalance(id));
      }
    });
  }

  @override
  void didUpdateWidget(covariant BookingBalanceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller) ||
        oldWidget.bookingId != widget.bookingId ||
        !identical(oldWidget.paymentLauncher, widget.paymentLauncher)) {
      ++_epoch;
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _consented = false;
      _launching = false;
      _actionBusy = false;
      _method = null;
      _displayedTerms = null;
      _scheduleRefresh();
    }
  }

  @override
  void dispose() {
    ++_epoch;
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  bool _current(
    ServiceBookingController controller,
    String id,
    PaymentProviderLauncher launcher,
    int epoch,
  ) =>
      mounted &&
      epoch == _epoch &&
      identical(widget.controller, controller) &&
      widget.bookingId == id &&
      identical(widget.paymentLauncher, launcher);

  String? _terms(BookingBalance? balance) => balance == null
      ? null
      : '${balance.bookingId}:${balance.intentId}:${balance.bookingRevision}:${balance.price.amountMinor}:${balance.advance.amountMinor}:${balance.balance.amountMinor}:${balance.balance.currency}:${balance.status.wireValue}:${balance.allowedMethods.map((m) => m.wireValue).join(',')}';

  Future<void> _launch(
    CustomerPayment? payment,
    ServiceBookingController controller,
    String id,
    PaymentProviderLauncher launcher,
    int epoch,
  ) async {
    if (payment == null ||
        !payment.canContinuePayment ||
        !_current(controller, id, launcher, epoch) ||
        controller.balanceRecoveryBlocked) {
      return;
    }
    final actual = controller.balanceFor(id);
    if (actual?.canResume != true || actual?.payment?.id != payment.id) return;
    setState(() => _launching = true);
    try {
      await launcher.launch(payment);
    } catch (_) {
      if (mounted && _current(controller, id, launcher, epoch)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'The payment window could not be opened. Your request is saved; refresh its status before trying again.',
            ),
          ),
        );
      }
    } finally {
      if (_current(controller, id, launcher, epoch)) {
        setState(() => _launching = false);
        await controller.refreshBalance(id);
      }
    }
  }

  Future<void> _pay() async {
    final controller = widget.controller,
        id = widget.bookingId,
        launcher = widget.paymentLauncher,
        epoch = _epoch;
    final method = _method;
    if (!_consented ||
        method == null ||
        _launching ||
        _actionBusy ||
        controller.balanceRecoveryBlocked) {
      return;
    }
    final live = controller.balanceFor(id);
    if (_terms(live) != _displayedTerms ||
        live?.canAuthorize != true ||
        !live!.allowedMethods.contains(method)) {
      setState(() => _consented = false);
      return;
    }
    setState(() => _actionBusy = true);
    try {
      final value = await controller.collectBalance(id, method);
      if (!_current(controller, id, launcher, epoch)) return;
      setState(() => _consented = false);
      if (value?.canResume == true) {
        await _launch(value!.payment, controller, id, launcher, epoch);
      }
    } finally {
      if (_current(controller, id, launcher, epoch)) {
        setState(() => _actionBusy = false);
      }
    }
  }

  Future<void> _recover() async {
    final controller = widget.controller,
        id = widget.bookingId,
        launcher = widget.paymentLauncher,
        epoch = _epoch;
    if (_launching || _actionBusy || !controller.balanceRecoveryPending(id)) {
      return;
    }
    setState(() => _actionBusy = true);
    try {
      final value = await controller.recoverBalanceCommand(id);
      if (!_current(controller, id, launcher, epoch)) return;
      setState(() => _consented = false);
      if (value?.canResume == true) {
        await _launch(value!.payment, controller, id, launcher, epoch);
      }
    } finally {
      if (_current(controller, id, launcher, epoch)) {
        setState(() => _actionBusy = false);
      }
    }
  }

  Future<void> _retry() async {
    final controller = widget.controller,
        id = widget.bookingId,
        launcher = widget.paymentLauncher,
        epoch = _epoch;
    final balance = controller.balanceFor(id),
        terms = _terms(controller.balanceFor(id));
    if (balance == null ||
        !balance.canRetry ||
        _actionBusy ||
        _launching ||
        controller.balanceRecoveryBlocked) {
      return;
    }
    setState(() => _actionBusy = true);
    try {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Retry this checkout?'),
          content: Text(
            'The amount remains ${balance.balance.display()}. Check that your earlier payment did not complete before continuing.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Retry checkout'),
            ),
          ],
        ),
      );
      if (accepted != true ||
          !_current(controller, id, launcher, epoch) ||
          _terms(controller.balanceFor(id)) != terms ||
          controller.balanceRecoveryBlocked) {
        return;
      }
      final payment = await controller.retryBalancePayment(id);
      if (!_current(controller, id, launcher, epoch)) return;
      await _launch(payment, controller, id, launcher, epoch);
    } finally {
      if (_current(controller, id, launcher, epoch)) {
        setState(() => _actionBusy = false);
      }
    }
  }

  Future<void> _resume() async {
    final controller = widget.controller,
        id = widget.bookingId,
        launcher = widget.paymentLauncher,
        epoch = _epoch;
    if (_actionBusy || _launching || controller.balanceRecoveryBlocked) return;
    final balance = controller.balanceFor(id);
    if (balance?.canResume != true) return;
    await _launch(balance!.payment, controller, id, launcher, epoch);
  }

  @override
  Widget build(BuildContext context) {
    final balance = widget.controller.balanceFor(widget.bookingId);
    final error = widget.controller.balanceMessage(widget.bookingId);
    final busy =
        _launching ||
        _actionBusy ||
        widget.controller.balanceBusy(widget.bookingId);
    final recoveryBlocked = widget.controller.balanceRecoveryBlocked;
    final signature = _terms(balance);
    if (signature != _displayedTerms) {
      _displayedTerms = signature;
      _consented = false;
      _method = balance?.allowedMethods.firstOrNull;
    }
    return Padding(
      padding: const EdgeInsets.only(top: Planext4uSpacing.x3),
      child: Planext4uSectionCard(
        title: 'Remaining balance',
        subtitle: balance == null
            ? 'Check the amount still due for this service.'
            : _message(balance.status),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (balance != null) ...[
              _amount('Service price', balance.price.display()),
              _amount('Original payment amount', balance.advance.display()),
              const Divider(),
              _amount(
                'Remaining payment',
                balance.balance.display(),
                strong: true,
              ),
              if (balance.status == BookingBalanceStatus.settled) ...[
                const SizedBox(height: Planext4uSpacing.x3),
                const Planext4uStatusPill(
                  label: 'Balance paid',
                  tone: Planext4uStatusTone.success,
                ),
              ],
              if (balance.canAuthorize && !recoveryBlocked) ...[
                const SizedBox(height: Planext4uSpacing.x3),
                RadioGroup<CustomerPaymentMethod>(
                  groupValue: _method,
                  onChanged: (value) {
                    if (!busy) setState(() => _method = value);
                  },
                  child: Column(
                    children: [
                      for (final method in balance.allowedMethods)
                        RadioListTile<CustomerPaymentMethod>(
                          contentPadding: EdgeInsets.zero,
                          enabled: !busy,
                          value: method,
                          title: Text(method.label),
                        ),
                    ],
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _consented,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => _consented = value ?? false),
                  title: Text(
                    'I authorize ${balance.balance.display()} as the remaining payment for this booking.',
                  ),
                ),
                FilledButton(
                  onPressed: busy || !_consented ? null : _pay,
                  child: Text('Pay ${balance.balance.display()}'),
                ),
              ],
              if (balance.canResume && !recoveryBlocked) ...[
                const SizedBox(height: Planext4uSpacing.x3),
                OutlinedButton(
                  onPressed: busy ? null : _resume,
                  child: const Text('Continue secure payment'),
                ),
              ],
              if (balance.canRetry && !recoveryBlocked) ...[
                const SizedBox(height: Planext4uSpacing.x3),
                OutlinedButton(
                  onPressed: busy ? null : _retry,
                  child: const Text('Retry checkout'),
                ),
              ],
            ],
            if (widget.controller.balanceRecoveryPending(widget.bookingId)) ...[
              const SizedBox(height: Planext4uSpacing.x3),
              OutlinedButton(
                onPressed: busy ? null : _recover,
                child: const Text('Recover original payment'),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: Planext4uSpacing.x3),
              Semantics(liveRegion: true, child: Text(error)),
            ],
            const SizedBox(height: Planext4uSpacing.x2),
            TextButton.icon(
              onPressed: busy
                  ? null
                  : () => widget.controller.refreshBalance(widget.bookingId),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh balance status'),
            ),
            if (_launching || widget.controller.balanceBusy(widget.bookingId))
              const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }

  Widget _amount(String label, String amount, {bool strong = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Planext4uSpacing.x2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: Planext4uSpacing.x3),
        Flexible(
          child: Text(
            amount,
            textAlign: TextAlign.end,
            style: strong ? Theme.of(context).textTheme.titleLarge : null,
          ),
        ),
      ],
    ),
  );
  String _message(BookingBalanceStatus status) => switch (status) {
    BookingBalanceStatus.available =>
      'Your advance is recorded. Pay the remaining amount when you’re ready.',
    BookingBalanceStatus.notRequired =>
      'No separate balance payment is required.',
    BookingBalanceStatus.unavailable =>
      'This booking cannot receive a balance payment in its current status.',
    BookingBalanceStatus.depositReview =>
      'Your original payment needs review before you can pay the balance.',
    BookingBalanceStatus.authorized =>
      'Your payment request is saved. Check status to continue.',
    BookingBalanceStatus.paymentPending =>
      'Payment is awaiting confirmation. Check its status before starting another payment.',
    BookingBalanceStatus.settled => 'The remaining payment has been confirmed.',
    BookingBalanceStatus.cancelPending =>
      'Your previous checkout is being cancelled. Wait for confirmation.',
    BookingBalanceStatus.cancelled =>
      'The previous checkout was cancelled. You can authorize a new payment if an amount is still due.',
    BookingBalanceStatus.expired =>
      'The payment request expired before checkout was ready. You can authorize a new payment.',
    BookingBalanceStatus.failed =>
      'This payment attempt failed. You can authorize a new one.',
    BookingBalanceStatus.refundPending =>
      'A refund has been requested. Completion awaits your payment provider’s confirmation.',
    BookingBalanceStatus.lateRefundPending =>
      'An earlier checkout is being refunded. Check its status for confirmation.',
    BookingBalanceStatus.refunded => 'The remaining payment has been refunded.',
    BookingBalanceStatus.reviewRequired =>
      'This payment needs review. Contact support before paying again.',
  };
}
