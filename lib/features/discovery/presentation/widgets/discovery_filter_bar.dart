// Gene - Dec, 25, 2026: multi-facet quick filter bar and smart sort menu for HomeDiscoveryScreen
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/neumorphic_colors.dart';
// Gene - Dec, 30, 2026: reflect active PHP/USD currency symbol and EN/FIL labels in filter chips
import '../../../../core/currency/currency_provider.dart';
import '../../../../core/l10n/locale_provider.dart';
import '../../../../models/platform_config.dart';
import '../../domain/discovery_filter_helper.dart';

class DiscoveryFilterBar extends ConsumerWidget {
  final EdgeInsetsGeometry padding;

  const DiscoveryFilterBar({
    super.key,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(discoveryFilterProvider);
    // Gene - Dec, 30, 2026: resolve active currency symbol and EN/FIL localizations for filter labels
    ref.watch(localeProvider);
    final l10n = context.l10nOrNull;
    final displayCurrency = ref.watch(displayCurrencyProvider);
    final priceSymbol = PlatformConfig.symbolFor(displayCurrency);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark
        ? NeumorphicColors.darkTextPrimary
        : NeumorphicColors.lightTextPrimary;
    final surface = isDark
        ? NeumorphicColors.darkSurface
        : NeumorphicColors.lightSurface;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.12);

    void update(DiscoveryFilterState next) {
      ref.read(discoveryFilterProvider.notifier).state = next;
    }

    return Padding(
      padding: padding,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (filter.hasActiveFilters) ...[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: NeumorphicColors.errorFor(isDark),
                  side: BorderSide(color: NeumorphicColors.errorFor(isDark)),
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => update(const DiscoveryFilterState()),
                icon: const Icon(Icons.close_rounded, size: 15),
                label: Text(
                  'Clear (${filter.activeFilterCount})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            // Sort Selector
            PopupMenuButton<DiscoverySortOption>(
              tooltip: 'Sort businesses',
              initialValue: filter.sortBy,
              onSelected: (sort) => update(filter.copyWith(sortBy: sort)),
              itemBuilder: (ctx) => [
                for (final opt in DiscoverySortOption.values)
                  PopupMenuItem<DiscoverySortOption>(
                    value: opt,
                    child: Row(
                      children: [
                        Icon(
                          filter.sortBy == opt
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          size: 16,
                          color: isDark
                              ? NeumorphicColors.tealLight
                              : NeumorphicColors.tealPrimary,
                        ),
                        const SizedBox(width: 8),
                        Text(opt.displayLabel),
                      ],
                    ),
                  ),
              ],
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: filter.sortBy != DiscoverySortOption.recommended
                      ? NeumorphicColors.tealPrimary
                      : surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.sort_rounded,
                      size: 16,
                      color: filter.sortBy != DiscoverySortOption.recommended
                          ? Colors.white
                          : textPrimary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      filter.sortBy.displayLabel,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: filter.sortBy != DiscoverySortOption.recommended
                            ? Colors.white
                            : textPrimary,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 18,
                      color: filter.sortBy != DiscoverySortOption.recommended
                          ? Colors.white
                          : textPrimary,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Facet Chips
            _FacetChip(
              // label: 'Available Today',
              label: l10n?.availableToday ?? 'Available Today',
              selected: filter.availableTodayOnly,
              surface: surface,
              borderColor: borderColor,
              textPrimary: textPrimary,
              onSelected: (v) => update(filter.copyWith(availableTodayOnly: v)),
            ),
            const SizedBox(width: 8),
            _FacetChip(
              // label: 'Home Service',
              label: l10n?.homeService ?? 'Home Service',
              selected: filter.homeServiceOnly,
              surface: surface,
              borderColor: borderColor,
              textPrimary: textPrimary,
              onSelected: (v) => update(filter.copyWith(homeServiceOnly: v)),
            ),
            const SizedBox(width: 8),
            _FacetChip(
              // label: '4.5+ Rated',
              label: l10n?.rated45Plus ?? '4.5+ Rated',
              selected: filter.minRating45,
              surface: surface,
              borderColor: borderColor,
              textPrimary: textPrimary,
              onSelected: (v) => update(filter.copyWith(minRating45: v)),
            ),
            const SizedBox(width: 8),
            _FacetChip(
              // label: 'Saved',
              label: l10n?.savedLabel ?? 'Saved',
              selected: filter.favoritesOnly,
              surface: surface,
              borderColor: borderColor,
              textPrimary: textPrimary,
              onSelected: (v) => update(filter.copyWith(favoritesOnly: v)),
            ),
            const SizedBox(width: 8),

            // Price Tier Selector
            PopupMenuButton<DiscoveryPriceTier>(
              tooltip: 'Filter by price tier',
              initialValue: filter.priceTier,
              onSelected: (tier) => update(filter.copyWith(priceTier: tier)),
              itemBuilder: (ctx) => [
                for (final tier in DiscoveryPriceTier.values)
                  PopupMenuItem<DiscoveryPriceTier>(
                    value: tier,
                    // child: Text(tier.displayLabel),
                    // Gene - Dec, 30, 2026: show ₱ or $ price tier labels
                    child: Text(tier.displayLabelFor(priceSymbol)),
                  ),
              ],
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: filter.priceTier != DiscoveryPriceTier.all
                      ? NeumorphicColors.tealPrimary
                      : surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      // filter.priceTier.displayLabel,
                      // Gene - Dec, 30, 2026: show active currency symbol on selected price tier
                      filter.priceTier.displayLabelFor(priceSymbol),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: filter.priceTier != DiscoveryPriceTier.all
                            ? Colors.white
                            : textPrimary,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 18,
                      color: filter.priceTier != DiscoveryPriceTier.all
                          ? Colors.white
                          : textPrimary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FacetChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color surface;
  final Color borderColor;
  final Color textPrimary;
  final ValueChanged<bool> onSelected;

  const _FacetChip({
    required this.label,
    required this.selected,
    required this.surface,
    required this.borderColor,
    required this.textPrimary,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : textPrimary,
        ),
      ),
      selected: selected,
      selectedColor: NeumorphicColors.tealPrimary,
      checkmarkColor: Colors.white,
      backgroundColor: surface,
      side: BorderSide(color: borderColor),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      onSelected: onSelected,
    );
  }
}
