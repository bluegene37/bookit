// Gene - Dec, 25, 2026: privacy-first en-route technician GPS tracking service powered by tracelet
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tracelet/tracelet.dart' as tl;

import '../core/constants/supabase_config.dart';
import '../core/utils/app_error_logger.dart';
import '../models/booking.dart';
import '../models/dispatch_location.dart';
import '../models/service_address.dart';
import 'supabase_service.dart';

class DispatchTrackingNotifier
    extends StateNotifier<Map<String, DispatchLocation>> {
  final Map<String, RealtimeChannel> _channels = {};
  StreamSubscription<tl.Location>? _traceletSub;
  String? _broadcastingBookingId;

  DispatchTrackingNotifier()
    : super(
        (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled)
            ? Map<String, DispatchLocation>.from(
                SupabaseService.mockDispatchLocations,
              )
            : const {},
      );

  String? get activeBroadcastingBookingId => _broadcastingBookingId;

  static double computeDistanceKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    return double.parse(
      HomeServiceGeoHelper.distanceKm(
        lat1,
        lng1,
        lat2,
        lng2,
      ).toStringAsFixed(2),
    );
  }

  static int estimateEtaMinutes(double distanceKm, {double? speedMps}) {
    if (distanceKm <= 0.08) return 1;
    // Urban city traffic default ~22 km/h when speed sensor is unavailable
    final speedKmh = (speedMps != null && speedMps > 1.0)
        ? (speedMps * 3.6).clamp(8.0, 70.0)
        : 22.0;
    final mins = ((distanceKm / speedKmh) * 60.0).ceil();
    return mins.clamp(1, 180);
  }

  Future<void> loadLocation(String bookingId) async {
    final client = SupabaseService.client;
    if (client == null) {
      if (SupabaseConfig.isDemoModeEnabled) {
        state = Map<String, DispatchLocation>.from(
          SupabaseService.mockDispatchLocations,
        );
      }
      return;
    }

    try {
      final row = await client
          .from('dispatch_locations')
          .select()
          .eq('booking_id', bookingId)
          .eq('is_active', true)
          .maybeSingle();
      final next = Map<String, DispatchLocation>.from(state);
      if (row == null) {
        next.remove(bookingId);
      } else {
        final loc = DispatchLocation.fromJson(Map<String, dynamic>.from(row));
        if (loc.hasCoordinates) {
          next[bookingId] = loc;
        } else {
          next.remove(bookingId);
        }
      }
      state = next;
    } catch (e, st) {
      AppErrorLogger.report(
        service: 'DispatchTrackingNotifier',
        operation: 'loadLocation',
        error: e,
        stackTrace: st,
      );
    }
  }

  void subscribeToBooking(String bookingId) {
    final client = SupabaseService.client;
    if (client == null || _channels.containsKey(bookingId)) return;
    final channel = client
        .channel('public:dispatch_locations:$bookingId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'dispatch_locations',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'booking_id',
            value: bookingId,
          ),
          callback: (_) => loadLocation(bookingId),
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

  Future<DispatchLocation> publishLocation({
    required Booking booking,
    required double latitude,
    required double longitude,
    double? heading,
    double? speedMps,
  }) async {
    if (booking.status != 'en_route') {
      throw StateError(
        'Live GPS broadcasting is only allowed while status is en_route.',
      );
    }

    final dest = booking.parsedServiceAddress;
    final double distKm = (dest.latitude != null && dest.longitude != null)
        ? computeDistanceKm(
            latitude,
            longitude,
            dest.latitude!,
            dest.longitude!,
          )
        : 0.0;
    final eta = estimateEtaMinutes(distKm, speedMps: speedMps);

    final location = DispatchLocation(
      bookingId: booking.id,
      businessId: booking.businessId,
      staffId: booking.staffId,
      latitude: latitude,
      longitude: longitude,
      heading: heading,
      speedMps: speedMps,
      etaMinutes: eta,
      distanceKm: distKm,
      isActive: true,
      updatedAt: DateTime.now(),
    );

    final client = SupabaseService.client;
    if (client != null) {
      await client.rpc(
        'upsert_dispatch_location',
        params: {
          'p_booking_id': booking.id,
          'p_latitude': latitude,
          'p_longitude': longitude,
          'p_heading': heading,
          'p_speed_mps': speedMps,
          'p_eta_minutes': eta,
          'p_distance_km': distKm,
        },
      );
      state = {...state, booking.id: location};
      return location;
    }

    if (!SupabaseConfig.isDemoModeEnabled) {
      throw StateError('Live GPS tracking requires a Supabase connection.');
    }

    SupabaseService.mockDispatchLocations[booking.id] = location;
    state = {...state, booking.id: location};
    return location;
  }

  // Starts tracelet live GPS broadcast on mobile while booking is en_route
  Future<bool> startTraceletBroadcast(Booking booking) async {
    if (booking.status != 'en_route') return false;
    if (kIsWeb) {
      await stepDemoLocation(booking);
      return true;
    }
    try {
      await stopTraceletBroadcast();
      await tl.Tracelet.ready(
        const tl.Config(
          geo: tl.GeoConfig(
            desiredAccuracy: tl.DesiredAccuracy.high,
            distanceFilter: 25,
          ),
        ),
      );
      _broadcastingBookingId = booking.id;
      _traceletSub = tl.Tracelet.onLocation((loc) {
        if (_broadcastingBookingId != booking.id) return;
        publishLocation(
          booking: booking,
          latitude: loc.coords.latitude,
          longitude: loc.coords.longitude,
          heading: loc.coords.heading,
          speedMps: loc.coords.speed,
        );
      });
      await tl.Tracelet.start();
      return true;
    } catch (e, st) {
      AppErrorLogger.report(
        service: 'DispatchTrackingNotifier',
        operation: 'startTraceletBroadcast',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  Future<void> stopTraceletBroadcast() async {
    _broadcastingBookingId = null;
    await _traceletSub?.cancel();
    _traceletSub = null;
    if (!kIsWeb) {
      try {
        await tl.Tracelet.stop();
      } catch (_) {}
    }
  }

  // Steps provider 35% closer toward destination for Web / Demo testing
  Future<DispatchLocation?> stepDemoLocation(Booking booking) async {
    if (booking.status != 'en_route') return null;
    final dest = booking.parsedServiceAddress;
    final targetLat = dest.latitude ?? 14.5547;
    final targetLng = dest.longitude ?? 121.0244;

    final current = state[booking.id];
    final curLat = current?.latitude ?? (targetLat - 0.022);
    final curLng = current?.longitude ?? (targetLng - 0.020);

    final nextLat = curLat + ((targetLat - curLat) * 0.35);
    final nextLng = curLng + ((targetLng - curLng) * 0.35);

    return publishLocation(
      booking: booking,
      latitude: nextLat,
      longitude: nextLng,
      speedMps: 6.5,
    );
  }

  // Privacy-first cleanup: stop Tracelet and hide/purge coordinates once booking leaves en_route
  Future<void> clearLocationForBooking(String bookingId) async {
    if (_broadcastingBookingId == bookingId) {
      await stopTraceletBroadcast();
    }
    SupabaseService.mockDispatchLocations.remove(bookingId);
    final next = Map<String, DispatchLocation>.from(state);
    next.remove(bookingId);
    state = next;
  }

  void syncFromDemoStore() {
    if (SupabaseService.client == null && SupabaseConfig.isDemoModeEnabled) {
      state = Map<String, DispatchLocation>.from(
        SupabaseService.mockDispatchLocations,
      );
    }
  }

  @override
  void dispose() {
    _traceletSub?.cancel();
    for (final id in _channels.keys.toList()) {
      unsubscribeFromBooking(id);
    }
    super.dispose();
  }
}

final dispatchTrackingProvider =
    StateNotifierProvider<
      DispatchTrackingNotifier,
      Map<String, DispatchLocation>
    >((ref) {
      return DispatchTrackingNotifier();
    });

final bookingDispatchLocationProvider =
    Provider.family<DispatchLocation?, String>((ref, bookingId) {
      final map = ref.watch(dispatchTrackingProvider);
      final loc = map[bookingId];
      return (loc != null && loc.hasCoordinates) ? loc : null;
    });
