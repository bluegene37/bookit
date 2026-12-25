// Gene - Dec, 25, 2026: TDD widget tests for StaffResourceTimeline, BookingChatSheet, and LiveDispatchTrackerCard
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/features/admin/presentation/widgets/staff_resource_timeline.dart';
import 'package:bookit/features/booking_engine/presentation/widgets/booking_chat_sheet.dart';
import 'package:bookit/features/client_bookings/presentation/widgets/live_dispatch_tracker_card.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/dispatch_location.dart';
import 'package:bookit/models/staff_blockout.dart';
import 'package:bookit/services/chat_service.dart';
import 'package:bookit/services/supabase_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    SupabaseService.resetToDefaultData();
  });

  group('StaffResourceTimeline', () {
    testWidgets(
      'renders practitioner columns, PTO overlay, booking block, and fires empty-cell tap',
      (tester) async {
        final business = DemoData.freshBusinesses.first;
        final staff = DemoData.freshStaff
            .where((s) => s.businessId == business.id)
            .take(2)
            .toList();
        final day = DateTime(2027, 2, 1);
        final booking = Booking(
          id: 'bk-tl-1',
          businessId: business.id,
          clientId: DemoData.clientUserId,
          clientName: 'Michael Chen',
          serviceName: 'Dental Checkup',
          staffId: staff[0].id,
          staffName: staff[0].name,
          bookingModel: 'slot_based',
          startTime: DateTime(day.year, day.month, day.day, 10, 0),
          endTime: DateTime(day.year, day.month, day.day, 11, 0),
          status: 'confirmed',
          totalPrice: 120,
          createdAt: DateTime.now(),
        );
        final pto = StaffBlockout(
          id: 'blk-tl-1',
          businessId: business.id,
          staffId: staff[1].id,
          title: 'Doctor PTO',
          blockoutType: 'pto',
          startTime: DateTime(day.year, day.month, day.day, 10, 0),
          endTime: DateTime(day.year, day.month, day.day, 12, 0),
        );

        String? tappedStaffId;
        DateTime? tappedTime;
        Booking? tappedBooking;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: StaffResourceTimeline(
                  business: business,
                  selectedDay: day,
                  staffList: staff,
                  bookings: [booking],
                  blockouts: [pto],
                  onEmptySlotTap: (st, time) {
                    tappedStaffId = st?.id;
                    tappedTime = time;
                  },
                  onBookingTap: (b) => tappedBooking = b,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Dr. Alexander Vance'), findsOneWidget);
        expect(find.textContaining('Dr. Sophia Martinez'), findsOneWidget);
        expect(find.textContaining('Michael Chen'), findsOneWidget);
        expect(find.textContaining('Doctor PTO'), findsOneWidget);

        await tester.tap(find.textContaining('Michael Chen'));
        await tester.pump();
        expect(tappedBooking?.id, 'bk-tl-1');

        // Tap empty 9:00 slot on staff[0]
        await tester.tap(find.byKey(Key('timeline_empty_${staff[0].id}_9')));
        await tester.pump();
        expect(tappedStaffId, staff[0].id);
        expect(tappedTime?.hour, 9);
      },
    );
  });

  group('BookingChatSheet', () {
    testWidgets(
      'renders conversation, sends quick reply, and sends typed message',
      (tester) async {
        final booking = DemoData.freshBookings.first;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(body: BookingChatSheet(booking: booking)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Looking forward to seeing you'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('booking_chat_input')),
          'See you in 10 minutes!',
        );
        await tester.tap(find.byKey(const Key('booking_chat_send_btn')));
        await tester.pumpAndSettle();

        expect(find.text('See you in 10 minutes!'), findsOneWidget);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(BookingChatSheet)),
        );
        expect(
          container
              .read(bookingMessagesProvider(booking.id))
              .any((m) => m.body == 'See you in 10 minutes!'),
          isTrue,
        );
      },
    );
  });

  group('LiveDispatchTrackerCard', () {
    testWidgets(
      'shows live ETA and distance when en_route, and hides when arrived',
      (tester) async {
        final enRouteBooking = Booking(
          id: 'bk-map-1',
          businessId: DemoData.freshBusinesses.first.id,
          clientId: DemoData.clientUserId,
          staffName: 'Carlo Reyes',
          bookingModel: 'slot_based',
          status: 'en_route',
          totalPrice: 950,
          fulfillmentType: 'home_service',
          serviceAddress: const {
            'latitude': 14.5649,
            'longitude': 121.0365,
            'city': 'Makati',
          },
          createdAt: DateTime.now(),
        );
        final location = DispatchLocation(
          bookingId: 'bk-map-1',
          businessId: enRouteBooking.businessId,
          latitude: 14.5500,
          longitude: 121.0220,
          etaMinutes: 9,
          distanceKm: 2.3,
          isActive: true,
          updatedAt: DateTime.now(),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: LiveDispatchTrackerCard(
                  booking: enRouteBooking,
                  location: location,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.textContaining('Live Provider ETA'), findsOneWidget);
        expect(find.textContaining('~9 min away'), findsOneWidget);
        expect(find.textContaining('2.3 km away'), findsOneWidget);

        // Privacy-first: when status leaves en_route, tracker collapses completely
        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: LiveDispatchTrackerCard(
                booking: enRouteBooking.copyWith(status: 'arrived'),
                location: location,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.textContaining('Live Provider ETA'), findsNothing);
      },
    );
  });
}
