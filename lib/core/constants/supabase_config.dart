// Gene - Nov, 04, 2026: Imported conditional test environment detector
// Gene - Nov, 22, 2026: Added foundation import for unified kReleaseMode / isDemoModeEnabled checks without circular service imports
// Gene - December, 2, 2026: Removed hardcoded live Supabase project ref, URL, and anon key (Security Override); require --dart-define env vars
import 'package:flutter/foundation.dart';

import 'test_environment.dart';

class SupabaseConfig {
  SupabaseConfig._();

  static const String projectRef = String.fromEnvironment(
    'SUPABASE_PROJECT_REF',
    defaultValue: '',
  );

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  // Gene - Nov, 04, 2026: Optional override flag for tests or forced offline mode
  static bool? overrideConfigured;

  // Gene - Nov, 08, 2026: Added FORCE_MOCK_MODE build flag and HTTPS/localhost transport security validation (CWE-319) for Vercel Web deployments
  static const bool forceMockMode = bool.fromEnvironment(
    'FORCE_MOCK_MODE',
    defaultValue: false,
  );

  // Gene - Nov, 22, 2026: Centralized runtime demo/release guard shared across models, services, and UI
  static bool debugSimulateReleaseMode = false;
  /*
  static bool get isDemoModeEnabled =>
      !kReleaseMode && !debugSimulateReleaseMode;
  */
  // Gene - Dec, 3, 2026: keep production release builds locked down while allowing explicit FORCE_MOCK_MODE sandbox builds to use demo personas
  static bool get isDemoModeEnabled =>
      !debugSimulateReleaseMode && (forceMockMode || !kReleaseMode);

  // Gene - Nov, 22, 2026: Canonical public app URL and Supabase Auth callback redirect URLs
  static const String appBaseUrl = String.fromEnvironment(
    'APP_BASE_URL',
    defaultValue: 'https://bookit.genexis.dev',
  );

  static String get normalizedAppBaseUrl {
    final trimmed = appBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return trimmed.isNotEmpty ? trimmed : 'https://bookit.genexis.dev';
  }

  static String get emailConfirmationRedirectUrl =>
      '$normalizedAppBaseUrl/auth/callback';

  static String get passwordResetRedirectUrl =>
      '$normalizedAppBaseUrl/auth/callback?type=recovery';

  /*
  static bool get isSecureUrl =>
      supabaseUrl.startsWith('https://') ||
      supabaseUrl.startsWith('http://localhost') ||
      supabaseUrl.startsWith('http://127.0.0.1');
  */
  // Gene - December, 2, 2026: Treat unconfigured empty URL as safe (offline mode) while strictly rejecting insecure http:// remote URLs
  static bool get isSecureUrl =>
      supabaseUrl.isEmpty ||
      supabaseUrl.startsWith('https://') ||
      supabaseUrl.startsWith('http://localhost') ||
      supabaseUrl.startsWith('http://127.0.0.1');

  static bool get hasLiveCredentials =>
      supabaseUrl.isNotEmpty &&
      isSecureUrl &&
      supabaseAnonKey != 'placeholder-anon-key' &&
      supabaseAnonKey.isNotEmpty;

  static bool get isConfigured {
    if (overrideConfigured != null) return overrideConfigured!;
    if (forceMockMode) return false;
    return !isFlutterTestRunning() && hasLiveCredentials;
  }
}
