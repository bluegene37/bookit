// Gene - Dec, 25, 2026: append-only operational audit log entry model
import 'package:intl/intl.dart';

class AuditLogEntry {
  final String id;
  final String businessId;
  final String? actorId;
  final String actorName;
  final String actorRole;
  final String action;
  final String entityType;
  final String? entityId;
  final String summary;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;

  const AuditLogEntry({
    required this.id,
    required this.businessId,
    this.actorId,
    required this.actorName,
    required this.actorRole,
    required this.action,
    required this.entityType,
    this.entityId,
    required this.summary,
    this.metadata = const {},
    required this.createdAt,
  });

  String get category {
    final a = action.toLowerCase();
    if (a.contains('reassign') ||
        a.contains('blockout') ||
        a.contains('shift')) {
      return 'schedule';
    }
    if (a.contains('promo') || a.contains('refund') || a.contains('payment')) {
      return 'payments';
    }
    if (a.contains('waitlist')) {
      return 'waitlist';
    }
    return 'bookings';
  }

  String get actionLabel {
    return action
        .split('_')
        .where((s) => s.isNotEmpty)
        .map((s) => '${s[0].toUpperCase()}${s.substring(1)}')
        .join(' ');
  }

  String get formattedTimestamp =>
      DateFormat('MMM d, h:mm a').format(createdAt);

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) {
    return AuditLogEntry(
      id: json['id'] as String? ?? 'aud-fallback-0',
      businessId: json['business_id'] as String? ?? '',
      actorId: json['actor_id'] as String?,
      actorName:
          (json['actor_name_snapshot'] as String?) ??
          (json['actor_name'] as String?) ??
          'Staff',
      actorRole: json['actor_role'] as String? ?? 'staff',
      action: json['action'] as String? ?? 'updated',
      entityType: json['entity_type'] as String? ?? 'booking',
      entityId: json['entity_id'] as String?,
      summary: json['summary'] as String? ?? '',
      metadata: json['metadata'] is Map
          ? Map<String, dynamic>.from(json['metadata'] as Map)
          : const {},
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
      'actor_id': actorId,
      'actor_name_snapshot': actorName,
      'actor_role': actorRole,
      'action': action,
      'entity_type': entityType,
      'entity_id': entityId,
      'summary': summary,
      'metadata': metadata,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }
}
