// Gene - Nov, 03, 2026: Universal Booking model supporting slot appointments, date ranges, and daily sessions
// Gene - Dec, 01, 2026: Added dart:math and ServiceAddress import for secure Arrival PIN generation and home-service address parsing
// Gene - Dec, 25, 2026: import BookingItem and RecurringFrequency for multi-service bundles and recurring series metadata
import 'dart:math' as math;

import 'package:intl/intl.dart';

import 'booking_item.dart';
import 'recurring_series.dart';
import 'service_address.dart';

class Booking {
  final String id;
  final String businessId;
  final String clientId;
  final String? serviceId;
  final String? staffId;
  final String bookingModel; // 'slot_based', 'date_range', 'daily'
  final DateTime? startTime;
  final DateTime? endTime;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final String
  status; // 'pending', 'confirmed', 'completed', 'cancelled', 'rejected'
  final double totalPrice;
  final String? clientNotes;
  final String? adminNotes;
  final String? cancellationReason;
  final DateTime createdAt;

  // Joined display attributes
  final String? businessName;
  final String? serviceName;
  final String? staffName;
  final String? clientName;

  // Gene - Nov, 04, 2026: Added Stripe payment, hold expiration, and financial tracking fields
  final String paymentStatus; // 'unpaid', 'deposit_paid', 'paid_in_full', 'refunded', 'partially_refunded'
  final DateTime? holdExpiresAt;
  final double amountPaid;
  final double amountDue;

  // Gene - Nov, 05, 2026: Added dual-stage automated reminder delivery tracking
  final DateTime? reminder24hSent;
  final DateTime? reminder2hSent;

  // Gene - Nov, 05, 2026: Added check-in timestamps, in_service status, and QR security token
  final DateTime? checkedInAt;
  final DateTime? inServiceAt;
  final String? qrToken;

  // Gene - Nov 07, 2026: Added hybrid payment method, reference number, and sender account fields
  final String? paymentMethod;
  final String? paymentReference;
  final String? paymentSender;

  // Gene - Nov, 22, 2026: Added structured intakeResponses, walkinClientName, and currency fields for live PostgreSQL persistence
  final Map<String, dynamic> intakeResponses;
  final String? walkinClientName;
  final String currency;

  // Gene - Dec, 01, 2026: Added home-service fulfillment, address, travel fee, doorstep PIN, dispatch/safety timestamps, and inspection photo metadata
  final String fulfillmentType;
  final Map<String, dynamic> serviceAddress;
  final double travelFee;
  final String? arrivalPin;
  final DateTime? enRouteAt;
  final DateTime? arrivedAt;
  final DateTime? checkedOutAt;
  final String safetyStatus;
  final Map<String, dynamic> inspectionPhotos;

  // Gene - Dec, 25, 2026: additive multi-service items, promo discount, and recurring series metadata
  final List<BookingItem> items;
  final double subtotalAmount;
  final double discountAmount;
  final String? promoCodeId;
  final String? promoCodeSnapshot;
  final String? seriesId;
  final int? seriesIndex;
  final int? seriesTotalCount;
  final String? seriesFrequency;
  // Gene - Dec, 25, 2026: practitioner tip amount for My Day earnings tracking
  final double tipAmount;

  static final math.Random _secureRandom = math.Random.secure();
  static String generateArrivalPin() =>
      (1000 + _secureRandom.nextInt(9000)).toString();

  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static bool isValidUuid(String? value) =>
      value != null && _uuidRegex.hasMatch(value);

  String get paymentMethodLabel {
    switch (paymentMethod) {
      case 'gcash':
        return 'GCash';
      case 'maya':
        return 'Maya';
      case 'bank_transfer':
        return 'Bank Transfer';
      case 'stripe_card':
        return 'Card (Stripe)';
      default:
        return '';
    }
  }

  /*
  const Booking({
    required this.id,
    required this.businessId,
    required this.clientId,
    this.serviceId,
    this.staffId,
    required this.bookingModel,
    this.startTime,
    this.endTime,
    this.dateFrom,
    this.dateTo,
    this.status = 'pending',
    required this.totalPrice,
    this.clientNotes,
    this.adminNotes,
    this.cancellationReason,
    required this.createdAt,
    this.businessName,
    this.serviceName,
    this.staffName,
    this.clientName,
  });
  */

  /*
  // Gene - Nov, 04, 2026: Updated constructor supporting payment status, deposit, and hold timer fields
  const Booking({
    required this.id,
    required this.businessId,
    required this.clientId,
    this.serviceId,
    this.staffId,
    required this.bookingModel,
    this.startTime,
    this.endTime,
    this.dateFrom,
    this.dateTo,
    this.status = 'pending',
    required this.totalPrice,
    this.clientNotes,
    this.adminNotes,
    this.cancellationReason,
    required this.createdAt,
    this.businessName,
    this.serviceName,
    this.staffName,
    this.clientName,
    this.paymentStatus = 'unpaid',
    this.holdExpiresAt,
    this.amountPaid = 0.0,
    this.amountDue = 0.0,
    this.reminder24hSent,
    this.reminder2hSent,
  });
  */

  /*
  // Gene - Nov, 05, 2026: Updated constructor supporting check-in timestamps, in_service status, and QR security token
  const Booking({
    required this.id,
    required this.businessId,
    required this.clientId,
    this.serviceId,
    this.staffId,
    required this.bookingModel,
    this.startTime,
    this.endTime,
    this.dateFrom,
    this.dateTo,
    this.status = 'pending',
    required this.totalPrice,
    this.clientNotes,
    this.adminNotes,
    this.cancellationReason,
    required this.createdAt,
    this.businessName,
    this.serviceName,
    this.staffName,
    this.clientName,
    this.paymentStatus = 'unpaid',
    this.holdExpiresAt,
    this.amountPaid = 0.0,
    this.amountDue = 0.0,
    this.reminder24hSent,
    this.reminder2hSent,
    this.checkedInAt,
    this.inServiceAt,
    this.qrToken,
  });
  */

  /*
  // Gene - Nov 07, 2026: Updated constructor supporting paymentMethod, paymentReference, and paymentSender
  // Gene - Nov, 22, 2026: Extended constructor with optional intakeResponses, walkinClientName, and currency
  const Booking({
    required this.id,
    required this.businessId,
    required this.clientId,
    this.serviceId,
    this.staffId,
    required this.bookingModel,
    this.startTime,
    this.endTime,
    this.dateFrom,
    this.dateTo,
    this.status = 'pending',
    required this.totalPrice,
    this.clientNotes,
    this.adminNotes,
    this.cancellationReason,
    required this.createdAt,
    this.businessName,
    this.serviceName,
    this.staffName,
    this.clientName,
    this.paymentStatus = 'unpaid',
    this.holdExpiresAt,
    this.amountPaid = 0.0,
    this.amountDue = 0.0,
    this.reminder24hSent,
    this.reminder2hSent,
    this.checkedInAt,
    this.inServiceAt,
    this.qrToken,
    this.paymentMethod,
    this.paymentReference,
    this.paymentSender,
    this.intakeResponses = const {},
    this.walkinClientName,
    this.currency = 'USD',
  });
  */

  // Gene - Dec, 01, 2026: Extended Booking constructor with home-service address, travel fee, arrival PIN, dispatch timestamps, and safety/inspection metadata
  const Booking({
    required this.id,
    required this.businessId,
    required this.clientId,
    this.serviceId,
    this.staffId,
    required this.bookingModel,
    this.startTime,
    this.endTime,
    this.dateFrom,
    this.dateTo,
    this.status = 'pending',
    required this.totalPrice,
    this.clientNotes,
    this.adminNotes,
    this.cancellationReason,
    required this.createdAt,
    this.businessName,
    this.serviceName,
    this.staffName,
    this.clientName,
    this.paymentStatus = 'unpaid',
    this.holdExpiresAt,
    this.amountPaid = 0.0,
    this.amountDue = 0.0,
    this.reminder24hSent,
    this.reminder2hSent,
    this.checkedInAt,
    this.inServiceAt,
    this.qrToken,
    this.paymentMethod,
    this.paymentReference,
    this.paymentSender,
    this.intakeResponses = const {},
    this.walkinClientName,
    this.currency = 'USD',
    this.fulfillmentType = 'in_venue',
    this.serviceAddress = const {},
    this.travelFee = 0.0,
    this.arrivalPin,
    this.enRouteAt,
    this.arrivedAt,
    this.checkedOutAt,
    this.safetyStatus = 'none',
    this.inspectionPhotos = const {},
    // Gene - Dec, 25, 2026: optional Milestone A fields with safe defaults for existing callers
    this.items = const [],
    this.subtotalAmount = 0.0,
    this.discountAmount = 0.0,
    this.promoCodeId,
    this.promoCodeSnapshot,
    this.seriesId,
    this.seriesIndex,
    this.seriesTotalCount,
    this.seriesFrequency,
    this.tipAmount = 0.0,
  });

  /*
  // Gene - Nov, 04, 2026: Added copyWith for immutability and state transitions
  Booking copyWith({
    String? id,
    String? businessId,
    String? clientId,
    String? serviceId,
    String? staffId,
    String? bookingModel,
    DateTime? startTime,
    DateTime? endTime,
    DateTime? dateFrom,
    DateTime? dateTo,
    String? status,
    double? totalPrice,
    String? clientNotes,
    String? adminNotes,
    String? cancellationReason,
    DateTime? createdAt,
    String? businessName,
    String? serviceName,
    String? staffName,
    String? clientName,
    String? paymentStatus,
    DateTime? holdExpiresAt,
    // Gene - December, 2, 2026: Explicit flag to allow clearing holdExpiresAt back to null
    bool clearHoldExpiresAt = false,
    double? amountPaid,
    double? amountDue,
    DateTime? reminder24hSent,
    DateTime? reminder2hSent,
  }) {
    return Booking(
      id: id ?? this.id,
      businessId: businessId ?? this.businessId,
      clientId: clientId ?? this.clientId,
      serviceId: serviceId ?? this.serviceId,
      staffId: staffId ?? this.staffId,
      bookingModel: bookingModel ?? this.bookingModel,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      dateFrom: dateFrom ?? this.dateFrom,
      dateTo: dateTo ?? this.dateTo,
      status: status ?? this.status,
      totalPrice: totalPrice ?? this.totalPrice,
      clientNotes: clientNotes ?? this.clientNotes,
      adminNotes: adminNotes ?? this.adminNotes,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      createdAt: createdAt ?? this.createdAt,
      businessName: businessName ?? this.businessName,
      serviceName: serviceName ?? this.serviceName,
      staffName: staffName ?? this.staffName,
      clientName: clientName ?? this.clientName,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      // holdExpiresAt: holdExpiresAt ?? this.holdExpiresAt,
      // Gene - December, 2, 2026: Support explicitly clearing holdExpiresAt to null once payment clears
      holdExpiresAt: clearHoldExpiresAt ? null : (holdExpiresAt ?? this.holdExpiresAt),
      amountPaid: amountPaid ?? this.amountPaid,
      amountDue: amountDue ?? this.amountDue,
      reminder24hSent: reminder24hSent ?? this.reminder24hSent,
      reminder2hSent: reminder2hSent ?? this.reminder2hSent,
    );
  }
  */

  /*
  // Gene - Nov, 05, 2026: Extended copyWith supporting check-in timestamps, in_service status, and QR security token
  Booking copyWith({
    String? id,
    String? businessId,
    String? clientId,
    String? serviceId,
    String? staffId,
    String? bookingModel,
    DateTime? startTime,
    DateTime? endTime,
    DateTime? dateFrom,
    DateTime? dateTo,
    String? status,
    double? totalPrice,
    String? clientNotes,
    String? adminNotes,
    String? cancellationReason,
    DateTime? createdAt,
    String? businessName,
    String? serviceName,
    String? staffName,
    String? clientName,
    String? paymentStatus,
    DateTime? holdExpiresAt,
    double? amountPaid,
    double? amountDue,
    DateTime? reminder24hSent,
    DateTime? reminder2hSent,
    DateTime? checkedInAt,
    DateTime? inServiceAt,
    String? qrToken,
  }) {
    return Booking(
      id: id ?? this.id,
      businessId: businessId ?? this.businessId,
      clientId: clientId ?? this.clientId,
      serviceId: serviceId ?? this.serviceId,
      staffId: staffId ?? this.staffId,
      bookingModel: bookingModel ?? this.bookingModel,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      dateFrom: dateFrom ?? this.dateFrom,
      dateTo: dateTo ?? this.dateTo,
      status: status ?? this.status,
      totalPrice: totalPrice ?? this.totalPrice,
      clientNotes: clientNotes ?? this.clientNotes,
      adminNotes: adminNotes ?? this.adminNotes,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      createdAt: createdAt ?? this.createdAt,
      businessName: businessName ?? this.businessName,
      serviceName: serviceName ?? this.serviceName,
      staffName: staffName ?? this.staffName,
      clientName: clientName ?? this.clientName,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      holdExpiresAt: holdExpiresAt ?? this.holdExpiresAt,
      amountPaid: amountPaid ?? this.amountPaid,
      amountDue: amountDue ?? this.amountDue,
      reminder24hSent: reminder24hSent ?? this.reminder24hSent,
      reminder2hSent: reminder2hSent ?? this.reminder2hSent,
      checkedInAt: checkedInAt ?? this.checkedInAt,
      inServiceAt: inServiceAt ?? this.inServiceAt,
      qrToken: qrToken ?? this.qrToken,
    );
  }
  */

  /*
  // Gene - Nov 07, 2026: Extended copyWith supporting paymentMethod, paymentReference, and paymentSender
  // Gene - Nov, 22, 2026: Extended copyWith supporting intakeResponses, walkinClientName, and currency
  Booking copyWith({
    String? id,
    String? businessId,
    String? clientId,
    String? serviceId,
    String? staffId,
    String? bookingModel,
    DateTime? startTime,
    DateTime? endTime,
    DateTime? dateFrom,
    DateTime? dateTo,
    String? status,
    double? totalPrice,
    String? clientNotes,
    String? adminNotes,
    String? cancellationReason,
    DateTime? createdAt,
    String? businessName,
    String? serviceName,
    String? staffName,
    String? clientName,
    String? paymentStatus,
    DateTime? holdExpiresAt,
    double? amountPaid,
    double? amountDue,
    DateTime? reminder24hSent,
    DateTime? reminder2hSent,
    DateTime? checkedInAt,
    DateTime? inServiceAt,
    String? qrToken,
    String? paymentMethod,
    String? paymentReference,
    String? paymentSender,
    Map<String, dynamic>? intakeResponses,
    String? walkinClientName,
    String? currency,
  }) {
    return Booking(
      id: id ?? this.id,
      businessId: businessId ?? this.businessId,
      clientId: clientId ?? this.clientId,
      serviceId: serviceId ?? this.serviceId,
      staffId: staffId ?? this.staffId,
      bookingModel: bookingModel ?? this.bookingModel,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      dateFrom: dateFrom ?? this.dateFrom,
      dateTo: dateTo ?? this.dateTo,
      status: status ?? this.status,
      totalPrice: totalPrice ?? this.totalPrice,
      clientNotes: clientNotes ?? this.clientNotes,
      adminNotes: adminNotes ?? this.adminNotes,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      createdAt: createdAt ?? this.createdAt,
      businessName: businessName ?? this.businessName,
      serviceName: serviceName ?? this.serviceName,
      staffName: staffName ?? this.staffName,
      clientName: clientName ?? this.clientName,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      holdExpiresAt: holdExpiresAt ?? this.holdExpiresAt,
      amountPaid: amountPaid ?? this.amountPaid,
      amountDue: amountDue ?? this.amountDue,
      reminder24hSent: reminder24hSent ?? this.reminder24hSent,
      reminder2hSent: reminder2hSent ?? this.reminder2hSent,
      checkedInAt: checkedInAt ?? this.checkedInAt,
      inServiceAt: inServiceAt ?? this.inServiceAt,
      qrToken: qrToken ?? this.qrToken,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentReference: paymentReference ?? this.paymentReference,
      paymentSender: paymentSender ?? this.paymentSender,
      intakeResponses: intakeResponses ?? this.intakeResponses,
      walkinClientName: walkinClientName ?? this.walkinClientName,
      currency: currency ?? this.currency,
    );
  }
  */

  // Gene - Dec, 01, 2026: Extended copyWith supporting home-service address, travel fee, arrival PIN, dispatch timestamps, and safety/inspection fields
  Booking copyWith({
    String? id,
    String? businessId,
    String? clientId,
    String? serviceId,
    String? staffId,
    String? bookingModel,
    DateTime? startTime,
    DateTime? endTime,
    DateTime? dateFrom,
    DateTime? dateTo,
    String? status,
    double? totalPrice,
    String? clientNotes,
    String? adminNotes,
    String? cancellationReason,
    DateTime? createdAt,
    String? businessName,
    String? serviceName,
    String? staffName,
    String? clientName,
    String? paymentStatus,
    DateTime? holdExpiresAt,
    // Gene - December, 2, 2026: Explicit flag to allow clearing holdExpiresAt back to null
    bool clearHoldExpiresAt = false,
    double? amountPaid,
    double? amountDue,
    DateTime? reminder24hSent,
    DateTime? reminder2hSent,
    DateTime? checkedInAt,
    DateTime? inServiceAt,
    String? qrToken,
    String? paymentMethod,
    String? paymentReference,
    String? paymentSender,
    Map<String, dynamic>? intakeResponses,
    String? walkinClientName,
    String? currency,
    String? fulfillmentType,
    Map<String, dynamic>? serviceAddress,
    double? travelFee,
    String? arrivalPin,
    DateTime? enRouteAt,
    DateTime? arrivedAt,
    DateTime? checkedOutAt,
    String? safetyStatus,
    Map<String, dynamic>? inspectionPhotos,
    // Gene - Dec, 25, 2026: copyWith parameters for multi-service items, promos, and recurring series
    List<BookingItem>? items,
    double? subtotalAmount,
    double? discountAmount,
    String? promoCodeId,
    String? promoCodeSnapshot,
    String? seriesId,
    int? seriesIndex,
    int? seriesTotalCount,
    String? seriesFrequency,
    double? tipAmount,
  }) {
    return Booking(
      id: id ?? this.id,
      businessId: businessId ?? this.businessId,
      clientId: clientId ?? this.clientId,
      serviceId: serviceId ?? this.serviceId,
      staffId: staffId ?? this.staffId,
      bookingModel: bookingModel ?? this.bookingModel,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      dateFrom: dateFrom ?? this.dateFrom,
      dateTo: dateTo ?? this.dateTo,
      status: status ?? this.status,
      totalPrice: totalPrice ?? this.totalPrice,
      clientNotes: clientNotes ?? this.clientNotes,
      adminNotes: adminNotes ?? this.adminNotes,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      createdAt: createdAt ?? this.createdAt,
      businessName: businessName ?? this.businessName,
      serviceName: serviceName ?? this.serviceName,
      staffName: staffName ?? this.staffName,
      clientName: clientName ?? this.clientName,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      // Gene - December, 2, 2026: Support explicitly clearing holdExpiresAt to null once payment clears
      holdExpiresAt: clearHoldExpiresAt
          ? null
          : (holdExpiresAt ?? this.holdExpiresAt),
      amountPaid: amountPaid ?? this.amountPaid,
      amountDue: amountDue ?? this.amountDue,
      reminder24hSent: reminder24hSent ?? this.reminder24hSent,
      reminder2hSent: reminder2hSent ?? this.reminder2hSent,
      checkedInAt: checkedInAt ?? this.checkedInAt,
      inServiceAt: inServiceAt ?? this.inServiceAt,
      qrToken: qrToken ?? this.qrToken,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentReference: paymentReference ?? this.paymentReference,
      paymentSender: paymentSender ?? this.paymentSender,
      intakeResponses: intakeResponses ?? this.intakeResponses,
      walkinClientName: walkinClientName ?? this.walkinClientName,
      currency: currency ?? this.currency,
      fulfillmentType: fulfillmentType ?? this.fulfillmentType,
      serviceAddress: serviceAddress ?? this.serviceAddress,
      travelFee: travelFee ?? this.travelFee,
      arrivalPin: arrivalPin ?? this.arrivalPin,
      enRouteAt: enRouteAt ?? this.enRouteAt,
      arrivedAt: arrivedAt ?? this.arrivedAt,
      checkedOutAt: checkedOutAt ?? this.checkedOutAt,
      safetyStatus: safetyStatus ?? this.safetyStatus,
      inspectionPhotos: inspectionPhotos ?? this.inspectionPhotos,
      items: items ?? this.items,
      subtotalAmount: subtotalAmount ?? this.subtotalAmount,
      discountAmount: discountAmount ?? this.discountAmount,
      promoCodeId: promoCodeId ?? this.promoCodeId,
      promoCodeSnapshot: promoCodeSnapshot ?? this.promoCodeSnapshot,
      seriesId: seriesId ?? this.seriesId,
      seriesIndex: seriesIndex ?? this.seriesIndex,
      seriesTotalCount: seriesTotalCount ?? this.seriesTotalCount,
      seriesFrequency: seriesFrequency ?? this.seriesFrequency,
      tipAmount: tipAmount ?? this.tipAmount,
    );
  }

  bool get isSlotBased => bookingModel == 'slot_based';
  bool get isDateRange => bookingModel == 'date_range';
  bool get isDaily => bookingModel == 'daily';

  // Gene - Nov, 05, 2026: Check-in, in-service status checks and wait duration calculator
  bool get isCheckedIn => status == 'checked_in';
  bool get isInService => status == 'in_service';

  // Gene - Dec, 01, 2026: Home-service dispatch, verification, and parsed address getters
  bool get isHomeService => fulfillmentType == 'home_service';
  bool get isEnRoute => status == 'en_route';
  bool get isArrived => status == 'arrived';
  bool get isPendingPaymentVerification =>
      paymentStatus == 'pending_verification';
  ServiceAddress get parsedServiceAddress =>
      ServiceAddress.fromJson(serviceAddress);

  // Gene - Dec, 25, 2026: helpers for multi-service carts, promo savings, and recurring visit labels
  bool get hasAddOnServices => items.length > 1;
  bool get hasPromoDiscount =>
      discountAmount > 0 && (promoCodeSnapshot?.isNotEmpty ?? false);
  bool get isRecurring => seriesId != null && seriesId!.isNotEmpty;

  int get totalDurationMinutes {
    if (items.isNotEmpty) {
      return items.fold<int>(0, (sum, item) => sum + item.durationMinutes);
    }
    if (startTime != null && endTime != null) {
      final mins = endTime!.difference(startTime!).inMinutes;
      if (mins > 0) return mins;
    }
    return 30;
  }

  String get displayServiceSummary {
    if (items.length > 1) {
      final extra = items.length - 1;
      return '${items.first.serviceNameSnapshot} + $extra ${extra == 1 ? 'add-on' : 'add-ons'}';
    }
    if (items.length == 1) return items.first.serviceNameSnapshot;
    return serviceName ?? 'Appointment';
  }

  String? get formattedSeriesLabel {
    if (!isRecurring) return null;
    final idx = seriesIndex ?? 1;
    final countPart = seriesTotalCount != null
        ? 'Visit $idx of $seriesTotalCount'
        : 'Visit #$idx';
    final freqLabel = seriesFrequency != null && seriesFrequency!.isNotEmpty
        ? RecurringFrequency.fromString(seriesFrequency).label
        : null;
    return freqLabel != null && freqLabel != 'One-time'
        ? '$countPart · $freqLabel'
        : countPart;
  }

  Duration? get currentWaitDuration {
    if (checkedInAt == null) return null;
    if (inServiceAt != null) {
      return inServiceAt!.difference(checkedInAt!);
    }
    return DateTime.now().difference(checkedInAt!);
  }

  // Gene - Nov, 05, 2026: Convenient 8-character uppercase booking reference ID getter
  // String get formattedId =>
  //     id.length >= 8 ? id.substring(0, 8).toUpperCase() : id.toUpperCase();
  // Gene - Dec, 30, 2026: keep short readable IDs (like BK-DEMO-1) intact without trailing-hyphen truncation
  String get formattedId {
    final trimmed = id.trim();
    if (trimmed.length <= 14 &&
        !RegExp(r'^[0-9a-fA-F]{8}-').hasMatch(trimmed)) {
      return trimmed.toUpperCase();
    }
    final slice = trimmed.length >= 8 ? trimmed.substring(0, 8) : trimmed;
    return slice.toUpperCase().replaceAll(RegExp(r'-+$'), '');
  }

  String get formattedSchedule {
    if (isSlotBased && startTime != null) {
      final dateStr = DateFormat('EEE, MMM d, yyyy').format(startTime!);
      final timeStr = DateFormat('h:mm a').format(startTime!);
      final endStr = endTime != null
          ? ' - ${DateFormat('h:mm a').format(endTime!)}'
          : '';
      return '$dateStr at $timeStr$endStr';
    } else if (isDateRange && dateFrom != null && dateTo != null) {
      final fromStr = DateFormat('MMM d, yyyy').format(dateFrom!);
      final toStr = DateFormat('MMM d, yyyy').format(dateTo!);
      final days = dateTo!.difference(dateFrom!).inDays;
      return '$fromStr → $toStr ($days ${days == 1 ? 'day' : 'days'})';
    } else if (isDaily && dateFrom != null) {
      return DateFormat('EEEE, MMM d, yyyy').format(dateFrom!);
    }
    return 'Schedule pending';
  }

  /*
  factory Booking.fromJson(Map<String, dynamic> json) {
    // Check joined nested maps if present
    final bMap = json['businesses'] as Map<String, dynamic>?;
    final sMap = json['services'] as Map<String, dynamic>?;
    final stMap = json['business_staff'] as Map<String, dynamic>?;
    final pMap = json['profiles'] as Map<String, dynamic>?;
    final serMap = json['recurring_series'] as Map<String, dynamic>?;
    final rawItems = json['booking_items'];
    final parsedItems = rawItems is List
        ? (rawItems
              .whereType<Map>()
              .map((m) => BookingItem.fromJson(Map<String, dynamic>.from(m)))
              .toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
        : const <BookingItem>[];

    return Booking(
      id: json['id'] as String,
      businessId: json['business_id'] as String,
      clientId: json['client_id'] as String,
      serviceId: json['service_id'] as String?,
      staffId: json['staff_id'] as String?,
      bookingModel: json['booking_model'] as String? ?? 'slot_based',
      startTime: json['start_time'] != null ? DateTime.parse(json['start_time'] as String) : null,
      endTime: json['end_time'] != null ? DateTime.parse(json['end_time'] as String) : null,
      dateFrom: json['date_from'] != null ? DateTime.parse(json['date_from'] as String) : null,
      dateTo: json['date_to'] != null ? DateTime.parse(json['date_to'] as String) : null,
      status: json['status'] as String? ?? 'pending',
      totalPrice: (json['total_price'] as num?)?.toDouble() ?? 0.0,
      clientNotes: json['client_notes'] as String?,
      adminNotes: json['admin_notes'] as String?,
      cancellationReason: json['cancellation_reason'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
      businessName: bMap != null ? bMap['name'] as String? : json['business_name'] as String?,
      serviceName: sMap != null ? sMap['name'] as String? : json['service_name'] as String?,
      staffName: stMap != null ? stMap['name'] as String? : json['staff_name'] as String?,
      // Gene - Nov, 22, 2026: Support nullable walk-in client_id and walkin_client_name fallback
      // clientName: pMap != null ? pMap['full_name'] as String? : json['client_name'] as String?,
      clientName: pMap?['full_name'] as String? ??
          json['walkin_client_name'] as String? ??
          json['client_name'] as String?,
    );
  }
  */

  /*
  // Gene - Nov, 04, 2026: Updated fromJson deserialization supporting payment status and financial amounts
  factory Booking.fromJson(Map<String, dynamic> json) {
    // Check joined nested maps if present
    final bMap = json['businesses'] as Map<String, dynamic>?;
    final sMap = json['services'] as Map<String, dynamic>?;
    final stMap = json['business_staff'] as Map<String, dynamic>?;
    final pMap = json['profiles'] as Map<String, dynamic>?;
    final serMap = json['recurring_series'] as Map<String, dynamic>?;
    final rawItems = json['booking_items'];
    final parsedItems = rawItems is List
        ? (rawItems
              .whereType<Map>()
              .map((m) => BookingItem.fromJson(Map<String, dynamic>.from(m)))
              .toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
        : const <BookingItem>[];

    return Booking(
      id: json['id'] as String,
      businessId: json['business_id'] as String,
      clientId: json['client_id'] as String,
      serviceId: json['service_id'] as String?,
      staffId: json['staff_id'] as String?,
      bookingModel: json['booking_model'] as String? ?? 'slot_based',
      startTime: json['start_time'] != null ? DateTime.parse(json['start_time'] as String) : null,
      endTime: json['end_time'] != null ? DateTime.parse(json['end_time'] as String) : null,
      dateFrom: json['date_from'] != null ? DateTime.parse(json['date_from'] as String) : null,
      dateTo: json['date_to'] != null ? DateTime.parse(json['date_to'] as String) : null,
      status: json['status'] as String? ?? 'pending',
      totalPrice: (json['total_price'] as num?)?.toDouble() ?? 0.0,
      clientNotes: json['client_notes'] as String?,
      adminNotes: json['admin_notes'] as String?,
      cancellationReason: json['cancellation_reason'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
      businessName: bMap != null ? bMap['name'] as String? : json['business_name'] as String?,
      serviceName: sMap != null ? sMap['name'] as String? : json['service_name'] as String?,
      staffName: stMap != null ? stMap['name'] as String? : json['staff_name'] as String?,
      // Gene - Nov, 22, 2026: Support nullable walk-in client_id and walkin_client_name fallback
      // clientName: pMap != null ? pMap['full_name'] as String? : json['client_name'] as String?,
      clientName: pMap?['full_name'] as String? ??
          json['walkin_client_name'] as String? ??
          json['client_name'] as String?,
      paymentStatus: json['payment_status'] as String? ?? 'unpaid',
      holdExpiresAt: json['hold_expires_at'] != null
          ? DateTime.parse(json['hold_expires_at'] as String)
          : null,
      amountPaid: (json['amount_paid'] as num?)?.toDouble() ?? 0.0,
      amountDue: (json['amount_due'] as num?)?.toDouble() ?? ((json['total_price'] as num?)?.toDouble() ?? 0.0),
    );
  }
  */

  // Gene - Nov, 05, 2026: Defensive fallback factory for missing bookings
  factory Booking.fallback({
    String id = 'bk-fallback-0',
    String businessId = '00000000-0000-0000-0000-000000000000',
    String clientId = '00000000-0000-0000-0000-000000000003',
  }) {
    return Booking(
      id: id,
      businessId: businessId,
      clientId: clientId,
      bookingModel: 'slot_based',
      startTime: DateTime.now().add(const Duration(days: 1, hours: 2)),
      endTime: DateTime.now().add(
        const Duration(days: 1, hours: 2, minutes: 45),
      ),
      status: 'confirmed',
      totalPrice: 100.0,
      businessName: 'Apex Dental & Orthodontic Care',
      serviceName: 'Comprehensive Dental Exam',
      staffName: 'Dr. Alexander Vance',
      clientName: 'Michael Chen',
      paymentStatus: 'paid_in_full',
      createdAt: DateTime.now(),
    );
  }

  /*
  // Gene - Nov, 05, 2026: Hardened fromJson with strict null-safety and default fallbacks
  factory Booking.fromJson(Map<String, dynamic> json) {
    final bMap = json['businesses'] as Map<String, dynamic>?;
    final sMap = json['services'] as Map<String, dynamic>?;
    final stMap = json['business_staff'] as Map<String, dynamic>?;
    final pMap = json['profiles'] as Map<String, dynamic>?;
    final serMap = json['recurring_series'] as Map<String, dynamic>?;
    final rawItems = json['booking_items'];
    final parsedItems = rawItems is List
        ? (rawItems
              .whereType<Map>()
              .map((m) => BookingItem.fromJson(Map<String, dynamic>.from(m)))
              .toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
        : const <BookingItem>[];

    return Booking(
      id: json['id'] as String? ?? 'bk-fallback-0',
      businessId: json['business_id'] as String? ?? '00000000-0000-0000-0000-000000000000',
      // Gene - Nov, 22, 2026: Allow nullable walk-in client_id without synthesizing mock UUID
      // clientId: json['client_id'] as String? ?? '00000000-0000-0000-0000-000000000003',
      clientId: json['client_id'] as String? ?? '',
      serviceId: json['service_id'] as String?,
      staffId: json['staff_id'] as String?,
      bookingModel: json['booking_model'] as String? ?? 'slot_based',
      startTime: json['start_time'] != null ? DateTime.tryParse(json['start_time'].toString()) : null,
      endTime: json['end_time'] != null ? DateTime.tryParse(json['end_time'].toString()) : null,
      dateFrom: json['date_from'] != null ? DateTime.tryParse(json['date_from'].toString()) : null,
      dateTo: json['date_to'] != null ? DateTime.tryParse(json['date_to'].toString()) : null,
      status: json['status'] as String? ?? 'pending',
      totalPrice: (json['total_price'] as num?)?.toDouble() ?? 0.0,
      clientNotes: json['client_notes'] as String?,
      adminNotes: json['admin_notes'] as String?,
      cancellationReason: json['cancellation_reason'] as String?,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
      businessName: bMap != null ? bMap['name'] as String? : json['business_name'] as String?,
      serviceName: sMap != null ? sMap['name'] as String? : json['service_name'] as String?,
      staffName: stMap != null ? stMap['name'] as String? : json['staff_name'] as String?,
      // Gene - Nov, 22, 2026: Support nullable walk-in client_id and walkin_client_name fallback
      // clientName: pMap != null ? pMap['full_name'] as String? : json['client_name'] as String?,
      clientName: pMap?['full_name'] as String? ??
          json['walkin_client_name'] as String? ??
          json['client_name'] as String?,
      paymentStatus: json['payment_status'] as String? ?? 'unpaid',
      holdExpiresAt: json['hold_expires_at'] != null
          ? DateTime.tryParse(json['hold_expires_at'].toString())
          : null,
      amountPaid: (json['amount_paid'] as num?)?.toDouble() ?? 0.0,
      amountDue: (json['amount_due'] as num?)?.toDouble() ?? ((json['total_price'] as num?)?.toDouble() ?? 0.0),
      // Gene - Nov, 05, 2026: Parsed dual-stage reminder sent timestamps
      reminder24hSent: json['reminder_24h_sent'] != null
          ? DateTime.tryParse(json['reminder_24h_sent'].toString())
          : null,
      reminder2hSent: json['reminder_2h_sent'] != null
          ? DateTime.tryParse(json['reminder_2h_sent'].toString())
          : null,
    );
  }
  */

  // Gene - Nov, 05, 2026: Added check-in timestamps, in_service status, and QR security token
  factory Booking.fromJson(Map<String, dynamic> json) {
    final bMap = json['businesses'] as Map<String, dynamic>?;
    final sMap = json['services'] as Map<String, dynamic>?;
    final stMap = json['business_staff'] as Map<String, dynamic>?;
    final pMap = json['profiles'] as Map<String, dynamic>?;
    final serMap = json['recurring_series'] as Map<String, dynamic>?;
    final rawItems = json['booking_items'];
    final parsedItems = rawItems is List
        ? (rawItems
              .whereType<Map>()
              .map((m) => BookingItem.fromJson(Map<String, dynamic>.from(m)))
              .toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
        : const <BookingItem>[];

    final bookingId = json['id'] as String? ?? 'bk-fallback-0';
    final fallbackToken =
        'BK-${bookingId.length >= 6 ? bookingId.substring(0, 6).toUpperCase() : bookingId.toUpperCase()}';

    return Booking(
      id: bookingId,
      businessId:
          json['business_id'] as String? ??
          '00000000-0000-0000-0000-000000000000',
      // Gene - Nov, 22, 2026: Allow nullable walk-in client_id without synthesizing mock UUID
      // clientId: json['client_id'] as String? ?? '00000000-0000-0000-0000-000000000003',
      clientId: json['client_id'] as String? ?? '',
      serviceId: json['service_id'] as String?,
      staffId: json['staff_id'] as String?,
      bookingModel: json['booking_model'] as String? ?? 'slot_based',
      startTime: json['start_time'] != null
          ? DateTime.tryParse(json['start_time'].toString())
          : null,
      endTime: json['end_time'] != null
          ? DateTime.tryParse(json['end_time'].toString())
          : null,
      dateFrom: json['date_from'] != null
          ? DateTime.tryParse(json['date_from'].toString())
          : null,
      dateTo: json['date_to'] != null
          ? DateTime.tryParse(json['date_to'].toString())
          : null,
      status: json['status'] as String? ?? 'pending',
      totalPrice: (json['total_price'] as num?)?.toDouble() ?? 0.0,
      clientNotes: json['client_notes'] as String?,
      adminNotes: json['admin_notes'] as String?,
      cancellationReason: json['cancellation_reason'] as String?,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
      businessName: bMap != null
          ? bMap['name'] as String?
          : json['business_name'] as String?,
      serviceName: sMap != null
          ? sMap['name'] as String?
          : json['service_name'] as String?,
      staffName: stMap != null
          ? stMap['name'] as String?
          : json['staff_name'] as String?,
      // Gene - Nov, 22, 2026: Support nullable walk-in client_id and walkin_client_name fallback
      // clientName: pMap != null ? pMap['full_name'] as String? : json['client_name'] as String?,
      clientName:
          pMap?['full_name'] as String? ??
          json['walkin_client_name'] as String? ??
          json['client_name'] as String?,
      paymentStatus: json['payment_status'] as String? ?? 'unpaid',
      holdExpiresAt: json['hold_expires_at'] != null
          ? DateTime.tryParse(json['hold_expires_at'].toString())
          : null,
      amountPaid: (json['amount_paid'] as num?)?.toDouble() ?? 0.0,
      amountDue:
          (json['amount_due'] as num?)?.toDouble() ??
          ((json['total_price'] as num?)?.toDouble() ?? 0.0),
      // Gene - Nov, 05, 2026: Parsed dual-stage reminder sent timestamps
      reminder24hSent: json['reminder_24h_sent'] != null
          ? DateTime.tryParse(json['reminder_24h_sent'].toString())
          : null,
      reminder2hSent: json['reminder_2h_sent'] != null
          ? DateTime.tryParse(json['reminder_2h_sent'].toString())
          : null,
      // Gene - Nov, 05, 2026: Parsed check-in timestamps and QR security token
      checkedInAt: json['checked_in_at'] != null
          ? DateTime.tryParse(json['checked_in_at'].toString())
          : null,
      inServiceAt: json['in_service_at'] != null
          ? DateTime.tryParse(json['in_service_at'].toString())
          : null,
      qrToken: (json['qr_token'] as String?)?.isNotEmpty == true
          ? json['qr_token'] as String
          : fallbackToken,
      // Gene - Nov 07, 2026: Parsed hybrid payment method, reference, and sender fields
      paymentMethod: json['payment_method'] as String?,
      paymentReference: json['payment_reference'] as String?,
      paymentSender: json['payment_sender'] as String?,
      // Gene - Nov, 22, 2026: Parse intakeResponses JSONB, walkinClientName, and currency
      intakeResponses: json['intake_responses'] is Map
          ? Map<String, dynamic>.from(json['intake_responses'] as Map)
          : const {},
      walkinClientName: json['walkin_client_name'] as String?,
      /*
      currency:
          bMap?['currency'] as String? ??
          (json['currency'] as String?) ??
          'USD',
      */
      // Gene - Dec, 3, 2026: prefer booking row currency, then joined business settings currency
      currency:
          ((json['currency'] as String?)?.trim().isNotEmpty == true
              ? (json['currency'] as String).trim()
              : null) ??
          ((bMap?['settings'] is Map)
              ? (bMap!['settings'] as Map)['currency'] as String?
              : null) ??
          (bMap?['currency'] as String?) ??
          'USD',
      // Gene - Dec, 01, 2026: Parse home-service address, travel fee, arrival PIN, dispatch timestamps, and safety/inspection fields
      fulfillmentType: json['fulfillment_type'] as String? ?? 'in_venue',
      serviceAddress: json['service_address'] is Map
          ? Map<String, dynamic>.from(json['service_address'] as Map)
          : const {},
      travelFee: (json['travel_fee'] as num?)?.toDouble() ?? 0.0,
      arrivalPin: json['arrival_pin'] as String?,
      enRouteAt: json['en_route_at'] != null
          ? DateTime.tryParse(json['en_route_at'].toString())
          : null,
      arrivedAt: json['arrived_at'] != null
          ? DateTime.tryParse(json['arrived_at'].toString())
          : null,
      checkedOutAt: json['checked_out_at'] != null
          ? DateTime.tryParse(json['checked_out_at'].toString())
          : null,
      safetyStatus: json['safety_status'] as String? ?? 'none',
      inspectionPhotos: json['inspection_photos'] is Map
          ? Map<String, dynamic>.from(json['inspection_photos'] as Map)
          : const {},
      // Gene - Dec, 25, 2026: parse multi-service items, promo totals, and recurring series link
      items: parsedItems,
      subtotalAmount:
          (json['subtotal_amount'] as num?)?.toDouble() ??
          (json['total_price'] as num?)?.toDouble() ??
          0.0,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0.0,
      promoCodeId: json['promo_code_id'] as String?,
      promoCodeSnapshot: json['promo_code_snapshot'] as String?,
      seriesId: json['series_id'] as String?,
      seriesIndex: (json['series_index'] as num?)?.toInt(),
      seriesTotalCount:
          (serMap?['occurrence_count'] as num?)?.toInt() ??
          (json['series_total_count'] as num?)?.toInt(),
      seriesFrequency:
          serMap?['frequency'] as String? ??
          json['series_frequency'] as String?,
      tipAmount: (json['tip_amount'] as num?)?.toDouble() ?? 0.0,
    );
  }

  // Gene - Nov, 05, 2026: Convenience alias for map deserialization
  factory Booking.fromMap(Map<String, dynamic> map) => Booking.fromJson(map);

  /*
  // Gene - Nov, 04, 2026: Updated toJson serialization with payment fields
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'business_id': businessId,
      'client_id': clientId,
      'service_id': serviceId,
      'staff_id': staffId,
      'booking_model': bookingModel,
      'start_time': startTime?.toIso8601String(),
      'end_time': endTime?.toIso8601String(),
      'date_from': dateFrom != null ? DateFormat('yyyy-MM-dd').format(dateFrom!) : null,
      'date_to': dateTo != null ? DateFormat('yyyy-MM-dd').format(dateTo!) : null,
      'status': status,
      'total_price': totalPrice,
      'client_notes': clientNotes,
      'admin_notes': adminNotes,
      'cancellation_reason': cancellationReason,
      'created_at': createdAt.toIso8601String(),
      'payment_status': paymentStatus,
      'hold_expires_at': holdExpiresAt?.toIso8601String(),
      'amount_paid': amountPaid,
      'amount_due': amountDue,
      'reminder_24h_sent': reminder24hSent?.toIso8601String(),
      'reminder_2h_sent': reminder2hSent?.toIso8601String(),
    };
  }
  */

  /*
  // Gene - Nov, 05, 2026: Updated toJson serialization with check-in timestamps and QR security token
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'business_id': businessId,
      'client_id': clientId,
      'service_id': serviceId,
      'staff_id': staffId,
      'booking_model': bookingModel,
      'start_time': startTime?.toIso8601String(),
      'end_time': endTime?.toIso8601String(),
      'date_from': dateFrom != null ? DateFormat('yyyy-MM-dd').format(dateFrom!) : null,
      'date_to': dateTo != null ? DateFormat('yyyy-MM-dd').format(dateTo!) : null,
      'status': status,
      'total_price': totalPrice,
      'client_notes': clientNotes,
      'admin_notes': adminNotes,
      'cancellation_reason': cancellationReason,
      'created_at': createdAt.toIso8601String(),
      'payment_status': paymentStatus,
      'hold_expires_at': holdExpiresAt?.toIso8601String(),
      'amount_paid': amountPaid,
      'amount_due': amountDue,
      'reminder_24h_sent': reminder24hSent?.toIso8601String(),
      'reminder_2h_sent': reminder2hSent?.toIso8601String(),
      'checked_in_at': checkedInAt?.toIso8601String(),
      'in_service_at': inServiceAt?.toIso8601String(),
      'qr_token': qrToken,
    };
  }
  */

  /*
  // Gene - Nov 07, 2026: Updated toJson serialization with payment_method, payment_reference, and payment_sender
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'business_id': businessId,
      'client_id': clientId,
      'service_id': serviceId,
      'staff_id': staffId,
      'booking_model': bookingModel,
      'start_time': startTime?.toIso8601String(),
      'end_time': endTime?.toIso8601String(),
      'date_from': dateFrom != null ? DateFormat('yyyy-MM-dd').format(dateFrom!) : null,
      'date_to': dateTo != null ? DateFormat('yyyy-MM-dd').format(dateTo!) : null,
      'status': status,
      'total_price': totalPrice,
      'client_notes': clientNotes,
      'admin_notes': adminNotes,
      'cancellation_reason': cancellationReason,
      'created_at': createdAt.toIso8601String(),
      'payment_status': paymentStatus,
      'hold_expires_at': holdExpiresAt?.toIso8601String(),
      'amount_paid': amountPaid,
      'amount_due': amountDue,
      'reminder_24h_sent': reminder24hSent?.toIso8601String(),
      'reminder_2h_sent': reminder2hSent?.toIso8601String(),
      'checked_in_at': checkedInAt?.toIso8601String(),
      'in_service_at': inServiceAt?.toIso8601String(),
      'qr_token': qrToken,
      'payment_method': paymentMethod,
      'payment_reference': paymentReference,
      'payment_sender': paymentSender,
    };
  }
  */

  // Gene - Nov, 22, 2026: Updated toJson supporting nullable walk-in client_id, walkin_client_name, intake_responses, and currency
  Map<String, dynamic> toJson() {
    final normalizedClientId = isValidUuid(clientId) ? clientId : null;
    final resolvedWalkinName =
        walkinClientName ??
        (normalizedClientId == null && clientName?.isNotEmpty == true
            ? clientName
            : null);

    return {
      'id': id,
      'business_id': businessId,
      'client_id': normalizedClientId,
      'walkin_client_name': resolvedWalkinName,
      'service_id': serviceId,
      'staff_id': staffId,
      'booking_model': bookingModel,
      // Gene - December, 2, 2026: Serialize all TIMESTAMPTZ fields in UTC so PostgreSQL never shifts non-UTC local appointments by timezone offset
      'start_time': startTime?.toUtc().toIso8601String(),
      'end_time': endTime?.toUtc().toIso8601String(),
      'date_from': dateFrom != null
          ? DateFormat('yyyy-MM-dd').format(dateFrom!)
          : null,
      'date_to': dateTo != null
          ? DateFormat('yyyy-MM-dd').format(dateTo!)
          : null,
      'status': status,
      'total_price': totalPrice,
      'client_notes': clientNotes,
      'admin_notes': adminNotes,
      'cancellation_reason': cancellationReason,
      'created_at': createdAt.toUtc().toIso8601String(),
      'payment_status': paymentStatus,
      'hold_expires_at': holdExpiresAt?.toUtc().toIso8601String(),
      'amount_paid': amountPaid,
      'amount_due': amountDue,
      'reminder_24h_sent': reminder24hSent?.toUtc().toIso8601String(),
      'reminder_2h_sent': reminder2hSent?.toUtc().toIso8601String(),
      'checked_in_at': checkedInAt?.toUtc().toIso8601String(),
      'in_service_at': inServiceAt?.toUtc().toIso8601String(),
      'qr_token': qrToken,
      'payment_method': paymentMethod,
      'payment_reference': paymentReference,
      'payment_sender': paymentSender,
      'intake_responses': intakeResponses,
      'currency': currency,
      // Gene - Dec, 01, 2026: Serialize home-service address, travel fee, arrival PIN, dispatch timestamps, and safety/inspection metadata
      'fulfillment_type': fulfillmentType,
      'service_address': serviceAddress,
      'travel_fee': travelFee,
      'arrival_pin': arrivalPin,
      'en_route_at': enRouteAt?.toUtc().toIso8601String(),
      'arrived_at': arrivedAt?.toUtc().toIso8601String(),
      'checked_out_at': checkedOutAt?.toUtc().toIso8601String(),
      'safety_status': safetyStatus,
      'inspection_photos': inspectionPhotos,
      // Gene - Dec, 25, 2026: serialize promo, subtotal, and recurring series columns
      'subtotal_amount': subtotalAmount > 0 ? subtotalAmount : totalPrice,
      'discount_amount': discountAmount,
      'promo_code_id': promoCodeId,
      'promo_code_snapshot': promoCodeSnapshot,
      'series_id': seriesId,
      'series_index': seriesIndex,
      'tip_amount': tipAmount,
    };
  }

  // Gene - Nov, 05, 2026: Convenience alias for map serialization
  Map<String, dynamic> toMap() => toJson();

  // Gene - Dec, 3, 2026: match bookings by id for Riverpod state comparisons and sets
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Booking && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
