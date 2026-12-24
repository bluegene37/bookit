// Gene - Dec, 24, 2026: checks for the Supabase hardening migration, config.toml, and Edge Functions
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _stripBlockAndLineComments(String input, {required String linePrefix}) {
  final withoutBlocks = input.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  return withoutBlocks
      .split('\n')
      .where((line) => !line.trimLeft().startsWith(linePrefix))
      .join('\n');
}

void main() {
  group('Supabase Security Hardening Migration & Master Setup', () {
    test('new migration and master_setup.sql include all RLS, trigger, RPC, and storage guards', () {
      final migration = File(
        'supabase/migrations/20261224080508_supabase_security_hardening.sql',
      ).readAsStringSync();
      final masterSetup = File('supabase/master_setup.sql').readAsStringSync();

      for (final sql in [migration, masterSetup]) {
        expect(sql, contains('public.is_end_user_request()'));
        expect(sql, contains('BEFORE INSERT OR UPDATE ON public.profiles'));
        expect(
          sql,
          contains('client_id IS NULL OR client_id = (SELECT auth.uid())'),
        );
        expect(sql, contains('bk.business_id = reviews.business_id'));
        expect(sql, contains('trg_protect_staff_kyc_documents'));
        expect(sql, contains('trg_enforce_safety_incident_integrity'));
        expect(sql, contains('app.trusted_booking_rpc'));
        expect(
          sql,
          contains(
            'REVOKE ALL ON FUNCTION public.expire_stale_payment_holds() FROM PUBLIC, anon, authenticated;',
          ),
        );
        expect(
          sql,
          contains(
            'REVOKE ALL ON FUNCTION public.get_busy_slots_for_date(UUID, DATE, UUID) FROM PUBLIC, anon;',
          ),
        );
        expect(sql, contains('record_manual_refund_atomic'));
        expect(sql, contains('reserve_stripe_refund'));
        expect(sql, contains('finalize_stripe_refund'));
        expect(
          sql,
          contains(
            'REVOKE ALL ON FUNCTION public.record_manual_refund_atomic(UUID, UUID, NUMERIC, TEXT, UUID) FROM PUBLIC, anon, authenticated;',
          ),
        );
        expect(
          sql,
          contains(
            'REVOKE ALL ON FUNCTION public.reserve_stripe_refund(UUID, UUID, NUMERIC, TEXT, UUID) FROM PUBLIC, anon, authenticated;',
          ),
        );
        expect(
          sql,
          contains(
            'REVOKE ALL ON FUNCTION public.finalize_stripe_refund(UUID, TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;',
          ),
        );
        expect(sql, contains('file_size_limit = 10485760'));
        expect(sql, contains('allowed_mime_types'));
        expect(sql, contains('kyc-documents'));
        expect(sql, contains('booking-evidence'));
      }

      // Active migration SQL must assign hold_expires_at strictly server-side
      final activeMigration = _stripBlockAndLineComments(
        migration,
        linePrefix: '--',
      );
      expect(
        activeMigration,
        contains("NEW.hold_expires_at := now() + interval '15 minutes';"),
      );
      expect(activeMigration, isNot(contains('COALESCE(NEW.hold_expires_at')));
    });
  });

  group('Supabase config.toml Hardening', () {
    test('trims exposed schemas, tightens auth limits, enables TOTP MFA, and sets function JWT policy', () {
      final raw = File('supabase/config.toml').readAsStringSync();
      final active = _stripBlockAndLineComments(raw, linePrefix: '#');

      expect(active, contains('schemas = ["public"]'));
      expect(active, isNot(contains('graphql_public')));
      expect(active, contains('max_frequency = "60s"'));
      expect(active, contains('otp_expiry = 1800'));
      expect(
        active,
        matches(
          RegExp(
            r'\[auth\.mfa\.totp\][\s\S]*?enroll_enabled\s*=\s*true[\s\S]*?verify_enabled\s*=\s*true',
          ),
        ),
      );

      for (final fn in [
        'stripe-webhook',
        'dispatch-reminders',
        'connect-onboarding',
        'create-checkout-session',
        'process-refund',
      ]) {
        expect(
          active,
          matches(RegExp('\\[functions\\.$fn\\]\\s+verify_jwt\\s*=\\s*false')),
          reason: '$fn must explicitly configure verify_jwt = false',
        );
      }
    });
  });

  group('Supabase Edge Functions Hardening', () {
    test(
      'shared helper exports fail-closed env check and idempotency sanitizer',
      () {
        final shared = File('supabase/functions/_shared/stripe.ts')
            .readAsStringSync();
        final activeShared = _stripBlockAndLineComments(
          shared,
          linePrefix: '//',
        );
        expect(activeShared, contains('export function getSupabaseAdminEnv'));
        expect(
          activeShared,
          contains('export function sanitizeIdempotencySuffix'),
        );
      },
    );

    test('all 5 Edge Functions fail closed when Supabase admin env vars are missing', () {
      for (final path in [
        'supabase/functions/create-checkout-session/index.ts',
        'supabase/functions/stripe-webhook/index.ts',
        'supabase/functions/process-refund/index.ts',
        'supabase/functions/dispatch-reminders/index.ts',
        'supabase/functions/connect-onboarding/index.ts',
      ]) {
        final active = _stripBlockAndLineComments(
          File(path).readAsStringSync(),
          linePrefix: '//',
        );
        expect(
          active,
          contains('getSupabaseAdminEnv()'),
          reason:
              '$path must validate SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY',
        );
      }
    });

    test(
      'checkout, webhook, refund, reminders, and connect apply targeted guards',
      () {
        final checkout = _stripBlockAndLineComments(
          File('supabase/functions/create-checkout-session/index.ts')
              .readAsStringSync(),
          linePrefix: '//',
        );
        expect(checkout, contains('sanitizeIdempotencySuffix'));
        expect(checkout, contains('hold_expires_at'));
        expect(checkout, contains('booking hold has expired'));
        expect(checkout, contains('is not enabled for this business'));

        final webhook = _stripBlockAndLineComments(
          File('supabase/functions/stripe-webhook/index.ts').readAsStringSync(),
          linePrefix: '//',
        );
        expect(webhook, contains('business_id: booking.business_id,'));
        expect(webhook, isNot(contains('businessId || booking.business_id')));

        final refund = _stripBlockAndLineComments(
          File('supabase/functions/process-refund/index.ts').readAsStringSync(),
          linePrefix: '//',
        );
        expect(refund, contains('record_manual_refund_atomic'));
        expect(refund, contains('reserve_stripe_refund'));
        expect(refund, contains('finalize_stripe_refund'));

        final reminders = _stripBlockAndLineComments(
          File('supabase/functions/dispatch-reminders/index.ts')
              .readAsStringSync(),
          linePrefix: '//',
        );
        expect(
          reminders,
          matches(
            RegExp(
              r'if\s*\(isGlobalAuthorized\)\s*\{[\s\S]*?expire_stale_payment_holds',
            ),
          ),
        );
        expect(reminders, contains(r'/^\+?[0-9()\-\s]{7,20}$/'));
        expect(reminders, contains(r'.replace(/[\r\n]+/g'));

        final connect = _stripBlockAndLineComments(
          File('supabase/functions/connect-onboarding/index.ts')
              .readAsStringSync(),
          linePrefix: '//',
        );
        expect(
          connect,
          contains("['onboard', 'login_link', 'dashboard'].includes(action)"),
        );
      },
    );
  });
}
