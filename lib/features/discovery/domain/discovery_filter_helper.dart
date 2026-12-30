// Gene - Dec, 25, 2026: multi-facet discovery filtering and smart sorting state + pure helper
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/business.dart';
import '../../../models/service_address.dart';
import 'next_slot_availability_helper.dart';

enum DiscoverySortOption {
  recommended,
  soonestAvailable,
  topRated,
  nearest,
  lowestPrice;

  String get displayLabel {
    switch (this) {
      case DiscoverySortOption.recommended:
        return 'Recommended';
      case DiscoverySortOption.soonestAvailable:
        return 'Soonest Available';
      case DiscoverySortOption.topRated:
        return 'Top Rated';
      case DiscoverySortOption.nearest:
        return 'Nearest';
      case DiscoverySortOption.lowestPrice:
        return 'Lowest Price';
    }
  }
}

enum DiscoveryPriceTier {
  all,
  budget,
  mid,
  premium;

  /*
  String get displayLabel {
    switch (this) {
      case DiscoveryPriceTier.all:
        return 'Any Price';
      case DiscoveryPriceTier.budget:
        return '\$ Budget';
      case DiscoveryPriceTier.mid:
        return '\$\$ Mid';
      case DiscoveryPriceTier.premium:
        return '\$\$\$ Premium';
    }
  }
  */
  // Gene - Dec, 30, 2026: format price tier labels with the active currency symbol
  String get displayLabel => displayLabelFor('\$');

  String displayLabelFor(String currencySymbol) {
    switch (this) {
      case DiscoveryPriceTier.all:
        return 'Any Price';
      case DiscoveryPriceTier.budget:
        return '$currencySymbol Budget';
      case DiscoveryPriceTier.mid:
        return '$currencySymbol$currencySymbol Mid';
      case DiscoveryPriceTier.premium:
        return '$currencySymbol$currencySymbol$currencySymbol Premium';
    }
  }
}

class DiscoveryFilterState {
  final DiscoverySortOption sortBy;
  final bool availableTodayOnly;
  final bool homeServiceOnly;
  final bool minRating45;
  final bool favoritesOnly;
  final DiscoveryPriceTier priceTier;

  const DiscoveryFilterState({
    this.sortBy = DiscoverySortOption.recommended,
    this.availableTodayOnly = false,
    this.homeServiceOnly = false,
    this.minRating45 = false,
    this.favoritesOnly = false,
    this.priceTier = DiscoveryPriceTier.all,
  });

  int get activeFilterCount {
    int count = 0;
    if (availableTodayOnly) count++;
    if (homeServiceOnly) count++;
    if (minRating45) count++;
    if (favoritesOnly) count++;
    if (priceTier != DiscoveryPriceTier.all) count++;
    if (sortBy != DiscoverySortOption.recommended) count++;
    return count;
  }

  bool get hasActiveFilters => activeFilterCount > 0;

  DiscoveryFilterState copyWith({
    DiscoverySortOption? sortBy,
    bool? availableTodayOnly,
    bool? homeServiceOnly,
    bool? minRating45,
    bool? favoritesOnly,
    DiscoveryPriceTier? priceTier,
  }) {
    return DiscoveryFilterState(
      sortBy: sortBy ?? this.sortBy,
      availableTodayOnly: availableTodayOnly ?? this.availableTodayOnly,
      homeServiceOnly: homeServiceOnly ?? this.homeServiceOnly,
      minRating45: minRating45 ?? this.minRating45,
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
      priceTier: priceTier ?? this.priceTier,
    );
  }
}

class DiscoveryFilterHelper {
  DiscoveryFilterHelper._();

  static bool matchesPriceTier({
    required Business business,
    required DiscoveryPriceTier tier,
    required double? minPrice,
  }) {
    if (tier == DiscoveryPriceTier.all || minPrice == null) return true;
    final isPhp = business.currency.toUpperCase() == 'PHP';
    final budgetCap = isPhp ? 1000.0 : 80.0;
    final midCap = isPhp ? 2500.0 : 200.0;
    switch (tier) {
      case DiscoveryPriceTier.all:
        return true;
      case DiscoveryPriceTier.budget:
        return minPrice <= budgetCap;
      case DiscoveryPriceTier.mid:
        return minPrice > budgetCap && minPrice <= midCap;
      case DiscoveryPriceTier.premium:
        return minPrice > midCap;
    }
  }

  static List<Business> apply({
    required List<Business> businesses,
    required DiscoveryFilterState filter,
    required Set<String> favoriteIds,
    required Map<String, NextAvailableSlotInfo> nextSlotsByBusiness,
    required Map<String, double> minPriceByBusiness,
    double? viewerLat,
    double? viewerLng,
  }) {
    final filtered = businesses.where((b) {
      if (filter.availableTodayOnly) {
        final slot = nextSlotsByBusiness[b.id];
        if (slot == null || !slot.isAvailable || !slot.isToday) return false;
      }
      if (filter.homeServiceOnly && !b.supportsHomeService) {
        return false;
      }
      if (filter.minRating45 && b.ratingAvg < 4.5) {
        return false;
      }
      if (filter.favoritesOnly && !favoriteIds.contains(b.id)) {
        return false;
      }
      if (!matchesPriceTier(
        business: b,
        tier: filter.priceTier,
        minPrice: minPriceByBusiness[b.id],
      )) {
        return false;
      }
      return true;
    }).toList();

    switch (filter.sortBy) {
      case DiscoverySortOption.recommended:
        return filtered;
      case DiscoverySortOption.topRated:
        filtered.sort((a, b) {
          final ratingCmp = b.ratingAvg.compareTo(a.ratingAvg);
          if (ratingCmp != 0) return ratingCmp;
          return b.ratingCount.compareTo(a.ratingCount);
        });
        return filtered;
      case DiscoverySortOption.soonestAvailable:
        filtered.sort((a, b) {
          final slotA = nextSlotsByBusiness[a.id];
          final slotB = nextSlotsByBusiness[b.id];
          final timeA = (slotA != null && slotA.isAvailable)
              ? slotA.startTime
              : null;
          final timeB = (slotB != null && slotB.isAvailable)
              ? slotB.startTime
              : null;
          if (timeA == null && timeB == null) return 0;
          if (timeA == null) return 1;
          if (timeB == null) return -1;
          return timeA.compareTo(timeB);
        });
        return filtered;
      case DiscoverySortOption.lowestPrice:
        filtered.sort((a, b) {
          final priceA = minPriceByBusiness[a.id] ?? double.infinity;
          final priceB = minPriceByBusiness[b.id] ?? double.infinity;
          return priceA.compareTo(priceB);
        });
        return filtered;
      case DiscoverySortOption.nearest:
        if (viewerLat == null || viewerLng == null) return filtered;
        filtered.sort((a, b) {
          final distA = (a.latitude != null && a.longitude != null)
              ? HomeServiceGeoHelper.distanceKm(
                  viewerLat,
                  viewerLng,
                  a.latitude!,
                  a.longitude!,
                )
              : double.infinity;
          final distB = (b.latitude != null && b.longitude != null)
              ? HomeServiceGeoHelper.distanceKm(
                  viewerLat,
                  viewerLng,
                  b.latitude!,
                  b.longitude!,
                )
              : double.infinity;
          return distA.compareTo(distB);
        });
        return filtered;
    }
  }
}

final discoveryFilterProvider = StateProvider<DiscoveryFilterState>(
  (ref) => const DiscoveryFilterState(),
);
