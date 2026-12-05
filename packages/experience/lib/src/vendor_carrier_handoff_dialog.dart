import 'dart:async';

import 'package:flutter/material.dart';

import 'localization.dart';
import 'role_operations.dart';

final class VendorCarrierHandoffDialog extends StatefulWidget {
  const VendorCarrierHandoffDialog({
    required this.load,
    required this.confirm,
    super.key,
  });

  final Future<VendorCarrierHandoff?> Function() load;
  final Future<VendorCarrierHandoff> Function(VendorCarrierHandoff) confirm;

  @override
  State<VendorCarrierHandoffDialog> createState() =>
      _VendorCarrierHandoffDialogState();
}

class _VendorCarrierHandoffDialogState
    extends State<VendorCarrierHandoffDialog> {
  VendorCarrierHandoff? _handoff;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_run(widget.load));
  }

  Future<void> _run(Future<VendorCarrierHandoff?> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final handoff = await action();
      if (mounted) setState(() => _handoff = handoff);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = Planext4uLocalizations.of(context);
    final handoff = _handoff;
    final key = _failed
        ? VendorCarrierText.unavailable
        : handoff == null
        ? VendorCarrierText.awaitingApproval
        : handoff.isBound
        ? VendorCarrierText.bound
        : VendorCarrierText.ready;
    return AlertDialog(
      scrollable: true,
      title: Text(strings.vendorCarrier(VendorCarrierText.title)),
      content: _busy
          ? LinearProgressIndicator(semanticsLabel: strings.checkStatus)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(strings.vendorCarrier(key)),
                if (!_failed && handoff != null) ...[
                  const SizedBox(height: 8),
                  if (!handoff.isBound)
                    Text(strings.vendorCarrier(VendorCarrierText.expires)),
                  Text(
                    formatIndiaInstant(
                      context,
                      handoff.boundAt ?? handoff.expiresAt,
                    ),
                  ),
                ],
              ],
            ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
        if (!_busy && (_failed || handoff == null))
          TextButton(
            onPressed: () => unawaited(_run(widget.load)),
            child: Text(strings.checkStatus),
          ),
        if (!_busy && !_failed && handoff != null && !handoff.isBound)
          FilledButton(
            onPressed: () => unawaited(_run(() => widget.confirm(handoff))),
            child: Text(strings.vendorCarrier(VendorCarrierText.confirm)),
          ),
      ],
    );
  }
}
