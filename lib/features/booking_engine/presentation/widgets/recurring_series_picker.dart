// Gene - Dec, 25, 2026: recurring appointment frequency picker with upfront conflict date pills
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_chip.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../models/recurring_series.dart';
import '../../domain/recurring_schedule_helper.dart';

class RecurringSeriesPicker extends StatelessWidget {
  final RecurringFrequency frequency;
  final int occurrenceCount;
  final List<RecurringOccurrencePreview> previews;
  final ValueChanged<RecurringFrequency> onFrequencyChanged;
  final ValueChanged<int> onCountChanged;

  const RecurringSeriesPicker({
    super.key,
    required this.frequency,
    required this.occurrenceCount,
    required this.previews,
    required this.onFrequencyChanged,
    required this.onCountChanged,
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
    final successColor = NeumorphicColors.successFor(isDark);
    final warningColor = NeumorphicColors.warningFor(isDark);

    final isRepeating = frequency != RecurringFrequency.none;
    final openCount = previews.where((p) => p.isAvailable).length;

    return NeumorphicContainer(
      borderRadius: 16.0,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.repeat_rounded, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Repeat This Appointment?',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: RecurringFrequency.values.map((freq) {
              return NeumorphicChip(
                label: freq.label,
                isSelected: frequency == freq,
                onTap: () => onFrequencyChanged(freq),
              );
            }).toList(),
          ),
          if (isRepeating) ...[
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                Text(
                  'Total Visits: $occurrenceCount',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Fewer visits',
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                      onPressed: occurrenceCount > 2
                          ? () => onCountChanged(occurrenceCount - 1)
                          : null,
                    ),
                    Text(
                      '$occurrenceCount',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                    IconButton(
                      tooltip: 'More visits',
                      icon: const Icon(Icons.add_circle_outline_rounded),
                      onPressed: occurrenceCount < 12
                          ? () => onCountChanged(occurrenceCount + 1)
                          : null,
                    ),
                  ],
                ),
              ],
            ),
            Text(
              'Visit 1 follows checkout today. Future visits in the series are payable at each visit.',
              style: TextStyle(fontSize: 11.5, color: textSecondary),
            ),
            if (previews.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                '$openCount of ${previews.length} dates open',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: openCount == previews.length
                      ? successColor
                      : warningColor,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: previews.map((p) {
                  final color = p.isAvailable ? successColor : warningColor;
                  final dateLabel = DateFormat('MMM d').format(p.startTime);
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: color.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      p.isAvailable
                          ? '#${p.index} $dateLabel · Open'
                          : '#${p.index} $dateLabel · Skipped',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
