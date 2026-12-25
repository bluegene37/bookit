// Gene - Dec, 25, 2026: schema and RLS security verification tests for Milestone C client_favorites migration
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const migrationPath =
      'supabase/migrations/20261225160000_milestone_c_discovery_and_favorites.sql';
  const masterPath = 'supabase/master_setup.sql';

  group('Milestone C client_favorites migration and master_setup parity', () {
    test('creates client_favorites with composite PK, FK cascades, and query indexes', () {
      final file = File(migrationPath);
      expect(file.existsSync(), isTrue, reason: 'Migration file must exist');
      final sql = file.readAsStringSync();

      expect(
        sql,
        contains('CREATE TABLE IF NOT EXISTS public.client_favorites'),
      );
      expect(sql, contains('PRIMARY KEY (user_id, business_id)'));
      expect(sql, contains('REFERENCES auth.users(id) ON DELETE CASCADE'));
      expect(
        sql,
        contains('REFERENCES public.businesses(id) ON DELETE CASCADE'),
      );
      expect(sql, contains('idx_client_favorites_user_created'));
      expect(sql, contains('idx_client_favorites_business'));
    });

    test('enforces per-user RLS with initPlan (SELECT auth.uid())', () {
      final sql = File(migrationPath).readAsStringSync();

      expect(
        sql,
        contains(
          'ALTER TABLE public.client_favorites ENABLE ROW LEVEL SECURITY',
        ),
      );
      expect(sql, contains('FOR SELECT'));
      expect(sql, contains('FOR INSERT'));
      expect(sql, contains('FOR DELETE'));
      expect(sql, contains('(SELECT auth.uid()) = user_id'));
      // Ensure raw uncached auth.uid() is never used in policies
      expect(
        RegExp(r'(?<!SELECT\s)auth\.uid\(\)').hasMatch(sql),
        isFalse,
        reason: 'Wrap auth.uid() inside (SELECT auth.uid()) for RLS initPlan',
      );
    });

    test('syncs client_favorites DDL, indexes, and RLS into supabase/master_setup.sql', () {
      final masterSql = File(masterPath).readAsStringSync();

      expect(
        masterSql,
        contains('CREATE TABLE IF NOT EXISTS public.client_favorites'),
      );
      expect(masterSql, contains('idx_client_favorites_user_created'));
      expect(masterSql, contains('idx_client_favorites_business'));
      expect(
        masterSql,
        contains(
          'ALTER TABLE public.client_favorites ENABLE ROW LEVEL SECURITY',
        ),
      );
    });
  });
}
