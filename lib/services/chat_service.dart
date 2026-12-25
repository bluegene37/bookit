// Gene - Dec, 25, 2026: two-way Realtime booking chat service with participant unread tracking
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/constants/supabase_config.dart';
import '../core/utils/app_error_logger.dart';
import '../models/booking_message.dart';
import 'supabase_service.dart';

class ChatNotifier extends StateNotifier<List<BookingMessage>> {
  final Map<String, RealtimeChannel> _channels = {};

  ChatNotifier()
    : super(
        (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled)
            ? List<BookingMessage>.from(SupabaseService.mockBookingMessages)
            : const [],
      );

  Future<void> loadMessages(String bookingId) async {
    final client = SupabaseService.client;
    if (client == null) {
      if (SupabaseConfig.isDemoModeEnabled) {
        state = List<BookingMessage>.from(SupabaseService.mockBookingMessages);
      }
      return;
    }

    try {
      final data = await client
          .from('booking_messages')
          .select()
          .eq('booking_id', bookingId)
          .order('created_at', ascending: true);
      final fetched = (data as List)
          .whereType<Map>()
          .map((row) => BookingMessage.fromJson(Map<String, dynamic>.from(row)))
          .toList();
      final others = state.where((m) => m.bookingId != bookingId).toList();
      state = [...others, ...fetched]
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    } catch (e, st) {
      AppErrorLogger.report(
        service: 'ChatNotifier',
        operation: 'loadMessages',
        error: e,
        stackTrace: st,
      );
    }
  }

  void subscribeToBooking(String bookingId) {
    final client = SupabaseService.client;
    if (client == null || _channels.containsKey(bookingId)) return;
    final channel = client
        .channel('public:booking_messages:$bookingId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'booking_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'booking_id',
            value: bookingId,
          ),
          callback: (_) => loadMessages(bookingId),
        )
        .subscribe();
    _channels[bookingId] = channel;
  }

  void unsubscribeFromBooking(String bookingId) {
    final channel = _channels.remove(bookingId);
    if (channel != null) {
      final client = SupabaseService.client;
      if (client != null) {
        client.removeChannel(channel);
      } else {
        channel.unsubscribe();
      }
    }
  }

  Future<BookingMessage> sendMessage({
    required String bookingId,
    required String businessId,
    required String senderId,
    required String senderRole,
    required String senderName,
    required String body,
    String messageType = 'text',
  }) async {
    final cleaned = body.trim();
    if (cleaned.isEmpty) {
      throw StateError('Message cannot be empty.');
    }

    final draft = BookingMessage(
      id: const Uuid().v4(),
      bookingId: bookingId,
      businessId: businessId,
      senderId: senderId,
      senderRole: senderRole,
      senderName: senderName,
      body: cleaned,
      messageType: messageType,
      createdAt: DateTime.now(),
    );

    final client = SupabaseService.client;
    if (client != null) {
      final res = await client
          .from('booking_messages')
          .insert({
            'booking_id': draft.bookingId,
            'business_id': draft.businessId,
            'sender_id': draft.senderId,
            'sender_role': draft.senderRole,
            'sender_name_snapshot': draft.senderName,
            'body': draft.body,
            'message_type': draft.messageType,
          })
          .select()
          .single();
      final created = BookingMessage.fromJson(Map<String, dynamic>.from(res));
      state = [...state, created]
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return created;
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError('Booking chat requires an active Supabase connection.');
    }

    SupabaseService.mockBookingMessages.add(draft);
    state = [...state, draft]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return draft;
  }

  int unreadCountForBooking(String bookingId, {required String viewerId}) {
    return state
        .where(
          (m) =>
              m.bookingId == bookingId && m.senderId != viewerId && m.isUnread,
        )
        .length;
  }

  Future<void> markAllRead(String bookingId, {required String viewerId}) async {
    final now = DateTime.now();
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client
            .from('booking_messages')
            .update({'read_at': now.toUtc().toIso8601String()})
            .eq('booking_id', bookingId)
            .neq('sender_id', viewerId)
            .isFilter('read_at', null);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'ChatNotifier',
          operation: 'markAllRead',
          error: e,
          stackTrace: st,
        );
      }
    }

    final updated = state.map((m) {
      if (m.bookingId == bookingId && m.senderId != viewerId && m.isUnread) {
        return m.copyWith(readAt: now);
      }
      return m;
    }).toList();

    if (client == null && SupabaseConfig.isDemoModeEnabled) {
      SupabaseService.mockBookingMessages
        ..clear()
        ..addAll(updated);
    }
    state = updated;
  }

  void syncFromDemoStore() {
    if (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled) {
      state = List<BookingMessage>.from(SupabaseService.mockBookingMessages);
    }
  }

  @override
  void dispose() {
    for (final id in _channels.keys.toList()) {
      unsubscribeFromBooking(id);
    }
    super.dispose();
  }
}

final chatProvider = StateNotifierProvider<ChatNotifier, List<BookingMessage>>((
  ref,
) {
  return ChatNotifier();
});

final bookingMessagesProvider = Provider.family<List<BookingMessage>, String>((
  ref,
  bookingId,
) {
  final all = ref.watch(chatProvider);
  return all.where((m) => m.bookingId == bookingId).toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
});
