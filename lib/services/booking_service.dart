// Gene - Nov, 03, 2026: Booking management repository and Riverpod providers
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/booking.dart';
import 'supabase_service.dart';
// Gene - Nov 07, 2026: Added auth_service and demo_data imports for user-scoped clientBookingsProvider filtering
import 'auth_service.dart';
import '../core/constants/demo_data.dart';
// Gene - Nov, 22, 2026: Added SupabaseConfig for strict live-vs-demo client booking isolation
import '../core/constants/supabase_config.dart';
// Gene - Nov 07, 2026: Added notification_item and notification_service imports for real-time lifecycle notifications
import '../models/notification_item.dart';
import 'notification_service.dart';

// Gene - Nov 07, 2026: Added AppErrorLogger, Business, BusinessStaff, and SlotCalculator imports for date-windowed queries and server-side RPC slot calculation
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/utils/app_error_logger.dart';
import '../models/business.dart';
import '../models/business_staff.dart';
// Gene - Dec, 01, 2026: Added Payment and ServiceItem imports for manual payment verification & dispatch transitions
import '../models/payment.dart';
import '../models/service_item.dart';
import '../features/booking_engine/domain/slot_calculator.dart';
// Gene - Dec, 25, 2026: import blockout, waitlist, and recurring series support for BookingNotifier
import '../models/recurring_series.dart';
import '../models/staff_blockout.dart';
import 'blockout_service.dart';
import 'waitlist_service.dart';
// Gene - Dec, 25, 2026: import audit log and dispatch tracking for reassignment logging and en-route privacy auto-stop
import 'audit_log_service.dart';
import 'dispatch_tracking_service.dart';
// Gene - Dec, 25, 2026: import OfflineMutation for reception offline queue replay
import 'offline_sync_queue_service.dart';

class BookingNotifier extends StateNotifier<List<Booking>> {
  final Ref? _ref;
  /*
  // Gene - Nov, 03, 2026: Initial constructor with mock bookings only
  BookingNotifier() : super(List.from(SupabaseService.mockBookings));
  */

  /*
  // Gene - Nov, 04, 2026: Updated constructor automatically syncing with live Supabase bookings table
  BookingNotifier() : super(List.from(SupabaseService.mockBookings)) {
    loadBookings();
  }
  */

  /*
  // Gene - Nov 07, 2026: Added optional Ref to dispatch real-time in-app notifications on booking lifecycle events
  BookingNotifier([this._ref]) : super(List.from(SupabaseService.mockBookings)) {
    loadBookings();
  }
  */

  /*
  // Gene - Nov, 22, 2026: Start with empty list in live Supabase mode so mock bookings never flash or linger
  // Gene - Dec, 23, 2026: allow skipping constructor autoLoad in live mode until auth user is ready
  BookingNotifier([this._ref, bool autoLoad = true])
    : super(
        SupabaseService.client != null
            ? const []
            : List.from(SupabaseService.mockBookings),
      ) {
    if (autoLoad) {
      loadBookings();
    }
  }
  */
  // Gene - Dec, 25, 2026: only seed mock bookings when demo mode is enabled
  BookingNotifier([this._ref, bool autoLoad = true])
    : super(
        (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled)
            ? List.from(SupabaseService.mockBookings)
            : const [],
      ) {
    if (autoLoad) {
      loadBookings();
    }
  }

  void _emitNotification({
    required String userId,
    String? businessId,
    String? bookingId,
    required String title,
    required String body,
    required String type,
  }) {
    // Gene - Nov, 22, 2026: Skip notification emission when clientId is empty (e.g. walk-in guest without user profile)
    if (userId.trim().isEmpty) return;
    final item = NotificationItem(
      id: 'notif-${DateTime.now().microsecondsSinceEpoch}',
      userId: userId,
      businessId: businessId,
      bookingId: bookingId,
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

  /*
  // Gene - Nov, 04, 2026: Synchronize bookings table with joined relations from Supabase
  Future<void> loadBookings({String? businessId, String? clientId}) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        var query = client.from('bookings').select('''
          *,
          businesses (name, settings),
          services (name),
          business_staff (name),
          profiles:client_id (full_name),
          booking_items (*),
          recurring_series (frequency, occurrence_count)
        ''');

        if (businessId != null) {
          query = query.eq('business_id', businessId);
        }
        if (clientId != null) {
          query = query.eq('client_id', clientId);
        }

        final data = await query.order('created_at', ascending: false);
        final list = (data as List).map((row) => Booking.fromJson(row)).toList();
        if (list.isNotEmpty) {
          state = list;
        }
      } catch (_) {}
    }
  }
  */

  // Gene - Nov 07, 2026: Enhanced loadBookings with server-side date-windowing (fromDate/toDate), range pagination (limit/offset), and structured error telemetry
  Future<void> loadBookings({
    String? businessId,
    String? clientId,
    DateTime? fromDate,
    DateTime? toDate,
    int limit = 200,
    int offset = 0,
  }) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        var query = client.from('bookings').select('''
          *,
          businesses (name, settings),
          services (name),
          business_staff (name),
          profiles:client_id (full_name),
          booking_items (*),
          recurring_series (frequency, occurrence_count)
        ''');

        if (businessId != null) {
          query = query.eq('business_id', businessId);
        }
        if (clientId != null) {
          query = query.eq('client_id', clientId);
        }
        if (fromDate != null) {
          query = query.gte('start_time', fromDate.toUtc().toIso8601String());
        }
        if (toDate != null) {
          query = query.lte('start_time', toDate.toUtc().toIso8601String());
        }

        final data = await query
            .order('created_at', ascending: false)
            .range(offset, offset + limit - 1);
        final list = (data as List)
            .map((row) => Booking.fromJson(row))
            .toList();
        // Gene - Nov, 22, 2026: Always assign live list (including empty) so stale mock items never persist
        // if (list.isNotEmpty) {
        //   state = list;
        // }
        state = list;
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'loadBookings',
          error: e,
          stackTrace: st,
        );
      }
    }
  }

  // Gene - Nov 07, 2026: Privacy-safe server-side slot calculation via `get_available_slots` RPC with deterministic local fallback
  /*
  Future<List<TimeSlot>> fetchAvailableSlots({
    required Business business,
    required DateTime date,
    int? customDurationMinutes,
    String? filterStaffId,
    BusinessStaff? staffMember,
  }) async {
  */
  // Gene - December, 2, 2026: Added optional excludeBookingId for conflict-free rescheduling and pass trustServerTimezone: true to SlotCalculator.fromRpcResponse (#16, #30)
  // Gene - Dec, 3, 2026: forward fulfillmentType to get_available_slots RPC and pass excludeBookingId to local fallback
  Future<List<TimeSlot>> fetchAvailableSlots({
    required Business business,
    required DateTime date,
    int? customDurationMinutes,
    String? filterStaffId,
    BusinessStaff? staffMember,
    String? excludeBookingId,
    String? fulfillmentType,
  }) async {
    final effectiveFulfillment =
        fulfillmentType ??
        (business.isHomeService ? 'home_service' : 'in_venue');
    final client = SupabaseService.client;
    if (client != null) {
      try {
        final dateStr =
            '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
        final rpcData = await client.rpc(
          'get_available_slots',
          params: {
            'p_business_id': business.id,
            'p_date': dateStr,
            'p_duration_minutes': customDurationMinutes,
            'p_staff_id': filterStaffId,
            'p_fulfillment_type': effectiveFulfillment,
            if (excludeBookingId != null && excludeBookingId.isNotEmpty)
              'p_exclude_booking_id': excludeBookingId,
          },
        );
        // Gene - Nov, 22, 2026: Trust live RPC result even when empty (e.g., closed day / outside notice window)
        // if (rpcData is List) {
        //   return SlotCalculator.fromRpcResponse(rpcData, staffMember: staffMember);
        // }
        // Gene - December, 2, 2026: Trust server IANA timezone availability on live RPC responses (#16)
        if (rpcData is List) {
          return SlotCalculator.fromRpcResponse(
            rpcData,
            staffMember: staffMember,
            trustServerTimezone: true,
          );
        }
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'fetchAvailableSlots',
          error: e,
          stackTrace: st,
        );
      }
    }

    final dayScopedBookings = SlotCalculator.filterBookingsForDate(
      state,
      date,
      businessId: business.id,
      staffId: filterStaffId,
      excludeBookingId: excludeBookingId,
    );

    // Gene - Dec, 25, 2026: pass active business blockouts and staff count into local SlotCalculator fallback
    final List<StaffBlockout> dayBlockouts = _ref != null
        ? _ref.read(businessBlockoutsProvider(business.id))
        : SupabaseService.mockBlockouts
              .where((b) => b.businessId == business.id)
              .toList();
    final activeStaffCount = SupabaseService.mockStaff
        .where((s) => s.businessId == business.id && s.isActive)
        .length;

    return SlotCalculator.calculateAvailableSlots(
      business: business,
      date: date,
      existingBookings: dayScopedBookings,
      customDurationMinutes: customDurationMinutes,
      filterStaffId: filterStaffId,
      staffMember: staffMember,
      excludeBookingId: excludeBookingId,
      blockouts: dayBlockouts,
      activeStaffCount: activeStaffCount > 0 ? activeStaffCount : 1,
    );
  }

  /*
  Future<void> createBooking(Booking booking) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        final res = await client.from('bookings').insert(booking.toJson()).select().single();
        final newBooking = Booking.fromJson(res);
        state = [newBooking, ...state];
        return;
      } catch (_) {}
    }

    // Local mock state update
    state = [booking, ...state];
  }
  */

  /*
  // Gene - Nov, 04, 2026: Updated createBooking to set status 'awaiting_payment', hold_expires_at, and payment_status for Stripe checkout
  Future<Booking> createBooking(Booking booking) async {
    final holdExpiresAt = DateTime.now().add(const Duration(minutes: 15));
    final pendingBooking = booking.copyWith(
      status: 'awaiting_payment',
      holdExpiresAt: booking.holdExpiresAt ?? holdExpiresAt,
      paymentStatus: 'unpaid',
      amountDue: booking.amountDue > 0 ? booking.amountDue : booking.totalPrice,
      amountPaid: 0.0,
    );

    final client = SupabaseService.client;
    if (client != null) {
      try {
        final res = await client.from('bookings').insert(pendingBooking.toJson()).select().single();
        final newBooking = Booking.fromJson(res);
        state = [newBooking, ...state];
        return newBooking;
      } catch (_) {}
    }

    // Local mock state update
    state = [pendingBooking, ...state];
    return pendingBooking;
  }
  */

  // Gene - Nov, 04, 2026: Updated createBooking to preserve confirmed status without hold timer for pay_at_venue services
  RealtimeChannel? _bookingsChannel;

  // Gene - December, 2, 2026: Live Supabase Realtime subscription on bookings table for multi-device reception & client sync
  void subscribeToRealtime() {
    final client = SupabaseService.client;
    if (client == null) return;
    _bookingsChannel?.unsubscribe();
    _bookingsChannel = client
        .channel('public:bookings:live')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'bookings',
          callback: (_) => loadBookings(),
        )
        .subscribe();
  }

  @override
  void dispose() {
    _bookingsChannel?.unsubscribe();
    super.dispose();
  }

  Future<Booking> createBooking(
    Booking booking, {
    bool preserveDirectStatus = false,
  }) async {
    /*
    final isConfirmed = booking.status == 'confirmed';
    final holdExpiresAt = isConfirmed ? null : (booking.holdExpiresAt ?? DateTime.now().add(const Duration(minutes: 15)));

    final bookingToInsert = booking.copyWith(
      status: isConfirmed ? 'confirmed' : 'awaiting_payment',
      holdExpiresAt: holdExpiresAt,
      paymentStatus: booking.paymentStatus.isNotEmpty ? booking.paymentStatus : 'unpaid',
      amountDue: booking.amountDue > 0 ? booking.amountDue : booking.totalPrice,
      amountPaid: booking.amountPaid,
    );
    */
    // Gene - December, 2, 2026: Preserve 'pending' for pay_at_venue + requires_approval when preserveDirectStatus is true (fixes #19)
    final isDirectStatus =
        booking.status == 'confirmed' ||
        booking.status == 'checked_in' ||
        (preserveDirectStatus && booking.status == 'pending');
    final holdExpiresAt = isDirectStatus
        ? null
        : (booking.holdExpiresAt ??
              DateTime.now().add(const Duration(minutes: 15)));

    final bookingToInsert = booking.copyWith(
      status: isDirectStatus ? booking.status : 'awaiting_payment',
      holdExpiresAt: holdExpiresAt,
      paymentStatus: booking.paymentStatus.isNotEmpty
          ? booking.paymentStatus
          : 'unpaid',
      amountDue: booking.amountDue > 0 ? booking.amountDue : booking.totalPrice,
      amountPaid: booking.amountPaid,
    );

    // Gene - Nov, 22, 2026: Optional businessOwnerId prevents falling back to DemoData.adminOwnerId for notifications and propagates live DB errors instead of masking them
    /*
    final client = SupabaseService.client;
    if (client != null) {
      try {
        final res = await client.from('bookings').insert(bookingToInsert.toJson()).select().single();
        final newBooking = Booking.fromJson(res);
        state = [newBooking, ...state];
        return newBooking;
      } catch (_) {}
    }

    // Local mock state update
    state = [bookingToInsert, ...state];
    // Gene - Nov 07, 2026: Emit real-time in-app notifications for client and business owner upon booking creation
    _emitNotification(
      userId: bookingToInsert.clientId,
      businessId: bookingToInsert.businessId,
      bookingId: bookingToInsert.id,
      title: bookingToInsert.status == 'checked_in'
          ? 'Walk-In Checked In'
          : (bookingToInsert.status == 'confirmed' ? 'Appointment Confirmed' : 'Booking Request Submitted'),
      body:
          '${bookingToInsert.serviceName ?? 'Appointment'} at ${bookingToInsert.businessName ?? 'Clinic'} (${bookingToInsert.formattedSchedule}).',
      type: 'booking_${bookingToInsert.status}',
    );
    _emitNotification(
      userId: DemoData.adminOwnerId,
      businessId: bookingToInsert.businessId,
      bookingId: bookingToInsert.id,
      title: bookingToInsert.status == 'checked_in' ? 'New Walk-In Checked In' : 'New Booking Received',
      body:
          '${bookingToInsert.clientName ?? 'Client'} booked ${bookingToInsert.serviceName ?? 'Appointment'} (${bookingToInsert.formattedSchedule}).',
      type: 'booking_${bookingToInsert.status}',
    );
    return bookingToInsert;
    */
    final client = SupabaseService.client;
    if (client != null) {
      try {
        /*
        // Gene - Nov, 22, 2026: Queried non-existent businesses.currency column causing 100% live PostgrestException 42703
        final res = await client.from('bookings').insert(bookingToInsert.toJson()).select('''
          *,
          businesses (name, currency),
          services (name),
          business_staff (name),
          profiles:client_id (full_name)
        ''').single();
        */
        // Gene - December, 2, 2026: Select businesses (name, settings) instead of non-existent businesses.currency column (fixes P0 #1)
        final res = await client
            .from('bookings')
            .insert(bookingToInsert.toJson())
            .select('''
          *,
          businesses (name, settings),
          services (name),
          business_staff (name),
          profiles:client_id (full_name)
        ''')
            .single();
        var newBooking = Booking.fromJson(res);
        // Gene - Dec, 25, 2026: persist multi-service line items when present
        if (bookingToInsert.items.isNotEmpty) {
          final itemRows = bookingToInsert.items
              .map(
                (item) => {
                  'booking_id': newBooking.id,
                  'service_id': item.serviceId,
                  'service_name_snapshot': item.serviceNameSnapshot,
                  'duration_minutes': item.durationMinutes,
                  'unit_price': item.unitPrice,
                  'sort_order': item.sortOrder,
                },
              )
              .toList();
          await client.from('booking_items').insert(itemRows);
          newBooking = newBooking.copyWith(items: bookingToInsert.items);
        }
        state = [newBooking, ...state];
        return newBooking;
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'createBooking',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    // Local mock state update
    state = [bookingToInsert, ...state];
    final venueName = bookingToInsert.businessName ?? 'BookIt Business';
    _emitNotification(
      userId: bookingToInsert.clientId,
      businessId: bookingToInsert.businessId,
      bookingId: bookingToInsert.id,
      title: bookingToInsert.status == 'checked_in'
          ? 'Walk-In Checked In'
          : (bookingToInsert.status == 'confirmed'
                ? 'Booking Confirmed'
                : 'Booking Request Submitted'),
      body:
          '${bookingToInsert.serviceName ?? 'Booking'} at $venueName (${bookingToInsert.formattedSchedule}).',
      type: 'booking_${bookingToInsert.status}',
    );
    _emitNotification(
      userId: DemoData.adminOwnerId,
      businessId: bookingToInsert.businessId,
      bookingId: bookingToInsert.id,
      title: bookingToInsert.status == 'checked_in'
          ? 'New Walk-In Checked In'
          : 'New Booking Received',
      body:
          '${bookingToInsert.clientName ?? 'Client'} booked ${bookingToInsert.serviceName ?? 'Service'} (${bookingToInsert.formattedSchedule}).',
      type: 'booking_${bookingToInsert.status}',
    );
    return bookingToInsert;
  }

  /*
  // Gene - Nov, 04, 2026: Added updateBookingPayment to update payment status and financial amounts
  Future<void> updateBookingPayment({
    required String bookingId,
    required String paymentStatus,
    required double amountPaid,
    required double amountDue,
  }) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.from('bookings').update({
          'status': 'confirmed',
          'payment_status': paymentStatus,
          'amount_paid': amountPaid,
          'amount_due': amountDue,
          'hold_expires_at': null,
        }).eq('id', bookingId);
      } catch (_) {}
    }

    state = state.map((b) {
      if (b.id == bookingId) {
        return b.copyWith(
          status: 'confirmed',
          paymentStatus: paymentStatus,
          amountPaid: amountPaid,
          amountDue: amountDue,
          holdExpiresAt: null,
        );
      }
      return b;
    }).toList();

  }
  */

  /*
  // Gene - Nov 07, 2026: Updated updateBookingPayment to persist paymentMethod, paymentReference, and paymentSender
  Future<void> updateBookingPayment({
    required String bookingId,
    required String paymentStatus,
    required double amountPaid,
    required double amountDue,
    String? paymentMethod,
    String? paymentReference,
    String? paymentSender,
  }) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.from('bookings').update({
          'status': 'confirmed',
          'payment_status': paymentStatus,
          'amount_paid': amountPaid,
          'amount_due': amountDue,
          'hold_expires_at': null,
          'payment_method': ?paymentMethod,
          'payment_reference': ?paymentReference,
          'payment_sender': ?paymentSender,
        }).eq('id', bookingId);
      } catch (_) {}
    }

    state = state.map((b) {
      if (b.id == bookingId) {
        return b.copyWith(
          status: 'confirmed',
          paymentStatus: paymentStatus,
          amountPaid: amountPaid,
          amountDue: amountDue,
          holdExpiresAt: null,
          paymentMethod: paymentMethod,
          paymentReference: paymentReference,
          paymentSender: paymentSender,
        );
      }
      return b;
    }).toList();

  }
  */

  // Gene - Dec, 01, 2026: Added optional bookingStatus parameter to support pending_verification before dispatch confirmation
  Future<void> updateBookingPayment({
    required String bookingId,
    required String paymentStatus,
    required double amountPaid,
    required double amountDue,
    String bookingStatus = 'confirmed',
    String? paymentMethod,
    String? paymentReference,
    String? paymentSender,
  }) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client
            .from('bookings')
            .update({
              'status': bookingStatus,
              'payment_status': paymentStatus,
              'amount_paid': amountPaid,
              'amount_due': amountDue,
              'hold_expires_at': null,
              'payment_method': ?paymentMethod,
              'payment_reference': ?paymentReference,
              'payment_sender': ?paymentSender,
            })
            .eq('id', bookingId);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'updateBookingPayment',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    state = state.map((b) {
      if (b.id == bookingId) {
        return b.copyWith(
          status: bookingStatus,
          paymentStatus: paymentStatus,
          amountPaid: amountPaid,
          amountDue: amountDue,
          clearHoldExpiresAt: true,
          paymentMethod: paymentMethod,
          paymentReference: paymentReference,
          paymentSender: paymentSender,
        );
      }
      return b;
    }).toList();
  }

  /*
  // Gene - Nov, 03, 2026: Original updateBookingStatus and cancelBooking
  Future<void> updateBookingStatus(String bookingId, String newStatus) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.from('bookings').update({'status': newStatus}).eq('id', bookingId);
      } catch (_) {}
    }

    state = state.map((b) {
      if (b.id == bookingId) {
        return Booking(
          id: b.id,
          businessId: b.businessId,
          clientId: b.clientId,
          serviceId: b.serviceId,
          staffId: b.staffId,
          bookingModel: b.bookingModel,
          startTime: b.startTime,
          endTime: b.endTime,
          dateFrom: b.dateFrom,
          dateTo: b.dateTo,
          status: newStatus,
          totalPrice: b.totalPrice,
          clientNotes: b.clientNotes,
          adminNotes: b.adminNotes,
          cancellationReason: b.cancellationReason,
          createdAt: b.createdAt,
          businessName: b.businessName,
          serviceName: b.serviceName,
          staffName: b.staffName,
          clientName: b.clientName,
        );
      }
      return b;
    }).toList();

  }

  Future<void> cancelBooking(String bookingId, String reason) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.from('bookings').update({
          'status': 'cancelled',
          'cancellation_reason': reason,
        }).eq('id', bookingId);
      } catch (_) {}
    }

    state = state.map((b) {
      if (b.id == bookingId) {
        return Booking(
          id: b.id,
          businessId: b.businessId,
          clientId: b.clientId,
          serviceId: b.serviceId,
          staffId: b.staffId,
          bookingModel: b.bookingModel,
          startTime: b.startTime,
          endTime: b.endTime,
          dateFrom: b.dateFrom,
          dateTo: b.dateTo,
          status: 'cancelled',
          totalPrice: b.totalPrice,
          clientNotes: b.clientNotes,
          adminNotes: b.adminNotes,
          cancellationReason: reason,
          createdAt: b.createdAt,
          businessName: b.businessName,
          serviceName: b.serviceName,
          staffName: b.staffName,
          clientName: b.clientName,
        );
      }
      return b;
    }).toList();

  }
  */

  /*
  // Gene - Nov, 05, 2026: Re-sync in-memory bookings with freshly reset DemoData
  void reloadDemoBookings() {
    state = List.from(SupabaseService.mockBookings);
  }
  */
  // Gene - Dec, 25, 2026: skip demo reload when demo mode is off
  void reloadDemoBookings() {
    if (!SupabaseConfig.isDemoModeEnabled) return;
    state = List.from(SupabaseService.mockBookings);
  }

  /*
  // Gene - Nov, 05, 2026: Reschedule booking with support for slot and date range models
  Future<void> rescheduleBooking({
    required String bookingId,
    DateTime? newStartTime,
    DateTime? newEndTime,
    DateTime? newDateFrom,
    DateTime? newDateTo,
  }) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        final updateMap = <String, dynamic>{
          'status': 'confirmed',
          if (newStartTime != null) 'start_time': newStartTime.toIso8601String(),
          if (newEndTime != null) 'end_time': newEndTime.toIso8601String(),
          if (newDateFrom != null) 'date_from': newDateFrom.toIso8601String(),
          if (newDateTo != null) 'date_to': newDateTo.toIso8601String(),
        };
        await client.from('bookings').update(updateMap).eq('id', bookingId);
      } catch (_) {}
    }

    state = state.map((b) {
      if (b.id == bookingId) {
        final updated = b.copyWith(
          status: 'confirmed',
          startTime: newStartTime ?? b.startTime,
          endTime: newEndTime ?? b.endTime,
          dateFrom: newDateFrom ?? b.dateFrom,
          dateTo: newDateTo ?? b.dateTo,
        );
        // Gene - Nov 07, 2026: Emit notification when appointment is rescheduled
        _emitNotification(
          userId: updated.clientId,
          businessId: updated.businessId,
          bookingId: updated.id,
          title: 'Appointment Rescheduled',
          body:
              'Your ${updated.serviceName ?? 'appointment'} at ${updated.businessName ?? 'Clinic'} is now scheduled for ${updated.formattedSchedule}.',
          type: 'booking_rescheduled',
        );
        return updated;
      }
      return b;
    }).toList();

  }
  */

  // Gene - Nov, 22, 2026: Use secure reschedule_client_booking RPC on live Supabase & universal venue wording
  Future<void> rescheduleBooking({
    required String bookingId,
    DateTime? newStartTime,
    DateTime? newEndTime,
    DateTime? newDateFrom,
    DateTime? newDateTo,
  }) async {
    String? fmtDate(DateTime? d) => d == null
        ? null
        : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final client = SupabaseService.client;
    if (client != null) {
      try {
        final rpcRes = await client.rpc(
          'reschedule_client_booking',
          params: {
            'p_booking_id': bookingId,
            'p_new_start_time': newStartTime?.toUtc().toIso8601String(),
            'p_new_end_time': newEndTime?.toUtc().toIso8601String(),
            'p_new_date_from': fmtDate(newDateFrom),
            'p_new_date_to': fmtDate(newDateTo),
          },
        );
        if (rpcRes is Map<String, dynamic>) {
          final serverBooking = Booking.fromJson(rpcRes);
          state = state.map((b) {
            if (b.id == bookingId) {
              return b.copyWith(
                status: serverBooking.status,
                startTime: serverBooking.startTime,
                endTime: serverBooking.endTime,
                dateFrom: serverBooking.dateFrom,
                dateTo: serverBooking.dateTo,
              );
            }
            return b;
          }).toList();
          return;
        }
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'rescheduleBooking',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    state = state.map((b) {
      if (b.id == bookingId) {
        final updated = b.copyWith(
          status: 'confirmed',
          startTime: newStartTime ?? b.startTime,
          endTime: newEndTime ?? b.endTime,
          dateFrom: newDateFrom ?? b.dateFrom,
          dateTo: newDateTo ?? b.dateTo,
        );
        _emitNotification(
          userId: updated.clientId,
          businessId: updated.businessId,
          bookingId: updated.id,
          title: 'Booking Rescheduled',
          body:
              'Your ${updated.serviceName ?? 'booking'} at ${updated.businessName ?? 'BookIt Business'} is now scheduled for ${updated.formattedSchedule}.',
          type: 'booking_rescheduled',
        );
        return updated;
      }
      return b;
    }).toList();
  }

  // Gene - December, 2, 2026: Propagate live DB errors on updateBookingStatus instead of mutating local UI falsely
  Future<void> updateBookingStatus(String bookingId, String newStatus) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client
            .from('bookings')
            .update({'status': newStatus})
            .eq('id', bookingId);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'updateBookingStatus',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    state = state.map((b) {
      if (b.id == bookingId) {
        final updated = b.copyWith(status: newStatus);
        // Gene - Nov 07, 2026: Emit notification on booking status transition
        _emitNotification(
          userId: updated.clientId,
          businessId: updated.businessId,
          bookingId: updated.id,
          title:
              'Booking Status: ${newStatus.replaceAll('_', ' ').toUpperCase()}',
          // Gene - Nov, 22, 2026: Replaced hardcoded 'Clinic' fallback with industry-neutral 'BookIt Business'
          // body: 'Your ${updated.serviceName ?? 'appointment'} at ${updated.businessName ?? 'Clinic'} was updated to ${newStatus.replaceAll('_', ' ')}.',
          body:
              'Your ${updated.serviceName ?? 'booking'} at ${updated.businessName ?? 'BookIt Business'} was updated to ${newStatus.replaceAll('_', ' ')}.',
          type: 'booking_$newStatus',
        );
        return updated;
      }
      return b;
    }).toList();

    // Gene - Dec, 25, 2026: stop live GPS broadcast and clear coordinates the moment a booking leaves en_route
    if (newStatus != 'en_route' && _ref != null) {
      await _ref
          .read(dispatchTrackingProvider.notifier)
          .clearLocationForBooking(bookingId);
    }
    if (_ref != null) {
      final changed = state.where((b) => b.id == bookingId).firstOrNull;
      if (changed != null) {
        await _ref
            .read(auditLogsProvider.notifier)
            .record(
              businessId: changed.businessId,
              action: 'status_changed',
              entityType: 'booking',
              entityId: bookingId,
              summary:
                  'Updated booking #${changed.formattedId} status to $newStatus',
            );
      }
    }
  }

  // Gene - Dec, 25, 2026: conflict-checked practitioner and time reassignment for multi-staff resource timeline
  Future<Booking> reassignBookingSlot({
    required String bookingId,
    required String? newStaffId,
    String? newStaffName,
    required DateTime newStartTime,
    required DateTime newEndTime,
  }) async {
    if (!newEndTime.isAfter(newStartTime)) {
      throw StateError('End time must be after start time.');
    }

    final target = state.where((b) => b.id == bookingId).firstOrNull;
    if (target == null) {
      throw StateError('Booking not found.');
    }

    final client = SupabaseService.client;
    if (client != null) {
      await client.rpc(
        'reassign_booking_slot',
        params: {
          'p_booking_id': bookingId,
          'p_staff_id': newStaffId,
          'p_start_time': newStartTime.toUtc().toIso8601String(),
          'p_end_time': newEndTime.toUtc().toIso8601String(),
        },
      );
      await loadBookings();
      return state.firstWhere(
        (b) => b.id == bookingId,
        orElse: () => target.copyWith(
          staffId: newStaffId,
          staffName: newStaffName,
          startTime: newStartTime,
          endTime: newEndTime,
        ),
      );
    }

    // Demo / local validation against PTO/holiday blockouts and overlapping bookings
    final List<StaffBlockout> blockouts = _ref != null
        ? _ref.read(businessBlockoutsProvider(target.businessId))
        : SupabaseService.mockBlockouts
              .where((b) => b.businessId == target.businessId)
              .toList();
    if (SlotCalculator.isSlotBlocked(
      slotStart: newStartTime,
      slotEnd: newEndTime,
      blockouts: blockouts,
      staffId: newStaffId,
    )) {
      throw StateError(
        'Target slot overlaps a scheduled staff PTO or clinic blockout.',
      );
    }

    if (newStaffId != null &&
        SlotCalculator.isSlotOccupied(
          slotStart: newStartTime,
          slotEnd: newEndTime,
          bookings: state
              .where((b) => b.businessId == target.businessId)
              .toList(),
          staffId: newStaffId,
          excludeBookingId: bookingId,
        )) {
      throw StateError(
        'Target staff member already has a booking during that slot.',
      );
    }

    final updated = target.copyWith(
      staffId: newStaffId,
      staffName: newStaffName ?? target.staffName,
      startTime: newStartTime,
      endTime: newEndTime,
    );
    state = state.map((b) => b.id == bookingId ? updated : b).toList();

    if (_ref != null) {
      await _ref
          .read(auditLogsProvider.notifier)
          .record(
            businessId: target.businessId,
            action: 'booking_reassigned',
            entityType: 'booking',
            entityId: bookingId,
            summary:
                'Reassigned booking #${target.formattedId} to ${updated.staffName ?? 'Unassigned'}',
          );
    }

    return updated;
  }

  // Gene - December, 2, 2026: Propagate live DB errors on cancelBooking and do NOT fabricate paymentStatus='refunded' without an actual refund
  Future<void> cancelBooking(String bookingId, String reason) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client
            .from('bookings')
            .update({'status': 'cancelled', 'cancellation_reason': reason})
            .eq('id', bookingId);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'cancelBooking',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    state = state.map((b) {
      if (b.id == bookingId) {
        final isOfflineMock = client == null;
        final hasPaid = b.amountPaid > 0;
        final updated = b.copyWith(
          status: 'cancelled',
          cancellationReason: reason,
          paymentStatus: (isOfflineMock && hasPaid)
              ? 'refunded'
              : b.paymentStatus,
        );
        // Gene - Nov, 22, 2026: Replaced hardcoded 'Clinic' fallback with industry-neutral wording
        // _emitNotification(
        //   userId: updated.clientId,
        //   businessId: updated.businessId,
        //   bookingId: updated.id,
        //   title: 'Appointment Cancelled',
        //   body:
        //       'Your ${updated.serviceName ?? 'appointment'} at ${updated.businessName ?? 'Clinic'} has been cancelled ($reason).',
        //   type: 'booking_cancelled',
        // );
        _emitNotification(
          userId: updated.clientId,
          businessId: updated.businessId,
          bookingId: updated.id,
          title: 'Booking Cancelled',
          body:
              'Your ${updated.serviceName ?? 'booking'} at ${updated.businessName ?? 'BookIt Business'} has been cancelled ($reason).',
          type: 'booking_cancelled',
        );
        return updated;
      }
      return b;
    }).toList();

    // Gene - Dec, 25, 2026: trigger 30-min waitlist priority offer when a future slot opens in demo mode
    if (client == null && _ref != null) {
      final cancelled = state.where((b) => b.id == bookingId).firstOrNull;
      if (cancelled != null &&
          cancelled.startTime != null &&
          cancelled.endTime != null &&
          cancelled.startTime!.isAfter(DateTime.now())) {
        await _ref
            .read(waitlistProvider.notifier)
            .offerNextForSlot(
              businessId: cancelled.businessId,
              slotStart: cancelled.startTime!,
              slotEnd: cancelled.endTime!,
              staffId: cancelled.staffId,
            );
      }
    }
  }

  // Gene - Dec, 25, 2026: create recurring_series parent row and atomically cancel remaining occurrences
  Future<RecurringSeries?> createRecurringSeriesRecord({
    required String seriesId,
    required String businessId,
    required String clientId,
    required RecurringFrequency frequency,
    required int occurrenceCount,
  }) async {
    if (frequency == RecurringFrequency.none || occurrenceCount < 2) {
      return null;
    }
    final series = RecurringSeries(
      id: seriesId,
      businessId: businessId,
      clientId: clientId,
      frequency: frequency,
      occurrenceCount: occurrenceCount,
      status: 'active',
      createdAt: DateTime.now(),
    );
    final client = SupabaseService.client;
    if (client != null) {
      final res = await client
          .from('recurring_series')
          .insert({
            'id': series.id,
            'business_id': series.businessId,
            'client_id': series.clientId,
            'frequency': series.frequency.dbValue,
            'occurrence_count': series.occurrenceCount,
            'status': 'active',
          })
          .select()
          .single();
      return RecurringSeries.fromJson(Map<String, dynamic>.from(res));
    }
    return series;
  }

  Future<int> cancelRecurringSeries({
    required String seriesId,
    int fromIndex = 1,
    String reason = 'Recurring series cancelled',
  }) async {
    final client = SupabaseService.client;
    if (client != null) {
      final count = await client.rpc(
        'cancel_recurring_series',
        params: {
          'p_series_id': seriesId,
          'p_from_index': fromIndex,
          'p_reason': reason,
        },
      );
      await loadBookings();
      return (count as num?)?.toInt() ?? 0;
    }

    int cancelledCount = 0;
    final List<Booking> freedSlots = [];
    state = state.map((b) {
      final idx = b.seriesIndex ?? 1;
      final canCancel =
          b.seriesId == seriesId &&
          idx >= fromIndex &&
          b.status != 'completed' &&
          b.status != 'in_service' &&
          b.status != 'cancelled' &&
          b.status != 'rejected' &&
          b.status != 'no_show';
      if (!canCancel) return b;
      cancelledCount++;
      if (b.startTime != null &&
          b.endTime != null &&
          b.startTime!.isAfter(DateTime.now())) {
        freedSlots.add(b);
      }
      return b.copyWith(status: 'cancelled', cancellationReason: reason);
    }).toList();

    if (_ref != null) {
      for (final freed in freedSlots) {
        await _ref
            .read(waitlistProvider.notifier)
            .offerNextForSlot(
              businessId: freed.businessId,
              slotStart: freed.startTime!,
              slotEnd: freed.endTime!,
              staffId: freed.staffId,
            );
      }
    }
    return cancelledCount;
  }

  // Gene - Nov, 05, 2026: Added reception QR scanner modal, check-in action sheet, and booking state transitions
  // Gene - December, 2, 2026: Serialize checked_in_at in UTC and propagate live DB errors
  Future<void> checkInBooking(String bookingId) async {
    final now = DateTime.now();
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client
            .from('bookings')
            .update({
              'status': 'checked_in',
              'checked_in_at': now.toUtc().toIso8601String(),
            })
            .eq('id', bookingId);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'checkInBooking',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }
    state = [
      for (final b in state)
        if (b.id == bookingId)
          () {
            final updated = b.copyWith(status: 'checked_in', checkedInAt: now);
            // Gene - Nov, 22, 2026: Replaced hardcoded 'Clinic' fallback with industry-neutral wording
            // _emitNotification(
            //   userId: updated.clientId,
            //   businessId: updated.businessId,
            //   bookingId: updated.id,
            //   title: 'Checked In at Reception',
            //   body: 'You are checked in for ${updated.serviceName ?? 'your visit'} at ${updated.businessName ?? 'Clinic'}.',
            //   type: 'booking_checked_in',
            // );
            _emitNotification(
              userId: updated.clientId,
              businessId: updated.businessId,
              bookingId: updated.id,
              title: 'Checked In at Reception',
              body:
                  'You are checked in for ${updated.serviceName ?? 'your visit'} at ${updated.businessName ?? 'BookIt Business'}.',
              type: 'booking_checked_in',
            );
            return updated;
          }()
        else
          b,
    ];
  }

  // Gene - Nov, 05, 2026: Transition booking from waiting room to in_service
  // Gene - December, 2, 2026: Serialize in_service_at in UTC and propagate live DB errors
  Future<void> startServiceBooking(String bookingId) async {
    final now = DateTime.now();
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client
            .from('bookings')
            .update({
              'status': 'in_service',
              'in_service_at': now.toUtc().toIso8601String(),
            })
            .eq('id', bookingId);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'startServiceBooking',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }
    state = [
      for (final b in state)
        if (b.id == bookingId)
          () {
            final updated = b.copyWith(status: 'in_service', inServiceAt: now);
            _emitNotification(
              userId: updated.clientId,
              businessId: updated.businessId,
              bookingId: updated.id,
              title: 'Your Specialist is Ready',
              body:
                  '${updated.staffName ?? 'Your provider'} is ready for your ${updated.serviceName ?? 'session'} now.',
              type: 'booking_in_service',
            );
            return updated;
          }()
        else
          b,
    ];
  }

  // Gene - Dec, 01, 2026: Home-service dispatch lifecycle (en_route, arrived, PIN-verified start, safe check-out, manual payment verification, and SOS)
  Future<void> markEnRoute(String bookingId) async {
    final now = DateTime.now();
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client
            .from('bookings')
            .update({
              'status': 'en_route',
              'en_route_at': now.toUtc().toIso8601String(),
            })
            .eq('id', bookingId);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'markEnRoute',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    state = [
      for (final b in state)
        if (b.id == bookingId)
          () {
            final updated = b.copyWith(status: 'en_route', enRouteAt: now);
            _emitNotification(
              userId: updated.clientId,
              businessId: updated.businessId,
              bookingId: updated.id,
              title: 'Provider On the Way',
              body:
                  '${updated.staffName ?? 'Your provider'} from ${updated.businessName ?? 'BookIt Business'} is en route to your location.',
              type: 'booking_en_route',
            );
            return updated;
          }()
        else
          b,
    ];
  }

  Future<void> markArrived(String bookingId) async {
    final now = DateTime.now();
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client
            .from('bookings')
            .update({
              'status': 'arrived',
              'arrived_at': now.toUtc().toIso8601String(),
            })
            .eq('id', bookingId);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'markArrived',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    state = [
      for (final b in state)
        if (b.id == bookingId)
          () {
            final updated = b.copyWith(status: 'arrived', arrivedAt: now);
            _emitNotification(
              userId: updated.clientId,
              businessId: updated.businessId,
              bookingId: updated.id,
              title: 'Provider Has Arrived',
              body:
                  '${updated.staffName ?? 'Your provider'} has arrived. Verify their ID before sharing Arrival PIN.',
              type: 'booking_arrived',
            );
            return updated;
          }()
        else
          b,
    ];
  }

  Future<bool> verifyPinAndStartHomeService({
    required String bookingId,
    required String enteredPin,
    bool markSafeCheckIn = true,
    Map<String, dynamic>? beforePhotos,
  }) async {
    final idx = state.indexWhere((b) => b.id == bookingId);
    if (idx == -1) return false;
    final target = state[idx];

    final expectedPin = target.arrivalPin?.trim();
    if (expectedPin != null &&
        expectedPin.isNotEmpty &&
        enteredPin.trim() != expectedPin) {
      return false;
    }

    final now = DateTime.now();
    final nextSafetyStatus = markSafeCheckIn
        ? 'checked_in_safe'
        : target.safetyStatus;
    final mergedPhotos = <String, dynamic>{
      ...target.inspectionPhotos,
      ...?beforePhotos,
    };

    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client
            .from('bookings')
            .update({
              'status': 'in_service',
              /*
              'in_service_at': now.toIso8601String(),
              */
              // Gene - Dec, 23, 2026: send TIMESTAMPTZ values in UTC
              'in_service_at': now.toUtc().toIso8601String(),
              'safety_status': nextSafetyStatus,
              'inspection_photos': mergedPhotos,
            })
            .eq('id', bookingId);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'verifyPinAndStartHomeService',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    final updated = target.copyWith(
      status: 'in_service',
      inServiceAt: now,
      safetyStatus: nextSafetyStatus,
      inspectionPhotos: mergedPhotos,
    );
    state = [
      for (final b in state)
        if (b.id == bookingId) updated else b,
    ];

    _emitNotification(
      userId: updated.clientId,
      businessId: updated.businessId,
      bookingId: updated.id,
      title: 'Home Service Started',
      body:
          '${updated.staffName ?? 'Your provider'} verified the Arrival PIN and started ${updated.serviceName ?? 'your service'}.',
      type: 'booking_in_service',
    );
    return true;
  }

  Future<void> completeHomeService({
    required String bookingId,
    Map<String, dynamic>? afterPhotos,
  }) async {
    final idx = state.indexWhere((b) => b.id == bookingId);
    if (idx == -1) return;
    final target = state[idx];
    final now = DateTime.now();
    final mergedPhotos = <String, dynamic>{
      ...target.inspectionPhotos,
      ...?afterPhotos,
    };

    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client
            .from('bookings')
            .update({
              'status': 'completed',
              /*
              'checked_out_at': now.toIso8601String(),
              */
              // Gene - Dec, 23, 2026: send TIMESTAMPTZ values in UTC
              'checked_out_at': now.toUtc().toIso8601String(),
              'safety_status': 'checked_out_safe',
              'inspection_photos': mergedPhotos,
            })
            .eq('id', bookingId);
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'completeHomeService',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    final updated = target.copyWith(
      status: 'completed',
      checkedOutAt: now,
      safetyStatus: 'checked_out_safe',
      inspectionPhotos: mergedPhotos,
    );
    state = [
      for (final b in state)
        if (b.id == bookingId) updated else b,
    ];

    _emitNotification(
      userId: updated.clientId,
      businessId: updated.businessId,
      bookingId: updated.id,
      title: 'Service Completed Safely',
      body:
          'Thank you for booking ${updated.serviceName ?? 'with us'} at ${updated.businessName ?? 'BookIt Business'}.',
      type: 'booking_completed',
    );
  }

  Future<void> verifyManualPayment({
    required String bookingId,
    required bool approve,
    String? note,
  }) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.rpc(
          'verify_manual_payment',
          params: {
            'p_booking_id': bookingId,
            'p_approve': approve,
            'p_note': note,
          },
        );
        await loadBookings();
        return;
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'verifyManualPayment',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    final idx = state.indexWhere((b) => b.id == bookingId);
    if (idx == -1) return;
    final target = state[idx];

    final service = target.serviceId != null
        ? SupabaseService.mockServices.cast<ServiceItem?>().firstWhere(
            (s) => s?.id == target.serviceId,
            orElse: () => null,
          )
        : null;

    final double total = target.totalPrice;
    final double paidAmount = approve
        ? (service != null
              ? service.calculateDepositAmount(totalOverride: total)
              : total)
        : 0.0;
    final double remainingDue = approve
        ? double.parse(
            (total - paidAmount).clamp(0.0, double.infinity).toStringAsFixed(2),
          )
        : total;
    final String newPaymentStatus = approve
        ? (paidAmount <= 0
              ? 'unpaid'
              : (remainingDue <= 0 ? 'paid_in_full' : 'deposit_paid'))
        : 'unpaid';
    final String newBookingStatus = approve ? 'confirmed' : 'awaiting_payment';

    final updated = target.copyWith(
      status: newBookingStatus,
      paymentStatus: newPaymentStatus,
      amountPaid: paidAmount,
      amountDue: remainingDue,
      adminNotes: (note != null && note.trim().isNotEmpty)
          ? note.trim()
          : target.adminNotes,
    );

    state = [
      for (final b in state)
        if (b.id == bookingId) updated else b,
    ];

    final mockIdx = SupabaseService.mockBookings.indexWhere(
      (b) => b.id == bookingId,
    );
    if (mockIdx != -1) {
      SupabaseService.mockBookings[mockIdx] = updated;
    }

    for (int i = 0; i < SupabaseService.mockPayments.length; i++) {
      final p = SupabaseService.mockPayments[i];
      if (p.bookingId == bookingId && p.paymentStatus == 'pending') {
        SupabaseService.mockPayments[i] = Payment(
          id: p.id,
          bookingId: p.bookingId,
          businessId: p.businessId,
          clientId: p.clientId,
          stripeSessionId: p.stripeSessionId,
          stripePaymentIntentId: p.stripePaymentIntentId,
          grossAmount: p.grossAmount,
          applicationFeeAmount: p.applicationFeeAmount,
          stripeFeeAmount: p.stripeFeeAmount,
          netAmount: p.netAmount,
          currency: p.currency,
          paymentStatus: approve ? 'succeeded' : 'failed',
          receiptUrl: p.receiptUrl,
          createdAt: p.createdAt,
          paymentMethod: p.paymentMethod,
          referenceNumber: p.referenceNumber,
          senderAccount: p.senderAccount,
        );
      }
    }

    _emitNotification(
      userId: updated.clientId,
      businessId: updated.businessId,
      bookingId: updated.id,
      title: approve
          ? 'Payment Verified & Confirmed'
          : 'Payment Reference Rejected',
      body: approve
          ? 'Your transfer for ${updated.businessName ?? 'your booking'} has been verified and confirmed.'
          : 'Your payment reference could not be verified. Please contact ${updated.businessName ?? 'the provider'} or resubmit.',
      type: approve ? 'payment_verified' : 'payment_rejected',
    );
  }

  Future<void> triggerSafetySos({
    required String bookingId,
    required String reporterRole,
    String? notes,
    double? lat,
    double? lng,
  }) async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.rpc(
          'trigger_safety_sos',
          params: {
            'p_booking_id': bookingId,
            'p_reporter_role': reporterRole,
            'p_notes': notes,
            'p_latitude': lat,
            'p_longitude': lng,
          },
        );
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'triggerSafetySos',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    }

    final idx = state.indexWhere((b) => b.id == bookingId);
    if (idx != -1) {
      final updated = state[idx].copyWith(safetyStatus: 'sos_triggered');
      state = [
        for (final b in state)
          if (b.id == bookingId) updated else b,
      ];
      final business = SupabaseService.mockBusinesses
          .cast<Business?>()
          .firstWhere((b) => b?.id == updated.businessId, orElse: () => null);
      _emitNotification(
        userId: business?.ownerId ?? DemoData.adminOwnerId,
        businessId: updated.businessId,
        bookingId: updated.id,
        title: 'URGENT: Safety SOS Triggered',
        body:
            'SOS triggered by $reporterRole for booking #${updated.formattedId}. ${notes ?? ''}'
                .trim(),
        type: 'safety_sos',
      );
      _emitNotification(
        userId: updated.clientId,
        businessId: updated.businessId,
        bookingId: updated.id,
        title: 'Safety SOS Logged',
        body:
            'Emergency dispatch alert sent for booking #${updated.formattedId}.',
        type: 'safety_sos',
      );
    }
  }

  // Gene - December, 2, 2026: Collect front-desk POS balance atomically (updates booking AND writes a payments ledger entry — fixes #29)
  Future<void> collectPosBalance({
    required Booking booking,
    double? amount,
    String method = 'cash',
  }) async {
    final collect = (amount ?? booking.amountDue)
        .clamp(0.0, booking.amountDue)
        .toDouble();
    if (collect <= 0) return;

    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.rpc(
          'record_pos_balance_collection',
          params: {
            'p_booking_id': booking.id,
            'p_amount': collect,
            'p_method': method,
          },
        );
      } catch (e, st) {
        AppErrorLogger.report(
          service: 'BookingNotifier',
          operation: 'collectPosBalance',
          error: e,
          stackTrace: st,
        );
        rethrow;
      }
    } else {
      SupabaseService.mockPayments.insert(
        0,
        Payment(
          id: 'pay-pos-${DateTime.now().millisecondsSinceEpoch}',
          bookingId: booking.id,
          businessId: booking.businessId,
          clientId: booking.clientId,
          grossAmount: collect,
          applicationFeeAmount: 0.0,
          stripeFeeAmount: 0.0,
          netAmount: collect,
          currency: booking.currency,
          paymentStatus: 'succeeded',
          paymentMethod: method,
          createdAt: DateTime.now(),
        ),
      );
    }

    final newPaid = (booking.amountPaid + collect)
        .clamp(0.0, booking.totalPrice)
        .toDouble();
    final newDue = (booking.totalPrice - newPaid)
        .clamp(0.0, booking.totalPrice)
        .toDouble();
    final newPayStatus = newDue <= 0.009 ? 'paid_in_full' : 'deposit_paid';

    state = [
      for (final b in state)
        if (b.id == booking.id)
          b.copyWith(
            paymentStatus: newPayStatus,
            amountPaid: newPaid,
            amountDue: newDue,
            clearHoldExpiresAt: true,
          )
        else
          b,
    ];
  }

  // Gene - Dec, 25, 2026: execute a queued offline reception mutation during Sync Now replay
  Future<void> executeOfflineMutation(OfflineMutation mutation) async {
    switch (mutation.operation) {
      case 'check_in':
        await checkInBooking(mutation.bookingId);
        return;
      case 'start_service':
        await startServiceBooking(mutation.bookingId);
        return;
      case 'en_route':
        await markEnRoute(mutation.bookingId);
        return;
      case 'arrived':
        await markArrived(mutation.bookingId);
        return;
      case 'complete':
        await updateBookingStatus(mutation.bookingId, 'completed');
        return;
      case 'status_update':
        final status = mutation.payload['status']?.toString();
        if (status != null && status.isNotEmpty) {
          await updateBookingStatus(mutation.bookingId, status);
        }
        return;
    }
  }
}

/*
final bookingsProvider = StateNotifierProvider<BookingNotifier, List<Booking>>((ref) {
  return BookingNotifier();
});
*/
// Gene - December, 2, 2026: Watch auth user ID so bookings reload on sign-in, clear on sign-out, and subscribe to Realtime in live mode (#17, #33)
final bookingsProvider = StateNotifierProvider<BookingNotifier, List<Booking>>((
  ref,
) {
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  /*
  final notifier = BookingNotifier(ref);
  */
  // Gene - Dec, 23, 2026: avoid unauthenticated duplicate load in live mode before userId arrives
  final notifier = BookingNotifier(ref, SupabaseService.client == null);
  if (SupabaseService.client != null) {
    if (userId != null) {
      Future.microtask(() {
        notifier.loadBookings();
        notifier.subscribeToRealtime();
      });
    }
  }
  return notifier;
});

// Gene - Nov, 05, 2026: Provider alias for backwards compatibility
final bookingProvider = bookingsProvider;

/*
final clientBookingsProvider = Provider<List<Booking>>((ref) {
  final all = ref.watch(bookingsProvider);
  return all;
});
*/
/*
// Gene - Nov 07, 2026: Filter clientBookingsProvider by authenticated client user ID (with Demo Client fallback when previewing as Demo Admin)
final clientBookingsProvider = Provider<List<Booking>>((ref) {
  final all = ref.watch(bookingsProvider);
  final user = ref.watch(authProvider).user;

  if (user == null) {
    return all
        .where((b) => b.clientId == DemoData.clientUserId || b.clientId.startsWith('guest-client-'))
        .toList();
  }

  final userBookings = all
      .where((b) => b.clientId == user.id || b.clientId.startsWith('guest-client-'))
      .toList();

  if (userBookings.isNotEmpty || !user.isBusinessOwner) {
    return userBookings.isNotEmpty
        ? userBookings
        : all.where((b) => b.clientId == DemoData.clientUserId).toList();
  }

  return all.where((b) => b.clientId == DemoData.clientUserId).toList();
});
*/

// Gene - Nov, 22, 2026: Strict user-scoped isolation in live/release mode; demo preview fallback only in offline demo mode
final clientBookingsProvider = Provider<List<Booking>>((ref) {
  final all = ref.watch(bookingsProvider);
  final user = ref.watch(authProvider).user;
  final isLiveOrRelease =
      SupabaseService.client != null || !SupabaseConfig.isDemoModeEnabled;

  if (isLiveOrRelease) {
    if (user == null) return const [];
    return all.where((b) => b.clientId == user.id).toList();
  }

  if (user == null) {
    return all
        .where(
          (b) =>
              b.clientId == DemoData.clientUserId ||
              b.clientId.startsWith('guest-client-'),
        )
        .toList();
  }

  final userBookings = all
      .where(
        (b) => b.clientId == user.id || b.clientId.startsWith('guest-client-'),
      )
      .toList();

  if (userBookings.isNotEmpty || !user.isBusinessOwner) {
    return userBookings;
  }

  return all.where((b) => b.clientId == DemoData.clientUserId).toList();
});

// Gene - Nov, 22, 2026: Live slot availability query provider backed by fetchAvailableSlots / get_available_slots RPC
typedef AvailableSlotsQuery = ({
  Business business,
  DateTime date,
  int? customDurationMinutes,
  String? filterStaffId,
  BusinessStaff? staffMember,
});

final availableSlotsProvider = FutureProvider.autoDispose
    .family<List<TimeSlot>, AvailableSlotsQuery>((ref, query) async {
      return ref
          .read(bookingsProvider.notifier)
          .fetchAvailableSlots(
            business: query.business,
            date: query.date,
            customDurationMinutes: query.customDurationMinutes,
            filterStaffId: query.filterStaffId,
            staffMember: query.staffMember,
          );
    });

final adminBookingsProvider = Provider.family<List<Booking>, String>((
  ref,
  businessId,
) {
  final all = ref.watch(bookingsProvider);
  return all.where((b) => b.businessId == businessId).toList();
});

// Gene - Nov 07, 2026: Date-windowed bookings provider scoping agenda/calendar views to [from, to]
typedef DateWindowBookingFilter = ({
  String businessId,
  DateTime from,
  DateTime to,
});

final dateWindowedBookingsProvider =
    Provider.family<List<Booking>, DateWindowBookingFilter>((ref, filter) {
      final all = ref.watch(bookingsProvider);
      return all.where((b) {
        if (b.businessId != filter.businessId) return false;
        final effectiveStart = b.startTime ?? b.dateFrom;
        final effectiveEnd = b.endTime ?? b.dateTo ?? effectiveStart;
        if (effectiveStart == null || effectiveEnd == null) return false;
        return !effectiveStart.isAfter(filter.to) &&
            !effectiveEnd.isBefore(filter.from);
      }).toList();
    });

// Gene - Dec, 25, 2026: fine-grained .select() providers to avoid full-list rebuilds on scalar UI badges
final bookingStatusByIdProvider = Provider.family<String?, String>((
  ref,
  bookingId,
) {
  return ref.watch(
    bookingsProvider.select((list) {
      for (final b in list) {
        if (b.id == bookingId) return b.status;
      }
      return null;
    }),
  );
});

final businessPendingBookingCountProvider = Provider.family<int, String>((
  ref,
  businessId,
) {
  return ref.watch(
    bookingsProvider.select(
      (list) => list
          .where((b) => b.businessId == businessId && b.status == 'pending')
          .length,
    ),
  );
});
