import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'bank_verification.dart';

/// Each authenticated app supplies its own scoped remote. Ordinary customers
/// receive no franchise entry unless the server confirms a current licence.
final class FranchiseBankAccessScope extends StatefulWidget {
  const FranchiseBankAccessScope({
    required this.remote,
    required this.child,
    super.key,
  });
  final FranchiseBankRemote remote;
  final Widget child;

  static ({FranchiseBankRemote remote, FranchiseBankAccess access})? lookup(
    BuildContext context,
  ) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_FranchiseBankAccess>();
    final access = scope?.access;
    if (scope == null || access == null || !access.eligible) return null;
    return (remote: scope.remote, access: access);
  }

  @override
  State<FranchiseBankAccessScope> createState() =>
      _FranchiseBankAccessScopeState();
}

class _FranchiseBankAccessScopeState extends State<FranchiseBankAccessScope> {
  FranchiseBankAccess? _access;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(FranchiseBankAccessScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.remote != widget.remote) {
      _access = null;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final remote = widget.remote;
    try {
      final access = await remote.franchiseEligibility();
      if (mounted && identical(remote, widget.remote)) {
        setState(() => _access = access);
      }
    } catch (_) {
      if (mounted && identical(remote, widget.remote)) {
        setState(() => _access = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) => _FranchiseBankAccess(
    remote: widget.remote,
    access: _access,
    child: widget.child,
  );
}

class _FranchiseBankAccess extends InheritedWidget {
  const _FranchiseBankAccess({
    required this.remote,
    required this.access,
    required super.child,
  });
  final FranchiseBankRemote remote;
  final FranchiseBankAccess? access;
  @override
  bool updateShouldNotify(_FranchiseBankAccess oldWidget) =>
      remote != oldWidget.remote || access != oldWidget.access;
}

final class FranchiseBankEntry extends StatelessWidget {
  const FranchiseBankEntry({super.key});
  @override
  Widget build(BuildContext context) {
    final scope = FranchiseBankAccessScope.lookup(context);
    if (scope == null) return const SizedBox.shrink();
    return ListTile(
      key: const ValueKey('franchise-bank-account'),
      leading: const Icon(Icons.account_balance_outlined),
      title: const Text('Franchise payout account'),
      subtitle: const Text(
        'Verify the bank account for your licensed earnings',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => FranchiseBankScreen(
            remote: scope.remote,
            available: scope.access.bankVerificationAvailable,
          ),
        ),
      ),
    );
  }
}

final class FranchiseBankScreen extends StatefulWidget {
  const FranchiseBankScreen({
    required this.remote,
    required this.available,
    this.launcher,
    super.key,
  });
  final BankVerificationRemote remote;
  final bool available;
  final BankHostedLauncher? launcher;
  @override
  State<FranchiseBankScreen> createState() => _FranchiseBankScreenState();
}

class _FranchiseBankScreenState extends State<FranchiseBankScreen> {
  late final _controller = BankVerificationController(widget.remote);
  final _name = TextEditingController();
  final _form = GlobalKey<FormState>();
  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
    if (widget.available) unawaited(_controller.load());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    _controller.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = _controller.session?.account;
    return Scaffold(
      appBar: AppBar(title: const Text('Franchise payout account')),
      body: Planext4uReadingPane(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(Planext4uSpacing.x4),
            children: [
              if (!widget.available)
                const Planext4uStatePanel(
                  state: Planext4uViewState.empty,
                  title: 'Bank verification unavailable',
                  message:
                      'Please try again later. Your recorded earnings remain unchanged.',
                )
              else ...[
                Planext4uSectionCard(
                  title: 'Your payout account',
                  subtitle:
                      'Verify through our bank partner. Enter account numbers only on the partner’s secure page.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (account != null) ...[
                        const Planext4uStatusPill(
                          label: 'Bank verified',
                          tone: Planext4uStatusTone.success,
                        ),
                        const SizedBox(height: Planext4uSpacing.x3),
                        Text(
                          account.holderName,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text('Account ending ${account.last4}'),
                        const SizedBox(height: Planext4uSpacing.x2),
                        const Text(
                          'Payouts still require finance approval and bank confirmation.',
                        ),
                      ] else
                        const Text(
                          'A verified account is required before franchise earnings can be transferred.',
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: Planext4uSpacing.x4),
                Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _name,
                        maxLength: 120,
                        decoration: const InputDecoration(
                          labelText: 'Account holder name',
                          helperText: 'Use the name registered with your bank.',
                        ),
                        validator: (value) => (value?.trim().length ?? 0) < 2
                            ? 'Enter the account holder name.'
                            : null,
                      ),
                      const SizedBox(height: Planext4uSpacing.x3),
                      FilledButton.icon(
                        onPressed: _controller.busy
                            ? null
                            : () async {
                                if (!(_form.currentState?.validate() ??
                                    false)) {
                                  return;
                                }
                                await showOnboardingBankVerification(
                                  context,
                                  controller: _controller,
                                  holderName: _name.text.trim(),
                                  launcher: widget.launcher,
                                );
                              },
                        icon: const Icon(Icons.open_in_new),
                        label: Text(
                          account == null
                              ? 'Verify bank account'
                              : 'Verify another account',
                        ),
                      ),
                    ],
                  ),
                ),
                if (_controller.message case final message?)
                  Padding(
                    padding: const EdgeInsets.only(top: Planext4uSpacing.x3),
                    child: Semantics(liveRegion: true, child: Text(message)),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
