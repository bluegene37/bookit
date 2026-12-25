// Gene - Dec, 25, 2026: admin smart waitlist queue panel with manual slot offer and 30-min cascade controls
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../models/waitlist_entry.dart';
import '../../../../services/waitlist_service.dart';

class AdminWaitlistPanel extends ConsumerWidget {
  final String businessId;

  const AdminWaitlistPanel({super.key, required this.businessId});

  static Future<void> showSheet(BuildContext context, String businessId) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.82,
            maxWidth: 680,
          ),
          margin: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark
                ? NeumorphicColors.darkCanvas
                : NeumorphicColors.lightCanvas,
            borderRadius: BorderRadius.circular(24),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: AdminWaitlistPanel(businessId: businessId),
          ),
        );
      },
    );
  }

  Future<void> _offerSlot(
    BuildContext context,
    WidgetRef ref,
    WaitlistEntry entry,
  ) async {
    final slotStart = DateTime(
      entry.preferredDate.year,
      entry.preferredDate.month,
      entry.preferredDate.day,
      entry.preferredWindow == 'afternoon'
          ? 14
          : (entry.preferredWindow == 'evening' ? 17 : 10),
      0,
    );
    final resolvedStart = slotStart.isAfter(DateTime.now())
        ? slotStart
        : DateTime.now().add(const Duration(hours: 2));
    await ref
        .read(waitlistProvider.notifier)
        .offerNextForSlot(
          businessId: businessId,
          slotStart: resolvedStart,
          slotEnd: resolvedStart.add(const Duration(minutes: 45)),
          staffId: entry.staffId,
        );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('30-minute priority slot offer sent to #1 in queue.'),
        ),
      );
    }
  }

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
    final warningColor = NeumorphicColors.warningFor(isDark);
    final errorColor = NeumorphicColors.errorFor(isDark);

    final entries = ref.watch(businessWaitlistProvider(businessId));

    return NeumorphicContainer(
      borderRadius: 18.0,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.hourglass_top_rounded, size: 19, color: accent),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Smart Waitlist Queue (${entries.length})',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                'Auto-offers 30m claim windows on cancellation',
                style: TextStyle(fontSize: 11.5, color: textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            Text(
              'No clients are currently on the waitlist for this business.',
              style: TextStyle(fontSize: 13, color: textSecondary),
            )
          else
            ...entries.map((entry) {
              final isOffered = entry.isOfferActive;
              final minsLeft = entry.remainingOfferDuration.inMinutes.clamp(
                1,
                30,
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: NeumorphicContainer(
                  borderRadius: 14.0,
                  isInset: isOffered,
                  border: isOffered
                      ? Border.all(color: warningColor.withValues(alpha: 0.6))
                      : null,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            entry.clientName ?? 'Waitlisted Client',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: (isOffered ? warningColor : accent)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              isOffered
                                  ? 'OFFERED · ${minsLeft}m left'
                                  : 'WAITING',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isOffered ? warningColor : accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${entry.serviceName ?? 'Service'} · ${entry.formattedPreferredDate} · ${entry.formattedWindowLabel}',
                        style: TextStyle(fontSize: 12, color: textSecondary),
                      ),
                      if (entry.notes != null && entry.notes!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          entry.notes!,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontStyle: FontStyle.italic,
                            color: textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (isOffered)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: warningColor,
                                minimumSize: const Size(110, 44),
                              ),
                              icon: const Icon(
                                Icons.skip_next_rounded,
                                size: 16,
                              ),
                              label: const Text('Cascade Next'),
                              onPressed: () => ref
                                  .read(waitlistProvider.notifier)
                                  .declineOffer(entry.id, asAdmin: true),
                            )
                          else
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: NeumorphicColors.tealPrimary,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(110, 44),
                              ),
                              icon: const Icon(
                                Icons.flash_on_rounded,
                                size: 15,
                              ),
                              label: const Text('Offer Slot'),
                              onPressed: () => _offerSlot(context, ref, entry),
                            ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: errorColor,
                              minimumSize: const Size(72, 44),
                            ),
                            onPressed: () => ref
                                .read(waitlistProvider.notifier)
                                .cancelEntry(entry.id),
                            child: const Text('Remove'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
