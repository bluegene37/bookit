// Gene - Dec, 25, 2026: regression tests for production QA fixes across release guards, SQL/Edge Functions, packaging, and WCAG AA
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:bookit/core/constants/demo_data.dart';
import 'package:bookit/core/constants/supabase_config.dart';
import 'package:bookit/core/theme/neumorphic_colors.dart';
import 'package:bookit/core/widgets/neumorphic_button.dart';
import 'package:bookit/core/widgets/neumorphic_text_field.dart';
import 'package:bookit/features/auth/presentation/login_screen.dart';
import 'package:bookit/features/auth/presentation/profile_screen.dart';
import 'package:bookit/features/booking_engine/providers/booking_wizard_provider.dart';
import 'package:bookit/features/client_bookings/presentation/checkin_landing_screen.dart';
import 'package:bookit/features/client_bookings/presentation/client_bookings_screen.dart';
import 'package:bookit/features/discovery/presentation/business_detail_screen.dart';
import 'package:bookit/models/booking.dart';
import 'package:bookit/models/business.dart';
import 'package:bookit/services/auth_service.dart';
import 'package:bookit/services/booking_service.dart';
import 'package:bookit/services/business_service.dart';
import 'package:bookit/services/notification_service.dart';
import 'package:bookit/services/payment_service.dart';
import 'package:bookit/services/supabase_service.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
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
  });

  group('1. Release Fail-Closed Service Guards (QA-CRIT-04)', () {
    setUp(() {
      SupabaseConfig.debugSimulateReleaseMode = true;
    });

    tearDown(() {
      SupabaseConfig.debugSimulateReleaseMode = false;
    });

    test('PaymentService fails closed outside demo mode instead of simulating payments or refunds', () async {
      final dummyClient = SupabaseClient(
        'https://example.supabase.co',
        'placeholder-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final service = PaymentService(dummyClient);

      var callbackTriggered = false;
      await expectLater(
        service.initiateCheckout(
          bookingId: 'bk-release-test',
          returnUrl: 'https://bookit.genexis.dev/booking-return',
          cancelUrl: 'https://bookit.genexis.dev/my-bookings',
          onSuccess: (_) => callbackTriggered = true,
        ),
        throwsA(isA<StateError>()),
      );
      expect(callbackTriggered, isFalse);

      await expectLater(
        service.processRefund(
          paymentId: 'pay-release-test',
          bookingId: 'bk-release-test',
          amount: 100.0,
          reason: 'Customer request',
        ),
        throwsA(isA<StateError>()),
      );

      await expectLater(
        service.createConnectOnboardingUrl(
          businessId: 'biz-release-test',
          returnUrl: 'https://bookit.genexis.dev/admin',
        ),
        throwsA(isA<StateError>()),
      );
    });

    test(
      'businessPaymentsProvider returns empty list outside demo mode',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final businessId = SupabaseService.mockBusinesses.first.id;
        final payments = await container.read(
          businessPaymentsProvider(businessId).future,
        );
        expect(payments, isEmpty);
      },
    );

    test('BusinessService reads return empty/null and writes fail closed outside demo mode', () async {
      final service = BusinessService();
      final businessId = SupabaseService.mockBusinesses.first.id;

      expect(await service.getBusinesses(), isEmpty);
      expect(await service.getBusinessById(businessId), isNull);
      expect(await service.getServices(businessId), isEmpty);
      expect(await service.getAdminServices(businessId), isEmpty);
      expect(await service.getStaff(businessId), isEmpty);
      expect(await service.getAdminStaff(businessId), isEmpty);
      expect(
        await service.getStaffAssignedBusinessIds(DemoData.demoStaff.id),
        isEmpty,
      );
      expect(await service.getCategories(), isEmpty);
      expect(await service.getTemplates(), isEmpty);
      expect(await service.getReviews(businessId), isEmpty);

      await expectLater(
        service.createBusiness(
          business: Business.fallback(id: 'new-biz'),
          services: const [],
          staff: const [],
        ),
        throwsA(isA<StateError>()),
      );
    });

    test(
      'BookingNotifier and NotificationsNotifier stay empty outside demo mode',
      () {
        final bookingNotifier = BookingNotifier(null, false);
        expect(bookingNotifier.state, isEmpty);
        bookingNotifier.reloadDemoBookings();
        expect(bookingNotifier.state, isEmpty);

        final notifNotifier = NotificationsNotifier();
        expect(notifNotifier.state, isEmpty);
        notifNotifier.reloadDemoNotifications();
        expect(notifNotifier.state, isEmpty);
      },
    );
  });

  group('2. Auth Password Policy, Re-Entrancy, and Check-In Token Guards', () {
    test('AuthNotifier.validateNewPassword matches supabase/config.toml complexity', () {
      expect(AuthNotifier.validateNewPassword('123456'), isNotNull);
      expect(AuthNotifier.validateNewPassword('abcdefgh'), isNotNull);
      expect(AuthNotifier.validateNewPassword('ABCDEFGH'), isNotNull);
      expect(AuthNotifier.validateNewPassword('Abcdefgh'), isNotNull);
      expect(AuthNotifier.validateNewPassword('abcdef12'), isNotNull);
      expect(AuthNotifier.validateNewPassword('BookIt2026'), isNull);
    });

    test(
      'AuthNotifier.signUp rejects weak passwords matching policy message',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final ok = await container
            .read(authProvider.notifier)
            .signUp(
              fullName: 'Test Client',
              email: 'client@example.com',
              password: 'password',
            );
        expect(ok, isFalse);
        expect(
          container.read(authProvider).error,
          equals(AuthNotifier.validateNewPassword('password')),
        );
      },
    );

    test('BookingWizardNotifier ignores re-entrant submit calls while already submitting', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final business = SupabaseService.mockBusinesses.first;
      final notifier = container.read(bookingWizardProvider(business).notifier);
      final dummyPaymentService = PaymentService(
        SupabaseClient(
          'https://example.supabase.co',
          'placeholder-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
      notifier.state = notifier.state.copyWith(isSubmitting: true);

      expect(await notifier.confirmBooking(), isFalse);
      expect(
        await notifier.proceedToPaymentAndConfirm(dummyPaymentService),
        isFalse,
      );
    });

    testWidgets(
      'CheckInLandingScreen requires matching QR token in release mode',
      (tester) async {
        SupabaseConfig.debugSimulateReleaseMode = true;
        addTearDown(() => SupabaseConfig.debugSimulateReleaseMode = false);

        final testBooking = Booking(
          id: 'bk-token-check-123',
          businessId: SupabaseService.mockBusinesses.first.id,
          clientId: DemoData.demoClient.id,
          businessName: 'Apex Dental',
          serviceName: 'Dental Cleaning',
          bookingModel: 'slot_based',
          startTime: DateTime.now().add(const Duration(hours: 2)),
          endTime: DateTime.now().add(const Duration(hours: 3)),
          status: 'confirmed',
          totalPrice: 1200,
          currency: 'PHP',
          qrToken: 'SECRET-QR-999',
          createdAt: DateTime.now(),
        );

        final container = ProviderContainer(
          overrides: [
            bookingsProvider.overrideWith((ref) {
              final n = BookingNotifier(ref, false);
              n.state = [testBooking];
              return n;
            }),
          ],
        );
        addTearDown(container.dispose);

        // Missing token must NOT expose the booking in release mode
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: CheckInLandingScreen(bookingId: 'bk-token-check-123'),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Dental Cleaning'), findsNothing);

        // Valid token renders the booking pass
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              key: ValueKey('valid-token'),
              home: CheckInLandingScreen(
                bookingId: 'bk-token-check-123',
                token: 'SECRET-QR-999',
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Dental Cleaning'), findsOneWidget);
      },
    );
  });

  group('3. Supabase Migration & Edge Function Security Checks', () {
    test('production QA migration, master_setup.sql, and create-checkout-session enforce fail-closed manual methods and storage UPDATE RLS', () {
      final migration = File(
        'supabase/migrations/20261225091636_production_qa_fixes.sql',
      ).readAsStringSync();
      final masterSetup = File('supabase/master_setup.sql').readAsStringSync();
      final checkoutFn = File(
        'supabase/functions/create-checkout-session/index.ts',
      ).readAsStringSync();

      for (final sql in [migration, masterSetup]) {
        expect(
          sql,
          contains(
            "(v_business.settings->'payment_methods'->>v_enabled_key)::boolean",
          ),
        );
        expect(sql, contains('IF NOT v_method_enabled THEN'));
        expect(
          sql,
          contains('REVOKE ALL ON FUNCTION public.submit_manual_payment'),
        );
        expect(
          sql,
          contains('Participants update own booking evidence objects'),
        );
        expect(sql, contains('FOR UPDATE'));
      }

      expect(checkoutFn, contains('pmConfig?.[enabledKey] !== true'));
    });
  });

  group('4. Secrets, Packaging, Deep Links, and Web/Vercel Checks', () {
    test('iOS project contains no hardcoded Apple Team ID and configures Info.plist + Podfile', () {
      final pbxproj = File('ios/Runner.xcodeproj/project.pbxproj')
          .readAsStringSync();
      expect(pbxproj, isNot(contains('DEVELOPMENT_TEAM')));

      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, contains('ITSAppUsesNonExemptEncryption'));
      expect(plist, contains('FlutterDeepLinkingEnabled'));

      final podfile = File('ios/Podfile').readAsStringSync();
      expect(
        podfile.split('\n').any((l) => l.trim() == "platform :ios, '15.0'"),
        isTrue,
      );
    });

    test('Android blocks unsigned release builds, configures R8 keep rules, and declares App Links', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('GradleException'));
      expect(gradle, contains('allowDebugReleaseSigning'));

      final proguard = File('android/app/proguard-rules.pro')
          .readAsStringSync();
      expect(proguard, contains('com.tracelet.**'));
      expect(proguard, contains('dev.steenbakker.mobile_scanner.**'));

      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('flutter_deeplinking_enabled'));
      expect(manifest, contains('android:autoVerify="true"'));
      expect(manifest, contains('android:host="bookit.genexis.dev"'));
    });

    test('Vercel, web/index.html, .well-known templates, build script, and pubspec are production-ready', () {
      final vercelJson = jsonDecode(
        File('vercel.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final headers = vercelJson['headers'] as List<dynamic>;

      final rootEntry = headers.firstWhere((h) => h['source'] == '/');
      final rootHeaders = <String, String>{
        for (final h in (rootEntry['headers'] as List<dynamic>))
          h['key'] as String: h['value'] as String,
      };
      expect(
        rootHeaders['Cache-Control'],
        equals('no-cache, no-store, must-revalidate'),
      );

      final globalEntry = headers.firstWhere((h) => h['source'] == '/(.*)');
      final globalHeaders = <String, String>{
        for (final h in (globalEntry['headers'] as List<dynamic>))
          h['key'] as String: h['value'] as String,
      };
      expect(
        globalHeaders['Content-Security-Policy'],
        contains('https://plus.unsplash.com'),
      );

      final aasaEntry = headers.firstWhere(
        (h) => h['source'] == '/.well-known/apple-app-site-association',
      );
      final aasaHeaders = <String, String>{
        for (final h in (aasaEntry['headers'] as List<dynamic>))
          h['key'] as String: h['value'] as String,
      };
      expect(aasaHeaders['Content-Type'], equals('application/json'));

      final indexHtml = File('web/index.html').readAsStringSync();
      expect(indexHtml, contains('<html lang="en">'));
      expect(
        indexHtml,
        contains('https://bookit.genexis.dev/icons/Icon-512.png'),
      );

      final assetLinks = jsonDecode(
        File('web/.well-known/assetlinks.json').readAsStringSync(),
      );
      expect(assetLinks, isA<List<dynamic>>());
      expect(
        jsonEncode(assetLinks),
        contains('<YOUR_ANDROID_RELEASE_SHA256_CERT_FINGERPRINT>'),
      );

      final aasa = jsonDecode(
        File('web/.well-known/apple-app-site-association').readAsStringSync(),
      );
      expect(aasa, isA<Map<String, dynamic>>());
      expect(jsonEncode(aasa), contains('<YOUR_APPLE_TEAM_ID>'));

      final buildScript = File('scripts/vercel_build.sh').readAsStringSync();
      expect(buildScript, contains('FLUTTER_VERSION'));
      expect(buildScript, contains('3.50.1'));

      final pubspecActive = File('pubspec.yaml')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('#'))
          .join('\n');
      expect(pubspecActive, isNot(contains('A new Flutter project.')));
      expect(pubspecActive, contains('Universal multi-tenant booking'));
    });
  });

  group('5. WCAG 2.1 AA Dark Mode & Keyboard Accessibility Verification', () {
    ThemeData buildOfflineTheme(Brightness brightness) {
      final isDark = brightness == Brightness.dark;
      final primaryText = isDark
          ? NeumorphicColors.darkTextPrimary
          : NeumorphicColors.lightTextPrimary;
      final secondaryText = isDark
          ? NeumorphicColors.darkTextSecondary
          : NeumorphicColors.lightTextSecondary;
      return ThemeData(
        useMaterial3: true,
        brightness: brightness,
        scaffoldBackgroundColor: isDark
            ? NeumorphicColors.darkCanvas
            : NeumorphicColors.lightCanvas,
        colorScheme: isDark
            ? const ColorScheme.dark(
                surface: NeumorphicColors.darkSurface,
                primary: NeumorphicColors.tealLight,
                secondary: NeumorphicColors.cyanLight,
                onSurface: NeumorphicColors.darkTextPrimary,
                onSurfaceVariant: NeumorphicColors.darkTextSecondary,
                error: NeumorphicColors.errorLight,
              )
            : const ColorScheme.light(
                surface: NeumorphicColors.lightSurface,
                primary: NeumorphicColors.tealPrimary,
                secondary: NeumorphicColors.cyanAccent,
                onSurface: NeumorphicColors.lightTextPrimary,
                onSurfaceVariant: NeumorphicColors.lightTextSecondary,
                error: NeumorphicColors.error,
              ),
        textTheme:
            (isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme)
                .copyWith(
                  displaySmall: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: primaryText,
                    letterSpacing: -0.5,
                  ),
                  titleLarge: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: primaryText,
                  ),
                  titleMedium: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: primaryText,
                  ),
                  bodyLarge: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    color: primaryText,
                  ),
                  bodyMedium: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: secondaryText,
                  ),
                  labelLarge: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
      );
    }

    testWidgets(
      'NeumorphicButton and NeumorphicTextField support keyboard focus and liveRegion error announcements',
      (tester) async {
        var pressed = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: buildOfflineTheme(Brightness.dark),
            home: Scaffold(
              body: Column(
                children: [
                  NeumorphicButton(
                    isPrimary: true,
                    onPressed: () => pressed = true,
                    child: const Text('Submit'),
                  ),
                  const SizedBox(height: 16),
                  const NeumorphicTextField(
                    labelText: 'Email',
                    hintText: 'you@example.com',
                    errorText: 'Invalid email address',
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        // Tab to NeumorphicButton and trigger with Enter
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(pressed, isTrue);

        final errorSemantics = tester.getSemantics(
          find.text('Invalid email address'),
        );
        expect(errorSemantics.label, contains('Invalid email address'));
      },
    );

    Future<void> verifyWcagScreen({
      required WidgetTester tester,
      required Brightness brightness,
      required Widget screen,
      void Function(ProviderContainer)? configure,
    }) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() async {
        await tester.binding.setSurfaceSize(null);
        tester.view.resetPhysicalSize();
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);
      configure?.call(container);

      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildOfflineTheme(brightness),
              home: screen,
            ),
          ),
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        semanticsHandle.dispose();
      }
    }

    testWidgets('WCAG: LoginScreen Dark (390x844)', (tester) async {
      await verifyWcagScreen(
        tester: tester,
        brightness: Brightness.dark,
        screen: const LoginScreen(),
      );
    });

    testWidgets('WCAG: BusinessDetailScreen Dark (390x844)', (tester) async {
      await verifyWcagScreen(
        tester: tester,
        brightness: Brightness.dark,
        screen: BusinessDetailScreen(
          businessId: SupabaseService.mockBusinesses.first.id,
        ),
      );
    });

    testWidgets('WCAG: ClientBookingsScreen Dark (390x844)', (tester) async {
      await verifyWcagScreen(
        tester: tester,
        brightness: Brightness.dark,
        configure: (c) => c.read(authProvider.notifier).loginAsDemoClient(),
        screen: const ClientBookingsScreen(),
      );
    });

    testWidgets('WCAG: ProfileScreen Dark (390x844)', (tester) async {
      await verifyWcagScreen(
        tester: tester,
        brightness: Brightness.dark,
        configure: (c) => c.read(authProvider.notifier).loginAsDemoClient(),
        screen: const ProfileScreen(),
      );
    });
  });
}
