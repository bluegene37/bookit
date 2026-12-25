// Gene - Dec, 25, 2026: responsive (320px @ 1.5x, 375px, 1440px) and WCAG 2.1 AA matrix for all Milestone A widgets
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/features/admin/presentation/widgets/admin_promo_codes_panel.dart';
import 'package:bookit/features/admin/presentation/widgets/admin_waitlist_panel.dart';
import 'package:bookit/features/admin/presentation/widgets/staff_blockout_dialog.dart';
import 'package:bookit/features/booking_engine/domain/recurring_schedule_helper.dart';
import 'package:bookit/features/booking_engine/presentation/widgets/promo_code_input_card.dart';
import 'package:bookit/features/booking_engine/presentation/widgets/recurring_series_picker.dart';
import 'package:bookit/features/booking_engine/presentation/widgets/service_cart_summary.dart';
import 'package:bookit/features/booking_engine/presentation/widgets/waitlist_optin_card.dart';
import 'package:bookit/features/client_bookings/presentation/widgets/waitlist_offer_banner.dart';
import 'package:bookit/models/promo_code.dart';
import 'package:bookit/models/recurring_series.dart';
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
    'Milestone A client and admin widgets render overflow-free across 320px@1.5x, 375px Dark, and 1440px',
    (tester) async {
      final business = DemoData.freshBusinesses.first;
      final services = DemoData.freshServices.take(2).toList();
      final offer = DemoData.freshWaitlistEntries.first;
      final previews = [
        RecurringOccurrencePreview(
          index: 1,
          startTime: DateTime(2027, 1, 4, 10, 0),
          endTime: DateTime(2027, 1, 4, 10, 45),
          isAvailable: true,
        ),
        RecurringOccurrencePreview(
          index: 2,
          startTime: DateTime(2027, 1, 11, 10, 0),
          endTime: DateTime(2027, 1, 11, 10, 45),
          isAvailable: false,
          conflictReason: 'Booked',
        ),
      ];

      for (final (label, size, textScale, mode) in viewports) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) => errors.add(details);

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
                        ServiceCartSummaryBar(
                          selectedServices: services,
                          currencyCode: business.currency,
                          onRemove: (_) {},
                        ),
                        PromoCodeInputCard(
                          currencyCode: business.currency,
                          onApply: (_) async =>
                              PromoValidationResult.invalid('x', 'Invalid'),
                          onRemove: () {},
                        ),
                        const SizedBox(height: 12),
                        WaitlistOptInCard(
                          preferredDate: DateTime(2027, 1, 5),
                          serviceName: services.first.name,
                          onJoin: (_, _) async {},
                        ),
                        const SizedBox(height: 12),
                        RecurringSeriesPicker(
                          frequency: RecurringFrequency.weekly,
                          occurrenceCount: 2,
                          previews: previews,
                          onFrequencyChanged: (_) {},
                          onCountChanged: (_) {},
                        ),
                        const SizedBox(height: 12),
                        WaitlistOfferBanner(
                          offer: offer,
                          onClaim: () {},
                          onDecline: () {},
                        ),
                        const SizedBox(height: 12),
                        ClinicBlockoutsCard(businessId: business.id),
                        const SizedBox(height: 12),
                        AdminWaitlistPanel(businessId: business.id),
                        const SizedBox(height: 12),
                        AdminPromoCodesPanel(
                          businessId: business.id,
                          currencyCode: business.currency,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        FlutterError.onError = prevOnError;
        expect(
          errors,
          isEmpty,
          reason: 'Overflow or layout error on $label: $errors',
        );
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  testWidgets(
    'Milestone A widgets pass WCAG 2.1 AA contrast & tap targets in Light and Dark mode',
    (tester) async {
      final business = DemoData.freshBusinesses.first;
      final offer = DemoData.freshWaitlistEntries.first;

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        tester.view.physicalSize = const Size(390, 900);
        tester.view.devicePixelRatio = 1.0;

        final handle = tester.ensureSemantics();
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
                      WaitlistOfferBanner(
                        offer: offer,
                        onClaim: () {},
                        onDecline: () {},
                      ),
                      const SizedBox(height: 12),
                      PromoCodeInputCard(
                        currencyCode: business.currency,
                        onApply: (_) async =>
                            PromoValidationResult.invalid('x', 'Invalid'),
                        onRemove: () {},
                      ),
                      const SizedBox(height: 12),
                      AdminWaitlistPanel(businessId: business.id),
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
        handle.dispose();
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
