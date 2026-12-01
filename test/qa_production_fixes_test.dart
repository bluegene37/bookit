// Gene - December, 2, 2026: Production QA Remediation Regression Test Suite covering all P0/P1/P2 fixes
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:bookit/core/constants/supabase_config.dart';
import 'package:bookit/core/router/app_router.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/business.dart';
import 'package:bookit/models/payment.dart';
import 'package:bookit/models/review.dart';
import 'package:bookit/models/service_address.dart';
import 'package:bookit/services/auth_service.dart';
import 'package:bookit/services/booking_service.dart';
import 'package:bookit/services/business_service.dart';
import 'package:bookit/services/calendar_sync_service.dart';
import 'package:bookit/services/payment_service.dart';
import 'package:bookit/features/admin/presentation/business_settings_tab.dart';
import 'package:bookit/features/admin/presentation/dashboard_overview_tab.dart';
import 'package:bookit/features/admin/presentation/widgets/refund_dialog.dart';
import 'package:bookit/features/auth/presentation/profile_screen.dart';

class _FailingPaymentService extends PaymentService {
  _FailingPaymentService()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'placeholder-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  @override
  Future<void> processRefund({
    required String paymentId,
    required String bookingId,
    required double amount,
    required String reason,
    String? createdBy,
  }) async {
    throw Exception('Stripe refund declined: charge already disputed');
  }
}

void main() {
  group('1. Data Models & Serialization Hardening (#2, #3, #18, #32, #38)', () {
    test('Booking.toJson() serializes all TIMESTAMPTZ fields in UTC and copyWith clears holdExpiresAt', () {
      final localStart = DateTime(2026, 12, 10, 14, 30);
      final localEnd = DateTime(2026, 12, 10, 15, 30);
      final hold = DateTime(2026, 12, 10, 14, 15);
      final booking = Booking(
        id: '11111111-1111-4111-8111-111111111111',
        businessId: '22222222-2222-4222-8222-222222222222',
        clientId: '33333333-3333-4333-8333-333333333333',
        bookingModel: 'slot_based',
        startTime: localStart,
        endTime: localEnd,
        holdExpiresAt: hold,
        totalPrice: 1200.0,
        currency: 'PHP',
        createdAt: localStart,
      );

      final json = booking.toJson();
      expect((json['start_time'] as String).endsWith('Z'), isTrue);
      expect((json['end_time'] as String).endsWith('Z'), isTrue);
      expect((json['hold_expires_at'] as String).endsWith('Z'), isTrue);
      expect((json['created_at'] as String).endsWith('Z'), isTrue);

      final cleared = booking.copyWith(clearHoldExpiresAt: true);
      expect(cleared.holdExpiresAt, isNull);
    });

    test('Review.toJson() omits non-UUID synthetic IDs and preserves RFC 4122 UUIDs', () {
      final legacyRev = Review(
        id: 'rev-1700000000000',
        businessId: '22222222-2222-4222-8222-222222222222',
        clientId: '33333333-3333-4333-8333-333333333333',
        bookingId: '66666666-6666-4666-8666-666666666666',
        rating: 5,
        createdAt: DateTime(2026, 12, 2, 10, 0),
      );
      expect(legacyRev.toJson().containsKey('id'), isFalse);

      final validRev = Review(
        id: '44444444-4444-4444-8444-444444444444',
        businessId: '22222222-2222-4222-8222-222222222222',
        clientId: '33333333-3333-4333-8333-333333333333',
        bookingId: '66666666-6666-4666-8666-666666666666',
        rating: 5,
        createdAt: DateTime(2026, 12, 2, 10, 0),
      );
      expect(
        validRev.toJson()['id'],
        equals('44444444-4444-4444-8444-444444444444'),
      );
      expect((validRev.toJson()['created_at'] as String).endsWith('Z'), isTrue);
    });

    test('HomeServiceGeoHelper rejects single-letter city bypass and enforces max_radius_km even when city matches', () {
      const cfg = <String, dynamic>{
        'covered_cities': ['Makati', 'Taguig'],
        'max_radius_km': 15.0,
        'free_radius_km': 3.0,
        'per_km_fee': 25.0,
      };

      // Single-letter city 'a' must NOT falsely match 'Makati'
      expect(
        HomeServiceGeoHelper.isWithinCoverage(
          distanceKm: null,
          city: 'a',
          serviceAreaConfig: cfg,
        ),
        isFalse,
      );

      // Matching city name but 80km away MUST still fail max_radius_km
      expect(
        HomeServiceGeoHelper.isWithinCoverage(
          distanceKm: 80.0,
          city: 'Makati',
          serviceAreaConfig: cfg,
        ),
        isFalse,
      );

      // Valid covered city within radius passes
      expect(
        HomeServiceGeoHelper.isWithinCoverage(
          distanceKm: 5.0,
          city: 'Makati',
          serviceAreaConfig: cfg,
        ),
        isTrue,
      );
    });

    test('sanitizeInternalRedirect neutralizes open redirects while allowing safe internal routes', () {
      expect(sanitizeInternalRedirect('/my-bookings'), equals('/my-bookings'));
      expect(
        sanitizeInternalRedirect('/book/biz-1?service=s1'),
        equals('/book/biz-1?service=s1'),
      );
      expect(
        sanitizeInternalRedirect('https://evil.example.com/phish'),
        isNull,
      );
      expect(sanitizeInternalRedirect('//evil.example.com/phish'), isNull);
      expect(sanitizeInternalRedirect('/\\evil.example.com'), isNull);
      expect(sanitizeInternalRedirect('javascript:alert(1)'), isNull);
      expect(sanitizeInternalRedirect('   '), isNull);
    });

    test('CalendarSyncService generates valid UTF-8 RFC 5545 ICS with exclusive DTEND on daily events', () {
      final dailyBooking = Booking(
        id: '55555555-5555-4555-8555-555555555555',
        businessId: 'biz-1',
        clientId: 'cli-1',
        bookingModel: 'daily',
        businessName: 'Manila Spa — Makati',
        serviceName: 'Day Pass ₱1,500',
        dateFrom: DateTime(2026, 12, 15),
        dateTo: DateTime(2026, 12, 15),
        totalPrice: 1500.0,
        currency: 'PHP',
        createdAt: DateTime(2026, 12, 2),
      );

      final ics = CalendarSyncService.generateIcsContent(booking: dailyBooking);
      expect(ics, contains('DTSTART;VALUE=DATE:20261215'));
      // RFC 5545 exclusive end date for single-day event on Dec 15 must be Dec 16
      expect(ics, contains('DTEND;VALUE=DATE:20261216'));
      expect(ics, contains('Manila Spa'));
    });
  });

  group('2. Security, Configuration & Static Hardening Checks (#4-#9, #14, #21, #26, #31, #41)', () {
    test('SupabaseConfig contains no hardcoded live credentials and treats empty/HTTPS safely', () {
      expect(SupabaseConfig.projectRef, isEmpty);
      expect(SupabaseConfig.supabaseUrl, isEmpty);
      expect(SupabaseConfig.supabaseAnonKey, isEmpty);
      expect(SupabaseConfig.isSecureUrl, isTrue);
    });

    test('Hardening SQL migration defines required RLS, triggers, concurrency constraints & atomic RPCs', () {
      final sql = File(
        'supabase/migrations/20261202000001_production_qa_hardening.sql',
      ).readAsStringSync();
      expect(sql, contains('trg_protect_business_privileged_fields'));
      expect(sql, contains('trg_protect_staff_kyc_fields'));
      expect(sql, contains('trg_enforce_booking_insert_integrity'));
      expect(sql, contains('expire_stale_payment_holds'));
      expect(sql, contains('no_overlapping_date_range_bookings'));
      expect(sql, contains('record_pos_balance_collection'));
      expect(sql, contains('create_business_with_starter_pack'));
      expect(sql, contains('idx_payments_unique_stripe_session'));
      expect(sql, contains('kyc-documents'));
      expect(sql, contains('booking-evidence'));
    });

    test('Edge Functions enforce async webhook verification, strict CORS, refund IDOR guard & idempotency', () {
      final shared = File('supabase/functions/_shared/stripe.ts')
          .readAsStringSync();
      expect(shared.contains("endsWith('.vercel.app')"), isFalse);
      expect(shared, contains('getCorsHeaders'));

      final webhook = File('supabase/functions/stripe-webhook/index.ts')
          .readAsStringSync();
      expect(webhook, contains('constructEventAsync'));

      final checkout = File(
        'supabase/functions/create-checkout-session/index.ts',
      ).readAsStringSync();
      expect(checkout, contains('pending_verification'));
      expect(checkout, contains('401'));

      final refund = File('supabase/functions/process-refund/index.ts')
          .readAsStringSync();
      expect(refund, contains('idempotencyKey'));
      expect(refund, contains('payment.booking_id !== booking.id'));

      final connect = File('supabase/functions/connect-onboarding/index.ts')
          .readAsStringSync();
      expect(connect, contains('login_link'));
    });

    test('Android, iOS, and CI production configurations are complete', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android.permission.INTERNET'));
      expect(manifest, contains('android.permission.CAMERA'));
      expect(manifest, contains('android.permission.ACCESS_FINE_LOCATION'));
      expect(manifest, contains('<queries>'));

      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('isMinifyEnabled = true'));
      expect(gradle, contains('key.properties'));

      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('NSCameraUsageDescription'));
      expect(plist, contains('NSLocationWhenInUseUsageDescription'));
      expect(plist, contains('<string>BookIt</string>'));

      final ci = File('.github/workflows/ci.yml').readAsStringSync();
      expect(ci, contains('flutter analyze'));
      expect(ci, contains('flutter test'));
      expect(ci, contains('flutter build web --release'));
    });
  });

  group('3. Widget Regression Tests (#11, #12, #15, #39, #45)', () {
    testWidgets(
      'BusinessSettingsTab resyncs form fields when switching between businesses (#11)',
      (tester) async {
        const bizA = Business(
          id: 'biz-a',
          ownerId: 'owner-1',
          name: 'Alpha Wellness Studio',
          slug: 'alpha-wellness',
          category: 'wellness',
          bookingModel: BookingModelType.slotBased,
        );
        const bizB = Business(
          id: 'biz-b',
          ownerId: 'owner-1',
          name: 'Beta Auto Detailing',
          slug: 'beta-auto',
          category: 'automotive',
          bookingModel: BookingModelType.slotBased,
        );

        final selected = ValueNotifier<Business>(bizA);
        addTearDown(selected.dispose);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: ValueListenableBuilder<Business>(
                  valueListenable: selected,
                  builder: (_, biz, _) => BusinessSettingsTab(business: biz),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Alpha Wellness Studio'), findsWidgets);

        selected.value = bizB;
        await tester.pumpAndSettle();
        expect(find.text('Beta Auto Detailing'), findsWidgets);
      },
    );

    testWidgets(
      'RefundDialog surfaces live PaymentService errors and formats PHP currency (#12, #39)',
      (tester) async {
        final phpPayment = Payment(
          id: 'pay-php-1',
          bookingId: 'bk-php-1',
          businessId: 'biz-1',
          clientId: 'cli-1',
          grossAmount: 1500.0,
          netAmount: 1450.0,
          currency: 'php',
          paymentMethod: 'gcash',
          createdAt: DateTime(2026, 12, 2),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              paymentServiceProvider.overrideWithValue(
                _FailingPaymentService(),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(body: RefundDialog(payment: phpPayment)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Shows real payment channel + PHP currency symbol instead of hardcoded Stripe & $
        expect(
          find.textContaining('GCash Transaction #pay-php-1'),
          findsOneWidget,
        );
        expect(find.textContaining('₱1500.00'), findsWidgets);

        await tester.tap(find.text('Process Refund'));
        await tester.pumpAndSettle();

        // Error must be visible inside dialog (dialog must NOT silently pop as success!)
        expect(find.text('Issue Refund'), findsOneWidget);
        expect(find.byIcon(Icons.error_outline), findsOneWidget);
      },
    );

    testWidgets(
      'DashboardOverviewTab shows truthful zero metrics for a new business with 0 bookings (#15)',
      (tester) async {
        const emptyBiz = Business(
          id: 'biz-brand-new',
          ownerId: 'owner-1',
          name: 'Brand New Studio',
          slug: 'brand-new-studio',
          category: 'wellness',
          bookingModel: BookingModelType.slotBased,
        );

        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              adminBookingsProvider(emptyBiz.id).overrideWithValue(const []),
              businessPaymentsProvider(emptyBiz.id)
                  .overrideWith((ref) => Stream.value(const <Payment>[])),
              businessServicesProvider(emptyBiz.id)
                  .overrideWith((ref) async => const []),
              businessStaffProvider(emptyBiz.id)
                  .overrideWith((ref) async => const []),
            ],
            child: const MaterialApp(
              home: Scaffold(body: DashboardOverviewTab(business: emptyBiz)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Must NOT fabricate $3,850 revenue, 24 bookings, 78.5% occupancy, or +14.2% growth
        expect(find.text('\$3,850'), findsNothing);
        expect(find.text('78.5%'), findsNothing);
        expect(find.textContaining('+14.2%'), findsNothing);
        expect(find.text('\$0'), findsWidgets);
        expect(find.text('0.0%'), findsOneWidget);
      },
    );

    testWidgets(
      'ProfileScreen exposes Privacy Policy, Terms of Service, and Account Deletion when signed in (#45)',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(authProvider.notifier).loginAsDemoClient();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: ProfileScreen()),
          ),
        );
        await tester.pumpAndSettle();

        final legalHeader = find.text('Legal & Privacy');
        await tester.scrollUntilVisible(legalHeader, 200);
        expect(legalHeader, findsOneWidget);
        expect(find.text('Privacy Policy'), findsOneWidget);
        expect(find.text('Terms of Service'), findsOneWidget);
        expect(find.text('Delete Account & Data'), findsOneWidget);

        await tester.tap(find.text('Privacy Policy'));
        await tester.pumpAndSettle();
        expect(find.text('BookIt Privacy Policy'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
      },
    );
  });
}
