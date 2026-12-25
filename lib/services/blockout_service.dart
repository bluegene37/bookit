// Gene - Dec, 25, 2026: staff PTO, partial-day break, maintenance, and clinic holiday blockout service
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/constants/supabase_config.dart';
import '../core/utils/app_error_logger.dart';
import '../models/staff_blockout.dart';
import 'supabase_service.dart';

class BlockoutNotifier extends StateNotifier<List<StaffBlockout>> {
  BlockoutNotifier({bool autoLoad = true})
    : super(
        (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled)
            ? List<StaffBlockout>.from(SupabaseService.mockBlockouts)
            : const [],
      ) {
    if (autoLoad) {
      loadBlockouts();
    }
  }

  Future<void> loadBlockouts({String? businessId}) async {
    final client = SupabaseService.client;
    if (client == null) {
      if (SupabaseConfig.isDemoModeEnabled) {
        final all = List<StaffBlockout>.from(SupabaseService.mockBlockouts);
        state = businessId == null
            ? all
            : all.where((b) => b.businessId == businessId).toList();
      }
      return;
    }

    try {
      var query = client
          .from('staff_blockouts')
          .select('*, business_staff (name)');
      if (businessId != null) {
        query = query.eq('business_id', businessId);
      }
      final data = await query.order('start_time', ascending: true);
      state = (data as List)
          .whereType<Map>()
          .map((row) => StaffBlockout.fromJson(Map<String, dynamic>.from(row)))
          .toList();
    } catch (e, st) {
      AppErrorLogger.report(
        service: 'BlockoutNotifier',
        operation: 'loadBlockouts',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<StaffBlockout> addBlockout(StaffBlockout blockout) async {
    if (!blockout.endTime.isAfter(blockout.startTime)) {
      throw StateError('Blockout end time must be after start time.');
    }

    final resolved = blockout.id.isEmpty
        ? blockout.copyWith(id: const Uuid().v4())
        : blockout;

    final client = SupabaseService.client;
    if (client != null) {
      final res = await client
          .from('staff_blockouts')
          .insert(resolved.toJson())
          .select('*, business_staff (name)')
          .single();
      final created = StaffBlockout.fromJson(Map<String, dynamic>.from(res));
      state = [...state, created]
        ..sort((a, b) => a.startTime.compareTo(b.startTime));
      return created;
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError('Blockouts require an active Supabase connection.');
    }

    SupabaseService.mockBlockouts.add(resolved);
    state = [...state, resolved]
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return resolved;
  }

  Future<void> removeBlockout(String blockoutId) async {
    final client = SupabaseService.client;
    if (client != null) {
      await client.from('staff_blockouts').delete().eq('id', blockoutId);
      state = state.where((b) => b.id != blockoutId).toList();
      return;
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError('Blockouts require an active Supabase connection.');
    }

    SupabaseService.mockBlockouts.removeWhere((b) => b.id == blockoutId);
    state = state.where((b) => b.id != blockoutId).toList();
  }

  void syncFromDemoStore() {
    if (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled) {
      state = List<StaffBlockout>.from(SupabaseService.mockBlockouts);
    }
  }
}

final blockoutsProvider =
    StateNotifierProvider<BlockoutNotifier, List<StaffBlockout>>((ref) {
      return BlockoutNotifier();
    });

final businessBlockoutsProvider = Provider.family<List<StaffBlockout>, String>((
  ref,
  businessId,
) {
  final all = ref.watch(blockoutsProvider);
  return all.where((b) => b.businessId == businessId).toList()
    ..sort((a, b) => a.startTime.compareTo(b.startTime));
});
