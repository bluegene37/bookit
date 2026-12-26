// Gene - Dec, 25, 2026: contract tests verifying Milestone D Deno Edge Function helpers, unit test suites, and CI pipeline wiring
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Milestone D Deno Edge Function helpers, tests, and CI pipeline', () {
    test('extracts pure pricing and waitlist helpers under supabase/functions/_shared/', () {
      final pricingFile = File('supabase/functions/_shared/pricing.ts');
      final waitlistFile = File('supabase/functions/_shared/waitlist_logic.ts');

      expect(pricingFile.existsSync(), isTrue);
      expect(waitlistFile.existsSync(), isTrue);

      final pricingSrc = pricingFile.readAsStringSync();
      expect(pricingSrc, contains('export function computeCheckoutPricing'));
      expect(pricingSrc, contains('isFreeSettlement'));

      final waitlistSrc = waitlistFile.readAsStringSync();
      expect(
        waitlistSrc,
        contains('export function findExpiredWaitlistOffers'),
      );
      expect(
        waitlistSrc,
        contains('export function selectNextWaitlistCandidate'),
      );
    });

    test('includes Deno.test unit test suites for stripe, pricing, and waitlist helpers', () {
      const testFiles = [
        'supabase/functions/_shared/stripe_test.ts',
        'supabase/functions/_shared/pricing_test.ts',
        'supabase/functions/_shared/waitlist_logic_test.ts',
      ];

      for (final path in testFiles) {
        final f = File(path);
        expect(f.existsSync(), isTrue, reason: '$path must exist');
        final content = f.readAsStringSync();
        expect(content, contains('Deno.test('));
      }
    });

    test('runs deno test alongside deno check in .github/workflows/ci.yml', () {
      final ciSql = File('.github/workflows/ci.yml').readAsStringSync();

      expect(ciSql, contains('deno check supabase/functions/**/*.ts'));
      expect(ciSql, contains('deno test --allow-env supabase/functions/'));
    });
  });
}
