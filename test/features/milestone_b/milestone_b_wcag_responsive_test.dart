// Gene - Dec, 25, 2026: responsive (320px@1.5x, 375px Dark, 1440px) and WCAG 2.1 AA matrix for all Milestone B widgets
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/features/admin/presentation/widgets/admin_audit_log_panel.dart';
import 'package:bookit/features/admin/presentation/widgets/admin_command_palette.dart';
import 'package:bookit/features/admin/presentation/widgets/staff_my_day_panel.dart';
import 'package:bookit/features/admin/presentation/widgets/staff_resource_timeline.dart';
import 'package:bookit/features/booking_engine/presentation/widgets/booking_chat_sheet.dart';
import 'package:bookit/features/client_bookings/presentation/widgets/live_dispatch_tracker_card.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/dispatch_location.dart';
import 'package:bookit/models/staff_blockout.dart';
import 'package:bookit/services/supabase_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SupabaseService.resetToDefaultData();
  });

  const viewports = [
    ('320x640 @ 1.5x Light', Size(320, 640), 1.5, ThemeMode.light),
    ('375x812 @ 1.0x Dark', Size(375, 812), 1.0, ThemeMode.dark),
    ('1440x900 @ 1.0x Light', Size(1440, 900), 1.0, ThemeMode.light),
  ];

  testWidgets(
    'Milestone B widgets render overflow-free across 320px@1.5x, 375px Dark, and 1440px',
    (tester) async {
      final business = DemoData.freshBusinesses.first;
      final staff = DemoData.freshStaff
          .where((s) => s.businessId == business.id)
          .take(2)
          .toList();
      final day = DateTime(2027, 2, 1);
      final bookings = [
        Booking(
          id: 'bk-mb-1',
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
          createdAt: day,
        ),
        Booking(
          id: 'bk-mb-2',
          businessId: business.id,
          clientId: DemoData.clientUserId,
          clientName: 'Elena Cruz',
          serviceName: 'Home Massage',
          staffId: staff[0].id,
          staffName: staff[0].name,
          bookingModel: 'slot_based',
          startTime: DateTime(day.year, day.month, day.day, 13, 0),
          endTime: DateTime(day.year, day.month, day.day, 14, 0),
          status: 'completed',
          totalPrice: 200,
          tipAmount: 30,
          createdAt: day,
        ),
      ];
      final enRouteBooking = Booking(
        id: 'bk-mb-map',
        businessId: business.id,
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
        createdAt: day,
      );
      final liveLoc = DispatchLocation(
        bookingId: enRouteBooking.id,
        businessId: business.id,
        latitude: 14.5500,
        longitude: 121.0220,
        etaMinutes: 9,
        distanceKm: 2.3,
        isActive: true,
        updatedAt: day,
      );
      final blockouts = [
        StaffBlockout(
          id: 'blk-mb-1',
          businessId: business.id,
          staffId: staff[0].id,
          title: 'Lunch Break',
          blockoutType: 'break',
          startTime: DateTime(day.year, day.month, day.day, 12, 0),
          endTime: DateTime(day.year, day.month, day.day, 13, 0),
        ),
      ];

      for (final (label, size, textScale, mode) in viewports) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        final errors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          final info =
              details.informationCollector
                  ?.call()
                  .take(3)
                  .map((d) => d.toString())
                  .join('\n') ??
              '';
          errors.add('${details.exceptionAsString()}\n$info');
        };

        try {
          // 1. Scrollable panels (Timeline, My Day, Audit Log, Live Tracker)
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: NeumorphicTheme.lightTheme,
                darkTheme: NeumorphicTheme.darkTheme,
                themeMode: mode,
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(textScale),
                  ),
                  child: Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          StaffResourceTimeline(
                            business: business,
                            selectedDay: day,
                            staffList: staff,
                            bookings: bookings,
                            blockouts: blockouts,
                            onEmptySlotTap: (_, _) {},
                            onBookingTap: (_) {},
                          ),
                          const SizedBox(height: 12),
                          StaffMyDayPanel(
                            business: business,
                            staff: staff[0],
                            bookings: bookings,
                            blockouts: blockouts,
                            onAddTimeOff: () {},
                            onOpenChat: (_) {},
                          ),
                          const SizedBox(height: 12),
                          AdminAuditLogPanel(
                            businessId: business.id,
                            isStaffRoleOverride: false,
                          ),
                          const SizedBox(height: 12),
                          LiveDispatchTrackerCard(
                            booking: enRouteBooking,
                            location: liveLoc,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
        } finally {
          FlutterError.onError = prevOnError;
        }
        expect(
          errors,
          isEmpty,
          reason: 'Overflow in panels on $label:\n${errors.join('\n---\n')}',
        );

        // 2. BookingChatSheet standalone
        errors.clear();
        FlutterError.onError = (details) {
          final info =
              details.informationCollector
                  ?.call()
                  .take(3)
                  .map((d) => d.toString())
                  .join('\n') ??
              '';
          errors.add('${details.exceptionAsString()}\n$info');
        };
        try {
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: NeumorphicTheme.lightTheme,
                darkTheme: NeumorphicTheme.darkTheme,
                themeMode: mode,
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(textScale),
                  ),
                  child: Scaffold(
                    body: BookingChatSheet(
                      booking: DemoData.freshBookings.first,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        } finally {
          FlutterError.onError = prevOnError;
        }
        expect(
          errors,
          isEmpty,
          reason:
              'Overflow in BookingChatSheet on $label:\n${errors.join('\n---\n')}',
        );

        // 3. AdminCommandPalette standalone
        errors.clear();
        FlutterError.onError = (details) {
          final info =
              details.informationCollector
                  ?.call()
                  .take(3)
                  .map((d) => d.toString())
                  .join('\n') ??
              '';
          errors.add('${details.exceptionAsString()}\n$info');
        };
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              darkTheme: NeumorphicTheme.darkTheme,
              themeMode: mode,
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(textScale),
                ),
                child: Scaffold(
                  body: AdminCommandPalette(
                    business: business,
                    isStaffRole: false,
                    bookings: bookings,
                    onSelectTab: (_) {},
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        } finally {
          FlutterError.onError = prevOnError;
        }
        expect(
          errors,
          isEmpty,
          reason:
              'Overflow in AdminCommandPalette on $label:\n${errors.join('\n---\n')}',
        );
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  testWidgets(
    'Milestone B widgets pass WCAG 2.1 AA contrast & tap targets in Light and Dark mode',
    (tester) async {
      final business = DemoData.freshBusinesses.first;
      final staff = DemoData.freshStaff
          .where((s) => s.businessId == business.id)
          .take(2)
          .toList();
      final day = DateTime(2027, 2, 1);
      final bookings = [
        Booking(
          id: 'bk-a11y-1',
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
          createdAt: day,
        ),
      ];

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        tester.view.physicalSize = const Size(390, 900);
        tester.view.devicePixelRatio = 1.0;

        final handle = tester.ensureSemantics();

        // Panels WCAG check
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              darkTheme: NeumorphicTheme.darkTheme,
              themeMode: mode,
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      StaffMyDayPanel(
                        business: business,
                        staff: staff[0],
                        bookings: bookings,
                        blockouts: const [],
                        onAddTimeOff: () {},
                      ),
                      const SizedBox(height: 12),
                      AdminAuditLogPanel(
                        businessId: business.id,
                        isStaffRoleOverride: false,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // BookingChatSheet WCAG check
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              darkTheme: NeumorphicTheme.darkTheme,
              themeMode: mode,
              home: Scaffold(
                body: BookingChatSheet(booking: DemoData.freshBookings.first),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        handle.dispose();
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
