// Gene - Dec, 25, 2026: multi-service visit cart summary bar showing bundled services, duration, and subtotal
import 'package:flutter/material.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_container.dart';
import '../../../../models/platform_config.dart';
import '../../../../models/service_item.dart';

class ServiceCartSummaryBar extends StatelessWidget {
  final List<ServiceItem> selectedServices;
  final String currencyCode;
  final ValueChanged<ServiceItem> onRemove;
  final VoidCallback? onClear;

  const ServiceCartSummaryBar({
    super.key,
    required this.selectedServices,
    required this.currencyCode,
    required this.onRemove,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    if (selectedServices.isEmpty) return const SizedBox.shrink();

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

    final totalMinutes = selectedServices.fold<int>(
      0,
      (sum, s) => sum + s.durationMinutes,
    );
    final subtotal = selectedServices.fold<double>(
      0.0,
      (sum, s) => sum + s.price,
    );
    final countLabel = selectedServices.length == 1
        ? '1 service'
        : '${selectedServices.length} services';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: NeumorphicContainer(
        borderRadius: 16.0,
        isInset: true,
        padding: const EdgeInsets.all(14),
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
                    Icon(Icons.shopping_bag_outlined, size: 16, color: accent),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '$countLabel · $totalMinutes min',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  PlatformConfig.formatCurrency(
                    subtotal,
                    currencyCode: currencyCode,
                  ),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Tap additional services below to bundle add-ons into one visit.',
              style: TextStyle(fontSize: 11.5, color: textSecondary),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: selectedServices.map((srv) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: accent.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          srv.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Semantics(
                        button: true,
                        label: 'Remove ${srv.name}',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => onRemove(srv),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
