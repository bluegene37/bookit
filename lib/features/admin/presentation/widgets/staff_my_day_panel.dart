// Gene - Dec, 25, 2026: practitioner My Day workspace with personal schedule, blockouts, and commission payout ledger
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../models/booking.dart';
import '../../../../models/business.dart';
import '../../../../models/business_staff.dart';
import '../../../../models/platform_config.dart';
import '../../../../models/staff_blockout.dart';
import '../../../../services/booking_service.dart';
import '../../domain/staff_earnings_helper.dart';
import 'staff_blockout_dialog.dart';

class StaffMyDayPanel extends ConsumerWidget {
  final Business business;
  final BusinessStaff staff;
  final List<Booking> bookings;
  final List<StaffBlockout> blockouts;
  final VoidCallback? onAddTimeOff;
  final ValueChanged<Booking>? onOpenChat;

  const StaffMyDayPanel({
    super.key,
    required this.business,
    required this.staff,
    required this.bookings,
    required this.blockouts,
    this.onAddTimeOff,
    this.onOpenChat,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
    final cardSurface = isDark ? NeumorphicColors.darkHighlight : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : Colors.black.withValues(alpha: 0.08);

    final summary = StaffEarningsHelper.summarize(
      staff: staff,
      bookings: bookings,
    );
    final currency = business.currency;

    final myBookings =
        bookings
            .where(
              (b) =>
                  b.staffId == staff.id &&
                  b.status != 'cancelled' &&
                  b.status != 'rejected' &&
                  b.status != 'no_show',
            )
            .toList()
          ..sort((a, b) {
            final ta = a.startTime ?? a.createdAt;
            final tb = b.startTime ?? b.createdAt;
            return ta.compareTo(tb);
          });

    final myBlockouts =
        blockouts.where((blk) => blk.appliesTo(staffId: staff.id)).toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "${staff.name}'s Day",
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${staff.specialty ?? business.resourceLabel} • ${staff.commissionRate.toStringAsFixed(0)}% commission',
                    style: TextStyle(fontSize: 12.5, color: textSecondary),
                  ),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: NeumorphicColors.tealPrimary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed:
                    onAddTimeOff ??
                    () => StaffBlockoutDialog.show(
                      context,
                      businessId: business.id,
                      staff: staff,
                    ),
                icon: const Icon(Icons.event_busy_rounded, size: 17),
                label: const Text(
                  'Add Time Off',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Commission & Payout Ledger
          LayoutBuilder(
            builder: (context, constraints) {
              final tileWidth = constraints.maxWidth >= 600
                  ? (constraints.maxWidth - 30) / 4
                  : (constraints.maxWidth >= 280
                        ? (constraints.maxWidth - 10) / 2
                        : constraints.maxWidth);
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _EarningsTile(
                    width: tileWidth,
                    label: 'Earned Commission',
                    value: PlatformConfig.formatCurrency(
                      summary.earnedCommission,
                      currencyCode: currency,
                    ),
                    subtitle:
                        '${summary.completedCount} completed (${summary.commissionRate.toStringAsFixed(0)}%)',
                    accent: accent,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    surface: cardSurface,
                    borderColor: borderColor,
                  ),
                  _EarningsTile(
                    width: tileWidth,
                    label: 'Tips Earned',
                    value: PlatformConfig.formatCurrency(
                      summary.tipsTotal,
                      currencyCode: currency,
                    ),
                    subtitle: '100% practitioner share',
                    accent: NeumorphicColors.successFor(isDark),
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    surface: cardSurface,
                    borderColor: borderColor,
                  ),
                  _EarningsTile(
                    width: tileWidth,
                    label: 'Total Payout',
                    value: PlatformConfig.formatCurrency(
                      summary.totalPayout,
                      currencyCode: currency,
                    ),
                    subtitle: 'Commission + tips',
                    accent: accent,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    surface: cardSurface,
                    borderColor: borderColor,
                  ),
                  _EarningsTile(
                    width: tileWidth,
                    label: 'Upcoming Projected',
                    value: PlatformConfig.formatCurrency(
                      summary.projectedCommission,
                      currencyCode: currency,
                    ),
                    subtitle: '${summary.upcomingCount} scheduled visits',
                    accent: NeumorphicColors.infoFor(isDark),
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    surface: cardSurface,
                    borderColor: borderColor,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),

          // Personal Schedule
          Text(
            'My Visits (${myBookings.length})',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          if (myBookings.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
              ),
              child: Text(
                'No assigned visits yet.',
                style: TextStyle(fontSize: 13, color: textSecondary),
              ),
            )
          else
            for (final b in myBookings)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            b.clientName ?? business.clientLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusBadge(status: b.status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${b.displayServiceSummary} • ${b.startTime != null ? DateFormat('MMM d, h:mm a').format(b.startTime!) : b.formattedSchedule}',
                      style: TextStyle(fontSize: 12.5, color: textSecondary),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          PlatformConfig.formatCurrency(
                            b.totalPrice,
                            currencyCode: b.currency,
                          ),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                        if (b.status == 'confirmed')
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: accent,
                              side: BorderSide(color: accent),
                              minimumSize: const Size(48, 44),
                            ),
                            onPressed: () => ref
                                .read(bookingsProvider.notifier)
                                .checkInBooking(b.id),
                            child: const Text('Check In'),
                          ),
                        if (b.status == 'checked_in' || b.status == 'arrived')
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: accent,
                              side: BorderSide(color: accent),
                              minimumSize: const Size(48, 44),
                            ),
                            onPressed: () => ref
                                .read(bookingsProvider.notifier)
                                .startServiceBooking(b.id),
                            child: const Text('Start Visit'),
                          ),
                        if (b.status == 'in_service')
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: NeumorphicColors.tealPrimary,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(48, 44),
                            ),
                            onPressed: () => ref
                                .read(bookingsProvider.notifier)
                                .updateBookingStatus(b.id, 'completed'),
                            child: const Text('Complete'),
                          ),
                        if (onOpenChat != null)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: accent,
                              side: BorderSide(
                                color: accent.withValues(alpha: 0.45),
                              ),
                              minimumSize: const Size(48, 44),
                            ),
                            onPressed: () => onOpenChat!(b),
                            icon: const Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 14,
                            ),
                            label: const Text('Message'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

          // Personal Blockouts / PTO
          if (myBlockouts.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Scheduled Time Off & Breaks',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            for (final blk in myBlockouts)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: NeumorphicColors.warningFor(isDark)
                      .withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: NeumorphicColors.warningFor(isDark)
                        .withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.event_busy_rounded,
                      size: 16,
                      color: NeumorphicColors.warningFor(isDark),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            blk.title,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          Text(
                            '${blk.typeLabel} • ${blk.formattedWindow}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _EarningsTile extends StatelessWidget {
  final double width;
  final String label;
  final String value;
  final String subtitle;
  final Color accent;
  final Color textPrimary;
  final Color textSecondary;
  final Color surface;
  final Color borderColor;

  const _EarningsTile({
    required this.width,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.accent,
    required this.textPrimary,
    required this.textSecondary,
    required this.surface,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
