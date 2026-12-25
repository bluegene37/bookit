// Gene - Dec, 25, 2026: two-way booking chat message model
import 'package:intl/intl.dart';

class BookingMessage {
  final String id;
  final String bookingId;
  final String businessId;
  final String senderId;
  final String senderRole; // 'client', 'staff', 'business_owner', 'admin'
  final String senderName;
  final String body;
  final String messageType; // 'text', 'quick_reply', 'system'
  final DateTime? readAt;
  final DateTime createdAt;

  const BookingMessage({
    required this.id,
    required this.bookingId,
    required this.businessId,
    required this.senderId,
    required this.senderRole,
    required this.senderName,
    required this.body,
    this.messageType = 'text',
    this.readAt,
    required this.createdAt,
  });

  bool get isUnread => readAt == null;
  bool get isFromClient => senderRole == 'client';
  String get formattedTime => DateFormat('h:mm a').format(createdAt);

  factory BookingMessage.fromJson(Map<String, dynamic> json) {
    return BookingMessage(
      id: json['id'] as String? ?? 'msg-fallback-0',
      bookingId: json['booking_id'] as String? ?? '',
      businessId: json['business_id'] as String? ?? '',
      senderId: json['sender_id'] as String? ?? '',
      senderRole: json['sender_role'] as String? ?? 'client',
      senderName:
          (json['sender_name_snapshot'] as String?) ??
          (json['sender_name'] as String?) ??
          'Participant',
      body: json['body'] as String? ?? '',
      messageType: json['message_type'] as String? ?? 'text',
      readAt: json['read_at'] != null
          ? DateTime.tryParse(json['read_at'].toString())?.toLocal()
          : null,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString())?.toLocal() ??
                DateTime.now())
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'booking_id': bookingId,
      'business_id': businessId,
      'sender_id': senderId,
      'sender_role': senderRole,
      'sender_name_snapshot': senderName,
      'body': body,
      'message_type': messageType,
      'read_at': readAt?.toUtc().toIso8601String(),
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  BookingMessage copyWith({
    String? id,
    String? bookingId,
    String? businessId,
    String? senderId,
    String? senderRole,
    String? senderName,
    String? body,
    String? messageType,
    DateTime? readAt,
    DateTime? createdAt,
  }) {
    return BookingMessage(
      id: id ?? this.id,
      bookingId: bookingId ?? this.bookingId,
      businessId: businessId ?? this.businessId,
      senderId: senderId ?? this.senderId,
      senderRole: senderRole ?? this.senderRole,
      senderName: senderName ?? this.senderName,
      body: body ?? this.body,
      messageType: messageType ?? this.messageType,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BookingMessage &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
