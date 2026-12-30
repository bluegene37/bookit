// Gene - Dec, 25, 2026: horizontal quick-rebook strip showing recent completed visits with 1-tap Book Again
import 'package:flutter/material.dart';

import '../../../../core/theme/neumorphic_colors.dart';
// Gene - Dec, 30, 2026: use EN/FIL localized Book Again label
import '../../../../core/l10n/locale_provider.dart';
import '../../../../models/booking.dart';
import '../../../../models/business.dart';

class BookAgainStrip extends StatelessWidget {
  final List<Booking> completedBookings;
  final Map<String, Business> businessesById;
  final ValueChanged<Booking> onBookAgain;

  const BookAgainStrip({
    super.key,
    required this.completedBookings,
    required this.businessesById,
    required this.onBookAgain,
  });

  @override
  Widget build(BuildContext context) {
    if (completedBookings.isEmpty) {
      return const SizedBox.shrink();
    }

    // Deduplicate by business + service summary, newest first
    final sorted = List<Booking>.from(completedBookings)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final seen = <String>{};
    final unique = <Booking>[];
    for (final b in sorted) {
      final key = '${b.businessId}::${b.displayServiceSummary.toLowerCase()}';
      if (seen.add(key)) {
        unique.add(b);
      }
      if (unique.length >= 5) break;
    }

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
    final surface = isDark
        ? NeumorphicColors.darkSurface
        : NeumorphicColors.lightSurface;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : Colors.black.withValues(alpha: 0.08);

    final textScale = MediaQuery.textScalerOf(context)
        .scale(1.0)
        .clamp(1.0, 1.6);
    final cardWidth = (248.0 * textScale.clamp(1.0, 1.2)).clamp(248.0, 290.0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.replay_rounded, size: 18, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  // 'Book Again',
                  context.l10nOrNull?.bookAgain ?? 'Book Again',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < unique.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  _BookAgainCard(
                    width: cardWidth,
                    booking: unique[i],
                    businessName:
                        businessesById[unique[i].businessId]?.name ??
                        'Previous Clinic',
                    surface: surface,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    onTap: () => onBookAgain(unique[i]),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BookAgainCard extends StatelessWidget {
  final double width;
  final Booking booking;
  final String businessName;
  final Color surface;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onTap;

  const _BookAgainCard({
    required this.width,
    required this.booking,
    required this.businessName,
    required this.surface,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            businessName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            booking.displayServiceSummary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: textSecondary),
          ),
          if (booking.staffName != null && booking.staffName!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'With ${booking.staffName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: textSecondary),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: NeumorphicColors.tealPrimary,
                foregroundColor: Colors.white,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: onTap,
              icon: const Icon(Icons.bolt_rounded, size: 16),
              label: Text(
                // 'Book Again',
                context.l10nOrNull?.bookAgain ?? 'Book Again',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
