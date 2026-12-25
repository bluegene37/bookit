// Gene - Dec, 25, 2026: staff PTO, partial-day break, maintenance, and clinic holiday blockout model
import 'package:intl/intl.dart';

class StaffBlockout {
  final String id;
  final String businessId;
  final String? staffId; // null = clinic-wide blockout
  final String title;
  final String blockoutType; // 'pto', 'break', 'maintenance', 'holiday'
  final DateTime startTime;
  final DateTime endTime;
  final bool isAllDay;
  final String? createdBy;
  final String? staffName;

  const StaffBlockout({
    required this.id,
    required this.businessId,
    this.staffId,
    required this.title,
    this.blockoutType = 'pto',
    required this.startTime,
    required this.endTime,
    this.isAllDay = false,
    this.createdBy,
    this.staffName,
  });

  bool get isClinicWide => staffId == null || staffId!.isEmpty;

  String get typeLabel {
    switch (blockoutType) {
      case 'pto':
        return 'PTO / Leave';
      case 'break':
        return 'Break';
      case 'maintenance':
        return 'Maintenance';
      case 'holiday':
        return 'Clinic Holiday';
      default:
        return 'Blockout';
    }
  }

  String get formattedWindow {
    final datePart = DateFormat('EEE, MMM d').format(startTime);
    if (isAllDay) return '$datePart · All day';
    final startStr = DateFormat('h:mm a').format(startTime);
    final endStr = DateFormat('h:mm a').format(endTime);
    return '$datePart · $startStr - $endStr';
  }

  bool overlapsRange(DateTime rangeStart, DateTime rangeEnd) {
    return startTime.isBefore(rangeEnd) && endTime.isAfter(rangeStart);
  }

  bool overlapsDate(DateTime date) {
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    return overlapsRange(dayStart, dayEnd);
  }

  bool appliesTo({String? staffId}) {
    if (isClinicWide) return true;
    if (staffId == null) return false;
    return this.staffId == staffId;
  }

  factory StaffBlockout.fromJson(Map<String, dynamic> json) {
    final stMap = json['business_staff'] as Map<String, dynamic>?;
    final parsedStart =
        DateTime.tryParse(json['start_time']?.toString() ?? '')?.toLocal() ??
        DateTime.now();
    final parsedEnd =
        DateTime.tryParse(json['end_time']?.toString() ?? '')?.toLocal() ??
        parsedStart.add(const Duration(hours: 1));
    return StaffBlockout(
      id: json['id'] as String? ?? 'blk-fallback-0',
      businessId: json['business_id'] as String? ?? '',
      staffId: json['staff_id'] as String?,
      title: json['title'] as String? ?? 'Scheduled Blockout',
      blockoutType: json['blockout_type'] as String? ?? 'pto',
      startTime: parsedStart,
      endTime: parsedEnd,
      isAllDay: json['is_all_day'] as bool? ?? false,
      createdBy: json['created_by'] as String?,
      staffName: stMap?['name'] as String? ?? json['staff_name'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'business_id': businessId,
      'staff_id': staffId,
      'title': title,
      'blockout_type': blockoutType,
      'start_time': startTime.toUtc().toIso8601String(),
      'end_time': endTime.toUtc().toIso8601String(),
      'is_all_day': isAllDay,
      'created_by': createdBy,
    };
  }

  StaffBlockout copyWith({
    String? id,
    String? businessId,
    String? staffId,
    bool clearStaffId = false,
    String? title,
    String? blockoutType,
    DateTime? startTime,
    DateTime? endTime,
    bool? isAllDay,
    String? createdBy,
    String? staffName,
  }) {
    return StaffBlockout(
      id: id ?? this.id,
      businessId: businessId ?? this.businessId,
      staffId: clearStaffId ? null : (staffId ?? this.staffId),
      title: title ?? this.title,
      blockoutType: blockoutType ?? this.blockoutType,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      isAllDay: isAllDay ?? this.isAllDay,
      createdBy: createdBy ?? this.createdBy,
      staffName: staffName ?? this.staffName,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StaffBlockout &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
