import 'package:flutter/material.dart';
import 'package:planext4u_design_system/planext4u_design_system.dart';

import 'localization.dart';

/// Public emergency information is available without a network request.
final class EmergencyServicesNotice extends StatelessWidget {
  const EmergencyServicesNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = Planext4uLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(Planext4uSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Planext4uIconTile(
                  Icons.phone_in_talk_outlined,
                  size: 32,
                  background: colors.error,
                  foreground: colors.onError,
                ),
                const SizedBox(width: Planext4uSpacing.x3),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      strings.emergency(EmergencyText.publicTitle),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Planext4uSpacing.x2),
            Text(
              strings.emergency(EmergencyText.publicGuidance),
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: colors.onErrorContainer),
            ),
          ],
        ),
      ),
    );
  }
}
