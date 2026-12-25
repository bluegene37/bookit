// Gene - Dec, 25, 2026: contract tests for Milestone A SQL schema, RLS, RPCs, master_setup parity, and Edge Functions
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const migrationPath =
      'supabase/migrations/20261225140000_milestone_a_booking_engine.sql';
  const masterSetupPath = 'supabase/master_setup.sql';
  const checkoutFnPath = 'supabase/functions/create-checkout-session/index.ts';
  const remindersFnPath = 'supabase/functions/dispatch-reminders/index.ts';

  group('Milestone A Supabase migration and master_setup parity', () {
    test(
      'creates all 6 normalized tables with RLS and initPlan auth.uid()',
      () {
        final file = File(migrationPath);
        expect(
          file.existsSync(),
          isTrue,
          reason: 'Milestone A migration must exist',
        );
        final sql = file.readAsStringSync();

        for (final table in [
          'booking_items',
          'staff_blockouts',
          'waitlist_entries',
          'promo_codes',
          'promo_redemptions',
          'recurring_series',
        ]) {
          expect(
            sql,
            contains('CREATE TABLE IF NOT EXISTS public.$table'),
            reason: 'Missing table $table',
          );
          expect(
            sql,
            contains('ALTER TABLE public.$table ENABLE ROW LEVEL SECURITY'),
            reason: 'Missing RLS enable on $table',
          );
        }

        expect(sql, contains('(SELECT auth.uid())'));
        expect(
          RegExp(r'(?<!SELECT\s)auth\.uid\(\)').hasMatch(sql),
          isFalse,
          reason: 'Wrap auth.uid() inside (SELECT auth.uid()) for initPlan',
        );
      },
    );

    test('adds bookings columns and protects them in protect_booking_financial_fields', () {
      final sql = File(migrationPath).readAsStringSync();
      for (final col in [
        'subtotal_amount',
        'discount_amount',
        'promo_code_id',
        'promo_code_snapshot',
        'series_id',
        'series_index',
      ]) {
        expect(sql, contains('ADD COLUMN IF NOT EXISTS $col'));
        expect(sql, contains('NEW.$col IS DISTINCT FROM OLD.$col'));
      }
    });

    test('defines atomic SECURITY DEFINER RPCs with FOR UPDATE locking and waitlist trigger', () {
      final sql = File(migrationPath).readAsStringSync();
      for (final fn in [
        'get_available_slots',
        'validate_promo_code',
        'redeem_promo_code',
        'offer_next_waitlist_slot',
        'claim_waitlist_offer',
        'decline_waitlist_offer',
        'cancel_recurring_series',
      ]) {
        expect(sql, contains('CREATE OR REPLACE FUNCTION public.$fn('));
      }
      expect(sql, contains('FOR UPDATE SKIP LOCKED'));
      expect(
        sql,
        contains('SECURITY DEFINER SET search_path = public, pg_temp'),
      );
      expect(sql, contains('trg_booking_cancelled_offer_waitlist'));
      expect(sql, contains('staff_blockouts'));
    });

    test(
      'syncs Milestone A schema and RPCs into supabase/master_setup.sql',
      () {
        final masterSql = File(masterSetupPath).readAsStringSync();
        for (final marker in [
          'CREATE TABLE IF NOT EXISTS public.booking_items',
          'CREATE TABLE IF NOT EXISTS public.staff_blockouts',
          'CREATE TABLE IF NOT EXISTS public.waitlist_entries',
          'CREATE TABLE IF NOT EXISTS public.promo_codes',
          'CREATE TABLE IF NOT EXISTS public.promo_redemptions',
          'CREATE TABLE IF NOT EXISTS public.recurring_series',
          'CREATE OR REPLACE FUNCTION public.validate_promo_code(',
          'CREATE OR REPLACE FUNCTION public.offer_next_waitlist_slot(',
          'CREATE OR REPLACE FUNCTION public.cancel_recurring_series(',
        ]) {
          expect(masterSql, contains(marker));
        }
      },
    );
  });

  group('Milestone A Edge Function contracts', () {
    test('create-checkout-session recomputes booking_items, promo discount, and handles zero-dollar free settlement', () {
      final ts = File(checkoutFnPath).readAsStringSync();
      expect(ts, contains('booking_items'));
      expect(ts, contains('promo_redemptions'));
      expect(ts, contains('discountAmount'));
      expect(ts, contains('free_promo_settled'));
    });

    test('dispatch-reminders sweeps expired waitlist offers and cascades to next waiting client', () {
      final ts = File(remindersFnPath).readAsStringSync();
      expect(ts, contains('waitlist_entries'));
      expect(ts, contains('offer_next_waitlist_slot'));
      expect(ts, contains('waitlist_expired'));
    });
  });
}
