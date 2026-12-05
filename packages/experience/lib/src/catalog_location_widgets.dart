import 'dart:async';

import 'package:flutter/material.dart';

import 'catalog_location.dart';
import 'localization.dart';

final class CatalogLocationControl extends StatelessWidget {
  const CatalogLocationControl({required this.controller, super.key});
  final CatalogLocationController controller;

  Future<void> _choose(BuildContext context) async {
    unawaited(controller.load());
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .8,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final strings = Planext4uLocalizations.of(context);
            return SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    strings.catalogLocation(CatalogLocationText.choose),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  if (controller.busy) const LinearProgressIndicator(),
                  if (controller.failed) ...[
                    Text(strings.catalogLocation(CatalogLocationText.failed)),
                    TextButton(
                      onPressed: () => controller.load(),
                      child: Text(strings.retry),
                    ),
                  ] else ...[
                    if (!controller.busy && controller.items.isEmpty)
                      Text(strings.catalogLocation(CatalogLocationText.empty)),
                    for (final location in controller.items)
                      ListTile(
                        key: ValueKey('catalog-location-${location.addressId}'),
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.location_on_outlined),
                        title: Text(location.label),
                        subtitle: Text(
                          '${location.locality} ${location.postalCode}',
                        ),
                        enabled: !controller.busy && !controller.isDisposed,
                        onTap: () {
                          if (controller.isDisposed ||
                              controller.busy ||
                              controller.failed) {
                            return;
                          }
                          // A required-mode refresh may replace Home's opener.
                          // The still-visible picker owns this explicit choice;
                          // the account-bound controller remains authoritative.
                          controller.select(location.addressId);
                          if (context.mounted &&
                              controller.scope.location?.addressId ==
                                  location.addressId) {
                            Navigator.pop(context);
                          }
                        },
                      ),
                    if (controller.hasMore)
                      TextButton(
                        onPressed: controller.busy
                            ? null
                            : () => controller.load(more: true),
                        child: Text(
                          strings.catalogLocation(CatalogLocationText.more),
                        ),
                      ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final strings = Planext4uLocalizations.of(context);
      return Card(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.catalogLocation(CatalogLocationText.title),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                controller.failed
                    ? strings.catalogLocation(CatalogLocationText.failed)
                    : controller.scope.location?.displayLabel ??
                          strings.catalogLocation(
                            CatalogLocationText.instruction,
                          ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('choose-catalog-location'),
                  onPressed: () => _choose(context),
                  icon: const Icon(Icons.location_on_outlined),
                  label: Text(
                    strings.catalogLocation(
                      controller.scope.location == null
                          ? CatalogLocationText.choose
                          : CatalogLocationText.change,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
