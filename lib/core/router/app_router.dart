// Gene - Nov, 03, 2026: Added Authentication (/login, /signup) and Profile (/profile) routes with Web Admin redirect
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/discovery/presentation/home_discovery_screen.dart';
import '../../features/discovery/presentation/business_detail_screen.dart';
import '../../features/booking_engine/presentation/universal_booking_screen.dart';
import '../../features/client_bookings/presentation/client_bookings_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/admin/presentation/admin_shell_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/signup_screen.dart';
import '../../features/auth/presentation/profile_screen.dart';
// Gene - Nov, 22, 2026: Added AuthCallbackScreen import for bookit.genexis.dev email verification redirects
import '../../features/auth/presentation/auth_callback_screen.dart';
// Gene - Dec, 19, 2026: add check-in pass landing route for QR codes
import '../../features/client_bookings/presentation/checkin_landing_screen.dart';
// Gene - Dec, 25, 2026: import SupabaseService for router-level live auth guard on /admin
import '../../services/supabase_service.dart';

// Gene - December, 2, 2026: Strictly validate post-login redirect targets to internal routes only (blocks open redirects like //evil.com or https://evil.com — fixes #22)
String? sanitizeInternalRedirect(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (!trimmed.startsWith('/') || trimmed.startsWith('//')) return null;
  if (trimmed.contains('://') || trimmed.contains('\\')) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  const allowedPrefixes = [
    '/',
    '/admin',
    '/my-bookings',
    '/notifications',
    '/profile',
    '/business/',
    '/book/',
    '/booking-return',
    // Gene - Dec, 19, 2026: allow post-login redirect back to check-in links
    '/checkin/',
  ];
  final path = uri.path;
  final allowed = allowedPrefixes.any(
    (p) => p == '/' ? path == '/' : path == p || path.startsWith(p),
  );
  return allowed ? trimmed : null;
}

/*
// Gene - Nov, 03, 2026: Previous initialLocation forced public web visitors into /admin login gate and lacked 404 errorBuilder
final appRouter = GoRouter(
  initialLocation: kIsWeb ? '/admin' : '/',
*/
// Gene - December, 2, 2026: Default all platforms (including public Web) to Client Discovery '/', add branded 404 errorBuilder, sanitize login redirect, and add /booking-return for Stripe Checkout return (#22, #35, #10)
final appRouter = GoRouter(
  initialLocation: '/',
  errorBuilder: (context, state) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.explore_off_rounded, size: 52),
            const SizedBox(height: 14),
            const Text(
              'Page Not Found',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'The page "${state.uri.path}" could not be found.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => context.go('/'),
              child: const Text('Return to Home'),
            ),
          ],
        ),
      ),
    ),
  ),
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const HomeDiscoveryScreen(),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) {
        final redirect = sanitizeInternalRedirect(
          state.uri.queryParameters['redirect'],
        );
        return LoginScreen(redirectPath: redirect);
      },
    ),
    GoRoute(path: '/signup', builder: (context, state) => const SignupScreen()),
    // Gene - Nov, 22, 2026: Added /auth/callback route for email confirmation & password recovery redirects
    GoRoute(
      path: '/auth/callback',
      builder: (context, state) {
        final q = state.uri.queryParameters;
        return AuthCallbackScreen(
          type: q['type'],
          code: q['code'],
          error: q['error'],
          errorCode: q['error_code'],
          errorDescription: q['error_description'],
        );
      },
    ),
    GoRoute(
      path: '/profile',
      builder: (context, state) => const ProfileScreen(),
    ),
    GoRoute(
      path: '/business/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return BusinessDetailScreen(businessId: id);
      },
    ),
    /*
    GoRoute(
      path: '/book/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return UniversalBookingScreen(businessId: id);
      },
    ),
    */
    /*
    // Gene - Dec, 25, 2026: forward optional waitlist_id query param for 1-tap waitlist claim prefill
    GoRoute(
      path: '/book/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return UniversalBookingScreen(
          businessId: id,
          waitlistEntryId: state.uri.queryParameters['waitlist_id'],
        );
      },
    ),
    */
    // Gene - Dec, 25, 2026: forward waitlist_id and rebook query params for prefill flows
    GoRoute(
      path: '/book/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return UniversalBookingScreen(
          businessId: id,
          waitlistEntryId: state.uri.queryParameters['waitlist_id'],
          rebookBookingId: state.uri.queryParameters['rebook'],
        );
      },
    ),
    /*
    GoRoute(
      path: '/my-bookings',
      builder: (context, state) => const ClientBookingsScreen(),
    ),
    */
    // Gene - Dec, 23, 2026: forward booking, payment return, and reschedule query params
    GoRoute(
      path: '/my-bookings',
      builder: (context, state) {
        final q = state.uri.queryParameters;
        final returnStatus =
            q['status'] ?? (q['payment_pending'] == 'true' ? 'pending' : null);
        return ClientBookingsScreen(
          highlightedBookingId: q['booking_id'],
          paymentReturnStatus: returnStatus,
          rescheduleBookingId: q['reschedule'],
        );
      },
    ),
    GoRoute(
      path: '/notifications',
      builder: (context, state) => const NotificationsScreen(),
    ),
    /*
    // Gene - Nov, 03, 2026: Enforce mobile devices (Android/iOS) client-only redirect
    GoRoute(
      path: '/admin',
      redirect: (context, state) {
        if (!kIsWeb) {
          return '/';
        }
        return null;
      },
      builder: (context, state) => const AdminShellScreen(),
    ),
    */

    // Gene - Dec, 19, 2026: handle QR boarding pass deep links
    GoRoute(
      path: '/checkin/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return CheckInLandingScreen(
          bookingId: id,
          token: state.uri.queryParameters['token'],
        );
      },
    ),
    /*
    // Gene - December, 2, 2026: Dedicated return landing route after Stripe Checkout redirects
    GoRoute(
      path: '/booking-return',
      builder: (context, state) => const ClientBookingsScreen(),
    ),
    */
    // Gene - Dec, 23, 2026: pass Stripe Checkout return params into ClientBookingsScreen
    GoRoute(
      path: '/booking-return',
      builder: (context, state) {
        final q = state.uri.queryParameters;
        final returnStatus =
            q['status'] ?? (q['payment_pending'] == 'true' ? 'pending' : null);
        return ClientBookingsScreen(
          highlightedBookingId: q['booking_id'],
          paymentReturnStatus: returnStatus,
          rescheduleBookingId: q['reschedule'],
        );
      },
    ),
    /*
    // Gene - Nov, 05, 2026: Enabled universal cross-platform access to /admin so business owners can manage practices on Mobile, Tablet, Desktop, and Web
    GoRoute(
      path: '/admin',
      builder: (context, state) => const AdminShellScreen(),
    ),
    */
    // Gene - Dec, 25, 2026: redirect unauthenticated live Supabase visitors away from /admin before loading the shell
    GoRoute(
      path: '/admin',
      redirect: (context, state) {
        final client = SupabaseService.client;
        if (client != null && client.auth.currentSession == null) {
          return '/login?redirect=%2Fadmin';
        }
        return null;
      },
      builder: (context, state) => const AdminShellScreen(),
    ),
  ],
);

/*
// Gene - Nov, 03, 2026: Previous router configuration without auth & profile routes
final _previousAppRouter = GoRouter(
  initialLocation: kIsWeb ? '/admin' : '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const HomeDiscoveryScreen(),
    ),
    GoRoute(
      path: '/business/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return BusinessDetailScreen(businessId: id);
      },
    ),
    GoRoute(
      path: '/book/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return UniversalBookingScreen(businessId: id);
      },
    ),
    GoRoute(
      path: '/my-bookings',
      builder: (context, state) => const ClientBookingsScreen(),
    ),
    GoRoute(
      path: '/notifications',
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/admin',
      redirect: (context, state) {
        if (!kIsWeb) {
          return '/';
        }
        return null;
      },
      builder: (context, state) => const AdminShellScreen(),
    ),
  ],
);
*/

/*
// Gene - Nov, 03, 2026: Previous router configuration without platform client/admin separation
final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const HomeDiscoveryScreen(),
    ),
    GoRoute(
      path: '/business/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return BusinessDetailScreen(businessId: id);
      },
    ),
    GoRoute(
      path: '/book/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return UniversalBookingScreen(businessId: id);
      },
    ),
    GoRoute(
      path: '/my-bookings',
      builder: (context, state) => const ClientBookingsScreen(),
    ),
    GoRoute(
      path: '/notifications',
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/admin',
      builder: (context, state) => const AdminShellScreen(),
    ),
  ],
);
*/
