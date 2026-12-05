import 'package:flutter/material.dart';

import 'delivery_codes.dart';

final class CustomerDeliveryCodesPanel extends StatefulWidget {
  const CustomerDeliveryCodesPanel({required this.controller, super.key});
  final CustomerDeliveryCodesController controller;
  @override
  State<CustomerDeliveryCodesPanel> createState() =>
      _CustomerDeliveryCodesPanelState();
}

final class _CustomerDeliveryCodesPanelState
    extends State<CustomerDeliveryCodesPanel>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) widget.controller.hide();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Secure delivery code',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Share this code only when the rider has arrived with your delivery.',
            ),
            if (controller.busy)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: LinearProgressIndicator(),
              ),
            if (controller.message case final String message) Text(message),
            if (controller.revealed && controller.items.isEmpty)
              const Text(
                'A delivery code will be available when your delivery is assigned.',
              ),
            for (final item in controller.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (controller.items.length > 1)
                      Text('Delivery ${controller.items.indexOf(item) + 1}'),
                    if (item.code case final String code)
                      Text(
                        '${code.substring(0, 3)} ${code.substring(3)}',
                        style: Theme.of(context).textTheme.headlineLarge
                            ?.copyWith(
                              letterSpacing: 5,
                              fontWeight: FontWeight.w700,
                            ),
                      )
                    else
                      Text(
                        item.state == 'LOCKED'
                            ? 'This code is locked after incorrect attempts.'
                            : 'This code has expired.',
                      ),
                    if (item.code != null)
                      Text(
                        'Expires ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(item.expiresAt.toLocal()))}',
                      ),
                    TextButton(
                      onPressed: controller.busy
                          ? null
                          : () => controller.reissue(item),
                      child: const Text('Request a new delivery code'),
                    ),
                  ],
                ),
              ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: controller.busy ? null : controller.reveal,
                  icon: const Icon(Icons.lock_outline),
                  label: Text(
                    controller.revealed
                        ? 'Check current code'
                        : 'Show delivery code',
                  ),
                ),
                if (controller.revealed)
                  TextButton(
                    onPressed: controller.hide,
                    child: const Text('Hide code'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
