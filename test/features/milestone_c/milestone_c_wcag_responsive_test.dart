// Gene - Dec, 25, 2026: responsive (320px@1.5x, 375px Dark, 1440px) and WCAG 2.1 AA matrix for all Milestone C widgets
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/core/widgets/shimmer_skeleton.dart';
import 'package:bookit/features/discovery/domain/next_slot_availability_helper.dart';
import 'package:bookit/features/discovery/presentation/widgets/book_again_strip.dart';
import 'package:bookit/features/discovery/presentation/widgets/discovery_filter_bar.dart';
import 'package:bookit/features/discovery/presentation/widgets/favorite_heart_button.dart';
import 'package:bookit/features/discovery/presentation/widgets/next_slot_badge.dart';
import 'package:bookit/models/booking.dart';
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
    'Milestone C widgets render overflow-free across 320px@1.5x, 375px Dark, and 1440px',
    (tester) async {
      final biz = DemoData.freshBusinesses.first;
      final completed = Booking(
        id: 'bk-mc-1',
        businessId: biz.id,
        clientId: DemoData.clientUserId,
        serviceName: 'Dental Checkup & Polish',
        staffName: 'Dr. Alexander Vance',
        bookingModel: 'slot_based',
        status: 'completed',
        totalPrice: 120,
        createdAt: DateTime.now().subtract(const Duration(days: 5)),
      );

      for (final (label, size, textScale, mode) in viewports) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        final errors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) =>
            errors.add(details.exceptionAsString());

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
                    disableAnimations: true,
                  ),
                  child: Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const DiscoveryFilterBar(),
                          const SizedBox(height: 10),
                          BookAgainStrip(
                            completedBookings: [completed],
                            businessesById: {biz.id: biz},
                            onBookAgain: (_) {},
                          ),
                          const SizedBox(height: 10),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const NextSlotBadge(
                                  slotInfo: NextAvailableSlotInfo(
                                    label: 'Today 2:00 PM',
                                    isToday: true,
                                    isAvailable: true,
                                  ),
                                ),
                                const NextSlotBadge(
                                  slotInfo: NextAvailableSlotInfo(
                                    label: 'Tomorrow 9:30 AM',
                                    isToday: false,
                                    isAvailable: true,
                                  ),
                                ),
                                FavoriteHeartButton(
                                  businessId: biz.id,
                                  overlayOnPhoto: true,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          const SizedBox(
                            height: 280,
                            child: DiscoveryCardSkeletonList(itemCount: 1),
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
        } finally {
          FlutterError.onError = prevOnError;
        }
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
    'Milestone C widgets pass WCAG 2.1 AA contrast & tap targets in Light and Dark mode',
    (tester) async {
      final biz = DemoData.freshBusinesses.first;
      final completed = Booking(
        id: 'bk-mc-a11y',
        businessId: biz.id,
        clientId: DemoData.clientUserId,
        serviceName: 'Dental Checkup & Polish',
        staffName: 'Dr. Alexander Vance',
        bookingModel: 'slot_based',
        status: 'completed',
        totalPrice: 120,
        createdAt: DateTime.now().subtract(const Duration(days: 5)),
      );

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
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(390, 900),
                  disableAnimations: true,
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const DiscoveryFilterBar(),
                        const SizedBox(height: 12),
                        BookAgainStrip(
                          completedBookings: [completed],
                          businessesById: {biz.id: biz},
                          onBookAgain: (_) {},
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            children: [
                              const NextSlotBadge(
                                slotInfo: NextAvailableSlotInfo(
                                  label: 'Today 2:00 PM',
                                  isToday: true,
                                  isAvailable: true,
                                ),
                              ),
                              const SizedBox(width: 10),
                              FavoriteHeartButton(
                                businessId: biz.id,
                                overlayOnPhoto: true,
                              ),
                            ],
                          ),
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

        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        handle.dispose();
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
