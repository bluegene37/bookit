// Gene - Dec, 25, 2026: next-available slot calculator for discovery cards and Soonest Available sorting
import 'package:intl/intl.dart';

import '../../../models/booking.dart';
import '../../../models/business.dart';
import '../../../models/staff_blockout.dart';
import '../../booking_engine/domain/slot_calculator.dart';

class NextAvailableSlotInfo {
  final DateTime? startTime;
  final String label;
  final bool isToday;
  final bool isAvailable;

  const NextAvailableSlotInfo({
    this.startTime,
    required this.label,
    required this.isToday,
    required this.isAvailable,
  });
}

class NextSlotAvailabilityHelper {
  NextSlotAvailabilityHelper._();

  static bool _isDayOpenInWorkingHours(Business business, DateTime date) {
    final wh = business.workingHours;
    if (wh == null) return true;
    final weekdayName = DateFormat('EEEE').format(date).toLowerCase();
    final dayCfg = wh[weekdayName];
    if (dayCfg is Map && dayCfg['is_open'] == false) {
      return false;
    }
    return true;
  }

  static NextAvailableSlotInfo computeNextAvailable({
    required Business business,
    required List<Booking> existingBookings,
    List<StaffBlockout> blockouts = const [],
    int activeStaffCount = 1,
    DateTime? now,
    int horizonDays = 7,
  }) {
    final clock = now ?? DateTime.now();
    final today = DateTime(clock.year, clock.month, clock.day);

    final bizBookings = existingBookings
        .where((b) => b.businessId == business.id)
        .toList();
    final bizBlockouts = blockouts
        .where((blk) => blk.businessId == business.id)
        .toList();

    if (business.bookingModel == BookingModelType.dateRange ||
        business.bookingModel == BookingModelType.daily) {
      for (int offset = 0; offset < horizonDays; offset++) {
        final day = today.add(Duration(days: offset));
        if (!_isDayOpenInWorkingHours(business, day)) continue;
        final blockedWholeDay = bizBlockouts.any(
          (blk) => blk.isClinicWide && blk.overlapsDate(day),
        );
        if (blockedWholeDay) continue;
        if (offset == 0) {
          return NextAvailableSlotInfo(
            startTime: day,
            label: 'Available Today',
            isToday: true,
            isAvailable: true,
          );
        }
        if (offset == 1) {
          return NextAvailableSlotInfo(
            startTime: day,
            label: 'Tomorrow',
            isToday: false,
            isAvailable: true,
          );
        }
        return NextAvailableSlotInfo(
          startTime: day,
          label: 'Next: ${DateFormat('EEE, MMM d').format(day)}',
          isToday: false,
          isAvailable: true,
        );
      }
      return const NextAvailableSlotInfo(
        label: 'Next 7 days full',
        isToday: false,
        isAvailable: false,
      );
    }

    for (int offset = 0; offset < horizonDays; offset++) {
      final day = today.add(Duration(days: offset));
      final slots = SlotCalculator.calculateAvailableSlots(
        business: business,
        date: day,
        existingBookings: bizBookings,
        blockouts: bizBlockouts,
        activeStaffCount: activeStaffCount < 1 ? 1 : activeStaffCount,
      );
      for (final slot in slots) {
        if (!slot.isAvailable) continue;
        if (offset == 0 && slot.startTime.isBefore(clock)) continue;
        final timeLabel = DateFormat('h:mm a').format(slot.startTime);
        if (offset == 0) {
          return NextAvailableSlotInfo(
            startTime: slot.startTime,
            label: 'Today $timeLabel',
            isToday: true,
            isAvailable: true,
          );
        }
        if (offset == 1) {
          return NextAvailableSlotInfo(
            startTime: slot.startTime,
            label: 'Tomorrow $timeLabel',
            isToday: false,
            isAvailable: true,
          );
        }
        return NextAvailableSlotInfo(
          startTime: slot.startTime,
          label: '${DateFormat('EEE').format(slot.startTime)} $timeLabel',
          isToday: false,
          isAvailable: true,
        );
      }
    }

    return const NextAvailableSlotInfo(
      label: 'Next 7 days full',
      isToday: false,
      isAvailable: false,
    );
  }
}
