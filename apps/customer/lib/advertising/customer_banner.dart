import 'package:flutter/material.dart';
import 'admission.dart';

/// Explicitly labeled, bounded banner; it never awards points or blocks a
/// purchase, feed item, registration, wallet, or support journey.
final class CustomerHomeAdvertisement extends StatelessWidget {
  const CustomerHomeAdvertisement({
    required this.controller,
    this.onPrivacyOptions,
    super.key,
  });
  final CustomerAdsController controller;
  final VoidCallback? onPrivacyOptions;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final banner = controller.banner;
      if (controller.state != CustomerAdsState.ready || banner == null) {
        if (!controller.privacyOptionsRequired) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: controller.privacyOptionsBusy
                ? null
                : onPrivacyOptions ?? controller.showPrivacyOptions,
            child: const Text('Advertising privacy choices'),
          ),
        );
      }
      return Semantics(
        label: 'Advertisement',
        container: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Advertisement'),
            SizedBox(
              width: banner.width,
              height: banner.height,
              child: banner.view,
            ),
            if (controller.privacyOptionsRequired)
              TextButton(
                onPressed: controller.privacyOptionsBusy
                    ? null
                    : onPrivacyOptions ?? controller.showPrivacyOptions,
                child: const Text('Advertising privacy choices'),
              ),
          ],
        ),
      );
    },
  );
}
