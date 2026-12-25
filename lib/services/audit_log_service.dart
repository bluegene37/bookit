// Gene - Dec, 25, 2026: append-only operational audit log service
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/constants/supabase_config.dart';
import '../core/utils/app_error_logger.dart';
import '../models/audit_log_entry.dart';
import 'auth_service.dart';
import 'supabase_service.dart';

class AuditLogNotifier extends StateNotifier<List<AuditLogEntry>> {
  final Ref? _ref;

  AuditLogNotifier([this._ref, bool autoLoad = true])
    : super(
        (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled)
            ? List<AuditLogEntry>.from(SupabaseService.mockAuditLogs)
            : const [],
      ) {
    if (autoLoad) {
      loadLogs();
    }
  }

  Future<void> loadLogs({String? businessId}) async {
    final client = SupabaseService.client;
    if (client == null) {
      if (SupabaseConfig.isDemoModeEnabled) {
        final all = List<AuditLogEntry>.from(SupabaseService.mockAuditLogs);
        state = businessId == null
            ? all
            : all.where((l) => l.businessId == businessId).toList();
      }
      return;
    }

    try {
      var query = client.from('audit_logs').select();
      if (businessId != null) {
        query = query.eq('business_id', businessId);
      }
      final data = await query.order('created_at', ascending: false).limit(150);
      state = (data as List)
          .whereType<Map>()
          .map((row) => AuditLogEntry.fromJson(Map<String, dynamic>.from(row)))
          .toList();
    } catch (e, st) {
      AppErrorLogger.report(
        service: 'AuditLogNotifier',
        operation: 'loadLogs',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<void> record({
    required String businessId,
    required String action,
    required String entityType,
    String? entityId,
    required String summary,
    Map<String, dynamic> metadata = const {},
  }) async {
    final user = _ref?.read(authProvider).user;
    final entry = AuditLogEntry(
      id: const Uuid().v4(),
      businessId: businessId,
      actorId: user?.id,
      actorName: user?.fullName ?? 'Clinic Manager',
      actorRole: user?.role ?? 'business_owner',
      action: action,
      entityType: entityType,
      entityId: entityId,
      summary: summary,
      metadata: metadata,
      createdAt: DateTime.now(),
    );

    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.rpc(
          'record_audit_log',
          params: {
            'p_business_id': businessId,
            'p_action': action,
            'p_entity_type': entityType,
            'p_entity_id': entityId,
            'p_summary': summary,
            'p_metadata': metadata,
          },
        );
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'AuditLogNotifier',
          operation: 'record',
          error: e,
          stackTrace: st,
        );
      }
      state = [entry, ...state];
      return;
    }

    if (!SupabaseConfig.isDemoModeEnabled) return;

    SupabaseService.mockAuditLogs.insert(0, entry);
    state = [entry, ...state];
  }

  void syncFromDemoStore() {
    if (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled) {
      state = List<AuditLogEntry>.from(SupabaseService.mockAuditLogs);
    }
  }
}

final auditLogsProvider =
    StateNotifierProvider<AuditLogNotifier, List<AuditLogEntry>>((ref) {
      return AuditLogNotifier(ref);
    });

final businessAuditLogsProvider = Provider.family<List<AuditLogEntry>, String>((
  ref,
  businessId,
) {
  final all = ref.watch(auditLogsProvider);
  return all.where((l) => l.businessId == businessId).toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
});
