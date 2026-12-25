// Gene - Dec, 25, 2026: TDD widget tests for ShimmerSkeleton, FavoriteHeartButton, NextSlotBadge, DiscoveryFilterBar, and BookAgainStrip
import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/core/widgets/shimmer_skeleton.dart';
import 'package:bookit/features/discovery/domain/discovery_filter_helper.dart';
import 'package:bookit/features/discovery/domain/next_slot_availability_helper.dart';
import 'package:bookit/features/discovery/presentation/widgets/book_again_strip.dart';
import 'package:bookit/features/discovery/presentation/widgets/discovery_filter_bar.dart';
import 'package:bookit/features/discovery/presentation/widgets/favorite_heart_button.dart';
import 'package:bookit/features/discovery/presentation/widgets/next_slot_badge.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/services/favorites_service.dart';
import 'package:bookit/services/supabase_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    SupabaseService.resetToDefaultData();
  });

  group('FavoriteHeartButton', () {
    testWidgets('toggles favorite state in favoritesProvider on tap', (
      tester,
    ) async {
      final bizId = DemoData.freshBusinesses.last.id;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: Center(child: FavoriteHeartButton(businessId: bizId)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(FavoriteHeartButton)),
      );
      expect(container.read(isBusinessFavoriteProvider(bizId)), isFalse);

      await tester.tap(find.byType(FavoriteHeartButton));
      await tester.pumpAndSettle();
      expect(container.read(isBusinessFavoriteProvider(bizId)), isTrue);
    });
  });

  group('DiscoveryFilterBar', () {
    testWidgets(
      'toggles quick filter chips and shows Clear button when active',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: const Scaffold(body: DiscoveryFilterBar()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Available Today'), findsOneWidget);
        expect(find.text('Home Service'), findsOneWidget);
        expect(find.text('4.5+ Rated'), findsOneWidget);
        expect(find.text('Saved'), findsOneWidget);

        await tester.tap(find.text('Available Today'));
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(DiscoveryFilterBar)),
        );
        expect(
          container.read(discoveryFilterProvider).availableTodayOnly,
          isTrue,
        );
        expect(find.textContaining('Clear'), findsOneWidget);

        await tester.tap(find.textContaining('Clear'));
        await tester.pumpAndSettle();
        expect(
          container.read(discoveryFilterProvider).hasActiveFilters,
          isFalse,
        );
      },
    );
  });

  group('BookAgainStrip & NextSlotBadge & ShimmerSkeleton', () {
    testWidgets(
      'BookAgainStrip renders completed visits and fires onBookAgain',
      (tester) async {
        final biz = DemoData.freshBusinesses.first;
        final completed = Booking(
          id: 'bk-strip-1',
          businessId: biz.id,
          clientId: DemoData.clientUserId,
          serviceName: 'Dental Checkup & Polish',
          staffName: 'Dr. Alexander Vance',
          bookingModel: 'slot_based',
          status: 'completed',
          totalPrice: 120,
          createdAt: DateTime.now().subtract(const Duration(days: 7)),
        );
        Booking? rebooked;

        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: BookAgainStrip(
                completedBookings: [completed],
                businessesById: {biz.id: biz},
                onBookAgain: (b) => rebooked = b,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Book Again'), findsWidgets);
        expect(find.textContaining('Dental Checkup & Polish'), findsOneWidget);

        await tester.tap(find.widgetWithText(ElevatedButton, 'Book Again'));
        await tester.pump();
        expect(rebooked?.id, 'bk-strip-1');
      },
    );

    testWidgets(
      'NextSlotBadge renders label and ShimmerSkeleton respects disableAnimations',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Scaffold(
                body: Column(
                  children: const [
                    NextSlotBadge(
                      slotInfo: NextAvailableSlotInfo(
                        label: 'Today 2:00 PM',
                        isToday: true,
                        isAvailable: true,
                      ),
                    ),
                    SizedBox(height: 12),
                    Expanded(child: DiscoveryCardSkeletonList(itemCount: 2)),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Today 2:00 PM'), findsOneWidget);
        expect(find.byType(ShimmerBox), findsWidgets);
      },
    );
  });
}
