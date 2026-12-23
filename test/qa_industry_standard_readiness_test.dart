// Gene - Dec, 23, 2026: regression tests covering RLS/Edge hardening, tracelet migration, RFC 5545 escaping, KPI accuracy, deep links, and WCAG map checks
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/constants/supabase_config.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/core/utils/app_error_formatter.dart';
import 'package:bookit/core/widgets/status_badge.dart';
import 'package:bookit/features/admin/presentation/tabs/payments_invoices_tab.dart';
import 'package:bookit/features/client_bookings/presentation/checkin_landing_screen.dart';
import 'package:bookit/features/client_bookings/presentation/client_bookings_screen.dart';
import 'package:bookit/features/discovery/presentation/widgets/discovery_map_view.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/business.dart';
import 'package:bookit/models/business_staff.dart';
import 'package:bookit/models/notification_item.dart';
import 'package:bookit/models/payment.dart';
import 'package:bookit/models/review.dart';
import 'package:bookit/models/service_address.dart';
import 'package:bookit/models/user_profile.dart';
import 'package:bookit/services/auth_service.dart';
import 'package:bookit/services/calendar_sync_service.dart';
import 'package:bookit/services/supabase_service.dart';

final _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

class _FakeHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeHttpClient();
}

class _FakeHttpClient implements HttpClient {
  @override
  bool autoUncompress = true;
  @override
  Duration? connectionTimeout;
  @override
  Duration idleTimeout = const Duration(seconds: 15);
  @override
  int? maxConnectionsPerHost;
  @override
  String? userAgent;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _FakeHttpClientRequest();
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeHttpClientRequest();
  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientRequest implements HttpClientRequest {
  @override
  final HttpHeaders headers = _FakeHttpHeaders();
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  int contentLength = -1;
  @override
  bool persistentConnection = false;
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();
  @override
  Future<HttpClientResponse> get done async => _FakeHttpClientResponse();
  @override
  Future<HttpClientResponse> close() async => _FakeHttpClientResponse();
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  void forEach(void Function(String name, List<String> values) action) {}
  @override
  String? value(String name) => null;
  @override
  List<String>? operator [](String name) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  @override
  int get statusCode => 200;
  @override
  String get reasonPhrase => 'OK';
  @override
  int get contentLength => _transparentPng.length;
  @override
  bool get isRedirect => false;
  @override
  bool get persistentConnection => false;
  @override
  List<RedirectInfo> get redirects => const [];
  @override
  final HttpHeaders headers = _FakeHttpHeaders();
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(_transparentPng).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _SignedOutAuthNotifier extends AuthNotifier {
  _SignedOutAuthNotifier() : super() {
    state = const AuthState(user: null);
  }
}

Future<void> _setViewport(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() async {
    await tester.binding.setSurfaceSize(null);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _FakeHttpOverrides();
  });

  setUp(() {
    SupabaseConfig.debugSimulateReleaseMode = false;
    SupabaseService.resetToDefaultData();
  });

  group('SQL Migration & Master Setup Hardening', () {
    test('new migration and master_setup.sql include RLS, RPC, and index fixes', () {
      final mig = File(
        'supabase/migrations/20261223000001_industry_standard_qa_hardening.sql',
      ).readAsStringSync();
      final master = File('supabase/master_setup.sql').readAsStringSync();

      for (final sql in [mig, master]) {
        expect(
          sql,
          contains('CREATE OR REPLACE FUNCTION public.is_platform_admin()'),
        );
        expect(
          sql,
          contains(
            'DROP POLICY IF EXISTS "Public profiles are viewable by authenticated users"',
          ),
        );
        expect(
          sql,
          contains(
            'DROP POLICY IF EXISTS "Assigned staff can update operational booking status"',
          ),
        );
        expect(
          sql,
          contains(
            'DROP POLICY IF EXISTS "Booking participants can insert safety incidents"',
          ),
        );
        expect(sql, contains('v_min_notice_cutoff'));
        expect(sql, contains('blocked_dates'));
        expect(sql, contains('reminder_24h_sent = NULL'));
        expect(sql, contains("b.status IN ('no_show', 'rejected')"));
        expect(sql, contains('idx_payments_unique_pending_booking_ref'));
        expect(sql, contains('idx_business_staff_user_active'));
        expect(sql, contains('idx_refunds_payment_id'));
        expect(sql, contains('https://bookit.genexis.dev'));
      }
    });
  });

  group('Edge Functions Hardening', () {
    test('all Edge Functions enforce POST guard, idempotency, timing-safe auth, and refund reconciliation', () {
      final shared = File('supabase/functions/_shared/stripe.ts')
          .readAsStringSync();
      expect(shared, contains('export function timingSafeEqual'));
      expect(shared, contains('export async function parseJsonBody'));
      final sharedActive = shared
          .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
          .split('\n')
          .where((l) => !l.trim().startsWith('//'))
          .join('\n');
      expect(
        sharedActive,
        isNot(contains("hostname.endsWith('.genexis.dev')")),
      );
      expect(
        sharedActive,
        contains("return parsed.hostname === 'bookit.genexis.dev';"),
      );

      final connect = File('supabase/functions/connect-onboarding/index.ts')
          .readAsStringSync();
      expect(connect, contains('status: 405'));
      expect(connect, contains('connect_acct_'));

      final checkout = File(
        'supabase/functions/create-checkout-session/index.ts',
      ).readAsStringSync();
      expect(checkout, contains('status: 405'));
      expect(checkout, contains('idempotencyKey'));
      expect(checkout, contains('already pending verification'));

      final webhook = File('supabase/functions/stripe-webhook/index.ts')
          .readAsStringSync();
      expect(webhook, contains("case 'charge.refunded':"));
      expect(webhook, contains("session.payment_status !== 'paid'"));
      expect(webhook, contains('payment_after_cancellation'));
      expect(
        webhook,
        contains("case 'checkout.session.async_payment_succeeded':"),
      );

      final refund = File('supabase/functions/process-refund/index.ts')
          .readAsStringSync();
      expect(refund, contains('status: 405'));
      expect(refund, contains("insRefErr.code === '23505'"));
      expect(refund, contains('isConnectCharge'));
      expect(refund, contains('refundParams.reverse_transfer = true'));

      final reminders = File('supabase/functions/dispatch-reminders/index.ts')
          .readAsStringSync();
      expect(reminders, contains('timingSafeEqual'));
      expect(reminders, contains('AbortSignal.timeout(8000)'));
      expect(reminders, contains('catch (err)'));
      expect(reminders, contains('.limit(200)'));
    });
  });

  group('Tracelet GPS Migration & Native Configs', () {
    test(
      'pubspec, geocoding service, Android, and iOS match tracelet policy',
      () {
        final pubspec = File('pubspec.yaml').readAsStringSync();
        expect(pubspec, contains('tracelet:'));
        expect(
          RegExp(r'^\s*geolocator\s*:', multiLine: true).hasMatch(pubspec),
          isFalse,
        );

        final geocoder = File('lib/services/location_geocoding_service.dart')
            .readAsStringSync();
        expect(geocoder, contains("import 'package:tracelet/tracelet.dart'"));
        expect(geocoder, contains('tl.Tracelet.getCurrentPosition'));

        final gradle = File('android/app/build.gradle.kts').readAsStringSync();
        expect(gradle, contains('minSdk = maxOf(flutter.minSdkVersion, 26)'));

        final manifest = File('android/app/src/main/AndroidManifest.xml')
            .readAsStringSync();
        expect(manifest, contains('xmlns:tools='));
        expect(manifest, contains('tools:node="remove"'));
        expect(manifest, contains('ACCESS_BACKGROUND_LOCATION'));

        final plist = File('ios/Runner/Info.plist').readAsStringSync();
        expect(plist, contains('NSLocationAlwaysAndWhenInUseUsageDescription'));
        expect(plist, contains('NSMotionUsageDescription'));
        expect(plist, contains('<string>location</string>'));
      },
    );
  });

  group('CalendarSyncService RFC 5545 & UTC', () {
    test('escapes commas, semicolons, backslashes, and formats Outlook UTC + daily Google dates', () {
      final dailyBooking = Booking(
        id: 'bk-daily-qa-1',
        businessId: 'biz-qa',
        clientId: 'cli-qa',
        bookingModel: 'daily',
        dateFrom: DateTime(2026, 12, 28),
        status: 'confirmed',
        totalPrice: 90.0,
        businessName: 'Studio A; North',
        serviceName: r'Day Pass, Wing \B',
        clientNotes: 'Line 1; with, comma\nLine 2',
        createdAt: DateTime.utc(2026, 12, 20, 9, 0),
      );
      final biz = Business(
        id: 'biz-qa',
        ownerId: 'own-qa',
        name: 'Studio A; North',
        slug: 'studio-a',
        category: 'Studio',
        bookingModel: BookingModelType.daily,
        address: '100 Main St',
        city: 'Makati',
      );

      final ics = CalendarSyncService.generateIcsContent(
        booking: dailyBooking,
        business: biz,
      );
      expect(ics, contains(r'SUMMARY:Day Pass\, Wing \\B at Studio A\; North'));
      expect(ics, contains(r'LOCATION:100 Main St\, Makati'));
      expect(ics, contains(r'Line 1\; with\, comma\nLine 2'));

      final gcal = CalendarSyncService.generateGoogleCalendarUrl(
        booking: dailyBooking,
        business: biz,
      );
      expect(gcal.queryParameters['dates'], equals('20261228/20261229'));

      final outlook = CalendarSyncService.generateOutlookCalendarUrl(
        booking: dailyBooking,
        business: biz,
      );
      expect(outlook.queryParameters['startdt'], endsWith('Z'));
      expect(outlook.queryParameters['enddt'], endsWith('Z'));
    });
  });

  group('AppErrorFormatter PostgreSQL Codes', () {
    test('formats 23P01 exclusion violation cleanly', () {
      const err = PostgrestException(
        message: 'conflicting key value violates exclusion constraint',
        code: '23P01',
      );
      expect(
        AppErrorFormatter.format(err, context: AppErrorContext.booking),
        equals(
          'This time slot is no longer available. Please select another time.',
        ),
      );
    });
  });

  group('Model Equality & hashCode', () {
    test('value equality matches across updated model classes', () {
      final now = DateTime.utc(2026, 12, 23, 8, 0);
      expect(
        UserProfile(
          id: 'u1',
          email: 'a@b.com',
          fullName: 'A',
          role: 'client',
          createdAt: now,
        ),
        equals(
          UserProfile(
            id: 'u1',
            email: 'a@b.com',
            fullName: 'A',
            role: 'client',
            createdAt: now,
          ),
        ),
      );
      expect(
        Payment(
          id: 'p1',
          bookingId: 'b1',
          businessId: 'bz1',
          clientId: 'u1',
          grossAmount: 100,
          netAmount: 97,
          createdAt: now,
        ),
        equals(
          Payment(
            id: 'p1',
            bookingId: 'b1',
            businessId: 'bz1',
            clientId: 'u1',
            grossAmount: 100,
            netAmount: 97,
            createdAt: now,
          ),
        ),
      );
      expect(
        const BusinessStaff(id: 's1', businessId: 'bz1', name: 'Staff'),
        equals(const BusinessStaff(id: 's1', businessId: 'bz1', name: 'Other')),
      );
      expect(
        Review(
          id: 'r1',
          businessId: 'bz1',
          clientId: 'u1',
          bookingId: 'bk1',
          rating: 5,
          comment: 'Great',
          createdAt: now,
        ),
        equals(
          Review(
            id: 'r1',
            businessId: 'bz1',
            clientId: 'u1',
            bookingId: 'bk1',
            rating: 5,
            comment: 'Great',
            createdAt: now,
          ),
        ),
      );
      expect(
        NotificationItem(
          id: 'n1',
          userId: 'u1',
          title: 'Hi',
          body: 'Body',
          type: 'info',
          isRead: false,
          createdAt: now,
        ),
        equals(
          NotificationItem(
            id: 'n1',
            userId: 'u1',
            title: 'Hi',
            body: 'Body',
            type: 'info',
            isRead: false,
            createdAt: now,
          ),
        ),
      );
      expect(
        const ServiceAddress(city: 'Taguig', barangay: 'Fort Bonifacio'),
        equals(
          const ServiceAddress(city: 'Taguig', barangay: 'Fort Bonifacio'),
        ),
      );
    });
  });

  group('Widget Regression Checks', () {
    testWidgets(
      'PaymentsInvoicesView excludes pending and failed payments from Gross Volume',
      (tester) async {
        await _setViewport(tester, const Size(1280, 900));
        final now = DateTime.now();
        final payments = [
          Payment(
            id: 'p-ok',
            bookingId: 'b1',
            businessId: 'biz',
            clientId: 'u1',
            grossAmount: 100,
            netAmount: 97,
            paymentStatus: 'succeeded',
            createdAt: now,
          ),
          Payment(
            id: 'p-pend',
            bookingId: 'b2',
            businessId: 'biz',
            clientId: 'u2',
            grossAmount: 200,
            netAmount: 200,
            paymentStatus: 'pending',
            createdAt: now,
          ),
          Payment(
            id: 'p-fail',
            bookingId: 'b3',
            businessId: 'biz',
            clientId: 'u3',
            grossAmount: 300,
            netAmount: 300,
            paymentStatus: 'failed',
            createdAt: now,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: Scaffold(
              body: PaymentsInvoicesView(
                payments: payments,
                businessId: 'biz',
                stripeConnected: true,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('1 settled, 1 pending'), findsOneWidget);
        expect(find.text('\$100.00'), findsWidgets);
      },
    );

    testWidgets('StatusBadge renders no_show and failed with semantic labels', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: const Scaffold(
              body: Column(
                children: [
                  StatusBadge(status: 'no_show'),
                  StatusBadge(status: 'failed'),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('No-Show'), findsOneWidget);
        expect(find.text('Failed'), findsOneWidget);
        expect(find.bySemanticsLabel('Status: No-Show'), findsOneWidget);
        expect(find.bySemanticsLabel('Status: Failed'), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('ClientBookingsScreen shows Stripe return banners', (
      tester,
    ) async {
      await _setViewport(tester, const Size(430, 860));
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: const ClientBookingsScreen(paymentReturnStatus: 'success'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('Payment received'), findsOneWidget);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: const ClientBookingsScreen(paymentReturnStatus: 'cancelled'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('Checkout was cancelled'), findsOneWidget);
    });

    testWidgets(
      'CheckInLandingScreen shows check-in action for staff and sign-in gate in release mode',
      (tester) async {
        await _setViewport(tester, const Size(430, 860));
        final adminContainer = ProviderContainer();
        addTearDown(adminContainer.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: adminContainer,
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: const CheckInLandingScreen(bookingId: 'bk-demo-1'),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Check In Guest Now'), findsOneWidget);

        SupabaseConfig.debugSimulateReleaseMode = true;
        addTearDown(() => SupabaseConfig.debugSimulateReleaseMode = false);
        final unauthContainer = ProviderContainer(
          overrides: [
            authProvider.overrideWith((ref) => _SignedOutAuthNotifier()),
          ],
        );
        addTearDown(unauthContainer.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: unauthContainer,
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: const CheckInLandingScreen(bookingId: 'unknown-pass'),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Sign In to Verify Pass'), findsWidgets);
      },
    );

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'DiscoveryMapView passes WCAG guidelines in ${mode.name} mode',
        (tester) async {
          await _setViewport(tester, const Size(1280, 720));
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(
                const MethodChannel('plugins.flutter.io/path_provider'),
                (call) async {
                  if (call.method == 'getApplicationCacheDirectory') {
                    return Directory.systemTemp.path;
                  }
                  throw MissingPluginException(call.method);
                },
              );
          addTearDown(() {
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(
                  const MethodChannel('plugins.flutter.io/path_provider'),
                  null,
                );
          });
          final semantics = tester.ensureSemantics();
          try {
            final container = ProviderContainer();
            addTearDown(container.dispose);

            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: container,
                child: MaterialApp(
                  theme: NeumorphicTheme.lightTheme,
                  darkTheme: NeumorphicTheme.darkTheme,
                  themeMode: mode,
                  home: Scaffold(
                    body: DiscoveryMapView(
                      businesses: DemoData.freshBusinesses,
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));

            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          } finally {
            semantics.dispose();
          }
        },
      );
    }
  });
}
