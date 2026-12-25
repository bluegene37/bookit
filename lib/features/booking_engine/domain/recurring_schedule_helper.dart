// Gene - Dec, 25, 2026: date generation and conflict preview helper for recurring appointment series
import '../../../models/booking.dart';
import '../../../models/business.dart';
import '../../../models/business_staff.dart';
import '../../../models/recurring_series.dart';
import '../../../models/staff_blockout.dart';
import 'slot_calculator.dart';

class RecurringOccurrencePreview {
  final int index; // 1-based
  final DateTime startTime;
  final DateTime endTime;
  final bool isAvailable;
  final String? conflictReason;

  const RecurringOccurrencePreview({
    required this.index,
    required this.startTime,
    required this.endTime,
    required this.isAvailable,
    this.conflictReason,
  });
}

class RecurringScheduleHelper {
  RecurringScheduleHelper._();

  static DateTime advanceOccurrenceDate(
    DateTime anchor,
    RecurringFrequency frequency,
    int step,
  ) {
    if (step <= 0 || frequency == RecurringFrequency.none) return anchor;
    switch (frequency) {
      case RecurringFrequency.weekly:
        return anchor.add(Duration(days: 7 * step));
      case RecurringFrequency.biweekly:
        return anchor.add(Duration(days: 14 * step));
      case RecurringFrequency.monthly:
        final targetMonth = anchor.month + step;
        final yearOffset = (targetMonth - 1) ~/ 12;
        final month = ((targetMonth - 1) % 12) + 1;
        final year = anchor.year + yearOffset;
        final maxDay = DateTime(year, month + 1, 0).day;
        final clampedDay = anchor.day > maxDay ? maxDay : anchor.day;
        return DateTime(
          year,
          month,
          clampedDay,
          anchor.hour,
          anchor.minute,
          anchor.second,
        );
      case RecurringFrequency.none:
        return anchor;
    }
  }

  static List<RecurringOccurrencePreview> previewOccurrences({
    required Business business,
    required DateTime firstStart,
    required int durationMinutes,
    required RecurringFrequency frequency,
    required int occurrenceCount,
    required List<Booking> existingBookings,
    String? filterStaffId,
    BusinessStaff? staffMember,
    List<StaffBlockout> blockouts = const [],
    int activeStaffCount = 1,
  }) {
    final safeCount = occurrenceCount.clamp(1, 12);
    final safeDuration = durationMinutes > 0 ? durationMinutes : 30;
    final List<RecurringOccurrencePreview> previews = [];

    for (int i = 0; i < safeCount; i++) {
      final candidateStart = advanceOccurrenceDate(firstStart, frequency, i);
      final candidateEnd = candidateStart.add(Duration(minutes: safeDuration));
      final candidateDate = DateTime(
        candidateStart.year,
        candidateStart.month,
        candidateStart.day,
      );

      final daySlots = SlotCalculator.calculateAvailableSlots(
        business: business,
        date: candidateDate,
        existingBookings: existingBookings,
        customDurationMinutes: safeDuration,
        filterStaffId: filterStaffId,
        staffMember: staffMember,
        blockouts: blockouts,
        activeStaffCount: activeStaffCount,
      );

      final matching = daySlots.where(
        (s) =>
            s.startTime.hour == candidateStart.hour &&
            s.startTime.minute == candidateStart.minute,
      );

      if (matching.isEmpty) {
        previews.add(
          RecurringOccurrencePreview(
            index: i + 1,
            startTime: candidateStart,
            endTime: candidateEnd,
            isAvailable: false,
            conflictReason: 'Clinic closed or outside shift',
          ),
        );
      } else {
        final slot = matching.first;
        previews.add(
          RecurringOccurrencePreview(
            index: i + 1,
            startTime: candidateStart,
            endTime: candidateEnd,
            isAvailable: slot.isAvailable,
            conflictReason: slot.isAvailable
                ? null
                : 'Slot booked or blocked on this date',
          ),
        );
      }
    }

    return previews;
  }
}
