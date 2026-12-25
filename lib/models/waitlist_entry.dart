// Gene - Dec, 25, 2026: smart waitlist queue entry model with 30-minute priority offer tracking
import 'package:intl/intl.dart';

class WaitlistEntry {
  final String id;
  final String businessId;
  final String clientId;
  final String serviceId;
  final String? staffId;
  final DateTime preferredDate;
  final String preferredWindow; // 'any', 'morning', 'afternoon', 'evening'
  final String
  status; // 'waiting', 'offered', 'claimed', 'expired', 'cancelled'
  final DateTime? offeredSlotStart;
  final DateTime? offeredSlotEnd;
  final DateTime? offerExpiresAt;
  final String? claimedBookingId;
  final String? notes;
  final DateTime createdAt;

  // Joined display labels
  final String? businessName;
  final String? serviceName;
  final String? staffName;
  final String? clientName;

  const WaitlistEntry({
    required this.id,
    required this.businessId,
    required this.clientId,
    required this.serviceId,
    this.staffId,
    required this.preferredDate,
    this.preferredWindow = 'any',
    this.status = 'waiting',
    this.offeredSlotStart,
    this.offeredSlotEnd,
    this.offerExpiresAt,
    this.claimedBookingId,
    this.notes,
    required this.createdAt,
    this.businessName,
    this.serviceName,
    this.staffName,
    this.clientName,
  });

  bool get isWaiting => status == 'waiting';
  bool get isOffered => status == 'offered';
  bool get isClaimed => status == 'claimed';

  bool get isOfferActive {
    if (status != 'offered') return false;
    if (offerExpiresAt == null) return true;
    return offerExpiresAt!.isAfter(DateTime.now());
  }

  Duration get remainingOfferDuration {
    if (!isOfferActive || offerExpiresAt == null) return Duration.zero;
    final diff = offerExpiresAt!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  String get formattedWindowLabel {
    switch (preferredWindow) {
      case 'morning':
        return 'Morning (before 12 PM)';
      case 'afternoon':
        return 'Afternoon (12 - 5 PM)';
      case 'evening':
        return 'Evening (after 5 PM)';
      default:
        return 'Any time';
    }
  }

  String get formattedPreferredDate =>
      DateFormat('EEE, MMM d, yyyy').format(preferredDate);

  String? get formattedOfferedSlot {
    if (offeredSlotStart == null) return null;
    final day = DateFormat('EEE, MMM d').format(offeredSlotStart!);
    final start = DateFormat('h:mm a').format(offeredSlotStart!);
    final end = offeredSlotEnd != null
        ? ' - ${DateFormat('h:mm a').format(offeredSlotEnd!)}'
        : '';
    return '$day at $start$end';
  }

  bool matchesSlotTime(DateTime slotStart) {
    final sameDay =
        slotStart.year == preferredDate.year &&
        slotStart.month == preferredDate.month &&
        slotStart.day == preferredDate.day;
    if (!sameDay) return false;
    if (preferredWindow == 'any') return true;
    if (preferredWindow == 'morning') return slotStart.hour < 12;
    if (preferredWindow == 'afternoon') {
      return slotStart.hour >= 12 && slotStart.hour < 17;
    }
    if (preferredWindow == 'evening') return slotStart.hour >= 17;
    return true;
  }

  factory WaitlistEntry.fromJson(Map<String, dynamic> json) {
    final bMap = json['businesses'] as Map<String, dynamic>?;
    final sMap = json['services'] as Map<String, dynamic>?;
    final stMap = json['business_staff'] as Map<String, dynamic>?;
    final pMap = json['profiles'] as Map<String, dynamic>?;

    final rawDate = json['preferred_date']?.toString();
    final parsedDate =
        (rawDate != null ? DateTime.tryParse(rawDate) : null) ?? DateTime.now();

    return WaitlistEntry(
      id: json['id'] as String? ?? 'wl-fallback-0',
      businessId: json['business_id'] as String? ?? '',
      clientId: json['client_id'] as String? ?? '',
      serviceId: json['service_id'] as String? ?? '',
      staffId: json['staff_id'] as String?,
      preferredDate: DateTime(
        parsedDate.year,
        parsedDate.month,
        parsedDate.day,
      ),
      preferredWindow: json['preferred_window'] as String? ?? 'any',
      status: json['status'] as String? ?? 'waiting',
      offeredSlotStart: json['offered_slot_start'] != null
          ? DateTime.tryParse(json['offered_slot_start'].toString())?.toLocal()
          : null,
      offeredSlotEnd: json['offered_slot_end'] != null
          ? DateTime.tryParse(json['offered_slot_end'].toString())?.toLocal()
          : null,
      offerExpiresAt: json['offer_expires_at'] != null
          ? DateTime.tryParse(json['offer_expires_at'].toString())?.toLocal()
          : null,
      claimedBookingId: json['claimed_booking_id'] as String?,
      notes: json['notes'] as String?,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString())?.toLocal() ??
                DateTime.now())
          : DateTime.now(),
      businessName:
          bMap?['name'] as String? ?? json['business_name'] as String?,
      serviceName: sMap?['name'] as String? ?? json['service_name'] as String?,
      staffName: stMap?['name'] as String? ?? json['staff_name'] as String?,
      clientName:
          pMap?['full_name'] as String? ?? json['client_name'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'business_id': businessId,
      'client_id': clientId,
      'service_id': serviceId,
      'staff_id': staffId,
      'preferred_date': DateFormat('yyyy-MM-dd').format(preferredDate),
      'preferred_window': preferredWindow,
      'status': status,
      'offered_slot_start': offeredSlotStart?.toUtc().toIso8601String(),
      'offered_slot_end': offeredSlotEnd?.toUtc().toIso8601String(),
      'offer_expires_at': offerExpiresAt?.toUtc().toIso8601String(),
      'claimed_booking_id': claimedBookingId,
      'notes': notes,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  WaitlistEntry copyWith({
    String? id,
    String? businessId,
    String? clientId,
    String? serviceId,
    String? staffId,
    DateTime? preferredDate,
    String? preferredWindow,
    String? status,
    DateTime? offeredSlotStart,
    DateTime? offeredSlotEnd,
    DateTime? offerExpiresAt,
    String? claimedBookingId,
    String? notes,
    DateTime? createdAt,
    String? businessName,
    String? serviceName,
    String? staffName,
    String? clientName,
  }) {
    return WaitlistEntry(
      id: id ?? this.id,
      businessId: businessId ?? this.businessId,
      clientId: clientId ?? this.clientId,
      serviceId: serviceId ?? this.serviceId,
      staffId: staffId ?? this.staffId,
      preferredDate: preferredDate ?? this.preferredDate,
      preferredWindow: preferredWindow ?? this.preferredWindow,
      status: status ?? this.status,
      offeredSlotStart: offeredSlotStart ?? this.offeredSlotStart,
      offeredSlotEnd: offeredSlotEnd ?? this.offeredSlotEnd,
      offerExpiresAt: offerExpiresAt ?? this.offerExpiresAt,
      claimedBookingId: claimedBookingId ?? this.claimedBookingId,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      businessName: businessName ?? this.businessName,
      serviceName: serviceName ?? this.serviceName,
      staffName: staffName ?? this.staffName,
      clientName: clientName ?? this.clientName,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WaitlistEntry &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
