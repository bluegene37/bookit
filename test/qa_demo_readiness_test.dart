// Gene - Dec, 19, 2026: regression tests for demo blockers (chart overflow, closed-day defaults, map clustering, checkin route, mobile header)
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/theme/neumorphic_theme.dart';
import 'package:bookit/features/admin/presentation/tabs/live_reception_queue_tab.dart';
import 'package:bookit/features/admin/presentation/widgets/charts/peak_hours_bar_chart.dart';
import 'package:bookit/features/booking_engine/providers/booking_wizard_provider.dart';
import 'package:bookit/features/client_bookings/presentation/checkin_landing_screen.dart';
import 'package:bookit/features/discovery/presentation/home_discovery_screen.dart';
import 'package:bookit/features/discovery/presentation/widgets/discovery_map_view.dart';
import 'package:bookit/l10n/app_localizations.dart';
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
  String? value(String name) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  @override
  int get statusCode => 200;
  @override
  int get contentLength => _transparentPng.length;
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
    SupabaseService.resetToDefaultData();
  });

  group('PeakHoursBarChart narrow 1.5x regression', () {
    for (final peakLabel in ['10 AM', '12 PM']) {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          'renders $peakLabel peak at 320x568 1.5x (${mode.name}) without overflow',
          (tester) async {
            await _setViewport(tester, const Size(320, 568));
            final errors = <FlutterErrorDetails>[];
            final prev = FlutterError.onError;
            FlutterError.onError = (details) => errors.add(details);
            addTearDown(() => FlutterError.onError = prev);

            await tester.pumpWidget(
              MaterialApp(
                theme: NeumorphicTheme.lightTheme,
                darkTheme: NeumorphicTheme.darkTheme,
                themeMode: mode,
                home: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(320, 568),
                    textScaler: TextScaler.linear(1.5),
                  ),
                  child: Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: PeakHoursBarChart(
                        hourlyData: [
                          const HourlyLoadItem(
                            hourLabel: '8 AM',
                            count: 1,
                            capacityRate: 0.25,
                          ),
                          HourlyLoadItem(
                            hourLabel: peakLabel,
                            count: 4,
                            capacityRate: 1.0,
                          ),
                          const HourlyLoadItem(
                            hourLabel: '2 PM',
                            count: 2,
                            capacityRate: 0.5,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));

            expect(
              errors,
              isEmpty,
              reason: errors.map((e) => e.exceptionAsString()).join('\n'),
            );
            expect(find.text('Peak at $peakLabel'), findsOneWidget);
          },
        );
      }
    }
  });

  group('BookingWizardNotifier.findNextOpenDate', () {
    test('skips closed Sunday and returns Monday for Apex Dental', () {
      final apexDental = DemoData.freshBusinesses.first;
      // 2026-12-19 is a Saturday; next day (Sunday) is closed.
      final nextOpen = BookingWizardNotifier.findNextOpenDate(
        apexDental,
        from: DateTime(2026, 12, 19),
      );
      expect(nextOpen, DateTime(2026, 12, 21));
    });

    test('returns Sunday for Sunday-open PH home car wash', () {
      final kintabGo = DemoData.freshBusinesses.firstWhere(
        (b) => b.name.contains('KintabGo'),
      );
      final nextOpen = BookingWizardNotifier.findNextOpenDate(
        kintabGo,
        from: DateTime(2026, 12, 19),
      );
      expect(nextOpen, DateTime(2026, 12, 20));
    });
  });

  group('DiscoveryMapView region clustering', () {
    testWidgets(
      // 'shows San Francisco and Metro Manila pills and Fit All runs cleanly',
      // Gene - Dec, 30, 2026: verify Metro Manila and Cebu City cluster pills for PH demo data
      'shows Metro Manila and Cebu City pills and Fit All runs cleanly',
      (tester) async {
        await _setViewport(tester, const Size(1280, 720));
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: DiscoveryMapView(businesses: DemoData.freshBusinesses),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // expect(find.textContaining('San Francisco ('), findsOneWidget);
        expect(find.textContaining('Cebu City ('), findsOneWidget);
        expect(find.textContaining('Metro Manila ('), findsOneWidget);

        await tester.tap(find.byTooltip('Fit All Locations'));
        await tester.pump(const Duration(milliseconds: 200));

        await tester.tap(find.textContaining('Metro Manila ('));
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('CheckInLandingScreen', () {
    testWidgets('renders verified pass details for bk-demo-1', (tester) async {
      await _setViewport(tester, const Size(430, 860));
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NeumorphicTheme.lightTheme,
            home: const CheckInLandingScreen(bookingId: 'bk-demo-1'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Verified Check-In Pass'), findsOneWidget);
      expect(find.text('Apex Dental & Orthodontic Care'), findsOneWidget);
      expect(find.text('Comprehensive Dental Exam & Cleaning'), findsOneWidget);
    });

    testWidgets('shows fallback message for unknown booking ID', (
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
            home: const CheckInLandingScreen(bookingId: 'unknown-pass-999'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Booking Pass Not Found'), findsOneWidget);
      expect(find.text('Back to Discovery'), findsOneWidget);
    });
  });

  group('HomeDiscoveryScreen mobile header', () {
    testWidgets(
      'renders full Available Businesses & Services heading at 375x812 without overflow',
      (tester) async {
        await _setViewport(tester, const Size(375, 812));
        final errors = <FlutterErrorDetails>[];
        final prev = FlutterError.onError;
        FlutterError.onError = (details) => errors.add(details);
        addTearDown(() => FlutterError.onError = prev);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: const HomeDiscoveryScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(
          errors,
          isEmpty,
          reason: errors.map((e) => e.exceptionAsString()).join('\n'),
        );
        final finder = find.text('Available Businesses & Services');
        expect(finder, findsOneWidget);
        final box = tester.renderObject<RenderBox>(finder);
        expect(box.size.width, greaterThan(220));
      },
    );
  });

  // Gene - Dec, 30, 2026: cover PH demo seed integrity, FIL localization, formattedId, and mobile queue header
  group('Philippines demo readiness & QA regression checks', () {
    test('Mindful Horizon has services and staff, en-route home booking exists, and short booking IDs avoid trailing hyphen', () {
      const mindfulId = '44444444-1111-1111-1111-111111111111';
      final mindfulServices = DemoData.freshServices
          .where((s) => s.businessId == mindfulId)
          .toList();
      final mindfulStaff = DemoData.freshStaff
          .where((s) => s.businessId == mindfulId && s.isActive)
          .toList();
      expect(mindfulServices.length, greaterThanOrEqualTo(2));
      expect(mindfulStaff.length, greaterThanOrEqualTo(2));

      final bookings = DemoData.freshBookings;
      final enrouteBooking = bookings
          .where((b) => b.id == 'bk-home-enroute-demo')
          .firstOrNull;
      expect(enrouteBooking, isNotNull);
      expect(enrouteBooking!.status, 'en_route');
      expect(enrouteBooking.arrivalPin, '4829');
      expect(
        DemoData.freshDispatchLocations.containsKey('bk-home-enroute-demo'),
        isTrue,
      );

      final demoOne = bookings.firstWhere((b) => b.id == 'bk-demo-1');
      expect(demoOne.formattedId, 'BK-DEMO-1');
      expect(demoOne.formattedId.endsWith('-'), isFalse);
    });

    testWidgets(
      'HomeDiscoveryScreen translates heading into Filipino when locale is fil',
      (tester) async {
        await _setViewport(tester, const Size(375, 812));
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              locale: const Locale('fil'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const HomeDiscoveryScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(
          find.text('Mga Available na Negosyo at Serbisyo'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'LiveReceptionQueueTab renders title and Waitlist button at 375x812 without overflow',
      (tester) async {
        await _setViewport(tester, const Size(375, 812));
        final errors = <FlutterErrorDetails>[];
        final prev = FlutterError.onError;
        FlutterError.onError = (details) => errors.add(details);
        addTearDown(() => FlutterError.onError = prev);

        final container = ProviderContainer();
        addTearDown(container.dispose);
        final apex = DemoData.freshBusinesses.first;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: NeumorphicTheme.lightTheme,
              home: Scaffold(
                body: LiveReceptionQueueTab(
                  businessId: apex.id,
                  business: apex,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(
          errors,
          isEmpty,
          reason: errors.map((e) => e.exceptionAsString()).join('\n'),
        );
        expect(find.text('Live Reception Queue'), findsOneWidget);
        expect(find.textContaining('Waitlist ('), findsOneWidget);
      },
    );
  });
}
