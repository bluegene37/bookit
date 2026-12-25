// Gene - Dec, 25, 2026: clinic-scoped promo code and validation result models
class PromoCode {
  final String id;
  final String businessId;
  final String code;
  final String? description;
  final String discountType; // 'percentage', 'fixed'
  final double discountValue;
  final double minSpend;
  final double? maxDiscount;
  final int? maxUses;
  final int maxUsesPerClient;
  final int currentUses;
  final List<String> applicableServiceIds;
  final DateTime? startsAt;
  final DateTime? expiresAt;
  final bool isActive;
  final DateTime? createdAt;

  const PromoCode({
    required this.id,
    required this.businessId,
    required this.code,
    this.description,
    required this.discountType,
    required this.discountValue,
    this.minSpend = 0.0,
    this.maxDiscount,
    this.maxUses,
    this.maxUsesPerClient = 1,
    this.currentUses = 0,
    this.applicableServiceIds = const [],
    this.startsAt,
    this.expiresAt,
    this.isActive = true,
    this.createdAt,
  });

  String get normalizedCode => code.trim().toUpperCase();

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);

  bool get isUsageExhausted => maxUses != null && currentUses >= maxUses!;

  String get discountLabel {
    if (discountType == 'percentage') {
      final pct = discountValue == discountValue.roundToDouble()
          ? discountValue.toStringAsFixed(0)
          : discountValue.toStringAsFixed(1);
      return '$pct% OFF';
    }
    final amt = discountValue == discountValue.roundToDouble()
        ? discountValue.toStringAsFixed(0)
        : discountValue.toStringAsFixed(2);
    return '$amt OFF';
  }

  double calculateDiscount(double subtotal) {
    if (subtotal <= 0) return 0.0;
    double raw;
    if (discountType == 'percentage') {
      raw = double.parse(
        (subtotal * (discountValue / 100.0)).toStringAsFixed(2),
      );
      if (maxDiscount != null && raw > maxDiscount!) {
        raw = maxDiscount!;
      }
    } else {
      raw = discountValue;
    }
    if (raw < 0) return 0.0;
    return raw > subtotal ? subtotal : double.parse(raw.toStringAsFixed(2));
  }

  factory PromoCode.fromJson(Map<String, dynamic> json) {
    final rawServices = json['applicable_service_ids'];
    final serviceIds = rawServices is List
        ? rawServices.map((e) => e.toString()).toList()
        : const <String>[];
    return PromoCode(
      id: json['id'] as String? ?? 'promo-fallback-0',
      businessId: json['business_id'] as String? ?? '',
      code: (json['code'] as String? ?? '').trim().toUpperCase(),
      description: json['description'] as String?,
      discountType: json['discount_type'] as String? ?? 'percentage',
      discountValue: (json['discount_value'] as num?)?.toDouble() ?? 0.0,
      minSpend: (json['min_spend'] as num?)?.toDouble() ?? 0.0,
      maxDiscount: (json['max_discount'] as num?)?.toDouble(),
      maxUses: (json['max_uses'] as num?)?.toInt(),
      maxUsesPerClient: (json['max_uses_per_client'] as num?)?.toInt() ?? 1,
      currentUses: (json['current_uses'] as num?)?.toInt() ?? 0,
      applicableServiceIds: serviceIds,
      startsAt: json['starts_at'] != null
          ? DateTime.tryParse(json['starts_at'].toString())?.toLocal()
          : null,
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'].toString())?.toLocal()
          : null,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'business_id': businessId,
      'code': normalizedCode,
      'description': description,
      'discount_type': discountType,
      'discount_value': discountValue,
      'min_spend': minSpend,
      'max_discount': maxDiscount,
      'max_uses': maxUses,
      'max_uses_per_client': maxUsesPerClient,
      'current_uses': currentUses,
      'applicable_service_ids': applicableServiceIds.isEmpty
          ? null
          : applicableServiceIds,
      'starts_at': startsAt?.toUtc().toIso8601String(),
      'expires_at': expiresAt?.toUtc().toIso8601String(),
      'is_active': isActive,
    };
  }

  PromoCode copyWith({
    String? id,
    String? businessId,
    String? code,
    String? description,
    String? discountType,
    double? discountValue,
    double? minSpend,
    double? maxDiscount,
    int? maxUses,
    int? maxUsesPerClient,
    int? currentUses,
    List<String>? applicableServiceIds,
    DateTime? startsAt,
    DateTime? expiresAt,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return PromoCode(
      id: id ?? this.id,
      businessId: businessId ?? this.businessId,
      code: code ?? this.code,
      description: description ?? this.description,
      discountType: discountType ?? this.discountType,
      discountValue: discountValue ?? this.discountValue,
      minSpend: minSpend ?? this.minSpend,
      maxDiscount: maxDiscount ?? this.maxDiscount,
      maxUses: maxUses ?? this.maxUses,
      maxUsesPerClient: maxUsesPerClient ?? this.maxUsesPerClient,
      currentUses: currentUses ?? this.currentUses,
      applicableServiceIds: applicableServiceIds ?? this.applicableServiceIds,
      startsAt: startsAt ?? this.startsAt,
      expiresAt: expiresAt ?? this.expiresAt,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PromoCode && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

class PromoValidationResult {
  final bool valid;
  final String? promoCodeId;
  final String? code;
  final String? discountType;
  final double discountValue;
  final double discountAmount;
  final double finalTotal;
  final String? errorCode;
  final String? errorMessage;

  const PromoValidationResult({
    required this.valid,
    this.promoCodeId,
    this.code,
    this.discountType,
    this.discountValue = 0.0,
    this.discountAmount = 0.0,
    this.finalTotal = 0.0,
    this.errorCode,
    this.errorMessage,
  });

  factory PromoValidationResult.invalid(String errorCode, String message) {
    return PromoValidationResult(
      valid: false,
      errorCode: errorCode,
      errorMessage: message,
    );
  }

  factory PromoValidationResult.fromJson(Map<String, dynamic> json) {
    return PromoValidationResult(
      valid: json['valid'] as bool? ?? false,
      promoCodeId: json['promo_code_id'] as String?,
      code: json['code'] as String?,
      discountType: json['discount_type'] as String?,
      discountValue: (json['discount_value'] as num?)?.toDouble() ?? 0.0,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0.0,
      finalTotal: (json['final_total'] as num?)?.toDouble() ?? 0.0,
      errorCode: json['error_code'] as String?,
      errorMessage: json['error_message'] as String?,
    );
  }
}
