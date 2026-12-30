// Gene - Dec, 25, 2026: TDD tests for Milestone A domain helpers, SlotCalculator blockouts, PromoService, WaitlistService, and recurring series
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/features/booking_engine/domain/recurring_schedule_helper.dart';
import 'package:bookit/features/booking_engine/domain/slot_calculator.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/promo_code.dart';
import 'package:bookit/models/recurring_series.dart';
import 'package:bookit/models/staff_blockout.dart';
import 'package:bookit/services/blockout_service.dart';
import 'package:bookit/services/booking_service.dart';
import 'package:bookit/services/promo_service.dart';
import 'package:bookit/services/supabase_service.dart';
import 'package:bookit/services/waitlist_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    SupabaseService.resetToDefaultData();
  });

  group('SlotCalculator staff and clinic blockouts', () {
    final business = DemoData.freshBusinesses.first;
    // Monday date in future
    final monday = DateTime(2027, 1, 4);

    test('suppresses overlapping slots for staff partial-day PTO blockout', () {
      final pto = StaffBlockout(
        id: 'blk-pto-1',
        businessId: business.id,
        staffId: 'st-1',
        title: 'Doctor Leave',
        blockoutType: 'pto',
        startTime: DateTime(2027, 1, 4, 10, 0),
        endTime: DateTime(2027, 1, 4, 12, 0),
      );

      final slots = SlotCalculator.calculateAvailableSlots(
        business: business,
        date: monday,
        existingBookings: const [],
        customDurationMinutes: 30,
        filterStaffId: 'st-1',
        blockouts: [pto],
      );

      final slot930 = slots.firstWhere(
        (s) => s.startTime.hour == 9 && s.startTime.minute == 30,
      );
      final slot1000 = slots.firstWhere(
        (s) => s.startTime.hour == 10 && s.startTime.minute == 0,
      );
      final slot1130 = slots.firstWhere(
        (s) => s.startTime.hour == 11 && s.startTime.minute == 30,
      );
      final slot1200 = slots.firstWhere(
        (s) => s.startTime.hour == 12 && s.startTime.minute == 0,
      );

      expect(slot930.isAvailable, isTrue);
      expect(slot1000.isAvailable, isFalse);
      expect(slot1130.isAvailable, isFalse);
      expect(slot1200.isAvailable, isTrue);
    });

    test('suppresses all slots during clinic-wide holiday blockout', () {
      final holiday = StaffBlockout(
        id: 'blk-hol-1',
        businessId: business.id,
        staffId: null,
        title: 'Clinic Holiday',
        blockoutType: 'holiday',
        startTime: DateTime(2027, 1, 4, 0, 0),
        endTime: DateTime(2027, 1, 5, 0, 0),
        isAllDay: true,
      );

      final slots = SlotCalculator.calculateAvailableSlots(
        business: business,
        date: monday,
        existingBookings: const [],
        customDurationMinutes: 30,
        blockouts: [holiday],
      );

      expect(slots, isNotEmpty);
      expect(slots.every((s) => !s.isAvailable), isTrue);
    });

    test(
      'reduces Any Available Staff capacity when a practitioner is blocked',
      () {
        final staffPto = StaffBlockout(
          id: 'blk-pto-2',
          businessId: business.id,
          staffId: 'st-1',
          title: 'PTO',
          blockoutType: 'pto',
          startTime: DateTime(2027, 1, 4, 10, 0),
          endTime: DateTime(2027, 1, 4, 11, 0),
        );
        final existingBooking = Booking(
          id: 'bk-cap-1',
          businessId: business.id,
          clientId: DemoData.clientUserId,
          staffId: 'st-2',
          bookingModel: 'slot_based',
          startTime: DateTime(2027, 1, 4, 10, 0),
          endTime: DateTime(2027, 1, 4, 10, 30),
          status: 'confirmed',
          totalPrice: 100,
          createdAt: DateTime(2026, 12, 25),
        );

        // 2 active staff: st-1 is on PTO at 10:00, st-2 is booked at 10:00 -> capacity 0 -> unavailable
        final slots = SlotCalculator.calculateAvailableSlots(
          business: business,
          date: monday,
          existingBookings: [existingBooking],
          customDurationMinutes: 30,
          blockouts: [staffPto],
          activeStaffCount: 2,
        );
        final slot1000 = slots.firstWhere(
          (s) => s.startTime.hour == 10 && s.startTime.minute == 0,
        );
        expect(slot1000.isAvailable, isFalse);
      },
    );
  });

  group('PromoService validation and redemption limits', () {
    test(
      'validates seeded codes, caps percentage, rejects expired and min spend',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final bizId = DemoData.freshBusinesses.first.id;
        final promoNotifier = container.read(promoCodesProvider.notifier);

        /*
        final validPct = await promoNotifier.validatePromoCode(
          businessId: bizId,
          code: 'welcome15',
          subtotal: 400.0,
          clientId: DemoData.clientUserId,
        );
        expect(validPct.valid, isTrue);
        // 15% of 400 = 60, capped at maxDiscount 40
        expect(validPct.discountAmount, 40.0);
        expect(validPct.finalTotal, 360.0);
        */
        // Gene - Dec, 30, 2026: match PH Peso WELCOME15 cap (15% of 4000 = 600, capped at 500)
        final validPct = await promoNotifier.validatePromoCode(
          businessId: bizId,
          code: 'welcome15',
          subtotal: 4000.0,
          clientId: DemoData.clientUserId,
        );
        expect(validPct.valid, isTrue);
        expect(validPct.discountAmount, 500.0);
        expect(validPct.finalTotal, 3500.0);

        final minSpendFail = await promoNotifier.validatePromoCode(
          businessId: bizId,
          code: 'CLINIC25',
          subtotal: 50.0,
          clientId: DemoData.clientUserId,
        );
        expect(minSpendFail.valid, isFalse);
        expect(minSpendFail.errorCode, 'min_spend');

        final expiredFail = await promoNotifier.validatePromoCode(
          businessId: bizId,
          code: 'EXPIRED10',
          subtotal: 200.0,
          clientId: DemoData.clientUserId,
        );
        expect(expiredFail.valid, isFalse);
        expect(expiredFail.errorCode, 'expired');

        final freePromo = await promoNotifier.validatePromoCode(
          businessId: bizId,
          code: 'VIPFREE',
          subtotal: 120.0,
          clientId: DemoData.clientUserId,
        );
        expect(freePromo.valid, isTrue);
        expect(freePromo.finalTotal, 0.0);
      },
    );

    test(
      'enforces per-client redemption limit after redeemPromoCode',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final bizId = DemoData.freshBusinesses.first.id;
        final notifier = container.read(promoCodesProvider.notifier);

        final created = await notifier.createPromoCode(
          PromoCode(
            id: 'promo-once-1',
            businessId: bizId,
            code: 'ONCE20',
            discountType: 'fixed',
            discountValue: 20.0,
            maxUses: 5,
            maxUsesPerClient: 1,
          ),
        );
        expect(created.normalizedCode, 'ONCE20');

        final redeemed = await notifier.redeemPromoCode(
          businessId: bizId,
          bookingId: 'bk-promo-test-1',
          clientId: DemoData.clientUserId,
          code: 'ONCE20',
          subtotal: 100.0,
        );
        expect(redeemed.valid, isTrue);
        expect(redeemed.discountAmount, 20.0);

        final secondTry = await notifier.validatePromoCode(
          businessId: bizId,
          code: 'ONCE20',
          subtotal: 100.0,
          clientId: DemoData.clientUserId,
        );
        expect(secondTry.valid, isFalse);
        expect(secondTry.errorCode, 'client_limit_reached');
      },
    );
  });

  group('WaitlistService 30-min priority offer and cascade', () {
    test(
      'offers #1 on cancel, cascades to #2 on decline, and claims active offer',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final bizId = DemoData.freshBusinesses.first.id;
        final srvId = DemoData.freshServices.first.id;
        final wlNotifier = container.read(waitlistProvider.notifier);
        final targetDate = DateTime.now().add(const Duration(days: 6));
        final slotStart = DateTime(
          targetDate.year,
          targetDate.month,
          targetDate.day,
          10,
          0,
        );
        final slotEnd = slotStart.add(const Duration(minutes: 45));

        final first = await wlNotifier.joinWaitlist(
          businessId: bizId,
          clientId: 'client-queue-1',
          clientName: 'Alice First',
          serviceId: srvId,
          serviceName: 'Dental Checkup',
          preferredDate: targetDate,
          preferredWindow: 'morning',
        );
        final second = await wlNotifier.joinWaitlist(
          businessId: bizId,
          clientId: 'client-queue-2',
          clientName: 'Bob Second',
          serviceId: srvId,
          serviceName: 'Dental Checkup',
          preferredDate: targetDate,
          preferredWindow: 'any',
        );

        final offeredId = await wlNotifier.offerNextForSlot(
          businessId: bizId,
          slotStart: slotStart,
          slotEnd: slotEnd,
        );
        expect(offeredId, first.id);

        final firstState = container
            .read(waitlistProvider)
            .firstWhere((e) => e.id == first.id);
        expect(firstState.status, 'offered');
        expect(firstState.isOfferActive, isTrue);

        // Decline #1 -> immediately cascades to #2
        final nextId = await wlNotifier.declineOffer(first.id);
        expect(nextId, second.id);

        final secondState = container
            .read(waitlistProvider)
            .firstWhere((e) => e.id == second.id);
        expect(secondState.status, 'offered');

        // #2 claims the offer
        await wlNotifier.claimOffer(second.id, bookingId: 'bk-claimed-2');
        final claimedState = container
            .read(waitlistProvider)
            .firstWhere((e) => e.id == second.id);
        expect(claimedState.status, 'claimed');
        expect(claimedState.claimedBookingId, 'bk-claimed-2');
      },
    );
  });

  group('RecurringScheduleHelper and series cancellation', () {
    test('previews weekly occurrences and flags conflicts against bookings and blockouts', () {
      final business = DemoData.freshBusinesses.first;
      final firstStart = DateTime(2027, 1, 4, 10, 0);
      final secondWeekConflict = Booking(
        id: 'bk-rec-conflict',
        businessId: business.id,
        clientId: DemoData.clientUserId,
        staffId: 'st-1',
        bookingModel: 'slot_based',
        startTime: DateTime(2027, 1, 11, 10, 0),
        endTime: DateTime(2027, 1, 11, 10, 30),
        status: 'confirmed',
        totalPrice: 100,
        createdAt: DateTime(2026, 12, 25),
      );

      final previews = RecurringScheduleHelper.previewOccurrences(
        business: business,
        firstStart: firstStart,
        durationMinutes: 30,
        frequency: RecurringFrequency.weekly,
        occurrenceCount: 4,
        existingBookings: [secondWeekConflict],
        filterStaffId: 'st-1',
        blockouts: const [],
      );

      expect(previews.length, 4);
      expect(previews[0].isAvailable, isTrue);
      expect(previews[1].isAvailable, isFalse);
      expect(previews[2].isAvailable, isTrue);
      expect(previews[3].isAvailable, isTrue);
    });

    test(
      'cancels only target visit vs this-and-future visits in recurring series',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final bookingsNotifier = container.read(bookingsProvider.notifier);
        const seriesId = 'ser-test-cancel-1';
        final base = DateTime.now().add(const Duration(days: 5));

        for (int i = 1; i <= 3; i++) {
          final start = DateTime(
            base.year,
            base.month,
            base.day,
            10,
            0,
          ).add(Duration(days: (i - 1) * 7));
          await bookingsNotifier.createBooking(
            Booking(
              id: 'bk-ser-$i',
              businessId: DemoData.freshBusinesses.first.id,
              clientId: DemoData.clientUserId,
              serviceId: DemoData.freshServices.first.id,
              bookingModel: 'slot_based',
              startTime: start,
              endTime: start.add(const Duration(minutes: 30)),
              status: 'confirmed',
              totalPrice: 80,
              createdAt: DateTime.now(),
              seriesId: seriesId,
              seriesIndex: i,
              seriesTotalCount: 3,
              seriesFrequency: 'weekly',
            ),
          );
        }

        // Cancel from visit 2 onward -> visit 1 stays confirmed, visits 2 and 3 become cancelled
        final count = await bookingsNotifier.cancelRecurringSeries(
          seriesId: seriesId,
          fromIndex: 2,
          reason: 'Schedule changed',
        );
        expect(count, 2);

        final all = container.read(bookingsProvider);
        expect(all.firstWhere((b) => b.id == 'bk-ser-1').status, 'confirmed');
        expect(all.firstWhere((b) => b.id == 'bk-ser-2').status, 'cancelled');
        expect(all.firstWhere((b) => b.id == 'bk-ser-3').status, 'cancelled');
      },
    );
  });

  group('BlockoutService CRUD and DemoData reset', () {
    test('creates and deletes blockouts and resets with SupabaseService.resetToDefaultData', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(blockoutsProvider.notifier);
      final initialCount = container.read(blockoutsProvider).length;
      expect(initialCount, greaterThanOrEqualTo(2));

      final created = await notifier.addBlockout(
        StaffBlockout(
          id: 'blk-custom-1',
          businessId: DemoData.freshBusinesses.first.id,
          staffId: 'st-1',
          title: 'Equipment Calibration',
          blockoutType: 'maintenance',
          startTime: DateTime.now().add(const Duration(days: 3, hours: 1)),
          endTime: DateTime.now().add(const Duration(days: 3, hours: 3)),
        ),
      );
      expect(
        container.read(blockoutsProvider).any((b) => b.id == created.id),
        isTrue,
      );

      await notifier.removeBlockout(created.id);
      expect(
        container.read(blockoutsProvider).any((b) => b.id == created.id),
        isFalse,
      );
    });
  });
}
