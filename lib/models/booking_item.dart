// Gene - Dec, 25, 2026: line item model for multi-service bundled bookings
import 'service_item.dart';

class BookingItem {
  final String id;
  final String bookingId;
  final String serviceId;
  final String serviceNameSnapshot;
  final int durationMinutes;
  final double unitPrice;
  final int sortOrder;

  const BookingItem({
    required this.id,
    required this.bookingId,
    required this.serviceId,
    required this.serviceNameSnapshot,
    required this.durationMinutes,
    required this.unitPrice,
    this.sortOrder = 0,
  });

  factory BookingItem.fromService({
    required String id,
    required String bookingId,
    required ServiceItem service,
    int sortOrder = 0,
  }) {
    return BookingItem(
      id: id,
      bookingId: bookingId,
      serviceId: service.id,
      serviceNameSnapshot: service.name,
      durationMinutes: service.durationMinutes,
      unitPrice: service.price,
      sortOrder: sortOrder,
    );
  }

  factory BookingItem.fromJson(Map<String, dynamic> json) {
    final svcMap = json['services'] as Map<String, dynamic>?;
    return BookingItem(
      id: json['id'] as String? ?? 'bi-fallback-0',
      bookingId: json['booking_id'] as String? ?? '',
      serviceId: json['service_id'] as String? ?? '',
      serviceNameSnapshot:
          (json['service_name_snapshot'] as String?) ??
          (svcMap?['name'] as String?) ??
          'Service',
      durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? 30,
      unitPrice: (json['unit_price'] as num?)?.toDouble() ?? 0.0,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'booking_id': bookingId,
      'service_id': serviceId,
      'service_name_snapshot': serviceNameSnapshot,
      'duration_minutes': durationMinutes,
      'unit_price': unitPrice,
      'sort_order': sortOrder,
    };
  }

  BookingItem copyWith({
    String? id,
    String? bookingId,
    String? serviceId,
    String? serviceNameSnapshot,
    int? durationMinutes,
    double? unitPrice,
    int? sortOrder,
  }) {
    return BookingItem(
      id: id ?? this.id,
      bookingId: bookingId ?? this.bookingId,
      serviceId: serviceId ?? this.serviceId,
      serviceNameSnapshot: serviceNameSnapshot ?? this.serviceNameSnapshot,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      unitPrice: unitPrice ?? this.unitPrice,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BookingItem &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
