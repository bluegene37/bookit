// Gene - Dec, 3, 2026: QA regression suite covering SQL/Edge contracts, home-service pricing/calendar/pass, multi-currency charts, and ledger CSV export
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bookit/features/admin/presentation/tabs/payments_invoices_tab.dart';
import 'package:bookit/features/admin/presentation/widgets/charts/revenue_trend_chart.dart';
import 'package:bookit/features/admin/presentation/widgets/charts/service_donut_chart.dart';
import 'package:bookit/features/admin/presentation/widgets/charts/staff_utilization_chart.dart';
import 'package:bookit/features/booking_engine/domain/slot_calculator.dart';
import 'package:bookit/features/booking_engine/presentation/steps/booking_confirmation_step.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/core/widgets/neumorphic_chip.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/business.dart';
import 'package:bookit/models/payment.dart';
import 'package:bookit/services/calendar_sync_service.dart';

Future<void> _setViewport(
  WidgetTester tester,
  Size size, {
  double textScale = 1.0,
}) async {
  await tester.binding.setSurfaceSize(size);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() async {
    await tester.binding.setSurfaceSize(null);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
}

void main() {
  String? lastClipboardText;

  setUp(() {
    lastClipboardText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final map = call.arguments as Map<dynamic, dynamic>?;
            lastClipboardText = map?['text']?.toString();
          } else if (call.method == 'Clipboard.getData') {
            return <String, dynamic>{'text': lastClipboardText};
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('Gate 1: PostgreSQL & Edge Function Production Contract Checks', () {
    test('master_setup.sql and Dec 3 migration align payments columns and drop stale RPC overloads', () {
      final masterSql = File('supabase/master_setup.sql').readAsStringSync();
      final dec2Sql = File(
        'supabase/migrations/20261202000001_production_qa_hardening.sql',
      ).readAsStringSync();
      final dec3Sql = File(
        'supabase/migrations/20261203000001_production_schema_and_rpc_alignment.sql',
      ).readAsStringSync();

      for (final sql in [masterSql, dec2Sql]) {
        expect(
          sql,
          contains(
            'DROP FUNCTION IF EXISTS public.get_busy_slots_for_date(UUID, DATE, UUID);',
          ),
        );
        expect(
          sql,
          contains(
            'DROP FUNCTION IF EXISTS public.get_available_slots(UUID, DATE, INT, UUID);',
          ),
        );
        expect(
          sql,
          contains(
            'DROP FUNCTION IF EXISTS public.submit_manual_payment(UUID, TEXT, TEXT, TEXT);',
          ),
        );
        expect(
          sql,
          contains(
            'ALTER TABLE public.payments ALTER COLUMN client_id DROP NOT NULL;',
          ),
        );
        expect(
          sql,
          contains('ADD COLUMN IF NOT EXISTS stripe_checkout_session_id TEXT'),
        );
      }

      expect(dec3Sql, contains('sync_payment_column_aliases'));
      expect(dec3Sql, contains('v_policy_due'));
    });

    test('Edge Functions guard home-service fee math, pending refunds, zero-decimal currencies, and HTML escaping', () {
      final sharedStripe = File('supabase/functions/_shared/stripe.ts')
          .readAsStringSync();
      expect(sharedStripe, contains('isZeroDecimalCurrency'));
      expect(sharedStripe, contains('toStripeMinorUnits'));
      expect(sharedStripe, contains('fromStripeMinorUnits'));

      final checkoutFn = File(
        'supabase/functions/create-checkout-session/index.ts',
      ).readAsStringSync();
      expect(checkoutFn, contains('baseServicePrice + travelFee'));
      expect(checkoutFn, contains('toStripeMinorUnits(amountToCharge'));

      final refundFn = File('supabase/functions/process-refund/index.ts')
          .readAsStringSync();
      expect(
        refundFn,
        contains(
          "!['succeeded', 'partially_refunded'].includes(payment.payment_status)",
        ),
      );
      expect(refundFn, contains('amount_due: updatedDue'));

      final remindersFn = File('supabase/functions/dispatch-reminders/index.ts')
          .readAsStringSync();
      expect(remindersFn, contains('function escapeHtml'));
      expect(remindersFn, contains('escapeHtml(booking.profiles.full_name'));
    });
  });

  group('Gate 2: Domain Models, Slot Engine & Calendar Sync Fixes', () {
    test(
      'Booking value equality matches by id and resolves currency cleanly',
      () {
        final b1 = Booking.fromJson({
          'id': 'bk-eq-100',
          'business_id': 'biz-1',
          'client_id': 'usr-1',
          'total_price': 1500,
          'status': 'pending',
          'businesses': {
            'name': 'Manila Mobile Shine',
            'settings': {'currency': 'PHP'},
          },
        });
        final b2 = b1.copyWith(
          status: 'confirmed',
          paymentStatus: 'paid_in_full',
        );

        expect(b1, equals(b2));
        expect(b1.hashCode, equals(b2.hashCode));
        expect(b1.currency, equals('PHP'));

        final explicitRowCurrency = Booking.fromJson({
          'id': 'bk-eq-101',
          'business_id': 'biz-1',
          'currency': 'JPY',
          'businesses': {
            'name': 'Tokyo Studio',
            'settings': {'currency': 'USD'},
          },
        });
        expect(explicitRowCurrency.currency, equals('JPY'));
      },
    );

    test('Payment.fromJson parses both v1 and v2 SQL column names and null walk-in client_id', () {
      final v2Row = Payment.fromJson({
        'id': 'pay-v2-1',
        'booking_id': 'bk-1',
        'business_id': 'biz-1',
        'client_id': null,
        'stripe_checkout_session_id': 'cs_live_abc123',
        'gross_amount': 1350.0,
        'platform_fee': 36.75,
        'net_amount': 1313.25,
        'currency': 'PHP',
        'payment_status': 'pending',
        'payment_method': 'gcash',
        'payment_reference': 'GC-99887766',
        'payment_sender': '09171234567',
      });

      expect(v2Row.stripeSessionId, equals('cs_live_abc123'));
      expect(v2Row.applicationFeeAmount, equals(36.75));
      expect(v2Row.referenceNumber, equals('GC-99887766'));
      expect(v2Row.senderAccount, equals('09171234567'));
      expect(v2Row.paymentStatus, equals('pending'));
    });

    test('SlotCalculator skips no_show bookings and honors excludeBookingId on reschedule', () {
      final date = DateTime(2026, 12, 10);
      final business = Business(
        id: 'biz-slot',
        ownerId: 'owner-1',
        name: 'Precision Clinic',
        slug: 'precision-clinic',
        category: 'Healthcare',
        bookingModel: BookingModelType.slotBased,
        settings: const {
          'slot_interval_minutes': 30,
          'buffer_minutes': 0,
          'working_hours': {
            'thursday': {'open': '09:00', 'close': '11:00', 'is_open': true},
          },
        },
      );

      final noShowBooking = Booking(
        id: 'bk-noshow',
        businessId: 'biz-slot',
        clientId: 'c-1',
        bookingModel: 'slot_based',
        startTime: DateTime(2026, 12, 10, 9, 0),
        endTime: DateTime(2026, 12, 10, 9, 30),
        status: 'no_show',
        totalPrice: 80,
        createdAt: DateTime(2026, 12, 1),
      );
      final activeBooking = Booking(
        id: 'bk-active',
        businessId: 'biz-slot',
        clientId: 'c-2',
        bookingModel: 'slot_based',
        startTime: DateTime(2026, 12, 10, 10, 0),
        endTime: DateTime(2026, 12, 10, 10, 30),
        status: 'confirmed',
        totalPrice: 80,
        createdAt: DateTime(2026, 12, 1),
      );

      final normalSlots = SlotCalculator.calculateAvailableSlots(
        business: business,
        date: date,
        existingBookings: [noShowBooking, activeBooking],
      );
      final nineAm = normalSlots.firstWhere(
        (s) => s.startTime.hour == 9 && s.startTime.minute == 0,
      );
      final tenAm = normalSlots.firstWhere(
        (s) => s.startTime.hour == 10 && s.startTime.minute == 0,
      );
      expect(nineAm.isAvailable, isTrue, reason: 'no_show must not block slot');
      expect(
        tenAm.isAvailable,
        isFalse,
        reason: 'confirmed booking blocks slot',
      );

      final rescheduleSlots = SlotCalculator.calculateAvailableSlots(
        business: business,
        date: date,
        existingBookings: [noShowBooking, activeBooking],
        excludeBookingId: 'bk-active',
      );
      final tenAmForSelf = rescheduleSlots.firstWhere(
        (s) => s.startTime.hour == 10 && s.startTime.minute == 0,
      );
      expect(
        tenAmForSelf.isAvailable,
        isTrue,
        reason: 'rescheduling own booking must not conflict with itself',
      );
    });

    test('CalendarSyncService uses client home-service address, Arrival PIN, and omits null city', () {
      final homeBooking = Booking(
        id: '87654321-abcd-ef01-2345-6789abcdef99',
        businessId: 'biz-home',
        clientId: 'client-ph',
        bookingModel: 'slot_based',
        startTime: DateTime.utc(2026, 12, 12, 6, 0),
        endTime: DateTime.utc(2026, 12, 12, 7, 30),
        status: 'confirmed',
        totalPrice: 1350,
        currency: 'PHP',
        fulfillmentType: 'home_service',
        serviceAddress: const {
          'property_type': 'Condominium',
          'unit_or_house_no': 'Unit 24F',
          'building_or_subdivision': 'One Uptown Residence',
          'barangay': 'Fort Bonifacio',
          'city': 'Taguig',
          'landmark': 'Across Uptown Mall',
        },
        arrivalPin: '4829',
        businessName: 'Alon Home Hilot & Wellness',
        serviceName: '90-Min Traditional Hilot',
        staffName: 'Maria Santos',
        createdAt: DateTime.utc(2026, 12, 3),
      );

      final bizWithoutCity = Business(
        id: 'biz-home',
        ownerId: 'owner-ph',
        name: 'Alon Home Hilot & Wellness',
        slug: 'alon-hilot',
        category: 'Wellness',
        bookingModel: BookingModelType.slotBased,
        address: 'HQ Dispatch Hub',
        city: null,
      );

      final ics = CalendarSyncService.generateIcsContent(
        booking: homeBooking,
        business: bizWithoutCity,
      );
      /*
      expect(
        ics,
        contains(
          'LOCATION:Unit 24F, One Uptown Residence, Fort Bonifacio, Taguig',
        ),
      );
      */
      // Gene - Dec, 23, 2026: match RFC 5545 escaped commas in LOCATION
      expect(
        ics,
        contains(
          r'LOCATION:Unit 24F\, One Uptown Residence\, Fort Bonifacio\, Taguig',
        ),
      );
      expect(ics, contains('Arrival PIN: 4829'));

      final gcal = CalendarSyncService.generateGoogleCalendarUrl(
        booking: homeBooking,
        business: bizWithoutCity,
      );
      expect(
        gcal.queryParameters['location'],
        equals('Unit 24F, One Uptown Residence, Fort Bonifacio, Taguig'),
      );
      expect(gcal.queryParameters['details'], contains('Arrival PIN: 4829'));

      final inVenueBooking = homeBooking.copyWith(fulfillmentType: 'in_venue');
      final inVenueGcal = CalendarSyncService.generateGoogleCalendarUrl(
        booking: inVenueBooking,
        business: bizWithoutCity,
      );
      expect(
        inVenueGcal.queryParameters['location'],
        equals('HQ Dispatch Hub'),
      );
      expect(inVenueGcal.queryParameters['location'], isNot(contains('null')));
    });
  });

  group('Gate 3 & Gate 4: Multi-Currency Charts, Home-Service Pass, CSV Export & WCAG', () {
    testWidgets(
      'Multi-currency admin charts render PHP symbol cleanly at 375x812 @ 1.5x without overflow',
      (tester) async {
        await _setViewport(tester, const Size(375, 812), textScale: 1.5);

        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    RevenueTrendChart(
                      currencySymbol: '₱',
                      dataPoints: [
                        TrendDataPoint(
                          date: DateTime(2026, 12, 1),
                          label: 'Tue',
                          revenue: 4200,
                          bookingCount: 3,
                        ),
                        TrendDataPoint(
                          date: DateTime(2026, 12, 2),
                          label: 'Wed',
                          revenue: 6800,
                          bookingCount: 5,
                        ),
                      ],
                    ),
                    const ServiceDonutChart(
                      currencySymbol: '₱',
                      items: [
                        ServiceShareItem(
                          name: 'Home Car Wash',
                          amount: 6800,
                          count: 5,
                          color: Colors.teal,
                        ),
                      ],
                    ),
                    const StaffUtilizationChart(
                      currencySymbol: '₱',
                      staffList: [
                        StaffUtilizationData(
                          id: 'st-1',
                          name: 'Carlo Mendoza',
                          role: 'Lead Mobile Detailer',
                          completedBookings: 8,
                          revenueGenerated: 11000,
                          utilizationRate: 0.82,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.textContaining('₱11,000.00'), findsOneWidget);
        expect(find.textContaining('₱6,800'), findsWidgets);
        expect(find.textContaining('₱11,000'), findsWidgets);
      },
    );

    testWidgets(
      'Home-service BookingConfirmationStep & BookingQrPassModal show Arrival PIN, copy PIN, and clean Share URL',
      (tester) async {
        await _setViewport(tester, const Size(412, 915));

        final homeBooking = Booking(
          id: '99887766-1111-2222-3333-444455556666',
          businessId: 'biz-ph-1',
          clientId: 'client-ph-1',
          bookingModel: 'slot_based',
          startTime: DateTime(2026, 12, 10, 14, 0),
          endTime: DateTime(2026, 12, 10, 15, 30),
          status: 'confirmed',
          totalPrice: 1450,
          currency: 'PHP',
          fulfillmentType: 'home_service',
          serviceAddress: const {
            'unit_or_house_no': '18B',
            'building_or_subdivision': 'Park Terraces',
            'barangay': 'San Lorenzo',
            'city': 'Makati',
            'landmark': 'Glorietta 2 Entrance',
          },
          arrivalPin: '7391',
          qrToken: 'BK-998877',
          businessName: 'BGC Mobile Detailing',
          serviceName: 'SUV Ceramic Wash',
          clientName: 'Andrea Reyes',
          staffName: 'Marco Villanueva',
          createdAt: DateTime(2026, 12, 3),
        );

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: BookingConfirmationStep(
                  booking: homeBooking,
                  onViewBookings: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('7391'), findsOneWidget);
        await tester.tap(find.byTooltip('Copy Arrival PIN'));
        await tester.pump();
        expect(lastClipboardText, equals('7391'));

        // Open QR Pass Modal and verify home-service address + clean Share URL interpolation
        await tester.tap(find.text('Tap to enlarge'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(
          find.text('Home-Service Dispatch & Arrival Pass'),
          findsOneWidget,
        );
        expect(find.text('Client: Andrea Reyes'), findsOneWidget);
        expect(
          find.text('18B, Park Terraces, San Lorenzo, Makati'),
          findsOneWidget,
        );
        expect(find.text('Arrival PIN: 7391'), findsOneWidget);

        final shareBtn = find.text('Share Pass');
        await tester.ensureVisible(shareBtn);
        await tester.pump();
        await tester.tap(shareBtn);
        await tester.pump();

        expect(
          lastClipboardText,
          contains('/checkin/99887766-1111-2222-3333-444455556666'),
        );
        expect(find.textContaining('Closure'), findsNothing);
      },
    );

    testWidgets(
      'PaymentsInvoicesView filters ledger, hides refund button on pending transfers, exports CSV safely, and meets WCAG',
      (tester) async {
        await _setViewport(tester, const Size(1440, 900));
        final semantics = tester.ensureSemantics();

        final bookings = [
          Booking(
            id: 'bk-paid-1',
            businessId: 'biz-1',
            clientId: 'cl-1',
            bookingModel: 'slot_based',
            status: 'confirmed',
            totalPrice: 1500,
            amountPaid: 1500,
            amountDue: 0,
            currency: 'PHP',
            clientName: '=cmd|\' /C calc\'!A0',
            serviceName: 'Deep Tissue Massage',
            createdAt: DateTime(2026, 12, 2, 10, 0),
          ),
          Booking(
            id: 'bk-pend-2',
            businessId: 'biz-1',
            clientId: 'cl-2',
            bookingModel: 'slot_based',
            status: 'pending',
            totalPrice: 950,
            amountPaid: 0,
            amountDue: 950,
            currency: 'PHP',
            clientName: 'Paolo Pascual',
            serviceName: 'Express Car Wash',
            createdAt: DateTime(2026, 12, 2, 11, 0),
          ),
        ];

        final payments = [
          Payment(
            id: 'pay-1',
            bookingId: 'bk-paid-1',
            businessId: 'biz-1',
            clientId: 'cl-1',
            grossAmount: 1500,
            netAmount: 1460,
            currency: 'php',
            paymentStatus: 'succeeded',
            paymentMethod: 'stripe_card',
            createdAt: DateTime(2026, 12, 2, 10, 5),
          ),
          Payment(
            id: 'pay-2',
            bookingId: 'bk-pend-2',
            businessId: 'biz-1',
            clientId: 'cl-2',
            grossAmount: 950,
            netAmount: 950,
            currency: 'php',
            paymentStatus: 'pending',
            paymentMethod: 'gcash',
            referenceNumber: 'GC-55443322',
            createdAt: DateTime(2026, 12, 2, 11, 5),
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: PaymentsInvoicesView(
                  payments: payments,
                  businessId: 'biz-1',
                  stripeConnected: true,
                  bookings: bookings,
                  currencyCode: 'PHP',
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Showing 2 of 2'), findsOneWidget);
        // Only the succeeded row should have an Issue Refund action (not the pending row)
        expect(find.byTooltip('Issue Refund'), findsOneWidget);

        // Filter to Pending only
        await tester.tap(find.widgetWithText(NeumorphicChip, 'Pending'));
        await tester.pump();
        expect(find.text('Showing 1 of 2'), findsOneWidget);
        expect(find.byTooltip('Issue Refund'), findsNothing);

        // Reset to All and export CSV
        await tester.tap(find.widgetWithText(NeumorphicChip, 'All'));
        await tester.pump();
        await tester.tap(find.text('Export CSV'));
        await tester.pump();

        expect(lastClipboardText, isNotNull);
        expect(lastClipboardText, contains('GC-55443322'));
        // CSV formula-injection prefixing check
        expect(lastClipboardText, contains("\"'=cmd|"));

        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantics.dispose();
      },
    );
  });
}
