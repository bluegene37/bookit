// Gene - Nov, 03, 2026: KPI metric card with Neumorphic extruded styling for admin dashboard
import 'package:flutter/material.dart';

import '../../../../core/theme/neumorphic_colors.dart';
import '../../../../core/widgets/neumorphic_container.dart';

class KpiMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? accentColor;
  final String? subtitle;

  const KpiMetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.accentColor,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color =
        accentColor ??
        (isDark ? NeumorphicColors.tealLight : NeumorphicColors.tealPrimary);

    // Gene - Nov, 03, 2026: Added Expanded to label and FittedBox to value to prevent RenderFlex overflow on mobile screens
    return NeumorphicContainer(
      borderRadius: 18.0,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? NeumorphicColors.darkTextSecondary
                        : NeumorphicColors.lightTextSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              NeumorphicContainer(
                isCircle: true,
                width: 32,
                height: 32,
                child: Icon(icon, size: 16, color: color),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: isDark
                    ? NeumorphicColors.darkTextPrimary
                    : NeumorphicColors.lightTextPrimary,
              ),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            // Gene - Nov, 14, 2026: Upgrade KPI subtitle to WCAG AA muted token and protect tight tile height with Flexible
            Flexible(
              child: Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                // style: TextStyle(fontSize: 10, color: isDark ? Colors.white38 : Colors.black38),
                style: TextStyle(
                  fontSize: 10,
                  color: isDark
                      ? NeumorphicColors.darkTextMuted
                      : NeumorphicColors.lightTextMuted,
                ),
              ),
            ),
          ],
        ],
      ),
    );
    /*
    // Gene - Nov, 03, 2026: Previous unconstrained Row layout causing RenderFlex overflow
    return NeumorphicContainer(
      borderRadius: 20.0,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? NeumorphicColors.darkTextSecondary : NeumorphicColors.lightTextSecondary,
                ),
              ),
              NeumorphicContainer(
                isCircle: true,
                width: 36,
                height: 36,
                child: Icon(icon, size: 18, color: color),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: isDark ? NeumorphicColors.darkTextPrimary : NeumorphicColors.lightTextPrimary,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black38),
            ),
          ],
        ],
      ),
    );
    */
  }
}
