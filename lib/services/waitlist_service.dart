// Gene - Dec, 25, 2026: smart waitlist queue service with 30-minute priority offer claim and cascade
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/constants/supabase_config.dart';
import '../core/utils/app_error_logger.dart';
import '../models/notification_item.dart';
import '../models/waitlist_entry.dart';
import 'auth_service.dart';
import 'notification_service.dart';
import 'supabase_service.dart';

class WaitlistNotifier extends StateNotifier<List<WaitlistEntry>> {
  final Ref? _ref;

  WaitlistNotifier([this._ref, bool autoLoad = true])
    : super(
        (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled)
            ? List<WaitlistEntry>.from(SupabaseService.mockWaitlistEntries)
            : const [],
      ) {
    if (autoLoad) {
      loadWaitlist();
    }
  }

  void _emitNotification({
    required String userId,
    required String businessId,
    required String title,
    required String body,
    required String type,
  }) {
    if (userId.trim().isEmpty) return;
    final item = NotificationItem(
      id: 'notif-wl-${DateTime.now().microsecondsSinceEpoch}',
      userId: userId,
      businessId: businessId,
      title: title,
      body: body,
      type: type,
      isRead: false,
      createdAt: DateTime.now(),
    );
    if (_ref != null) {
      _ref.read(notificationsProvider.notifier).addNotification(item);
    } else {
      SupabaseService.mockNotifications.insert(0, item);
    }
  }

  Future<void> loadWaitlist({String? businessId, String? clientId}) async {
    final client = SupabaseService.client;
    if (client == null) {
      if (SupabaseConfig.isDemoModeEnabled) {
        var list = List<WaitlistEntry>.from(
          SupabaseService.mockWaitlistEntries,
        );
        if (businessId != null) {
          list = list.where((e) => e.businessId == businessId).toList();
        }
        if (clientId != null) {
          list = list.where((e) => e.clientId == clientId).toList();
        }
        state = list;
      }
      return;
    }

    try {
      var query = client.from('waitlist_entries').select('''
        *,
        businesses (name),
        services (name),
        business_staff (name),
        profiles:client_id (full_name)
      ''');
      if (businessId != null) {
        query = query.eq('business_id', businessId);
      }
      if (clientId != null) {
        query = query.eq('client_id', clientId);
      }
      final data = await query.order('created_at', ascending: true);
      state = (data as List)
          .whereType<Map>()
          .map((row) => WaitlistEntry.fromJson(Map<String, dynamic>.from(row)))
          .toList();
    } catch (e, st) {
      AppErrorLogger.report(
        service: 'WaitlistNotifier',
        operation: 'loadWaitlist',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<WaitlistEntry> joinWaitlist({
    required String businessId,
    required String clientId,
    required String serviceId,
    String? staffId,
    required DateTime preferredDate,
    String preferredWindow = 'any',
    String? notes,
    String? businessName,
    String? serviceName,
    String? staffName,
    String? clientName,
  }) async {
    final entry = WaitlistEntry(
      id: const Uuid().v4(),
      businessId: businessId,
      clientId: clientId,
      serviceId: serviceId,
      staffId: staffId,
      preferredDate: DateTime(
        preferredDate.year,
        preferredDate.month,
        preferredDate.day,
      ),
      preferredWindow: preferredWindow,
      status: 'waiting',
      notes: notes?.trim().isNotEmpty == true ? notes!.trim() : null,
      createdAt: DateTime.now(),
      businessName: businessName,
      serviceName: serviceName,
      staffName: staffName,
      clientName: clientName,
    );

    final client = SupabaseService.client;
    if (client != null) {
      final res = await client
          .from('waitlist_entries')
          .insert({
            'business_id': entry.businessId,
            'client_id': entry.clientId,
            'service_id': entry.serviceId,
            'staff_id': entry.staffId,
            'preferred_date': entry.toJson()['preferred_date'],
            'preferred_window': entry.preferredWindow,
            'status': 'waiting',
            'notes': entry.notes,
          })
          .select('''
            *,
            businesses (name),
            services (name),
            business_staff (name),
            profiles:client_id (full_name)
          ''')
          .single();
      final created = WaitlistEntry.fromJson(Map<String, dynamic>.from(res));
      state = [...state, created];
      return created;
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError('Joining a waitlist requires a Supabase connection.');
    }

    SupabaseService.mockWaitlistEntries.add(entry);
    state = [...state, entry];
    return entry;
  }

  Future<String?> offerNextForSlot({
    required String businessId,
    required DateTime slotStart,
    required DateTime slotEnd,
    String? staffId,
  }) async {
    if (!slotStart.isAfter(DateTime.now())) return null;

    final client = SupabaseService.client;
    if (client != null) {
      try {
        final nextId = await client.rpc(
          'offer_next_waitlist_slot',
          params: {
            'p_business_id': businessId,
            'p_slot_start': slotStart.toUtc().toIso8601String(),
            'p_slot_end': slotEnd.toUtc().toIso8601String(),
            'p_staff_id': staffId,
          },
        );
        await loadWaitlist(businessId: businessId);
        return nextId?.toString();
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'WaitlistNotifier',
          operation: 'offerNextForSlot',
          error: e,
          stackTrace: st,
        );
        return null;
      }
    }

    if (!SupabaseConfig.isDemoModeEnabled) return null;

    final now = DateTime.now();
    // Expire overdue offers first
    final refreshed = state.map((e) {
      if (e.businessId == businessId &&
          e.status == 'offered' &&
          e.offerExpiresAt != null &&
          !e.offerExpiresAt!.isAfter(now)) {
        return e.copyWith(status: 'expired');
      }
      return e;
    }).toList();

    final candidates = refreshed.where((e) {
      if (e.businessId != businessId || e.status != 'waiting') return false;
      if (!e.matchesSlotTime(slotStart)) return false;
      if (e.staffId != null && staffId != null && e.staffId != staffId) {
        return false;
      }
      return true;
    }).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    if (candidates.isEmpty) {
      _replaceLocalState(refreshed);
      return null;
    }

    final winner = candidates.first;
    final offered = winner.copyWith(
      status: 'offered',
      offeredSlotStart: slotStart,
      offeredSlotEnd: slotEnd,
      offerExpiresAt: now.add(const Duration(minutes: 30)),
    );

    final updated = refreshed
        .map((e) => e.id == winner.id ? offered : e)
        .toList();
    _replaceLocalState(updated);

    _emitNotification(
      userId: offered.clientId,
      businessId: offered.businessId,
      title: 'Priority Slot Opened: ${offered.serviceName ?? 'Appointment'}',
      body:
          'A slot opened at ${offered.businessName ?? 'your clinic'} (${offered.formattedOfferedSlot ?? offered.formattedPreferredDate}). Claim it within 30 minutes.',
      type: 'waitlist_offer',
    );
    return offered.id;
  }

  Future<void> claimOffer(String waitlistId, {String? bookingId}) async {
    final client = SupabaseService.client;
    if (client != null) {
      await client.rpc(
        'claim_waitlist_offer',
        params: {'p_waitlist_id': waitlistId, 'p_booking_id': bookingId},
      );
      state = state
          .map(
            (e) => e.id == waitlistId
                ? e.copyWith(status: 'claimed', claimedBookingId: bookingId)
                : e,
          )
          .toList();
      return;
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError(
        'Claiming a waitlist offer requires a Supabase connection.',
      );
    }

    final target = state.where((e) => e.id == waitlistId).firstOrNull;
    if (target == null || !target.isOfferActive) {
      throw StateError('This waitlist offer is no longer active.');
    }

    final updated = state
        .map(
          (e) => e.id == waitlistId
              ? e.copyWith(status: 'claimed', claimedBookingId: bookingId)
              : e,
        )
        .toList();
    _replaceLocalState(updated);
  }

  Future<String?> declineOffer(
    String waitlistId, {
    bool asAdmin = false,
  }) async {
    final client = SupabaseService.client;
    if (client != null) {
      final nextId = await client.rpc(
        'decline_waitlist_offer',
        params: {'p_waitlist_id': waitlistId},
      );
      await loadWaitlist();
      return nextId?.toString();
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError(
        'Declining a waitlist offer requires a Supabase connection.',
      );
    }

    final target = state.where((e) => e.id == waitlistId).firstOrNull;
    if (target == null) return null;

    final nextStatus = asAdmin ? 'expired' : 'cancelled';
    final updated = state
        .map((e) => e.id == waitlistId ? e.copyWith(status: nextStatus) : e)
        .toList();
    _replaceLocalState(updated);

    if (target.offeredSlotStart != null && target.offeredSlotEnd != null) {
      return offerNextForSlot(
        businessId: target.businessId,
        slotStart: target.offeredSlotStart!,
        slotEnd: target.offeredSlotEnd!,
        staffId: target.staffId,
      );
    }
    return null;
  }

  Future<void> cancelEntry(String waitlistId) async {
    final client = SupabaseService.client;
    if (client != null) {
      await client
          .from('waitlist_entries')
          .update({'status': 'cancelled'})
          .eq('id', waitlistId);
      state = state
          .map((e) => e.id == waitlistId ? e.copyWith(status: 'cancelled') : e)
          .toList();
      return;
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError(
        'Updating waitlist entries requires a Supabase connection.',
      );
    }

    final updated = state
        .map((e) => e.id == waitlistId ? e.copyWith(status: 'cancelled') : e)
        .toList();
    _replaceLocalState(updated);
  }

  void _replaceLocalState(List<WaitlistEntry> next) {
    SupabaseService.mockWaitlistEntries
      ..clear()
      ..addAll(next);
    state = next;
  }

  void syncFromDemoStore() {
    if (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled) {
      state = List<WaitlistEntry>.from(SupabaseService.mockWaitlistEntries);
    }
  }
}

final waitlistProvider =
    StateNotifierProvider<WaitlistNotifier, List<WaitlistEntry>>((ref) {
      return WaitlistNotifier(ref);
    });

final clientWaitlistProvider = Provider<List<WaitlistEntry>>((ref) {
  final all = ref.watch(waitlistProvider);
  final user = ref.watch(authProvider).user;
  if (user == null) return const [];
  return all
      .where((e) => e.clientId == user.id && e.status != 'cancelled')
      .toList()
    ..sort((a, b) {
      if (a.isOfferActive != b.isOfferActive) {
        return a.isOfferActive ? -1 : 1;
      }
      return a.preferredDate.compareTo(b.preferredDate);
    });
});

final businessWaitlistProvider = Provider.family<List<WaitlistEntry>, String>((
  ref,
  businessId,
) {
  final all = ref.watch(waitlistProvider);
  return all
      .where(
        (e) =>
            e.businessId == businessId &&
            (e.status == 'waiting' || e.status == 'offered'),
      )
      .toList()
    ..sort((a, b) {
      if (a.isOfferActive != b.isOfferActive) {
        return a.isOfferActive ? -1 : 1;
      }
      return a.createdAt.compareTo(b.createdAt);
    });
});
