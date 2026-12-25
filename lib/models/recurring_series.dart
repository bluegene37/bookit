// Gene - Dec, 25, 2026: recurring appointment series and frequency models
enum RecurringFrequency {
  none,
  weekly,
  biweekly,
  monthly;

  String get dbValue {
    switch (this) {
      case RecurringFrequency.weekly:
        return 'weekly';
      case RecurringFrequency.biweekly:
        return 'biweekly';
      case RecurringFrequency.monthly:
        return 'monthly';
      case RecurringFrequency.none:
        return 'none';
    }
  }

  String get label {
    switch (this) {
      case RecurringFrequency.weekly:
        return 'Weekly';
      case RecurringFrequency.biweekly:
        return 'Every 2 Weeks';
      case RecurringFrequency.monthly:
        return 'Monthly';
      case RecurringFrequency.none:
        return 'One-time';
    }
  }

  static RecurringFrequency fromString(String? raw) {
    switch (raw?.toLowerCase().trim()) {
      case 'weekly':
        return RecurringFrequency.weekly;
      case 'biweekly':
        return RecurringFrequency.biweekly;
      case 'monthly':
        return RecurringFrequency.monthly;
      default:
        return RecurringFrequency.none;
    }
  }
}

class RecurringSeries {
  final String id;
  final String businessId;
  final String clientId;
  final RecurringFrequency frequency;
  final int occurrenceCount;
  final String status; // 'active', 'cancelled', 'completed'
  final DateTime createdAt;

  const RecurringSeries({
    required this.id,
    required this.businessId,
    required this.clientId,
    required this.frequency,
    required this.occurrenceCount,
    this.status = 'active',
    required this.createdAt,
  });

  factory RecurringSeries.fromJson(Map<String, dynamic> json) {
    return RecurringSeries(
      id: json['id'] as String? ?? 'ser-fallback-0',
      businessId: json['business_id'] as String? ?? '',
      clientId: json['client_id'] as String? ?? '',
      frequency: RecurringFrequency.fromString(json['frequency'] as String?),
      occurrenceCount: (json['occurrence_count'] as num?)?.toInt() ?? 2,
      status: json['status'] as String? ?? 'active',
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString())?.toLocal() ??
                DateTime.now())
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'business_id': businessId,
      'client_id': clientId,
      'frequency': frequency.dbValue,
      'occurrence_count': occurrenceCount,
      'status': status,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
