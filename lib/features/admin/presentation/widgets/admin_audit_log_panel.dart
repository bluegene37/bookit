// Gene - Dec, 25, 2026: owner-only append-only operational audit log panel with category filter chips
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../services/audit_log_service.dart';
import '../../../../services/auth_service.dart';

class AdminAuditLogPanel extends ConsumerStatefulWidget {
  final String businessId;
  final bool? isStaffRoleOverride;

  const AdminAuditLogPanel({
    super.key,
    required this.businessId,
    this.isStaffRoleOverride,
  });

  @override
  ConsumerState<AdminAuditLogPanel> createState() => _AdminAuditLogPanelState();
}

class _AdminAuditLogPanelState extends ConsumerState<AdminAuditLogPanel> {
  String _selectedCategory = 'all';

  static const _categories = <({String key, String label})>[
    (key: 'all', label: 'All'),
    (key: 'bookings', label: 'Bookings'),
    (key: 'schedule', label: 'Schedule'),
    (key: 'payments', label: 'Payments'),
    (key: 'waitlist', label: 'Waitlist'),
  ];

  @override
  Widget build(BuildContext context) {
    final isStaffRole =
        widget.isStaffRoleOverride ??
        (ref.watch(authProvider).user?.isStaff ?? false);
    if (isStaffRole) {
      return const SizedBox.shrink();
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
    final cardSurface = isDark ? NeumorphicColors.darkHighlight : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : Colors.black.withValues(alpha: 0.08);

    final allLogs = ref.watch(businessAuditLogsProvider(widget.businessId));
    final visibleLogs = _selectedCategory == 'all'
        ? allLogs
        : allLogs.where((l) => l.category == _selectedCategory).toList();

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
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.history_edu_rounded, size: 20, color: accent),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Operational Audit Log',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: NeumorphicColors.tealPrimary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Append-only',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Immutable record of status changes, slot reassignments, blockouts, promos, and waitlist actions.',
            style: TextStyle(fontSize: 12, color: textSecondary),
          ),
          const SizedBox(height: 12),

          // Category Filter Strip
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final cat in _categories) ...[
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        cat.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _selectedCategory == cat.key
                              ? Colors.white
                              : textPrimary,
                        ),
                      ),
                      selected: _selectedCategory == cat.key,
                      selectedColor: NeumorphicColors.tealPrimary,
                      backgroundColor: cardSurface,
                      side: BorderSide(color: borderColor),
                      onSelected: (_) =>
                          setState(() => _selectedCategory = cat.key),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (visibleLogs.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: Text(
                'No audit activity recorded for this filter yet.',
                style: TextStyle(fontSize: 12.5, color: textSecondary),
              ),
            )
          else
            for (final entry in visibleLogs.take(25))
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          entry.actionLabel,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                        Text(
                          entry.formattedTimestamp,
                          style: TextStyle(fontSize: 11, color: textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.summary,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'By ${entry.actorName} (${entry.actorRole})',
                      style: TextStyle(fontSize: 11, color: textSecondary),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
