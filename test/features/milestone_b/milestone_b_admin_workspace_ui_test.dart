// Gene - Dec, 25, 2026: TDD widget tests for StaffMyDayPanel, AdminCommandPalette, and AdminAuditLogPanel
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/features/admin/presentation/widgets/admin_audit_log_panel.dart';
import 'package:bookit/features/admin/presentation/widgets/admin_command_palette.dart';
import 'package:bookit/features/admin/presentation/widgets/staff_my_day_panel.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/staff_blockout.dart';
import 'package:bookit/services/supabase_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    SupabaseService.resetToDefaultData();
  });

  group('StaffMyDayPanel', () {
    testWidgets(
      'renders practitioner commission payout, personal visits, and triggers Add Time Off',
      (tester) async {
        final business = DemoData.freshBusinesses.first;
        final staff = DemoData.freshStaff.first.copyWith(commissionRate: 40.0);
        final day = DateTime.now();
        final bookings = [
          Booking(
            id: 'bk-md-1',
            businessId: business.id,
            clientId: DemoData.clientUserId,
            clientName: 'Elena Cruz',
            serviceName: 'Teeth Whitening',
            staffId: staff.id,
            staffName: staff.name,
            bookingModel: 'slot_based',
            startTime: DateTime(day.year, day.month, day.day, 10, 0),
            endTime: DateTime(day.year, day.month, day.day, 11, 0),
            status: 'completed',
            totalPrice: 200.0,
            tipAmount: 25.0,
            createdAt: day,
          ),
          Booking(
            id: 'bk-md-2',
            businessId: business.id,
            clientId: DemoData.clientUserId,
            clientName: 'Marco Polo',
            serviceName: 'Dental Checkup',
            staffId: staff.id,
            staffName: staff.name,
            bookingModel: 'slot_based',
            startTime: DateTime(day.year, day.month, day.day, 14, 0),
            endTime: DateTime(day.year, day.month, day.day, 15, 0),
            status: 'confirmed',
            totalPrice: 100.0,
            createdAt: day,
          ),
        ];
        final blockouts = [
          StaffBlockout(
            id: 'blk-md-1',
            businessId: business.id,
            staffId: staff.id,
            title: 'Lunch Break',
            blockoutType: 'break',
            startTime: DateTime(day.year, day.month, day.day, 12, 0),
            endTime: DateTime(day.year, day.month, day.day, 13, 0),
          ),
        ];

        bool addedTimeOff = false;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: StaffMyDayPanel(
                    business: business,
                    staff: staff,
                    bookings: bookings,
                    blockouts: blockouts,
                    onAddTimeOff: () => addedTimeOff = true,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 40% of $200 = $80 commission + $25 tips = $105 payout
        expect(find.textContaining('40%'), findsWidgets);
        expect(find.textContaining('80.00'), findsOneWidget);
        expect(find.textContaining('25.00'), findsOneWidget);
        expect(find.textContaining('105.00'), findsOneWidget);
        expect(find.textContaining('Marco Polo'), findsOneWidget);
        expect(find.textContaining('Lunch Break'), findsOneWidget);

        await tester.tap(find.text('Add Time Off'));
        await tester.pump();
        expect(addedTimeOff, isTrue);
      },
    );
  });

  group('AdminCommandPalette', () {
    testWidgets(
      'filters commands by query, enforces staff RBAC, and fires selection callback',
      (tester) async {
        final business = DemoData.freshBusinesses.first;
        int? selectedTab;

        // 1. Staff role: Payments & Settings must be hidden
        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: AdminCommandPalette(
                business: business,
                isStaffRole: true,
                bookings: DemoData.freshBookings,
                onSelectTab: (idx) => selectedTab = idx,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Payments & Invoices'), findsNothing);
        expect(find.text('Business Settings'), findsNothing);
        expect(find.text('Calendar & Timeline'), findsOneWidget);

        // 2. Owner role: search filters down to Payments and selects tab 6
        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: AdminCommandPalette(
                business: business,
                isStaffRole: false,
                bookings: DemoData.freshBookings,
                onSelectTab: (idx) => selectedTab = idx,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('cmd_palette_input')),
          'payments',
        );
        await tester.pumpAndSettle();

        expect(find.text('Payments & Invoices'), findsOneWidget);
        await tester.tap(find.text('Payments & Invoices'));
        await tester.pump();
        expect(selectedTab, 6);
      },
    );
  });

  group('AdminAuditLogPanel', () {
    testWidgets(
      'renders audit entries, filters by category chip, and hides from staff role',
      (tester) async {
        final businessId = DemoData.freshBusinesses.first.id;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: AdminAuditLogPanel(
                    businessId: businessId,
                    isStaffRoleOverride: false,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Operational Audit Log'), findsOneWidget);
        expect(find.textContaining('Afternoon Conference PTO'), findsOneWidget);
        expect(find.textContaining('WELCOME15'), findsOneWidget);

        // Filter to Payments only -> WELCOME15 stays, Schedule PTO entry hides
        await tester.tap(find.text('Payments'));
        await tester.pumpAndSettle();
        expect(find.textContaining('WELCOME15'), findsOneWidget);
        expect(find.textContaining('Afternoon Conference PTO'), findsNothing);

        // Staff role -> hidden completely
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: AdminAuditLogPanel(
                  businessId: businessId,
                  isStaffRoleOverride: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Operational Audit Log'), findsNothing);
      },
    );
  });
}
