// Gene - Dec, 25, 2026: unit tests for Milestone A models and Booking extensions
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/booking_item.dart';
import 'package:bookit/models/promo_code.dart';
import 'package:bookit/models/recurring_series.dart';
import 'package:bookit/models/staff_blockout.dart';
import 'package:bookit/models/waitlist_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BookingItem model', () {
    test('serializes and deserializes with snapshot fields', () {
      const item = BookingItem(
        id: 'item-1',
        bookingId: 'bk-1',
        serviceId: 'srv-1',
        serviceNameSnapshot: 'Teeth Whitening Add-On',
        durationMinutes: 45,
        unitPrice: 120.0,
        sortOrder: 1,
      );

      final parsed = BookingItem.fromJson(item.toJson());
      expect(parsed.id, 'item-1');
      expect(parsed.bookingId, 'bk-1');
      expect(parsed.serviceId, 'srv-1');
      expect(parsed.serviceNameSnapshot, 'Teeth Whitening Add-On');
      expect(parsed.durationMinutes, 45);
      expect(parsed.unitPrice, 120.0);
      expect(parsed.sortOrder, 1);
    });
  });

  group('StaffBlockout model', () {
    test(
      'detects overlapping ranges and clinic-wide vs staff-scoped rules',
      () {
        final blockout = StaffBlockout(
          id: 'blk-1',
          businessId: 'biz-1',
          staffId: 'st-1',
          title: 'Afternoon PTO',
          blockoutType: 'pto',
          startTime: DateTime(2026, 12, 28, 13, 0),
          endTime: DateTime(2026, 12, 28, 17, 0),
          isAllDay: false,
        );

        expect(blockout.isClinicWide, isFalse);
        expect(
          blockout.overlapsRange(
            DateTime(2026, 12, 28, 12, 30),
            DateTime(2026, 12, 28, 13, 30),
          ),
          isTrue,
        );
        expect(
          blockout.overlapsRange(
            DateTime(2026, 12, 28, 11, 0),
            DateTime(2026, 12, 28, 13, 0),
          ),
          isFalse,
        );
        expect(blockout.appliesTo(staffId: 'st-1'), isTrue);
        expect(blockout.appliesTo(staffId: 'st-2'), isFalse);

        final clinicHoliday = blockout.copyWith(
          clearStaffId: true,
          blockoutType: 'holiday',
          isAllDay: true,
        );
        expect(clinicHoliday.isClinicWide, isTrue);
        expect(clinicHoliday.appliesTo(staffId: 'st-2'), isTrue);
        expect(clinicHoliday.appliesTo(staffId: null), isTrue);
      },
    );
  });

  group('WaitlistEntry model', () {
    test(
      'computes active 30-min offer window and matches preferred time window',
      () {
        final now = DateTime.now();
        final offered = WaitlistEntry(
          id: 'wl-1',
          businessId: 'biz-1',
          clientId: 'client-1',
          serviceId: 'srv-1',
          preferredDate: DateTime(2026, 12, 29),
          preferredWindow: 'morning',
          status: 'offered',
          offeredSlotStart: DateTime(2026, 12, 29, 10, 0),
          offeredSlotEnd: DateTime(2026, 12, 29, 10, 30),
          offerExpiresAt: now.add(const Duration(minutes: 25)),
          createdAt: now.subtract(const Duration(hours: 2)),
        );

        expect(offered.isOfferActive, isTrue);
        expect(
          offered.remainingOfferDuration.inMinutes,
          greaterThanOrEqualTo(24),
        );
        expect(offered.matchesSlotTime(DateTime(2026, 12, 29, 10, 0)), isTrue);
        expect(offered.matchesSlotTime(DateTime(2026, 12, 29, 15, 0)), isFalse);

        final expired = offered.copyWith(
          offerExpiresAt: now.subtract(const Duration(minutes: 1)),
        );
        expect(expired.isOfferActive, isFalse);
        expect(expired.remainingOfferDuration, Duration.zero);
      },
    );
  });

  group('PromoCode model', () {
    test('calculates percentage with max cap and fixed discounts clamped to subtotal', () {
      final pctPromo = PromoCode(
        id: 'promo-1',
        businessId: 'biz-1',
        code: 'WELCOME15',
        discountType: 'percentage',
        discountValue: 15,
        minSpend: 50,
        maxDiscount: 40,
        isActive: true,
      );
      expect(pctPromo.calculateDiscount(100), 15.0);
      expect(pctPromo.calculateDiscount(500), 40.0);

      final fixedPromo = PromoCode(
        id: 'promo-2',
        businessId: 'biz-1',
        code: 'BIG50',
        discountType: 'fixed',
        discountValue: 50,
        isActive: true,
      );
      expect(fixedPromo.calculateDiscount(30), 30.0);
      expect(fixedPromo.calculateDiscount(80), 50.0);
    });
  });

  group('RecurringSeries and Booking Milestone A extensions', () {
    test(
      'parses RecurringSeries and Booking items, promo, and series metadata',
      () {
        final series = RecurringSeries(
          id: 'ser-1',
          businessId: 'biz-1',
          clientId: 'client-1',
          frequency: RecurringFrequency.biweekly,
          occurrenceCount: 4,
          status: 'active',
          createdAt: DateTime(2026, 12, 25),
        );
        final parsedSeries = RecurringSeries.fromJson(series.toJson());
        expect(parsedSeries.frequency, RecurringFrequency.biweekly);
        expect(parsedSeries.occurrenceCount, 4);

        final booking = Booking.fromJson({
          'id': 'bk-ma-1',
          'business_id': 'biz-1',
          'client_id': 'client-1',
          'service_id': 'srv-1',
          'booking_model': 'slot_based',
          'status': 'confirmed',
          'subtotal_amount': 200.0,
          'discount_amount': 30.0,
          'total_price': 170.0,
          'promo_code_id': 'promo-1',
          'promo_code_snapshot': 'WELCOME15',
          'series_id': 'ser-1',
          'series_index': 2,
          'recurring_series': {'frequency': 'weekly', 'occurrence_count': 4},
          'booking_items': [
            {
              'id': 'bi-1',
              'booking_id': 'bk-ma-1',
              'service_id': 'srv-1',
              'service_name_snapshot': 'Dental Checkup',
              'duration_minutes': 30,
              'unit_price': 80.0,
              'sort_order': 0,
            },
            {
              'id': 'bi-2',
              'booking_id': 'bk-ma-1',
              'service_id': 'srv-2',
              'service_name_snapshot': 'Whitening Boost',
              'duration_minutes': 45,
              'unit_price': 120.0,
              'sort_order': 1,
            },
          ],
          'created_at': '2026-12-25T10:00:00Z',
        });

        expect(booking.items.length, 2);
        expect(booking.totalDurationMinutes, 75);
        expect(booking.hasAddOnServices, isTrue);
        expect(booking.displayServiceSummary, 'Dental Checkup + 1 add-on');
        expect(booking.subtotalAmount, 200.0);
        expect(booking.discountAmount, 30.0);
        expect(booking.promoCodeSnapshot, 'WELCOME15');
        expect(booking.isRecurring, isTrue);
        expect(booking.seriesIndex, 2);
        expect(booking.seriesTotalCount, 4);
        expect(booking.seriesFrequency, 'weekly');
        expect(booking.formattedSeriesLabel, 'Visit 2 of 4 · Weekly');
      },
    );
  });
}
