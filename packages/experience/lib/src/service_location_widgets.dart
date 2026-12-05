import 'dart:async';

import 'package:flutter/material.dart';

import 'localization.dart';
import 'service_booking.dart';

final class ServiceLocationControl extends StatelessWidget {
  const ServiceLocationControl({required this.controller, super.key});

  final ServiceBookingController controller;

  Future<void> _choose(BuildContext context) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .8,
        child: _ServiceLocationPicker(controller: controller),
      ),
    );
    if (context.mounted && selected != null && !controller.isDisposed) {
      await controller.selectServiceLocation(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = Planext4uLocalizations.of(context);
    final selected = controller.directoryLocation;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.serviceLocation(ServiceLocationText.title),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              selected?.displayLabel ??
                  strings.serviceLocation(ServiceLocationText.instruction),
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              key: const ValueKey('choose-service-location'),
              onPressed: controller.recoveringTender || controller.purchaseBusy
                  ? null
                  : () => _choose(context),
              icon: const Icon(Icons.location_on_outlined),
              label: Text(
                strings.serviceLocation(
                  selected == null
                      ? ServiceLocationText.choose
                      : ServiceLocationText.change,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _ServiceLocationPicker extends StatefulWidget {
  const _ServiceLocationPicker({required this.controller});
  final ServiceBookingController controller;

  @override
  State<_ServiceLocationPicker> createState() => _ServiceLocationPickerState();
}

final class _ServiceLocationPickerState extends State<_ServiceLocationPicker> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.controller.loadServiceLocations());
    });
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final strings = Planext4uLocalizations.of(context);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            strings.serviceLocation(ServiceLocationText.choose),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          if (controller.locationOptionsBusy) const LinearProgressIndicator(),
          if (controller.locationOptionsFailed) ...[
            Text(strings.serviceLocation(ServiceLocationText.failed)),
            TextButton(
              onPressed: () => controller.loadServiceLocations(),
              child: Text(strings.retry),
            ),
          ] else ...[
            if (!controller.locationOptionsBusy &&
                controller.serviceLocations.isEmpty)
              Text(strings.serviceLocation(ServiceLocationText.empty)),
            for (final location in controller.serviceLocations)
              ListTile(
                key: ValueKey('service-location-${location.addressId}'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.location_on_outlined),
                title: Text(location.label),
                subtitle: Text('${location.locality} ${location.postalCode}'),
                enabled: !controller.locationOptionsBusy,
                onTap: () => Navigator.pop(context, location.addressId),
              ),
            if (controller.hasMoreServiceLocations)
              TextButton(
                onPressed: controller.locationOptionsBusy
                    ? null
                    : () => controller.loadServiceLocations(more: true),
                child: Text(strings.serviceLocation(ServiceLocationText.more)),
              ),
          ],
        ],
      ),
    );
  }
}
