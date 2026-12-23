// Gene - Dec, 01, 2026: Structured Philippine ServiceAddress model and HomeServiceGeoHelper for Haversine distance, coverage checks, and tiered mobilization fees
import 'dart:math' as math;

class ServiceAddress {
  static const List<String> propertyTypes = [
    'House / Subdivision',
    'Condominium',
    'Townhouse',
    'Office / Commercial',
    'Hotel / Serviced Residence',
  ];

  final String propertyType;
  final String unitOrHouseNo;
  final String buildingOrSubdivision;
  final String barangay;
  final String city;
  final String landmark;
  final String gatePassNotes;
  final double? latitude;
  final double? longitude;
  final String? formattedMapAddress;

  const ServiceAddress({
    this.propertyType = 'House / Subdivision',
    this.unitOrHouseNo = '',
    this.buildingOrSubdivision = '',
    this.barangay = '',
    this.city = '',
    this.landmark = '',
    this.gatePassNotes = '',
    this.latitude,
    this.longitude,
    this.formattedMapAddress,
  });

  bool get isComplete =>
      unitOrHouseNo.trim().isNotEmpty &&
      buildingOrSubdivision.trim().isNotEmpty &&
      barangay.trim().isNotEmpty &&
      city.trim().isNotEmpty &&
      landmark.trim().isNotEmpty;

  bool get isCondoOrHotel =>
      propertyType == 'Condominium' ||
      propertyType == 'Hotel / Serviced Residence';

  String get singleLineSummary {
    final parts = [
      unitOrHouseNo.trim(),
      buildingOrSubdivision.trim(),
      barangay.trim(),
      city.trim(),
    ].where((p) => p.isNotEmpty).toList();
    return parts.join(', ');
  }

  factory ServiceAddress.fromJson(Map<String, dynamic> json) {
    return ServiceAddress(
      propertyType:
          (json['property_type'] as String?)?.trim().isNotEmpty == true
          ? (json['property_type'] as String).trim()
          : 'House / Subdivision',
      unitOrHouseNo: json['unit_or_house_no'] as String? ?? '',
      buildingOrSubdivision: json['building_or_subdivision'] as String? ?? '',
      barangay: json['barangay'] as String? ?? '',
      city: json['city'] as String? ?? '',
      landmark: json['landmark'] as String? ?? '',
      gatePassNotes: json['gate_pass_notes'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      formattedMapAddress: json['formatted_map_address'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'property_type': propertyType,
      'unit_or_house_no': unitOrHouseNo.trim(),
      'building_or_subdivision': buildingOrSubdivision.trim(),
      'barangay': barangay.trim(),
      'city': city.trim(),
      'landmark': landmark.trim(),
      'gate_pass_notes': gatePassNotes.trim(),
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (formattedMapAddress != null && formattedMapAddress!.trim().isNotEmpty)
        'formatted_map_address': formattedMapAddress!.trim(),
    };
  }

  ServiceAddress copyWith({
    String? propertyType,
    String? unitOrHouseNo,
    String? buildingOrSubdivision,
    String? barangay,
    String? city,
    String? landmark,
    String? gatePassNotes,
    double? latitude,
    double? longitude,
    String? formattedMapAddress,
  }) {
    return ServiceAddress(
      propertyType: propertyType ?? this.propertyType,
      unitOrHouseNo: unitOrHouseNo ?? this.unitOrHouseNo,
      buildingOrSubdivision:
          buildingOrSubdivision ?? this.buildingOrSubdivision,
      barangay: barangay ?? this.barangay,
      city: city ?? this.city,
      landmark: landmark ?? this.landmark,
      gatePassNotes: gatePassNotes ?? this.gatePassNotes,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      formattedMapAddress: formattedMapAddress ?? this.formattedMapAddress,
    );
  }

  // Gene - Dec, 23, 2026: value equality for wizard state comparisons
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ServiceAddress &&
          runtimeType == other.runtimeType &&
          propertyType == other.propertyType &&
          unitOrHouseNo == other.unitOrHouseNo &&
          buildingOrSubdivision == other.buildingOrSubdivision &&
          barangay == other.barangay &&
          city == other.city &&
          landmark == other.landmark &&
          gatePassNotes == other.gatePassNotes &&
          latitude == other.latitude &&
          longitude == other.longitude &&
          formattedMapAddress == other.formattedMapAddress;

  @override
  int get hashCode => Object.hash(
    propertyType,
    unitOrHouseNo,
    buildingOrSubdivision,
    barangay,
    city,
    landmark,
    gatePassNotes,
    latitude,
    longitude,
    formattedMapAddress,
  );
}

class HomeServiceGeoHelper {
  HomeServiceGeoHelper._();

  static const double _earthRadiusKm = 6371.0;

  static double _degToRad(double deg) => deg * (math.pi / 180.0);

  /// Great-circle Haversine distance in kilometers between two coordinates.
  static double distanceKm(double lat1, double lng1, double lat2, double lng2) {
    final dLat = _degToRad(lat2 - lat1);
    final dLng = _degToRad(lng2 - lng1);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusKm * c;
  }

  /// Calculates tiered mobilization / travel fee from distance and serviceArea config.
  static double calculateTravelFee({
    required double? distanceKm,
    required Map<String, dynamic> serviceAreaConfig,
  }) {
    final freeRadius =
        (serviceAreaConfig['free_radius_km'] as num?)?.toDouble() ?? 3.0;
    final baseFee =
        (serviceAreaConfig['base_travel_fee'] as num?)?.toDouble() ?? 0.0;
    final perKmFee =
        (serviceAreaConfig['per_km_fee'] as num?)?.toDouble() ?? 25.0;
    final maxFee =
        (serviceAreaConfig['max_travel_fee'] as num?)?.toDouble() ?? 350.0;
    final defaultFee =
        (serviceAreaConfig['default_travel_fee'] as num?)?.toDouble() ?? 100.0;

    if (distanceKm == null) {
      return defaultFee.clamp(0.0, maxFee).toDouble();
    }
    if (distanceKm <= freeRadius) {
      return baseFee.clamp(0.0, maxFee).toDouble();
    }
    final extraKm = (distanceKm - freeRadius).ceil();
    return (baseFee + (extraKm * perKmFee)).clamp(0.0, maxFee).toDouble();
  }

  /// Checks whether a client location is covered by either covered_cities or max_radius_km.
  static bool isWithinCoverage({
    required double? distanceKm,
    required String city,
    required Map<String, dynamic> serviceAreaConfig,
  }) {
    final rawCities = serviceAreaConfig['covered_cities'];
    final coveredCities = rawCities is List
        ? rawCities
              .map((e) => e.toString().trim().toLowerCase())
              .where((e) => e.isNotEmpty)
              .toList()
        : const <String>[];
    final maxRadiusKm = (serviceAreaConfig['max_radius_km'] as num?)
        ?.toDouble();

    final hasCitiesConfig = coveredCities.isNotEmpty;
    final hasRadiusConfig = maxRadiusKm != null && maxRadiusKm > 0;

    if (!hasCitiesConfig && !hasRadiusConfig) {
      return true;
    }

    /*
    final normalizedCity = city.trim().toLowerCase();
    final cityMatched = hasCitiesConfig &&
        normalizedCity.isNotEmpty &&
        coveredCities.any(
          (c) => normalizedCity.contains(c) || c.contains(normalizedCity),
        );

    final radiusMatched = hasRadiusConfig && distanceKm != null && distanceKm <= maxRadiusKm;

    if (hasCitiesConfig && hasRadiusConfig) {
      if (distanceKm == null && normalizedCity.isEmpty) return true;
      return cityMatched || radiusMatched;
    }
    */
    // Gene - December, 2, 2026: Require word-boundary/exact city token match (blocks single-letter matches like 'a') and enforce max_radius_km whenever GPS distance is known
    final normalizedCity = city.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    bool matchesCoveredCity(String candidate, String covered) {
      if (candidate.length < 2 || covered.isEmpty) return false;
      if (candidate == covered) return true;
      final wordPattern = RegExp(
        r'(^|[\s,\-])' + RegExp.escape(covered) + r'($|[\s,\-])',
      );
      return wordPattern.hasMatch(candidate);
    }

    final cityMatched =
        hasCitiesConfig &&
        normalizedCity.length >= 2 &&
        coveredCities.any((c) => matchesCoveredCity(normalizedCity, c));

    final radiusMatched =
        hasRadiusConfig && distanceKm != null && distanceKm <= maxRadiusKm;

    if (hasCitiesConfig && hasRadiusConfig) {
      if (distanceKm == null && normalizedCity.isEmpty) return true;
      if (distanceKm != null) {
        if (!radiusMatched) return false;
        return normalizedCity.isEmpty ? true : (cityMatched || radiusMatched);
      }
      return cityMatched;
    }
    if (hasCitiesConfig) {
      return normalizedCity.isEmpty ? true : cityMatched;
    }
    return distanceKm == null ? true : radiusMatched;
  }
}
