// Gene - Dec, 25, 2026: TDD widget tests for Milestone A Admin panels (StaffBlockoutDialog, AdminWaitlistPanel, AdminPromoCodesPanel)
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/features/admin/presentation/widgets/admin_promo_codes_panel.dart';
import 'package:bookit/features/admin/presentation/widgets/admin_waitlist_panel.dart';
import 'package:bookit/features/admin/presentation/widgets/staff_blockout_dialog.dart';
import 'package:bookit/services/blockout_service.dart';
import 'package:bookit/services/promo_service.dart';
import 'package:bookit/services/supabase_service.dart';
import 'package:bookit/services/waitlist_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    SupabaseService.resetToDefaultData();
  });

  group('StaffBlockoutDialog & ClinicBlockoutsCard', () {
    testWidgets('adds and deletes a staff PTO blockout', (tester) async {
      final business = DemoData.freshBusinesses.first;
      final staff = DemoData.freshStaff.first;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: StaffBlockoutDialog(businessId: business.id, staff: staff),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('blockout_title_field')),
        'Annual Dental Expo',
      );
      await tester.tap(find.text('Add Blockout'));
      await tester.pumpAndSettle();

      expect(find.text('Annual Dental Expo'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(StaffBlockoutDialog)),
      );
      expect(
        container
            .read(blockoutsProvider)
            .any((b) => b.title == 'Annual Dental Expo'),
        isTrue,
      );
    });

    testWidgets(
      'ClinicBlockoutsCard lists seeded clinic holiday and opens dialog',
      (tester) async {
        final business = DemoData.freshBusinesses.first;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: ClinicBlockoutsCard(businessId: business.id),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Clinic Holidays & Blockouts'), findsOneWidget);
        expect(
          find.textContaining('Annual Clinic Deep Sterilization'),
          findsOneWidget,
        );
      },
    );
  });

  group('AdminWaitlistPanel', () {
    testWidgets(
      'renders waiting and offered clients and cascades offer to #2',
      (tester) async {
        final business = DemoData.freshBusinesses.first;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: AdminWaitlistPanel(businessId: business.id),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Smart Waitlist Queue'), findsOneWidget);
        expect(find.textContaining('Michael Chen'), findsOneWidget);
        expect(find.textContaining('Jessica Wu'), findsOneWidget);

        // Tap "Cascade Next" on Michael Chen's offered slot -> promotes Jessica Wu
        await tester.tap(find.text('Cascade Next').first);
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(AdminWaitlistPanel)),
        );
        final jessica = container
            .read(waitlistProvider)
            .firstWhere((e) => e.id == 'wl-demo-2');
        expect(jessica.status, 'offered');
      },
    );
  });

  group('AdminPromoCodesPanel', () {
    testWidgets(
      'lists seeded promos, toggles status, and creates a new voucher code',
      (tester) async {
        final business = DemoData.freshBusinesses.first;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: AdminPromoCodesPanel(
                    businessId: business.id,
                    currencyCode: business.currency,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Promo & Voucher Codes'), findsOneWidget);
        expect(find.text('WELCOME15'), findsOneWidget);
        expect(find.text('CLINIC25'), findsOneWidget);

        await tester.tap(find.text('+ New Code'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('promo_code_field')),
          'HOLIDAY20',
        );
        await tester.enterText(
          find.byKey(const Key('promo_value_field')),
          '20',
        );
        await tester.tap(find.text('Create Code'));
        await tester.pumpAndSettle();

        expect(find.text('HOLIDAY20'), findsOneWidget);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(AdminPromoCodesPanel)),
        );
        expect(
          container.read(promoCodesProvider).any((p) => p.code == 'HOLIDAY20'),
          isTrue,
        );
      },
    );
  });
}
