// Gene - Dec, 25, 2026: live en-route technician GPS location and ETA model
class DispatchLocation {
  final String bookingId;
  final String businessId;
  final String? staffId;
  final double? latitude;
  final double? longitude;
  final double? heading;
  final double? speedMps;
  final int etaMinutes;
  final double distanceKm;
  final bool isActive;
  final DateTime updatedAt;

  const DispatchLocation({
    required this.bookingId,
    required this.businessId,
    this.staffId,
    this.latitude,
    this.longitude,
    this.heading,
    this.speedMps,
    this.etaMinutes = 0,
    this.distanceKm = 0.0,
    this.isActive = true,
    required this.updatedAt,
  });

  bool get hasCoordinates => isActive && latitude != null && longitude != null;

  String get formattedEta {
    if (etaMinutes <= 1) return 'Arriving now';
    return '~$etaMinutes min away';
  }

  String get formattedDistance => '${distanceKm.toStringAsFixed(1)} km away';

  factory DispatchLocation.fromJson(Map<String, dynamic> json) {
    return DispatchLocation(
      bookingId: json['booking_id'] as String? ?? '',
      businessId: json['business_id'] as String? ?? '',
      staffId: json['staff_id'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      heading: (json['heading'] as num?)?.toDouble(),
      speedMps: (json['speed_mps'] as num?)?.toDouble(),
      etaMinutes: (json['eta_minutes'] as num?)?.toInt() ?? 0,
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0.0,
      isActive: json['is_active'] as bool? ?? false,
      updatedAt: json['updated_at'] != null
          ? (DateTime.tryParse(json['updated_at'].toString())?.toLocal() ??
                DateTime.now())
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'booking_id': bookingId,
      'business_id': businessId,
      'staff_id': staffId,
      'latitude': latitude,
      'longitude': longitude,
      'heading': heading,
      'speed_mps': speedMps,
      'eta_minutes': etaMinutes,
      'distance_km': distanceKm,
      'is_active': isActive,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  DispatchLocation copyWith({
    String? bookingId,
    String? businessId,
    String? staffId,
    double? latitude,
    double? longitude,
    double? heading,
    double? speedMps,
    int? etaMinutes,
    double? distanceKm,
    bool? isActive,
    DateTime? updatedAt,
  }) {
    return DispatchLocation(
      bookingId: bookingId ?? this.bookingId,
      businessId: businessId ?? this.businessId,
      staffId: staffId ?? this.staffId,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      heading: heading ?? this.heading,
      speedMps: speedMps ?? this.speedMps,
      etaMinutes: etaMinutes ?? this.etaMinutes,
      distanceKm: distanceKm ?? this.distanceKm,
      isActive: isActive ?? this.isActive,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
