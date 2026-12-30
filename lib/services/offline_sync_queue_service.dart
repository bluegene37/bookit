// Gene - Dec, 25, 2026: persistent FIFO offline reception mutation queue with replay and retry tracking
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/storage/local_key_value_store.dart';

enum OfflineMutationStatus { pending, syncing, failed }

class OfflineMutation {
  final String id;
  final String bookingId;
  final String businessId;
  final String operation;
  final String summary;
  final Map<String, dynamic> payload;
  final OfflineMutationStatus status;
  final int retryCount;
  final String? lastError;
  final DateTime createdAt;

  const OfflineMutation({
    required this.id,
    required this.bookingId,
    required this.businessId,
    required this.operation,
    required this.summary,
    this.payload = const {},
    this.status = OfflineMutationStatus.pending,
    this.retryCount = 0,
    this.lastError,
    required this.createdAt,
  });

  OfflineMutation copyWith({
    OfflineMutationStatus? status,
    int? retryCount,
    String? lastError,
    bool clearError = false,
  }) {
    return OfflineMutation(
      id: id,
      bookingId: bookingId,
      businessId: businessId,
      operation: operation,
      summary: summary,
      payload: payload,
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      lastError: clearError ? null : (lastError ?? this.lastError),
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'booking_id': bookingId,
      'business_id': businessId,
      'operation': operation,
      'summary': summary,
      'payload': payload,
      'status': status.name,
      'retry_count': retryCount,
      'last_error': lastError,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  factory OfflineMutation.fromJson(Map<String, dynamic> json) {
    final statusName = json['status']?.toString() ?? 'pending';
    final parsedStatus =
        OfflineMutationStatus.values
            .where((s) => s.name == statusName)
            .firstOrNull ??
        OfflineMutationStatus.pending;
    return OfflineMutation(
      id: json['id']?.toString() ?? const Uuid().v4(),
      bookingId: json['booking_id']?.toString() ?? '',
      businessId: json['business_id']?.toString() ?? '',
      operation: json['operation']?.toString() ?? 'status_update',
      summary: json['summary']?.toString() ?? 'Pending reception update',
      payload: json['payload'] is Map
          ? Map<String, dynamic>.from(json['payload'] as Map)
          : const {},
      status: parsedStatus,
      retryCount: (json['retry_count'] as num?)?.toInt() ?? 0,
      lastError: json['last_error']?.toString(),
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}

class OfflineReplayResult {
  final int syncedCount;
  final int failedCount;

  const OfflineReplayResult({
    required this.syncedCount,
    required this.failedCount,
  });
}

class OfflineSyncQueueNotifier extends StateNotifier<List<OfflineMutation>> {
  static const String storageKey = 'bookit_offline_sync_queue_v1';
  static const int maxRetries = 5;

  final LocalKeyValueStore _store;
  bool _isReplaying = false;

  OfflineSyncQueueNotifier(this._store, {bool autoLoad = true})
    : super(const []) {
    if (autoLoad) {
      loadPersisted();
    }
  }

  bool get isReplaying => _isReplaying;

  Future<void> loadPersisted() async {
    final raw = await _store.getString(storageKey);
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        state = decoded
            .whereType<Map>()
            .map(
              (item) =>
                  OfflineMutation.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList();
      }
    } catch (_) {
      state = const [];
    }
  }

  Future<void> _persist() async {
    if (state.isEmpty) {
      await _store.remove(storageKey);
      return;
    }
    final encoded = jsonEncode(state.map((m) => m.toJson()).toList());
    await _store.setString(storageKey, encoded);
  }

  Future<OfflineMutation> enqueue({
    required String bookingId,
    required String businessId,
    required String operation,
    required String summary,
    Map<String, dynamic> payload = const {},
  }) async {
    final mutation = OfflineMutation(
      id: const Uuid().v4(),
      bookingId: bookingId,
      businessId: businessId,
      operation: operation,
      summary: summary,
      payload: payload,
      createdAt: DateTime.now(),
    );
    state = [...state, mutation];
    await _persist();
    return mutation;
  }

  Future<void> discardMutation(String id) async {
    state = state.where((m) => m.id != id).toList();
    await _persist();
  }

  Future<void> clearBusinessQueue(String businessId) async {
    state = state.where((m) => m.businessId != businessId).toList();
    await _persist();
  }

  // Gene - Dec, 30, 2026: clear all queued offline mutations when resetting demo state
  Future<void> clearAll() async {
    state = const [];
    await _persist();
  }

  Future<OfflineReplayResult> replayPending({
    required Future<void> Function(OfflineMutation mutation) executor,
    String? businessId,
  }) async {
    if (_isReplaying) {
      return const OfflineReplayResult(syncedCount: 0, failedCount: 0);
    }
    _isReplaying = true;
    int synced = 0;
    int failed = 0;

    try {
      final snapshot = List<OfflineMutation>.from(state);
      for (final item in snapshot) {
        if (businessId != null && item.businessId != businessId) continue;
        if (item.retryCount >= maxRetries) continue;

        state = state
            .map(
              (m) => m.id == item.id
                  ? m.copyWith(
                      status: OfflineMutationStatus.syncing,
                      clearError: true,
                    )
                  : m,
            )
            .toList();

        try {
          await executor(item);
          state = state.where((m) => m.id != item.id).toList();
          synced++;
        } catch (e) {
          failed++;
          state = state
              .map(
                (m) => m.id == item.id
                    ? m.copyWith(
                        status: OfflineMutationStatus.failed,
                        retryCount: m.retryCount + 1,
                        lastError: e.toString(),
                      )
                    : m,
              )
              .toList();
        }
      }
      await _persist();
      return OfflineReplayResult(syncedCount: synced, failedCount: failed);
    } finally {
      _isReplaying = false;
    }
  }
}

final offlineSyncQueueProvider =
    StateNotifierProvider<OfflineSyncQueueNotifier, List<OfflineMutation>>((
      ref,
    ) {
      final store = ref.watch(localKeyValueStoreProvider);
      return OfflineSyncQueueNotifier(store);
    });

final pendingOfflineMutationCountProvider = Provider.family<int, String>((
  ref,
  businessId,
) {
  return ref.watch(
    offlineSyncQueueProvider.select(
      (list) => list.where((m) => m.businessId == businessId).length,
    ),
  );
});
