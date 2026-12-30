// Gene - Dec, 25, 2026: widget and wizard state TDD tests for Milestone A client flows
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/features/booking_engine/domain/recurring_schedule_helper.dart';
import 'package:bookit/features/booking_engine/presentation/widgets/promo_code_input_card.dart';
import 'package:bookit/features/booking_engine/presentation/widgets/recurring_series_picker.dart';
import 'package:bookit/features/booking_engine/presentation/widgets/service_cart_summary.dart';
import 'package:bookit/features/booking_engine/presentation/widgets/waitlist_optin_card.dart';
import 'package:bookit/features/booking_engine/providers/booking_wizard_provider.dart';
import 'package:bookit/features/client_bookings/presentation/widgets/recurring_cancel_dialog.dart';
import 'package:bookit/features/client_bookings/presentation/widgets/waitlist_offer_banner.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/promo_code.dart';
import 'package:bookit/models/recurring_series.dart';
import 'package:bookit/models/waitlist_entry.dart';
import 'package:bookit/services/supabase_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    SupabaseService.resetToDefaultData();
  });

  group(
    'BookingWizardState multi-service cart, promo, and recurring state',
    () {
      test('chains multiple services, computes strictest deposit, and applies promo discount', () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final business = DemoData.freshBusinesses.first;
        final services = DemoData.freshServices
            .where((s) => s.businessId == business.id)
            .toList();
        final notifier = container.read(
          bookingWizardProvider(business).notifier,
        );

        /*
        // Select Exam ($120, 45m, $30 fixed deposit) + Whitening ($350, 60m, $50 fixed deposit)
        notifier.toggleService(services[0]);
        notifier.toggleService(services[1]);

        var state = container.read(bookingWizardProvider(business));
        expect(state.selectedServices.length, 2);
        expect(state.selectedService?.id, services[0].id);
        expect(state.totalDurationMinutes, 105);
        expect(state.subtotalAmount, 470.0);
        expect(state.calculateTotalPrice(), 470.0);
        expect(state.dueTodayAmount, 80.0); // 30 + 50 fixed deposits

        // Apply WELCOME15 (15% capped at $40)
        final res = await notifier.applyPromoCode('WELCOME15');
        expect(res.valid, isTrue);

        state = container.read(bookingWizardProvider(business));
        expect(state.discountAmount, 40.0);
        expect(state.appliedPromo?.code, 'WELCOME15');
        expect(state.calculateTotalPrice(), 430.0);
        */
        // Gene - Dec, 30, 2026: match PH Peso Apex Dental demo rates (1500 + 8500 = 10000, deposits 500 + 1500 = 2000, WELCOME15 cap 500)
        notifier.toggleService(services[0]);
        notifier.toggleService(services[1]);

        var state = container.read(bookingWizardProvider(business));
        expect(state.selectedServices.length, 2);
        expect(state.selectedService?.id, services[0].id);
        expect(state.totalDurationMinutes, 105);
        expect(state.subtotalAmount, 10000.0);
        expect(state.calculateTotalPrice(), 10000.0);
        expect(state.dueTodayAmount, 2000.0);

        final res = await notifier.applyPromoCode('WELCOME15');
        expect(res.valid, isTrue);

        state = container.read(bookingWizardProvider(business));
        expect(state.discountAmount, 500.0);
        expect(state.appliedPromo?.code, 'WELCOME15');
        expect(state.calculateTotalPrice(), 9500.0);

        // Remove add-on -> clears stale promo or recalculates cleanly
        notifier.toggleService(services[1]);
        state = container.read(bookingWizardProvider(business));
        expect(state.selectedServices.length, 1);
        expect(state.totalDurationMinutes, 45);
      });

      test('sets recurring frequency and count cleanly', () {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final business = DemoData.freshBusinesses.first;
        final notifier = container.read(
          bookingWizardProvider(business).notifier,
        );

        notifier.setRecurringFrequency(RecurringFrequency.weekly);
        notifier.setRecurringCount(4);

        final state = container.read(bookingWizardProvider(business));
        expect(state.recurringFrequency, RecurringFrequency.weekly);
        expect(state.recurringCount, 4);
        expect(state.isRecurring, isTrue);
      });
    },
  );

  group('Milestone A client modular widgets', () {
    testWidgets(
      'ServiceCartSummaryBar shows chained count, duration, and remove callback',
      (tester) async {
        final services = DemoData.freshServices.take(2).toList();
        String? removedId;

        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: ServiceCartSummaryBar(
                selectedServices: services,
                currencyCode: 'USD',
                onRemove: (s) => removedId = s.id,
              ),
            ),
          ),
        );

        expect(find.textContaining('2 services'), findsOneWidget);
        expect(find.textContaining('105 min'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close_rounded).first);
        await tester.pump();
        expect(removedId, services.first.id);
      },
    );

    testWidgets('PromoCodeInputCard applies and removes voucher code', (
      tester,
    ) async {
      String? submittedCode;
      bool removed = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: NeumorphicTheme.lightTheme,
          home: Scaffold(
            body: PromoCodeInputCard(
              currencyCode: 'USD',
              onApply: (code) async {
                submittedCode = code;
                return const PromoValidationResult(
                  valid: true,
                  promoCodeId: 'p-1',
                  code: 'WELCOME15',
                  discountAmount: 18.0,
                  finalTotal: 102.0,
                );
              },
              onRemove: () => removed = true,
            ),
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), 'welcome15');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(submittedCode, 'welcome15');

      // Render applied state and verify Remove button works
      await tester.pumpWidget(
        MaterialApp(
          theme: NeumorphicTheme.lightTheme,
          home: Scaffold(
            body: PromoCodeInputCard(
              currencyCode: 'USD',
              appliedPromo: const PromoValidationResult(
                valid: true,
                promoCodeId: 'p-1',
                code: 'WELCOME15',
                discountAmount: 18.0,
                finalTotal: 102.0,
              ),
              onApply: (_) async => PromoValidationResult.invalid('x', 'x'),
              onRemove: () => removed = true,
            ),
          ),
        ),
      );
      expect(find.textContaining('WELCOME15'), findsOneWidget);
      await tester.tap(find.text('Remove'));
      await tester.pump();
      expect(removed, isTrue);
    });

    testWidgets('WaitlistOptInCard submits selected window and note', (
      tester,
    ) async {
      String? joinedWindow;
      String? joinedNote;

      await tester.pumpWidget(
        MaterialApp(
          theme: NeumorphicTheme.lightTheme,
          home: Scaffold(
            body: WaitlistOptInCard(
              preferredDate: DateTime(2027, 1, 5),
              serviceName: 'Dental Cleaning',
              onJoin: (window, note) async {
                joinedWindow = window;
                joinedNote = note;
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Morning'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Call me if 10am opens');
      await tester.tap(find.text('Join Waitlist'));
      await tester.pumpAndSettle();

      expect(joinedWindow, 'morning');
      expect(joinedNote, 'Call me if 10am opens');
      expect(find.textContaining('on the waitlist'), findsOneWidget);
    });

    testWidgets(
      'RecurringSeriesPicker renders frequency options and conflict pills',
      (tester) async {
        RecurringFrequency? picked;
        final previews = [
          RecurringOccurrencePreview(
            index: 1,
            startTime: DateTime(2027, 1, 4, 10, 0),
            endTime: DateTime(2027, 1, 4, 10, 30),
            isAvailable: true,
          ),
          RecurringOccurrencePreview(
            index: 2,
            startTime: DateTime(2027, 1, 11, 10, 0),
            endTime: DateTime(2027, 1, 11, 10, 30),
            isAvailable: false,
            conflictReason: 'Booked',
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: RecurringSeriesPicker(
                  frequency: RecurringFrequency.weekly,
                  occurrenceCount: 2,
                  previews: previews,
                  onFrequencyChanged: (f) => picked = f,
                  onCountChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        expect(find.textContaining('1 of 2 dates open'), findsOneWidget);
        await tester.tap(find.text('Monthly'));
        await tester.pump();
        expect(picked, RecurringFrequency.monthly);
      },
    );

    testWidgets(
      'WaitlistOfferBanner triggers Claim Slot and Decline callbacks',
      (tester) async {
        bool claimed = false;
        bool declined = false;
        final offer = WaitlistEntry(
          id: 'wl-banner-1',
          businessId: 'biz-1',
          clientId: 'client-1',
          serviceId: 'srv-1',
          preferredDate: DateTime(2027, 1, 6),
          status: 'offered',
          offeredSlotStart: DateTime(2027, 1, 6, 10, 30),
          offeredSlotEnd: DateTime(2027, 1, 6, 11, 15),
          offerExpiresAt: DateTime.now().add(const Duration(minutes: 20)),
          createdAt: DateTime.now(),
          businessName: 'Apex Dental',
          serviceName: 'Laser Whitening',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: WaitlistOfferBanner(
                offer: offer,
                onClaim: () => claimed = true,
                onDecline: () => declined = true,
              ),
            ),
          ),
        );

        expect(find.textContaining('Priority Slot Opened'), findsOneWidget);
        await tester.tap(find.text('Claim Slot'));
        await tester.pump();
        expect(claimed, isTrue);

        await tester.tap(find.text('Decline'));
        await tester.pump();
        expect(declined, isTrue);
      },
    );

    testWidgets(
      'RecurringCancelDialog exposes single vs series cancel options',
      (tester) async {
        bool? cancelSeriesChoice;
        final booking = Booking(
          id: 'bk-rc-1',
          businessId: 'biz-1',
          clientId: 'client-1',
          bookingModel: 'slot_based',
          status: 'confirmed',
          totalPrice: 100,
          createdAt: DateTime.now(),
          businessName: 'Apex Dental',
          seriesId: 'ser-1',
          seriesIndex: 2,
          seriesTotalCount: 4,
          seriesFrequency: 'weekly',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: RecurringCancelDialog(
                booking: booking,
                remainingCount: 3,
                onConfirm: (cancelSeries, _) async {
                  cancelSeriesChoice = cancelSeries;
                },
              ),
            ),
          ),
        );

        expect(
          find.textContaining('Cancel only this appointment'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Cancel this & remaining 3 visits'),
          findsOneWidget,
        );
        await tester.tap(
          find.textContaining('Cancel this & remaining 3 visits'),
        );
        await tester.pump();
        await tester.tap(find.text('Confirm Cancellation'));
        await tester.pumpAndSettle();
        expect(cancelSeriesChoice, isTrue);
      },
    );
  });
}
