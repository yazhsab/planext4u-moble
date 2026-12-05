import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'bank_verification.dart';
import 'vendor_bank_replacement.dart';

final class VendorBankReplacementPanel extends StatefulWidget {
  const VendorBankReplacementPanel({
    required this.controller,
    required this.bankVerification,
    required this.applicationRevision,
    required this.holderName,
    required this.reloadApplication,
    super.key,
  });

  final VendorBankReplacementController controller;
  final BankVerificationController bankVerification;
  final int applicationRevision;
  final String holderName;
  final Future<void> Function() reloadApplication;

  @override
  State<VendorBankReplacementPanel> createState() =>
      _VendorBankReplacementPanelState();
}

final class _VendorBankReplacementPanelState
    extends State<VendorBankReplacementPanel> {
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.controller.load());
    });
  }

  Future<void> _request() async {
    final revision = widget.applicationRevision;
    final controller = widget.controller;
    setState(() => _dialogOpen = true);
    try {
      final account = await showOnboardingBankVerification(
        context,
        controller: widget.bankVerification,
        holderName: widget.holderName,
        replacement: true,
      );
      if (!mounted || account == null) return;
      if (await _confirm(
            title: 'Submit bank change for review?',
            message:
                'Request payouts to the verified account ending ${account.last4}. Your current bank stays active until the change is approved.',
            action: 'Submit request',
          ) &&
          mounted) {
        await controller.propose(revision, account.reference);
      }
    } finally {
      if (mounted) setState(() => _dialogOpen = false);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _withdraw(VendorBankReplacement proposal) async {
    if (await _confirm(
          title: 'Withdraw this bank change?',
          message:
              'This ends the review for the account ending ${proposal.last4}.',
          action: 'Withdraw request',
        ) &&
        mounted) {
      await widget.controller.withdraw(proposal.id);
    }
  }

  Future<void> _checkStatus() async {
    await widget.controller.load();
    if (mounted && widget.controller.proposal?.status == 'APPLIED') {
      await widget.reloadApplication();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.available && controller.message == null) {
          return const SizedBox.shrink();
        }
        final proposal = controller.proposal;
        final busy = controller.busy || _dialogOpen;
        return Planext4uSectionCard(
          title: 'Change payout bank',
          subtitle: 'Verify a new account and submit it for review.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (controller.busy) const LinearProgressIndicator(),
              if (proposal != null) ...[
                Text(switch (proposal.status) {
                  'PENDING_APPROVAL' =>
                    'Awaiting review · account ending ${proposal.last4}',
                  'APPLIED' => 'Approved · account ending ${proposal.last4}',
                  _ => 'Withdrawn · account ending ${proposal.last4}',
                }),
                if (proposal.pending) ...[
                  const SizedBox(height: Planext4uSpacing.x2),
                  const Text('Proposal ID'),
                  SelectableText(proposal.id),
                ],
              ],
              if (controller.message != null)
                Semantics(liveRegion: true, child: Text(controller.message!)),
              if (controller.awaitingReceipt)
                const Text(
                  'Check the request status or retry the same submission.',
                ),
              Wrap(
                spacing: Planext4uSpacing.x2,
                children: [
                  TextButton(
                    onPressed: busy ? null : _checkStatus,
                    child: const Text('Check status'),
                  ),
                  if (controller.available && controller.awaitingReceipt)
                    FilledButton(
                      onPressed: busy ? null : controller.retry,
                      child: const Text('Retry submission'),
                    )
                  else if (proposal != null && proposal.pending) ...[
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => controller.refreshVerification(
                              widget.bankVerification.remote,
                            ),
                      child: const Text('Refresh bank verification'),
                    ),
                    TextButton(
                      onPressed: busy ? null : () => _withdraw(proposal),
                      child: const Text('Withdraw request'),
                    ),
                  ] else if (controller.available)
                    FilledButton(
                      onPressed: busy ? null : _request,
                      child: const Text('Verify new account'),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
