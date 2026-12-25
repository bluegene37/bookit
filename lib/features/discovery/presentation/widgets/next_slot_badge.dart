// Gene - Dec, 25, 2026: high-contrast next-available slot pill for Discovery cards
import 'package:flutter/material.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../domain/next_slot_availability_helper.dart';

class NextSlotBadge extends StatelessWidget {
  final NextAvailableSlotInfo slotInfo;

  const NextSlotBadge({super.key, required this.slotInfo});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isUrgentToday = slotInfo.isAvailable && slotInfo.isToday;

    final bgColor = isUrgentToday
        ? NeumorphicColors.tealPrimary
        : (isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06));
    final fgColor = isUrgentToday
        ? Colors.white
        : (slotInfo.isAvailable
              ? (isDark
                    ? NeumorphicColors.darkTextPrimary
                    : NeumorphicColors.lightTextPrimary)
              : (isDark
                    ? NeumorphicColors.darkTextSecondary
                    : NeumorphicColors.lightTextSecondary));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            slotInfo.isAvailable
                ? Icons.bolt_rounded
                : Icons.event_busy_rounded,
            size: 13,
            color: fgColor,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              slotInfo.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: fgColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
