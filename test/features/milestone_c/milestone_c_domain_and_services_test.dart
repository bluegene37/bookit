// Gene - Dec, 25, 2026: TDD unit and service tests for FavoritesNotifier, NextSlotAvailabilityHelper, DiscoveryFilterHelper, and BookAgainHelper
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/features/booking_engine/domain/book_again_helper.dart';
import 'package:bookit/features/booking_engine/providers/booking_wizard_provider.dart';
import 'package:bookit/features/discovery/domain/discovery_filter_helper.dart';
import 'package:bookit/features/discovery/domain/next_slot_availability_helper.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/booking_item.dart';
import 'package:bookit/models/business.dart';
import 'package:bookit/models/staff_blockout.dart';
import 'package:bookit/services/favorites_service.dart';
import 'package:bookit/services/supabase_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    SupabaseService.resetToDefaultData();
  });

  group('FavoritesNotifier', () {
    test(
      'loads seeded demo favorites and toggles save/unsave cleanly',
      () async {
        final notifier = FavoritesNotifier(autoLoad: false);
        final targetId = DemoData.freshBusinesses.last.id;

        expect(notifier.isFavorite(DemoData.freshBusinesses.first.id), isTrue);
        expect(notifier.isFavorite(targetId), isFalse);

        final saved = await notifier.toggleFavorite(targetId);
        expect(saved, isTrue);
        expect(notifier.isFavorite(targetId), isTrue);
        expect(
          SupabaseService.mockFavoriteBusinessIds.contains(targetId),
          isTrue,
        );

        final unsaved = await notifier.toggleFavorite(targetId);
        expect(unsaved, isFalse);
        expect(notifier.isFavorite(targetId), isFalse);
        expect(
          SupabaseService.mockFavoriteBusinessIds.contains(targetId),
          isFalse,
        );
      },
    );
  });

  group('NextSlotAvailabilityHelper', () {
    test('returns Today slot when open and skips clinic-wide blockouts', () {
      final biz = DemoData.freshBusinesses.first;
      // Pick a Monday at 09:30 AM
      final mondayMorning = DateTime(2027, 2, 1, 9, 30);

      final openNow = NextSlotAvailabilityHelper.computeNextAvailable(
        business: biz,
        existingBookings: const [],
        blockouts: const [],
        now: mondayMorning,
      );
      expect(openNow.isAvailable, isTrue);
      expect(openNow.isToday, isTrue);
      expect(openNow.label, startsWith('Today'));

      // Block the entire Monday with a clinic-wide holiday
      final holiday = StaffBlockout(
        id: 'blk-c-1',
        businessId: biz.id,
        title: 'Clinic Maintenance',
        blockoutType: 'holiday',
        startTime: DateTime(2027, 2, 1, 0, 0),
        endTime: DateTime(2027, 2, 2, 0, 0),
        isAllDay: true,
      );

      final afterHoliday = NextSlotAvailabilityHelper.computeNextAvailable(
        business: biz,
        existingBookings: const [],
        blockouts: [holiday],
        now: mondayMorning,
      );
      expect(afterHoliday.isAvailable, isTrue);
      expect(afterHoliday.isToday, isFalse);
      expect(afterHoliday.label, startsWith('Tomorrow'));
    });

    test('returns Available Today for dateRange businesses when unblocked', () {
      final stayBiz = DemoData.freshBusinesses.firstWhere(
        (b) => b.bookingModel == BookingModelType.dateRange,
      );
      final monday = DateTime(2027, 2, 1, 10, 0);

      final info = NextSlotAvailabilityHelper.computeNextAvailable(
        business: stayBiz,
        existingBookings: const [],
        blockouts: const [],
        now: monday,
      );
      expect(info.isAvailable, isTrue);
      expect(info.isToday, isTrue);
      expect(info.label, 'Available Today');
    });
  });

  group('DiscoveryFilterHelper', () {
    test('applies multi-facet filters and smart sort orders accurately', () {
      final businesses = DemoData.freshBusinesses;
      final firstId = businesses[0].id;
      final secondId = businesses[1].id;
      final now = DateTime(2027, 2, 1, 10, 0);

      final nextSlots = <String, NextAvailableSlotInfo>{
        for (final b in businesses)
          b.id: NextAvailableSlotInfo(
            startTime: b.id == secondId
                ? now.add(const Duration(minutes: 30))
                : now.add(const Duration(hours: 26)),
            label: b.id == secondId ? 'Today 10:30 AM' : 'Tomorrow 12:00 PM',
            isToday: b.id == secondId,
            isAvailable: true,
          ),
      };
      final minPrices = <String, double>{
        for (int i = 0; i < businesses.length; i++)
          businesses[i].id: (i + 1) * 50.0,
      };

      // Available Today filter isolates secondId
      final todayOnly = DiscoveryFilterHelper.apply(
        businesses: businesses,
        filter: const DiscoveryFilterState(availableTodayOnly: true),
        favoriteIds: {firstId},
        nextSlotsByBusiness: nextSlots,
        minPriceByBusiness: minPrices,
      );
      expect(todayOnly.map((b) => b.id), [secondId]);

      // Saved Only filter isolates firstId
      final savedOnly = DiscoveryFilterHelper.apply(
        businesses: businesses,
        filter: const DiscoveryFilterState(favoritesOnly: true),
        favoriteIds: {firstId},
        nextSlotsByBusiness: nextSlots,
        minPriceByBusiness: minPrices,
      );
      expect(savedOnly.map((b) => b.id), [firstId]);

      // Soonest Available sort puts secondId first
      final soonest = DiscoveryFilterHelper.apply(
        businesses: businesses,
        filter: const DiscoveryFilterState(
          sortBy: DiscoverySortOption.soonestAvailable,
        ),
        favoriteIds: {firstId},
        nextSlotsByBusiness: nextSlots,
        minPriceByBusiness: minPrices,
      );
      expect(soonest.first.id, secondId);

      // Lowest Price sort puts businesses[0] ($50) first
      final cheapest = DiscoveryFilterHelper.apply(
        businesses: businesses,
        filter: const DiscoveryFilterState(
          sortBy: DiscoverySortOption.lowestPrice,
        ),
        favoriteIds: {firstId},
        nextSlotsByBusiness: nextSlots,
        minPriceByBusiness: minPrices,
      );
      expect(cheapest.first.id, businesses.first.id);

      // Home Service filter returns only businesses supporting home service
      final homeOnly = DiscoveryFilterHelper.apply(
        businesses: businesses,
        filter: const DiscoveryFilterState(homeServiceOnly: true),
        favoriteIds: const {},
        nextSlotsByBusiness: nextSlots,
        minPriceByBusiness: minPrices,
      );
      expect(homeOnly.every((b) => b.supportsHomeService), isTrue);
    });
  });

  group('BookAgainHelper & BookingWizardNotifier.prefillFromPastBooking', () {
    test('resolves multi-service past booking to Step 1 and falls back to Step 0 if archived', () {
      final biz = DemoData.freshBusinesses.first;
      final services = DemoData.freshServices
          .where((s) => s.businessId == biz.id)
          .take(2)
          .toList();
      final staff = DemoData.freshStaff
          .where((s) => s.businessId == biz.id)
          .toList();

      final pastBooking = Booking(
        id: 'bk-past-1',
        businessId: biz.id,
        clientId: DemoData.clientUserId,
        serviceId: services.first.id,
        serviceName: services.first.name,
        staffId: staff.first.id,
        staffName: staff.first.name,
        bookingModel: 'slot_based',
        status: 'completed',
        totalPrice: services.fold(0.0, (s, e) => s + e.price),
        items: [
          for (int i = 0; i < services.length; i++)
            BookingItem.fromService(
              id: 'bi-$i',
              bookingId: 'bk-past-1',
              service: services[i],
              sortOrder: i,
            ),
        ],
        createdAt: DateTime.now().subtract(const Duration(days: 14)),
      );

      final resolved = BookAgainHelper.resolve(
        pastBooking: pastBooking,
        activeServices: services,
        activeStaff: staff,
      );
      expect(resolved.targetStep, 1);
      expect(resolved.matchedServices.length, 2);
      expect(resolved.matchedStaff?.id, staff.first.id);
      expect(resolved.notice, isNull);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final wizard = container.read(bookingWizardProvider(biz).notifier);
      wizard.prefillFromPastBooking(resolved);
      final wizardState = container.read(bookingWizardProvider(biz));
      expect(wizardState.currentStep, 1);
      expect(wizardState.selectedServices.length, 2);
      expect(wizardState.selectedStaff?.id, staff.first.id);

      // Archived services -> fallback to Step 0 with notice
      final archivedResolved = BookAgainHelper.resolve(
        pastBooking: pastBooking,
        activeServices: const [],
        activeStaff: staff,
      );
      expect(archivedResolved.targetStep, 0);
      expect(archivedResolved.matchedServices, isEmpty);
      expect(archivedResolved.notice, isNotNull);
    });
  });
}
