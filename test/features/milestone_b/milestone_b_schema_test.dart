// Gene - Dec, 25, 2026: contract tests for Milestone B SQL schema, en-route privacy RLS, Realtime publication, and atomic RPCs
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const migrationPath =
      'supabase/migrations/20261225150000_milestone_b_live_ops_and_comms.sql';
  const masterSetupPath = 'supabase/master_setup.sql';

  group('Milestone B Supabase migration and master_setup parity', () {
    test('creates booking_messages, dispatch_locations, and audit_logs with RLS and initPlan auth.uid()', () {
      final file = File(migrationPath);
      expect(file.existsSync(), isTrue);
      final sql = file.readAsStringSync();

      for (final table in [
        'booking_messages',
        'dispatch_locations',
        'audit_logs',
      ]) {
        expect(sql, contains('CREATE TABLE IF NOT EXISTS public.$table'));
        expect(
          sql,
          contains('ALTER TABLE public.$table ENABLE ROW LEVEL SECURITY'),
        );
      }

      expect(sql, contains('(SELECT auth.uid())'));
      expect(
        RegExp(r'(?<!SELECT\s)auth\.uid\(\)').hasMatch(sql),
        isFalse,
        reason: 'Wrap auth.uid() inside (SELECT auth.uid())',
      );
    });

    test('enforces en-route privacy window on dispatch_locations and append-only audit_logs', () {
      final sql = File(migrationPath).readAsStringSync();
      expect(sql, contains("bk.status = 'en_route'"));
      expect(sql, contains('trg_booking_clear_dispatch_location'));
      expect(sql, contains('is_active = false'));
      expect(sql, isNot(contains('ON public.audit_logs FOR UPDATE')));
      expect(sql, isNot(contains('ON public.audit_logs FOR DELETE')));
    });

    test('adds commission_rate and tip_amount, Realtime publications, and atomic RPCs', () {
      final sql = File(migrationPath).readAsStringSync();
      expect(sql, contains('ADD COLUMN IF NOT EXISTS commission_rate'));
      expect(sql, contains('ADD COLUMN IF NOT EXISTS tip_amount'));
      expect(sql, contains('NEW.tip_amount IS DISTINCT FROM OLD.tip_amount'));
      expect(
        sql,
        contains('CREATE OR REPLACE FUNCTION public.reassign_booking_slot('),
      );
      expect(
        sql,
        contains('CREATE OR REPLACE FUNCTION public.upsert_dispatch_location('),
      );
      expect(
        sql,
        contains('CREATE OR REPLACE FUNCTION public.record_audit_log('),
      );
      expect(sql, contains('supabase_realtime'));
      expect(
        sql,
        contains('SECURITY DEFINER SET search_path = public, pg_temp'),
      );
    });

    test(
      'syncs Milestone B tables and RPCs into supabase/master_setup.sql',
      () {
        final masterSql = File(masterSetupPath).readAsStringSync();
        for (final marker in [
          'CREATE TABLE IF NOT EXISTS public.booking_messages',
          'CREATE TABLE IF NOT EXISTS public.dispatch_locations',
          'CREATE TABLE IF NOT EXISTS public.audit_logs',
          'CREATE OR REPLACE FUNCTION public.reassign_booking_slot(',
          'CREATE OR REPLACE FUNCTION public.upsert_dispatch_location(',
          'CREATE OR REPLACE FUNCTION public.record_audit_log(',
        ]) {
          expect(masterSql, contains(marker));
        }
      },
    );
  });
}
