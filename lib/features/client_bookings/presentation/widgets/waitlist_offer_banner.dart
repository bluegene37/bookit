// Gene - Dec, 25, 2026: priority 30-minute waitlist slot offer banner for ClientBookingsScreen
import 'package:flutter/material.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../models/waitlist_entry.dart';

class WaitlistOfferBanner extends StatelessWidget {
  final WaitlistEntry offer;
  final VoidCallback onClaim;
  final VoidCallback onDecline;

  const WaitlistOfferBanner({
    super.key,
    required this.offer,
    required this.onClaim,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? NeumorphicColors.tealLight
        : NeumorphicColors.tealPrimary;
    final textPrimary = isDark
        ? NeumorphicColors.darkTextPrimary
        : NeumorphicColors.lightTextPrimary;
    final textSecondary = isDark
        ? NeumorphicColors.darkTextSecondary
        : NeumorphicColors.lightTextSecondary;
    final warningColor = NeumorphicColors.warningFor(isDark);

    final minsLeft = offer.remainingOfferDuration.inMinutes.clamp(1, 30);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: NeumorphicContainer(
        borderRadius: 18.0,
        padding: const EdgeInsets.all(16),
        border: Border.all(color: accent, width: 1.6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.flash_on_rounded, size: 18, color: warningColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Priority Slot Opened',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: warningColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$minsLeft min left',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: warningColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${offer.serviceName ?? 'Appointment'} at ${offer.businessName ?? 'your clinic'}',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              offer.formattedOfferedSlot ?? offer.formattedPreferredDate,
              style: TextStyle(fontSize: 12.5, color: textSecondary),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: NeumorphicColors.tealPrimary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(120, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.event_available_rounded, size: 17),
                  label: const Text(
                    'Claim Slot',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: onClaim,
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textSecondary,
                    minimumSize: const Size(96, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: onDecline,
                  child: const Text('Decline'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
