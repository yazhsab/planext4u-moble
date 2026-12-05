import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';
import 'package:flutter/services.dart';

import 'catalog.dart';
import 'localization.dart';
import 'transaction_screens.dart';
import 'transactions.dart';
import 'wallet_cash.dart';

final class CashWalletPanel extends StatelessWidget {
  const CashWalletPanel({
    required this.controller,
    required this.paymentLauncher,
    super.key,
  });
  final CashWalletController controller;
  final PaymentProviderLauncher paymentLauncher;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final account = controller.account;
      final colors = Theme.of(context).colorScheme;
      final strings = Planext4uLocalizations.of(context);
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        strings.walletMoneyTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (account == null) ...[
                Text(controller.message ?? 'Loading your money balance.'),
                TextButton.icon(
                  onPressed: controller.loading ? null : controller.load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh money balance'),
                ),
              ] else ...[
                Planext4uSummaryHeader(
                  emphasized: true,
                  title: account.available.display(),
                  label: strings.walletAvailableMoney,
                  icon: Icons.currency_rupee_rounded,
                ),
                const SizedBox(height: 8),
                Text(strings.walletMoneyExplanation),
                if (account.reservedMinor > 0)
                  Text(
                    '${CatalogMoney(amountMinor: account.reservedMinor, currency: account.currency).display()} reserved for pending purchases.',
                  ),
                if (account.requiresReconciliation)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      account.debtMinor > 0
                          ? 'A funding refund affected money already used. Amount to resolve: ${CatalogMoney(amountMinor: account.debtMinor, currency: account.currency).display()}.'
                          : 'Your money balance is under review. Spending will resume after reconciliation.',
                      style: TextStyle(color: colors.error),
                    ),
                  ),
                if (controller.message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(controller.message!),
                  ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: controller.busy
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CashWalletTopupScreen(
                              controller: controller,
                              paymentLauncher: paymentLauncher,
                            ),
                          ),
                        ),
                  icon: const Icon(Icons.add),
                  label: Text(
                    controller.current?.awaitingFunding == true
                        ? strings.walletPendingTopup
                        : strings.walletAddMoney,
                  ),
                ),
                if (account.entries.isNotEmpty) ...[
                  const Divider(height: 32),
                  Text(
                    'Money history',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final entry in account.entries.take(5))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(entry.label),
                      subtitle: Text(
                        MaterialLocalizations.of(
                          context,
                        ).formatMediumDate(entry.createdAt.toLocal()),
                      ),
                      trailing: Text(
                        '${entry.deltaMinor > 0 ? '+' : '−'}${CatalogMoney(amountMinor: entry.deltaMinor.abs(), currency: entry.currency).display()}',
                      ),
                    ),
                ],
              ],
            ],
          ),
        ),
      );
    },
  );
}

final class CashWalletTopupScreen extends StatefulWidget {
  const CashWalletTopupScreen({
    required this.controller,
    required this.paymentLauncher,
    super.key,
  });
  final CashWalletController controller;
  final PaymentProviderLauncher paymentLauncher;
  @override
  State<CashWalletTopupScreen> createState() => _CashWalletTopupScreenState();
}

final class _CashWalletTopupScreenState extends State<CashWalletTopupScreen> {
  final _amount = TextEditingController();
  bool _consent = false, _launching = false;
  int _generation = 0;
  String? _handoffMessage;
  bool _same(
    int generation,
    CashWalletController owner,
    PaymentProviderLauncher launcher,
  ) =>
      mounted &&
      generation == _generation &&
      identical(widget.controller, owner) &&
      identical(widget.paymentLauncher, launcher);
  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  void _loadCurrent() {
    final generation = _generation;
    final owner = widget.controller;
    final launcher = widget.paymentLauncher;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_same(generation, owner, launcher)) unawaited(owner.load());
    });
  }

  @override
  void didUpdateWidget(covariant CashWalletTopupScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller) ||
        !identical(oldWidget.paymentLauncher, widget.paymentLauncher)) {
      ++_generation;
      _consent = false;
      _launching = false;
      _handoffMessage = null;
      _amount.clear();
      _loadCurrent();
    }
  }

  @override
  void dispose() {
    ++_generation;
    _amount.dispose();
    super.dispose();
  }

  Future<void> _launchFor(
    CustomerPayment payment,
    CashWalletController owner,
    PaymentProviderLauncher launcher,
    int generation,
  ) async {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (!_same(generation, owner, launcher) ||
        owner.recoveryBlocked ||
        !payment.canContinuePayment ||
        _launching ||
        ModalRoute.of(context)?.isCurrent == false ||
        lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return;
    }
    setState(() => _launching = true);
    try {
      await launcher.launch(payment);
    } catch (_) {
      if (_same(generation, owner, launcher)) {
        setState(
          () => _handoffMessage =
              'The payment window closed. Check the original top-up status before trying again.',
        );
      }
    } finally {
      if (_same(generation, owner, launcher)) {
        setState(() => _launching = false);
        await owner.refreshTopup();
      }
    }
  }

  Future<void> _add() async {
    final amount = cashAmountMinor(_amount.text);
    if (amount == null || !_consent || _launching) return;
    final generation = _generation;
    final owner = widget.controller;
    final launcher = widget.paymentLauncher;
    final result = await owner.addMoney(amountMinor: amount, consent: true);
    if (!_same(generation, owner, launcher)) return;
    if (result != null) {
      setState(() => _consent = false);
      final payment = result.payment;
      if (payment != null) {
        await _launchFor(payment, owner, launcher, generation);
      }
    }
  }

  Future<void> _recover() async {
    if (_launching) return;
    final generation = _generation;
    final owner = widget.controller;
    final launcher = widget.paymentLauncher;
    final result = await owner.recoverOriginalTopup();
    if (!_same(generation, owner, launcher)) return;
    final payment = result?.payment;
    if (payment != null) await _launchFor(payment, owner, launcher, generation);
  }

  Future<void> _continue() async {
    if (_launching) return;
    final generation = _generation;
    final owner = widget.controller;
    final launcher = widget.paymentLauncher;
    final payment = await owner.continuePayment();
    if (_same(generation, owner, launcher) && payment != null) {
      await _launchFor(payment, owner, launcher, generation);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: MediaQuery.textScalerOf(
        context,
      ).scale(kToolbarHeight).clamp(kToolbarHeight, double.infinity),
      title: Text(Planext4uLocalizations.of(context).walletAddMoney),
    ),
    body: Planext4uReadingPane(
      child: SafeArea(
        child: AnimatedBuilder(
          animation: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            final account = controller.account;
            final current = controller.current;
            final amount = cashAmountMinor(_amount.text);
            final pending = current?.awaitingFunding == true;
            final disabled =
                controller.busy || controller.loading || _launching;
            final payment = current?.payment;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Your money balance',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  account?.available.display() ?? 'Checking balance…',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Use money at checkout and keep your reward points separate.',
                ),
                if (current != null) ...[
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _status(current),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text('Original top-up: ${current.amount.display()}'),
                          if (current.refundedMinor > 0)
                            Text(
                              'Refunded: ${CatalogMoney(amountMinor: current.refundedMinor, currency: current.amount.currency).display()}',
                            ),
                          if (current.status == CashTopupStatus.refunded)
                            const Text(
                              'Returned to the original payment method.',
                            ),
                          if (pending)
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Text(
                                'Your balance updates only after payment is confirmed.',
                              ),
                            ),
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: disabled
                                    ? null
                                    : controller.refreshTopup,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Check top-up status'),
                              ),
                              if (payment != null &&
                                  (payment.canContinuePayment ||
                                      payment.canRetryPayment))
                                FilledButton(
                                  onPressed: disabled ? null : _continue,
                                  child: Text(
                                    payment.canRetryPayment
                                        ? 'Retry original payment'
                                        : 'Continue original payment',
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (_handoffMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(_handoffMessage!),
                  ),
                if (controller.recoveryRequired) ...[
                  const SizedBox(height: 16),
                  Text(
                    controller.originalTopupAmount == null
                        ? 'Your original top-up request is saved.'
                        : 'Saved top-up request: ${controller.originalTopupAmount!.display()}',
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: disabled ? null : _recover,
                    icon: const Icon(Icons.restore),
                    label: const Text('Recover original top-up'),
                  ),
                ],
                if (controller.message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      controller.message!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (account != null &&
                    !pending &&
                    !controller.recoveryRequired &&
                    !controller.recoveryBlocked) ...[
                  const SizedBox(height: 24),
                  TextField(
                    controller: _amount,
                    enabled: !disabled,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Amount (${account.currency})',
                      hintText: '0.00',
                      border: const OutlineInputBorder(),
                      errorText: _amount.text.isNotEmpty && amount == null
                          ? 'Enter a valid amount with up to two decimal places.'
                          : null,
                    ),
                    onChanged: (_) => setState(() => _consent = false),
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _consent,
                    onChanged: disabled || amount == null
                        ? null
                        : (value) => setState(() => _consent = value ?? false),
                    title: Text(
                      amount == null
                          ? 'I authorize adding this amount to my money balance.'
                          : 'I authorize adding ${CatalogMoney(amountMinor: amount, currency: account.currency).display()} to my money balance using ${account.fundingMethod.label}.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const ValueKey('cash-add-money'),
                    onPressed: disabled || amount == null || !_consent
                        ? null
                        : _add,
                    icon: disabled
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.lock_outline),
                    label: Text(
                      amount == null
                          ? 'Continue to payment'
                          : 'Add ${CatalogMoney(amountMinor: amount, currency: account.currency).display()}',
                    ),
                  ),
                ],
                if (account == null)
                  OutlinedButton(
                    onPressed: disabled ? null : controller.load,
                    child: const Text('Refresh money balance'),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
  String _status(CashWalletTopup topup) => switch (topup.status) {
    CashTopupStatus.authorized => 'Preparing your payment',
    CashTopupStatus.paymentPending => 'Waiting for payment confirmation',
    CashTopupStatus.credited =>
      topup.confirmedFunding ? 'Money added' : 'Funding recorded',
    CashTopupStatus.expired => 'Payment authorization expired',
    CashTopupStatus.cancelled => 'Payment cancelled',
    CashTopupStatus.failed => 'Payment was not completed',
    CashTopupStatus.refundPending => 'Payment refund pending',
    CashTopupStatus.refunded => 'Payment refunded',
    CashTopupStatus.reviewRequired => 'Top-up requires review',
  };
}
