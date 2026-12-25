// Gene - Dec, 25, 2026: TDD tests for Milestone B models, ChatService, DispatchTrackingService (en-route privacy), AuditLogService, StaffEarningsHelper, and timeline reassignment
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/features/admin/domain/staff_earnings_helper.dart';
import 'package:bookit/models/audit_log_entry.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/booking_message.dart';
import 'package:bookit/models/business_staff.dart';
import 'package:bookit/models/dispatch_location.dart';
import 'package:bookit/models/staff_blockout.dart';
import 'package:bookit/services/audit_log_service.dart';
import 'package:bookit/services/blockout_service.dart';
import 'package:bookit/services/booking_service.dart';
import 'package:bookit/services/chat_service.dart';
import 'package:bookit/services/dispatch_tracking_service.dart';
import 'package:bookit/services/supabase_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    SupabaseService.resetToDefaultData();
  });

  group('Milestone B models serialization', () {
    test(
      'BookingMessage, DispatchLocation, and AuditLogEntry round-trip JSON',
      () {
        final msg = BookingMessage(
          id: 'msg-1',
          bookingId: 'bk-1',
          businessId: 'biz-1',
          senderId: 'user-1',
          senderRole: 'client',
          senderName: 'Michael Chen',
          body: 'Running 5 minutes late',
          messageType: 'quick_reply',
          createdAt: DateTime(2026, 12, 25, 10, 0),
        );
        final parsedMsg = BookingMessage.fromJson(msg.toJson());
        expect(parsedMsg.body, 'Running 5 minutes late');
        expect(parsedMsg.isUnread, isTrue);

        final loc = DispatchLocation(
          bookingId: 'bk-hs-1',
          businessId: 'biz-hs-1',
          staffId: 'st-hs-1',
          latitude: 14.5547,
          longitude: 121.0244,
          etaMinutes: 12,
          distanceKm: 3.4,
          isActive: true,
          updatedAt: DateTime(2026, 12, 25, 10, 5),
        );
        final parsedLoc = DispatchLocation.fromJson(loc.toJson());
        expect(parsedLoc.etaMinutes, 12);
        expect(parsedLoc.hasCoordinates, isTrue);

        final audit = AuditLogEntry(
          id: 'aud-1',
          businessId: 'biz-1',
          actorId: 'admin-1',
          actorName: 'Dr. Alexander Vance',
          actorRole: 'business_owner',
          action: 'booking_reassigned',
          entityType: 'booking',
          entityId: 'bk-1',
          summary: 'Moved to Dr. Sophia Martinez',
          createdAt: DateTime(2026, 12, 25, 10, 10),
        );
        final parsedAudit = AuditLogEntry.fromJson(audit.toJson());
        expect(parsedAudit.action, 'booking_reassigned');
        expect(parsedAudit.category, 'schedule');
      },
    );
  });

  group('ChatService two-way messaging and unread tracking', () {
    test(
      'sends messages, tracks unread counts, and marks messages read',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final chat = container.read(chatProvider.notifier);
        final initial = container.read(bookingMessagesProvider('bk-demo-1'));
        expect(initial, isNotEmpty);

        await chat.sendMessage(
          bookingId: 'bk-demo-1',
          businessId: DemoData.freshBusinesses.first.id,
          senderId: DemoData.clientUserId,
          senderRole: 'client',
          senderName: 'Michael Chen',
          body: 'Just parked outside the lobby.',
          messageType: 'quick_reply',
        );

        final updated = container.read(bookingMessagesProvider('bk-demo-1'));
        expect(updated.last.body, 'Just parked outside the lobby.');

        // Unread count for admin excludes admin's own messages
        expect(
          chat.unreadCountForBooking(
            'bk-demo-1',
            viewerId: DemoData.adminOwnerId,
          ),
          greaterThanOrEqualTo(1),
        );

        await chat.markAllRead('bk-demo-1', viewerId: DemoData.adminOwnerId);
        expect(
          chat.unreadCountForBooking(
            'bk-demo-1',
            viewerId: DemoData.adminOwnerId,
          ),
          0,
        );
      },
    );
  });

  group('DispatchTrackingService en-route privacy window', () {
    test('rejects GPS publish outside en_route, steps demo ETA closer, and clears on arrival', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final tracking = container.read(dispatchTrackingProvider.notifier);
      final confirmedBooking = DemoData.freshBookings.first.copyWith(
        status: 'confirmed',
      );

      expect(
        () => tracking.publishLocation(
          booking: confirmedBooking,
          latitude: 14.5547,
          longitude: 121.0244,
        ),
        throwsStateError,
      );

      final enRouteBooking = Booking(
        id: 'bk-enroute-test',
        businessId: DemoData.freshBusinesses.first.id,
        clientId: DemoData.clientUserId,
        staffId: DemoData.freshStaff.first.id,
        bookingModel: 'slot_based',
        status: 'en_route',
        totalPrice: 1200,
        fulfillmentType: 'home_service',
        serviceAddress: const {
          'latitude': 14.5649,
          'longitude': 121.0365,
          'city': 'Makati',
        },
        createdAt: DateTime.now(),
      );

      final firstPing = await tracking.publishLocation(
        booking: enRouteBooking,
        latitude: 14.5400,
        longitude: 121.0100,
      );
      expect(firstPing.isActive, isTrue);
      expect(firstPing.distanceKm, greaterThan(0));

      final stepped = await tracking.stepDemoLocation(enRouteBooking);
      expect(stepped, isNotNull);
      expect(stepped!.distanceKm, lessThan(firstPing.distanceKm));

      // Privacy-first: leaving en_route clears live coordinates immediately
      await tracking.clearLocationForBooking(enRouteBooking.id);
      final afterClear = container.read(
        bookingDispatchLocationProvider(enRouteBooking.id),
      );
      expect(afterClear, isNull);
    });
  });

  group('StaffEarningsHelper commission and tip calculations', () {
    test(
      'calculates completed commission, tips, and ignores cancelled bookings',
      () {
        const staff = BusinessStaff(
          id: 'st-earn-1',
          businessId: 'biz-1',
          name: 'Dr. Sophia Martinez',
          commissionRate: 40.0,
        );
        final now = DateTime.now();
        final bookings = [
          Booking(
            id: 'bk-e-1',
            businessId: 'biz-1',
            clientId: 'c-1',
            staffId: 'st-earn-1',
            bookingModel: 'slot_based',
            startTime: now,
            endTime: now.add(const Duration(minutes: 45)),
            status: 'completed',
            totalPrice: 200.0,
            tipAmount: 25.0,
            createdAt: now,
          ),
          Booking(
            id: 'bk-e-2',
            businessId: 'biz-1',
            clientId: 'c-2',
            staffId: 'st-earn-1',
            bookingModel: 'slot_based',
            startTime: now.add(const Duration(hours: 2)),
            endTime: now.add(const Duration(hours: 3)),
            status: 'confirmed',
            totalPrice: 100.0,
            createdAt: now,
          ),
          Booking(
            id: 'bk-e-3',
            businessId: 'biz-1',
            clientId: 'c-3',
            staffId: 'st-earn-1',
            bookingModel: 'slot_based',
            startTime: now,
            endTime: now.add(const Duration(minutes: 30)),
            status: 'cancelled',
            totalPrice: 500.0,
            tipAmount: 50.0,
            createdAt: now,
          ),
        ];

        final summary = StaffEarningsHelper.summarize(
          staff: staff,
          bookings: bookings,
        );
        expect(summary.completedCount, 1);
        expect(summary.upcomingCount, 1);
        expect(summary.completedRevenue, 200.0);
        expect(summary.earnedCommission, 80.0); // 40% of 200
        expect(summary.tipsTotal, 25.0);
        expect(summary.totalPayout, 105.0); // 80 + 25
        expect(summary.projectedCommission, 40.0); // 40% of 100 upcoming
      },
    );
  });

  group('BookingNotifier.reassignBookingSlot and AuditLogService', () {
    test('rejects blockout or booking overlap and records audit log on success', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final bizId = DemoData.freshBusinesses.first.id;
      final staff1 = DemoData.freshStaff[0];
      final staff2 = DemoData.freshStaff[1];
      final day = DateTime(2027, 2, 1);

      final bookingsNotifier = container.read(bookingsProvider.notifier);
      final targetBooking = await bookingsNotifier.createBooking(
        Booking(
          id: 'bk-reassign-1',
          businessId: bizId,
          clientId: DemoData.clientUserId,
          staffId: staff1.id,
          staffName: staff1.name,
          bookingModel: 'slot_based',
          startTime: DateTime(day.year, day.month, day.day, 10, 0),
          endTime: DateTime(day.year, day.month, day.day, 10, 45),
          status: 'confirmed',
          totalPrice: 120,
          createdAt: DateTime.now(),
        ),
      );

      await container
          .read(blockoutsProvider.notifier)
          .addBlockout(
            StaffBlockout(
              id: 'blk-reassign-pto',
              businessId: bizId,
              staffId: staff2.id,
              title: 'Afternoon PTO',
              blockoutType: 'pto',
              startTime: DateTime(day.year, day.month, day.day, 13, 0),
              endTime: DateTime(day.year, day.month, day.day, 17, 0),
            ),
          );

      // Reassign into staff2's PTO -> rejected
      await expectLater(
        () => bookingsNotifier.reassignBookingSlot(
          bookingId: targetBooking.id,
          newStaffId: staff2.id,
          newStaffName: staff2.name,
          newStartTime: DateTime(day.year, day.month, day.day, 14, 0),
          newEndTime: DateTime(day.year, day.month, day.day, 14, 45),
        ),
        throwsStateError,
      );

      // Reassign to open morning slot on staff2 -> succeeds + records audit log
      final updated = await bookingsNotifier.reassignBookingSlot(
        bookingId: targetBooking.id,
        newStaffId: staff2.id,
        newStaffName: staff2.name,
        newStartTime: DateTime(day.year, day.month, day.day, 11, 0),
        newEndTime: DateTime(day.year, day.month, day.day, 11, 45),
      );
      expect(updated.staffId, staff2.id);
      expect(updated.startTime?.hour, 11);

      final logs = container.read(businessAuditLogsProvider(bizId));
      expect(logs.any((l) => l.action == 'booking_reassigned'), isTrue);
    });
  });
}
