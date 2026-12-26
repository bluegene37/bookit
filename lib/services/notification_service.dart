// Gene - Nov, 03, 2026: In-App Notifications service with read/unread state management
// Gene - Nov, 04, 2026: Supabase notifications table synchronization & realtime updates
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/notification_item.dart';
import 'supabase_service.dart';
// Gene - Nov 07, 2026: Added auth_service and demo_data imports for user-scoped notification filtering and markAllAsRead
import 'auth_service.dart';
// Gene - Nov, 22, 2026: Added SupabaseConfig import for strict live-vs-demo notification scoping
import '../core/constants/supabase_config.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/constants/demo_data.dart';
import '../core/utils/app_error_logger.dart';

class NotificationsNotifier extends StateNotifier<List<NotificationItem>> {
  /*
  NotificationsNotifier()
      : super([
          NotificationItem(
            id: 'n-1',
            userId: '00000000-0000-0000-0000-000000000003',
            title: 'Booking Confirmed! 🎉',
            body: 'Your appointment at Apex Dental & Orthodontic Care is confirmed for this week.',
            type: 'booking_confirmed',
            isRead: false,
            createdAt: DateTime.now().subtract(const Duration(hours: 1)),
          ),
          NotificationItem(
            id: 'n-2',
            userId: '00000000-0000-0000-0000-000000000003',
            title: 'Pre-Visit Dental Reminder 🦷',
            body: 'Please arrive 10 minutes early to complete initial health check questions.',
            type: 'booking_reminder',
            isRead: true,
            createdAt: DateTime.now().subtract(const Duration(days: 1)),
          ),
        ]);
  */
  /*
  // Gene - Nov 07, 2026: Seed NotificationsNotifier from SupabaseService.mockNotifications
  NotificationsNotifier() : super(List.from(SupabaseService.mockNotifications));

  void reloadDemoNotifications() {
    state = List.from(SupabaseService.mockNotifications);
  }

  // Gene - Nov, 04, 2026: Load notifications from Supabase notifications table
  Future<void> loadNotifications(String userId) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        final data = await client
            .from('notifications')
            .select()
            .eq('user_id', userId)
            .order('created_at', ascending: false);
        final list = (data as List).map((r) => NotificationItem.fromJson(r)).toList();
        if (list.isNotEmpty) {
          state = list;
        }
      } catch (_) {}
    }
  }
  */

  // Gene - Nov, 22, 2026: Start with empty notifications in live mode and always replace state on loadNotifications
  RealtimeChannel? _realtimeChannel;

  /*
  NotificationsNotifier()
    : super(
        SupabaseService.client != null
            ? const []
            : List.from(SupabaseService.mockNotifications),
      );

  // Gene - December, 2, 2026: Subscribe to live Supabase Realtime notification inserts/updates per user
  void subscribeToRealtime(String userId) {
    final client = SupabaseService.client;
    if (client == null) return;
    _realtimeChannel?.unsubscribe();
    _realtimeChannel = client
        .channel('public:notifications:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) => loadNotifications(userId),
        )
        .subscribe();
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }
  */
  // Gene - Dec, 25, 2026: seed mock notifications only in demo mode and clean up Realtime channels with removeChannel
  NotificationsNotifier()
    : super(
        (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled)
            ? List.from(SupabaseService.mockNotifications)
            : const [],
      );

  void _cleanupRealtimeChannel() {
    final channel = _realtimeChannel;
    _realtimeChannel = null;
    if (channel == null) return;
    final client = SupabaseService.client;
    if (client != null) {
      client.removeChannel(channel);
    } else {
      channel.unsubscribe();
    }
  }

  void subscribeToRealtime(String userId) {
    final client = SupabaseService.client;
    if (client == null) return;
    _cleanupRealtimeChannel();
    _realtimeChannel = client
        .channel('public:notifications:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) => loadNotifications(userId),
        )
        .subscribe();
  }

  @override
  void dispose() {
    _cleanupRealtimeChannel();
    super.dispose();
  }

  void reloadDemoNotifications() {
    if (!SupabaseConfig.isDemoModeEnabled) return;
    state = List.from(SupabaseService.mockNotifications);
  }

  Future<void> loadNotifications(String userId) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        final data = await client
            .from('notifications')
            .select()
            .eq('user_id', userId)
            .order('created_at', ascending: false);
        state = (data as List)
            .map((r) => NotificationItem.fromJson(r))
            .toList();
      } catch (_) {}
    }
  }

  // Gene - December, 2, 2026: Return Future<void> and log live errors on markAsRead
  Future<void> markAsRead(String id) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client
            .from('notifications')
            .update({'is_read': true})
            .eq('id', id);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'NotificationsNotifier',
          operation: 'markAsRead',
          error: e,
          stackTrace: st,
        );
      }
    }

    state = state.map((n) {
      if (n.id == id) {
        return NotificationItem(
          id: n.id,
          userId: n.userId,
          businessId: n.businessId,
          bookingId: n.bookingId,
          title: n.title,
          body: n.body,
          type: n.type,
          isRead: true,
          createdAt: n.createdAt,
        );
      }
      return n;
    }).toList();
  }

  /*
  void addNotification(NotificationItem item) {
    state = [item, ...state];
  }
}

final notificationsProvider = StateNotifierProvider<NotificationsNotifier, List<NotificationItem>>((ref) {
  return NotificationsNotifier();
});

final unreadNotificationCountProvider = Provider<int>((ref) {
  final items = ref.watch(notificationsProvider);
  return items.where((n) => !n.isRead).length;
});
  */
  // Gene - Nov 07, 2026: Sync addNotification and markAllAsRead with SupabaseService.mockNotifications (avoid duplicate insert)
  void addNotification(NotificationItem item) {
    if (!SupabaseService.mockNotifications.any((n) => n.id == item.id)) {
      SupabaseService.mockNotifications.insert(0, item);
    }
    state = [item, ...state];
  }

  // Gene - December, 2, 2026: Return Future<void> and log live errors on markAllAsRead
  Future<void> markAllAsRead({String? userId}) async {
    final client = SupabaseService.client;
    if (client != null && userId != null) {
      try {
        await client
            .from('notifications')
            .update({'is_read': true})
            .eq('user_id', userId);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'NotificationsNotifier',
          operation: 'markAllAsRead',
          error: e,
          stackTrace: st,
        );
      }
    }

    for (int i = 0; i < SupabaseService.mockNotifications.length; i++) {
      final n = SupabaseService.mockNotifications[i];
      if (userId == null || n.userId == userId) {
        SupabaseService.mockNotifications[i] = NotificationItem(
          id: n.id,
          userId: n.userId,
          businessId: n.businessId,
          bookingId: n.bookingId,
          title: n.title,
          body: n.body,
          type: n.type,
          isRead: true,
          createdAt: n.createdAt,
        );
      }
    }

    state = state.map((n) {
      if (userId == null || n.userId == userId) {
        return NotificationItem(
          id: n.id,
          userId: n.userId,
          businessId: n.businessId,
          bookingId: n.bookingId,
          title: n.title,
          body: n.body,
          type: n.type,
          isRead: true,
          createdAt: n.createdAt,
        );
      }
      return n;
    }).toList();
  }
}

/*
final notificationsProvider = StateNotifierProvider<NotificationsNotifier, List<NotificationItem>>((ref) {
  return NotificationsNotifier();
});

// Gene - Nov 07, 2026: User-scoped notifications provider with Demo fallback
final userNotificationsProvider = Provider<List<NotificationItem>>((ref) {
  final items = ref.watch(notificationsProvider);
  final user = ref.watch(authProvider).user;
  if (user == null) {
    return items.where((n) => n.userId == DemoData.clientUserId).toList();
  }
  final filtered = items.where((n) => n.userId == user.id).toList();
  return filtered.isNotEmpty ? filtered : items;
});
*/

// Gene - Nov, 22, 2026: Auto-load live user notifications on auth changes and strictly isolate notifications in live/release mode
final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, List<NotificationItem>>((ref) {
      final notifier = NotificationsNotifier();
      final userId = ref.watch(authProvider.select((s) => s.user?.id));
      if (userId != null && SupabaseService.client != null) {
        Future.microtask(() {
          notifier.loadNotifications(userId);
          notifier.subscribeToRealtime(userId);
        });
      }
      return notifier;
    });

final userNotificationsProvider = Provider<List<NotificationItem>>((ref) {
  final items = ref.watch(notificationsProvider);
  final user = ref.watch(authProvider).user;
  final isLiveOrRelease =
      SupabaseService.client != null || !SupabaseConfig.isDemoModeEnabled;

  if (isLiveOrRelease) {
    if (user == null) return const [];
    return items.where((n) => n.userId == user.id).toList();
  }

  if (user == null) {
    return items.where((n) => n.userId == DemoData.clientUserId).toList();
  }
  final filtered = items.where((n) => n.userId == user.id).toList();
  return filtered.isNotEmpty ? filtered : items;
});

/*
final unreadNotificationCountProvider = Provider<int>((ref) {
  final items = ref.watch(userNotificationsProvider);
  return items.where((n) => !n.isRead).length;
});
*/
// Gene - Dec, 25, 2026: narrow rebuilds with .select() so badge widgets only rebuild when unread count changes
final unreadNotificationCountProvider = Provider<int>((ref) {
  return ref.watch(
    userNotificationsProvider.select(
      (items) => items.where((n) => !n.isRead).length,
    ),
  );
});
