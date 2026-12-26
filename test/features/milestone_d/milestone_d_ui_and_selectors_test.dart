// Gene - Dec, 25, 2026: TDD widget, .select() rebuild isolation, and WCAG/responsive tests for Milestone D
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/storage/local_key_value_store.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/features/admin/presentation/widgets/admin_portal_gates.dart';
import 'package:bookit/features/admin/presentation/widgets/offline_sync_banner.dart';
import 'package:bookit/features/client_bookings/presentation/widgets/home_service_safety_dialogs.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/services/booking_service.dart';
import 'package:bookit/services/favorites_service.dart';
import 'package:bookit/services/offline_sync_queue_service.dart';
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

  group('OfflineSyncBanner', () {
    testWidgets(
      'shows queued offline count, replays on Sync Now, and collapses when synced',
      (tester) async {
        final store = InMemoryKeyValueStore();
        final queue = OfflineSyncQueueNotifier(store, autoLoad: false);
        await queue.enqueue(
          bookingId: 'bk-sync-1',
          businessId: 'biz-sync',
          operation: 'check_in',
          summary: 'Check in client',
        );

        final executed = <String>[];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localKeyValueStoreProvider.overrideWithValue(store),
              offlineSyncQueueProvider.overrideWith((_) => queue),
            ],
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: OfflineSyncBanner(
                    businessId: 'biz-sync',
                    onExecuteMutation: (m) async {
                      executed.add(m.bookingId);
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('1 offline update queued'), findsOneWidget);
        await tester.tap(find.text('Sync Now'));
        await tester.pumpAndSettle();

        expect(executed, ['bk-sync-1']);
        expect(find.textContaining('1 offline update queued'), findsNothing);
      },
    );
  });

  group('Riverpod .select() rebuild isolation', () {
    testWidgets(
      'isBusinessFavoriteProvider only rebuilds the toggled business card',
      (tester) async {
        final bizA = DemoData.freshBusinesses[0].id;
        final bizB = DemoData.freshBusinesses[1].id;
        int buildsA = 0;
        int buildsB = 0;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    Consumer(
                      builder: (_, ref, _) {
                        buildsA++;
                        final fav = ref.watch(isBusinessFavoriteProvider(bizA));
                        return Text('A:$fav');
                      },
                    ),
                    Consumer(
                      builder: (_, ref, _) {
                        buildsB++;
                        final fav = ref.watch(isBusinessFavoriteProvider(bizB));
                        return Text('B:$fav');
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(buildsA, 1);
        expect(buildsB, 1);

        final container = ProviderScope.containerOf(
          tester.element(find.textContaining('A:')),
        );
        await container.read(favoritesProvider.notifier).toggleFavorite(bizB);
        await tester.pump();

        expect(
          buildsA,
          1,
          reason: 'Clinic A should not rebuild when Clinic B is toggled',
        );
        expect(buildsB, 2);
      },
    );

    test('bookingStatusByIdProvider tracks single booking status cleanly', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final target = DemoData.freshBookings.first;
      expect(
        container.read(bookingStatusByIdProvider(target.id)),
        target.status,
      );
    });
  });

  group(
    'Extracted portal gates, safety dialogs, and WCAG/responsive matrix',
    () {
      testWidgets(
        'AdminPortalGates and HomeServiceSafetyDialogs render cleanly across viewports and Light/Dark WCAG AA',
        (tester) async {
          final store = InMemoryKeyValueStore();
          final queue = OfflineSyncQueueNotifier(store, autoLoad: false);
          await queue.enqueue(
            bookingId: 'bk-a11y',
            businessId: 'biz-a11y',
            operation: 'check_in',
            summary: 'Check in client',
          );

          final sampleHomeBooking = Booking(
            id: 'bk-gate-1',
            businessId: DemoData.freshBusinesses.first.id,
            clientId: DemoData.clientUserId,
            serviceName: 'Home Massage',
            staffName: 'Carlo Reyes',
            bookingModel: 'slot_based',
            status: 'en_route',
            totalPrice: 950,
            fulfillmentType: 'home_service',
            arrivalPin: '4821',
            createdAt: DateTime.now(),
          );

          const viewports = [
            ('320x640 @ 1.5x Light', Size(320, 640), 1.5, ThemeMode.light),
            ('375x812 @ 1.0x Dark', Size(375, 812), 1.0, ThemeMode.dark),
            ('1440x900 @ 1.0x Light', Size(1440, 900), 1.0, ThemeMode.light),
          ];

          for (final (label, size, textScale, mode) in viewports) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;

            final errors = <String>[];
            final prevOnError = FlutterError.onError;
            FlutterError.onError = (d) => errors.add(d.exceptionAsString());

            try {
              await tester.pumpWidget(
                ProviderScope(
                  overrides: [
                    localKeyValueStoreProvider.overrideWithValue(store),
                    offlineSyncQueueProvider.overrideWith((_) => queue),
                  ],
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
                            children: [
                              OfflineSyncBanner(
                                businessId: 'biz-a11y',
                                onExecuteMutation: (_) async {},
                              ),
                              SizedBox(
                                height: 460,
                                child: AdminAuthGate(
                                  onSignInTap: () {},
                                  onDemoAdminTap: () {},
                                  onReturnClientTap: () {},
                                ),
                              ),
                              SizedBox(
                                height: 440,
                                child: AdminUnauthorizedRoleGate(
                                  onReturnClientTap: () {},
                                  onSignInBusinessTap: () {},
                                ),
                              ),
                              SizedBox(
                                height: 440,
                                child: AdminZeroStateView(
                                  onRegisterBusinessTap: () {},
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
            } finally {
              FlutterError.onError = prevOnError;
            }
            expect(errors, isEmpty, reason: 'Layout error on $label: $errors');
          }

          // Gate Pass dialog smoke test + WCAG contrast check in Light & Dark
          for (final mode in [ThemeMode.light, ThemeMode.dark]) {
            tester.view.physicalSize = const Size(390, 900);
            tester.view.devicePixelRatio = 1.0;

            final handle = tester.ensureSemantics();
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  localKeyValueStoreProvider.overrideWithValue(store),
                  offlineSyncQueueProvider.overrideWith((_) => queue),
                ],
                child: MaterialApp(
                  theme: NeumorphicTheme.lightTheme,
                  darkTheme: NeumorphicTheme.darkTheme,
                  themeMode: mode,
                  home: Builder(
                    builder: (ctx) => Scaffold(
                      body: Column(
                        children: [
                          OfflineSyncBanner(
                            businessId: 'biz-a11y',
                            onExecuteMutation: (_) async {},
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0A665E),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: () =>
                                HomeServiceSafetyDialogs.showGatePassDialog(
                                  ctx,
                                  booking: sampleHomeBooking,
                                  staff: DemoData.freshStaff.first,
                                ),
                            child: const Text('Open Gate Pass'),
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
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );

            await tester.tap(find.text('Open Gate Pass'));
            await tester.pumpAndSettle();
            expect(find.text('Verified Provider Gate Pass'), findsOneWidget);
            expect(find.textContaining('4821'), findsOneWidget);
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await tester.tap(find.text('Close'));
            await tester.pumpAndSettle();

            handle.dispose();
          }

          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        },
      );
    },
  );
}
