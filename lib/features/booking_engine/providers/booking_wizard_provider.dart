// Gene - Nov, 03, 2026: Universal dynamic booking wizard state manager and provider
// Gene - Nov, 08, 2026: Imported foundation.dart for kIsWeb origin-aware checkout redirect URLs
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../models/business.dart';
import '../../../models/business_staff.dart';
import '../../../models/service_item.dart';
import '../../../models/booking.dart';
// Gene - Dec, 30, 2026: resolve active PHP/USD currency when creating bookings
import '../../../models/platform_config.dart';
// Gene - Dec, 01, 2026: Added ServiceAddress and HomeServiceGeoHelper for home-service coverage & mobilization fee computation
import '../../../models/service_address.dart';
import '../domain/slot_calculator.dart';
import '../../../services/booking_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/payment_service.dart';
// Gene - Dec, 25, 2026: import Milestone A models and services for cart, promos, waitlist, and recurring series
import '../../../models/booking_item.dart';
import '../../../models/promo_code.dart';
import '../../../models/recurring_series.dart';
import '../../../models/waitlist_entry.dart';
// Gene - Dec, 25, 2026: import BookAgainResolution helper for 1-tap repeat booking prefill
import '../domain/book_again_helper.dart';
import '../../../services/blockout_service.dart';
import '../../../services/promo_service.dart';
import '../../../services/waitlist_service.dart';
import '../domain/recurring_schedule_helper.dart';
// Gene - Nov, 22, 2026: Added SupabaseConfig and SupabaseService imports for live-mode auth guard & demo separation
import '../../../core/constants/supabase_config.dart';
// Gene - Nov, 22, 2026: Added AppErrorFormatter import for user-friendly booking & payment error messages
import '../../../core/utils/app_error_formatter.dart';
import '../../../services/supabase_service.dart';

class BookingWizardState {
  final int currentStep;
  final ServiceItem? selectedService;
  final BusinessStaff? selectedStaff;
  final DateTime selectedDate;
  final TimeSlot? selectedSlot;
  final DateTime? dateRangeStart;
  final DateTime? dateRangeEnd;
  final String clientNotes;
  final bool isSubmitting;
  final Booking? completedBooking;
  // Gene - Nov 07, 2026: Added hybrid payment method, reference number, and sender account fields to wizard state
  final String
  selectedPaymentMethod; // 'stripe_card', 'gcash', 'maya', 'bank_transfer'
  final String paymentReference;
  final String paymentSender;
  // Gene - Nov, 7, 2026: Added hasIntakeBlocker to prevent advancing past Step 2 when a clinical contraindication is active
  final bool hasIntakeBlocker;
  // Gene - Nov, 22, 2026: Added structured intakeResponses, required-field validation gate, and actionable wizard errorMessage
  final Map<String, dynamic> intakeResponses;
  final bool hasMissingRequiredIntake;
  final String? errorMessage;
  // Gene - Dec, 01, 2026: Added home-service fulfillmentType, serviceAddress, distanceKm, travelFee, isOutOfCoverage, and genderFilter
  final String fulfillmentType;
  final ServiceAddress serviceAddress;
  final double? distanceKm;
  final double travelFee;
  final bool isOutOfCoverage;
  final String? genderFilter;
  // Gene - Dec, 25, 2026: multi-service cart, promo code result, recurring series config, and waitlist claim id
  final List<ServiceItem> selectedServices;
  final PromoValidationResult? appliedPromo;
  final RecurringFrequency recurringFrequency;
  final int recurringCount;
  final String? waitlistEntryId;

  /*
  BookingWizardState({
    this.currentStep = 0,
    this.selectedService,
    this.selectedStaff,
    DateTime? selectedDate,
    this.selectedSlot,
    this.dateRangeStart,
    this.dateRangeEnd,
    this.clientNotes = '',
    this.isSubmitting = false,
    this.completedBooking,
  }) : selectedDate = selectedDate ?? DateTime.now().add(const Duration(days: 1));
  */

  /*
  // Gene - Nov 07, 2026: Updated BookingWizardState constructor supporting selectedPaymentMethod, paymentReference, and paymentSender
  BookingWizardState({
    this.currentStep = 0,
    this.selectedService,
    this.selectedStaff,
    DateTime? selectedDate,
    this.selectedSlot,
    this.dateRangeStart,
    this.dateRangeEnd,
    this.clientNotes = '',
    this.isSubmitting = false,
    this.completedBooking,
    this.selectedPaymentMethod = 'stripe_card',
    this.paymentReference = '',
    this.paymentSender = '',
  }) : selectedDate = selectedDate ?? DateTime.now().add(const Duration(days: 1));
  */

  /*
  // Gene - Nov, 7, 2026: Updated BookingWizardState constructor supporting hasIntakeBlocker
  BookingWizardState({
    this.currentStep = 0,
    this.selectedService,
    this.selectedStaff,
    DateTime? selectedDate,
    this.selectedSlot,
    this.dateRangeStart,
    this.dateRangeEnd,
    this.clientNotes = '',
    this.isSubmitting = false,
    this.completedBooking,
    this.selectedPaymentMethod = 'stripe_card',
    this.paymentReference = '',
    this.paymentSender = '',
    this.hasIntakeBlocker = false,
  }) : selectedDate = selectedDate ?? DateTime.now().add(const Duration(days: 1));
  */

  /*
  // Gene - Nov, 22, 2026: Extended BookingWizardState constructor with intakeResponses, hasMissingRequiredIntake, and errorMessage
  BookingWizardState({
    this.currentStep = 0,
    this.selectedService,
    this.selectedStaff,
    DateTime? selectedDate,
    this.selectedSlot,
    this.dateRangeStart,
    this.dateRangeEnd,
    this.clientNotes = '',
    this.isSubmitting = false,
    this.completedBooking,
    this.selectedPaymentMethod = 'stripe_card',
    this.paymentReference = '',
    this.paymentSender = '',
    this.hasIntakeBlocker = false,
    this.intakeResponses = const {},
    this.hasMissingRequiredIntake = false,
    this.errorMessage,
  }) : selectedDate = selectedDate ?? DateTime.now().add(const Duration(days: 1));

  double calculateTotalPrice() {
    if (selectedService == null) return 0.0;
    if (dateRangeStart != null && dateRangeEnd != null) {
      final days = dateRangeEnd!.difference(dateRangeStart!).inDays;
      final count = days <= 0 ? 1 : days;
      return selectedService!.price * count;
    }
    return selectedService!.price;
  }
  */

  // Gene - Dec, 01, 2026: Extended constructor & calculateTotalPrice with home-service fulfillment, address, travel fee, and gender filter
  // Gene - Dec, 25, 2026: sync selectedService with multi-service cart, apply promo discount, and calculate strictest bundled deposit
  BookingWizardState({
    this.currentStep = 0,
    ServiceItem? selectedService,
    List<ServiceItem>? selectedServices,
    this.selectedStaff,
    DateTime? selectedDate,
    this.selectedSlot,
    this.dateRangeStart,
    this.dateRangeEnd,
    this.clientNotes = '',
    this.isSubmitting = false,
    this.completedBooking,
    this.selectedPaymentMethod = 'stripe_card',
    this.paymentReference = '',
    this.paymentSender = '',
    this.hasIntakeBlocker = false,
    this.intakeResponses = const {},
    this.hasMissingRequiredIntake = false,
    this.errorMessage,
    this.fulfillmentType = 'in_venue',
    this.serviceAddress = const ServiceAddress(),
    this.distanceKm,
    this.travelFee = 0.0,
    this.isOutOfCoverage = false,
    this.genderFilter,
    this.appliedPromo,
    this.recurringFrequency = RecurringFrequency.none,
    this.recurringCount = 4,
    this.waitlistEntryId,
  }) : selectedServices =
           selectedServices ??
           (selectedService != null ? [selectedService] : const []),
       selectedService =
           selectedService ??
           ((selectedServices != null && selectedServices.isNotEmpty)
               ? selectedServices.first
               : null),
       selectedDate =
           selectedDate ?? DateTime.now().add(const Duration(days: 1));

  bool get isRecurring =>
      recurringFrequency != RecurringFrequency.none && recurringCount >= 2;

  int get totalDurationMinutes {
    if (selectedServices.isEmpty) {
      return selectedService?.durationMinutes ?? 30;
    }
    return selectedServices.fold<int>(0, (sum, s) => sum + s.durationMinutes);
  }

  double get serviceSubtotalAmount {
    if (selectedServices.isEmpty) return 0.0;
    final int multiplier;
    if (dateRangeStart != null && dateRangeEnd != null) {
      final days = dateRangeEnd!.difference(dateRangeStart!).inDays;
      multiplier = days <= 0 ? 1 : days;
    } else {
      multiplier = 1;
    }
    final raw = selectedServices.fold<double>(
      0.0,
      (sum, s) => sum + (s.price * multiplier),
    );
    return double.parse(raw.toStringAsFixed(2));
  }

  double get subtotalAmount {
    final travel = fulfillmentType == 'home_service' ? travelFee : 0.0;
    return double.parse((serviceSubtotalAmount + travel).toStringAsFixed(2));
  }

  double get discountAmount {
    if (appliedPromo == null || !appliedPromo!.valid) return 0.0;
    final cap = serviceSubtotalAmount;
    final raw = appliedPromo!.discountAmount;
    return double.parse(
      (raw > cap ? cap : raw).clamp(0.0, double.infinity).toStringAsFixed(2),
    );
  }

  double calculateTotalPrice() {
    if (selectedServices.isEmpty && selectedService == null) return 0.0;
    return double.parse(
      (subtotalAmount - discountAmount)
          .clamp(0.0, double.infinity)
          .toStringAsFixed(2),
    );
  }

  int _policyRank(String policy) {
    if (policy == 'full_upfront') return 3;
    if (policy == 'deposit' || policy == 'deposit_required') return 2;
    return 1;
  }

  String get effectivePaymentPolicy {
    if (selectedServices.isEmpty) {
      return selectedService?.paymentPolicy ?? 'pay_at_venue';
    }
    String strictest = 'pay_at_venue';
    for (final srv in selectedServices) {
      if (_policyRank(srv.paymentPolicy) > _policyRank(strictest)) {
        strictest = srv.paymentPolicy;
      }
    }
    return strictest;
  }

  double get dueTodayAmount {
    if (selectedServices.isEmpty && selectedService == null) return 0.0;
    final total = calculateTotalPrice();
    if (total <= 0) return 0.0;
    if (selectedServices.length <= 1 && selectedService != null) {
      return selectedService!.calculateDepositAmount(totalOverride: total);
    }
    final policy = effectivePaymentPolicy;
    if (policy == 'pay_at_venue' || policy == 'free_consultation') return 0.0;
    if (policy == 'full_upfront') return total;

    double maxPct = 0.0;
    double fixedSum = 0.0;
    for (final srv in selectedServices) {
      if (srv.paymentPolicy == 'deposit' ||
          srv.paymentPolicy == 'deposit_required') {
        if (srv.depositType == 'percentage') {
          if (srv.depositAmount > maxPct) maxPct = srv.depositAmount;
        } else {
          fixedSum += srv.depositAmount;
        }
      }
    }
    if (maxPct > 0) {
      return double.parse((total * (maxPct / 100.0)).toStringAsFixed(2));
    }
    return fixedSum > total ? total : double.parse(fixedSum.toStringAsFixed(2));
  }

  double get dueAtVenueAmount {
    final total = calculateTotalPrice();
    final dueToday = dueTodayAmount;
    final balance = total - dueToday;
    return balance > 0 ? double.parse(balance.toStringAsFixed(2)) : 0.0;
  }

  bool get isDepositOnly =>
      effectivePaymentPolicy == 'deposit' ||
      effectivePaymentPolicy == 'deposit_required';
  bool get isPayAtVenue =>
      effectivePaymentPolicy == 'pay_at_venue' ||
      effectivePaymentPolicy == 'free_consultation' ||
      calculateTotalPrice() <= 0;

  /*
  bool canProceed(BookingModelType modelType) {
    switch (currentStep) {
      case 0: // Select Service
        return selectedService != null;
      case 1: // Scheduling Step
        if (modelType == BookingModelType.slotBased) {
          return selectedSlot != null;
        } else if (modelType == BookingModelType.dateRange) {
          return dateRangeStart != null && dateRangeEnd != null && dateRangeEnd!.isAfter(dateRangeStart!);
        } else {
          return true; // daily: selectedDate is always set
        }
      case 2: // Intake notes
        return true;
      default:
        return false;
    }
  }
  */

  /*
  // Gene - Nov, 04, 2026: Updated canProceed to support Step 3 payment review step
  bool canProceed(BookingModelType modelType) {
    switch (currentStep) {
      case 0: // Select Service
        return selectedService != null;
      case 1: // Scheduling Step
        if (modelType == BookingModelType.slotBased) {
          return selectedSlot != null;
        } else if (modelType == BookingModelType.dateRange) {
          return dateRangeStart != null && dateRangeEnd != null && dateRangeEnd!.isAfter(dateRangeStart!);
        } else {
          return true; // daily: selectedDate is always set
        }
      case 2: // Intake notes
        return true;
      case 3: // Payment review
        return true;
      default:
        return false;
    }
  }
  */

  // Gene - Nov, 22, 2026: Enforce date-range min/max nights & required intake fields (including waivers) in canProceed, and support clearStaff/clearError in copyWith
  bool canProceed(BookingModelType modelType, {int minDays = 1, int? maxDays}) {
    switch (currentStep) {
      case 0: // Select Service
        return selectedService != null;
      case 1: // Scheduling Step
        if (modelType == BookingModelType.slotBased) {
          return selectedSlot != null;
        } else if (modelType == BookingModelType.dateRange) {
          if (dateRangeStart == null ||
              dateRangeEnd == null ||
              !dateRangeEnd!.isAfter(dateRangeStart!)) {
            return false;
          }
          final nights = dateRangeEnd!.difference(dateRangeStart!).inDays;
          if (nights < minDays) return false;
          if (maxDays != null && nights > maxDays) return false;
          return true;
        } else {
          return true; // daily: selectedDate is always set
        }
      /*
      case 2: // Intake notes & waivers
        return !hasIntakeBlocker && !hasMissingRequiredIntake;
      */
      // Gene - Dec, 01, 2026: Enforce complete in-coverage Philippine address on Step 2 for home-service bookings
      case 2: // Intake notes, waivers & home-service location
        final intakeOk = !hasIntakeBlocker && !hasMissingRequiredIntake;
        if (fulfillmentType == 'home_service') {
          return intakeOk && serviceAddress.isComplete && !isOutOfCoverage;
        }
        return intakeOk;
      case 3: // Payment review
        return true;
      default:
        return false;
    }
  }

  /*
  BookingWizardState copyWith({
    int? currentStep,
    ServiceItem? selectedService,
    BusinessStaff? selectedStaff,
    DateTime? selectedDate,
    TimeSlot? selectedSlot,
    DateTime? dateRangeStart,
    DateTime? dateRangeEnd,
    String? clientNotes,
    bool? isSubmitting,
    Booking? completedBooking,
    bool clearSlot = false,
  }) {
    return BookingWizardState(
      currentStep: currentStep ?? this.currentStep,
      selectedService: selectedService ?? this.selectedService,
      selectedStaff: selectedStaff ?? this.selectedStaff,
      selectedDate: selectedDate ?? this.selectedDate,
      selectedSlot: clearSlot ? null : (selectedSlot ?? this.selectedSlot),
      dateRangeStart: dateRangeStart ?? this.dateRangeStart,
      dateRangeEnd: dateRangeEnd ?? this.dateRangeEnd,
      clientNotes: clientNotes ?? this.clientNotes,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      completedBooking: completedBooking ?? this.completedBooking,
    );
  }
  */

  /*
  // Gene - Nov 07, 2026: Extended copyWith supporting selectedPaymentMethod, paymentReference, and paymentSender
  BookingWizardState copyWith({
    int? currentStep,
    ServiceItem? selectedService,
    BusinessStaff? selectedStaff,
    DateTime? selectedDate,
    TimeSlot? selectedSlot,
    DateTime? dateRangeStart,
    DateTime? dateRangeEnd,
    String? clientNotes,
    bool? isSubmitting,
    Booking? completedBooking,
    bool clearSlot = false,
    String? selectedPaymentMethod,
    String? paymentReference,
    String? paymentSender,
  }) {
    return BookingWizardState(
      currentStep: currentStep ?? this.currentStep,
      selectedService: selectedService ?? this.selectedService,
      selectedStaff: selectedStaff ?? this.selectedStaff,
      selectedDate: selectedDate ?? this.selectedDate,
      selectedSlot: clearSlot ? null : (selectedSlot ?? this.selectedSlot),
      dateRangeStart: dateRangeStart ?? this.dateRangeStart,
      dateRangeEnd: dateRangeEnd ?? this.dateRangeEnd,
      clientNotes: clientNotes ?? this.clientNotes,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      completedBooking: completedBooking ?? this.completedBooking,
      selectedPaymentMethod: selectedPaymentMethod ?? this.selectedPaymentMethod,
      paymentReference: paymentReference ?? this.paymentReference,
      paymentSender: paymentSender ?? this.paymentSender,
    );
  }
  */

  /*
  // Gene - Nov, 22, 2026: Extended copyWith with clearStaff, clearError, intakeResponses, hasMissingRequiredIntake, and errorMessage
  BookingWizardState copyWith({
    int? currentStep,
    ServiceItem? selectedService,
    BusinessStaff? selectedStaff,
    DateTime? selectedDate,
    TimeSlot? selectedSlot,
    DateTime? dateRangeStart,
    DateTime? dateRangeEnd,
    String? clientNotes,
    bool? isSubmitting,
    Booking? completedBooking,
    bool clearSlot = false,
    bool clearStaff = false,
    bool clearError = false,
    String? selectedPaymentMethod,
    String? paymentReference,
    String? paymentSender,
    bool? hasIntakeBlocker,
    Map<String, dynamic>? intakeResponses,
    bool? hasMissingRequiredIntake,
    String? errorMessage,
  }) {
    return BookingWizardState(
      currentStep: currentStep ?? this.currentStep,
      selectedService: selectedService ?? this.selectedService,
      selectedStaff: clearStaff ? null : (selectedStaff ?? this.selectedStaff),
      selectedDate: selectedDate ?? this.selectedDate,
      selectedSlot: clearSlot ? null : (selectedSlot ?? this.selectedSlot),
      dateRangeStart: dateRangeStart ?? this.dateRangeStart,
      dateRangeEnd: dateRangeEnd ?? this.dateRangeEnd,
      clientNotes: clientNotes ?? this.clientNotes,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      completedBooking: completedBooking ?? this.completedBooking,
      selectedPaymentMethod: selectedPaymentMethod ?? this.selectedPaymentMethod,
      paymentReference: paymentReference ?? this.paymentReference,
      paymentSender: paymentSender ?? this.paymentSender,
      hasIntakeBlocker: hasIntakeBlocker ?? this.hasIntakeBlocker,
      intakeResponses: intakeResponses ?? this.intakeResponses,
      hasMissingRequiredIntake: hasMissingRequiredIntake ?? this.hasMissingRequiredIntake,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
  */

  // Gene - Dec, 01, 2026: Extended copyWith supporting home-service fulfillment, address, distanceKm, travelFee, coverage, and genderFilter
  BookingWizardState copyWith({
    int? currentStep,
    ServiceItem? selectedService,
    BusinessStaff? selectedStaff,
    DateTime? selectedDate,
    TimeSlot? selectedSlot,
    DateTime? dateRangeStart,
    DateTime? dateRangeEnd,
    String? clientNotes,
    bool? isSubmitting,
    Booking? completedBooking,
    bool clearSlot = false,
    bool clearStaff = false,
    bool clearError = false,
    bool clearGenderFilter = false,
    bool clearDistanceKm = false,
    String? selectedPaymentMethod,
    String? paymentReference,
    String? paymentSender,
    bool? hasIntakeBlocker,
    Map<String, dynamic>? intakeResponses,
    bool? hasMissingRequiredIntake,
    String? errorMessage,
    String? fulfillmentType,
    ServiceAddress? serviceAddress,
    double? distanceKm,
    double? travelFee,
    bool? isOutOfCoverage,
    String? genderFilter,
    // Gene - Dec, 25, 2026: copyWith support for multi-service cart, promo code, recurring config, and waitlist claim
    List<ServiceItem>? selectedServices,
    PromoValidationResult? appliedPromo,
    bool clearPromo = false,
    RecurringFrequency? recurringFrequency,
    int? recurringCount,
    String? waitlistEntryId,
    bool clearWaitlistEntryId = false,
  }) {
    final resolvedServices =
        selectedServices ??
        (selectedService != null ? [selectedService] : this.selectedServices);
    return BookingWizardState(
      currentStep: currentStep ?? this.currentStep,
      selectedService:
          selectedService ??
          (resolvedServices.isNotEmpty ? resolvedServices.first : null),
      selectedServices: resolvedServices,
      selectedStaff: clearStaff ? null : (selectedStaff ?? this.selectedStaff),
      selectedDate: selectedDate ?? this.selectedDate,
      selectedSlot: clearSlot ? null : (selectedSlot ?? this.selectedSlot),
      dateRangeStart: dateRangeStart ?? this.dateRangeStart,
      dateRangeEnd: dateRangeEnd ?? this.dateRangeEnd,
      clientNotes: clientNotes ?? this.clientNotes,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      completedBooking: completedBooking ?? this.completedBooking,
      selectedPaymentMethod:
          selectedPaymentMethod ?? this.selectedPaymentMethod,
      paymentReference: paymentReference ?? this.paymentReference,
      paymentSender: paymentSender ?? this.paymentSender,
      hasIntakeBlocker: hasIntakeBlocker ?? this.hasIntakeBlocker,
      intakeResponses: intakeResponses ?? this.intakeResponses,
      hasMissingRequiredIntake:
          hasMissingRequiredIntake ?? this.hasMissingRequiredIntake,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      fulfillmentType: fulfillmentType ?? this.fulfillmentType,
      serviceAddress: serviceAddress ?? this.serviceAddress,
      distanceKm: clearDistanceKm ? null : (distanceKm ?? this.distanceKm),
      travelFee: travelFee ?? this.travelFee,
      isOutOfCoverage: isOutOfCoverage ?? this.isOutOfCoverage,
      genderFilter: clearGenderFilter
          ? null
          : (genderFilter ?? this.genderFilter),
      appliedPromo: clearPromo ? null : (appliedPromo ?? this.appliedPromo),
      recurringFrequency: recurringFrequency ?? this.recurringFrequency,
      recurringCount: recurringCount ?? this.recurringCount,
      waitlistEntryId: clearWaitlistEntryId
          ? null
          : (waitlistEntryId ?? this.waitlistEntryId),
    );
  }
}

class BookingWizardNotifier extends StateNotifier<BookingWizardState> {
  final Ref ref;
  final Business business;

  static String _initialPaymentMethod(Business business) {
    final cfg = business.paymentMethodsConfig;
    // Gene - Dec, 30, 2026: pre-select GCash first when running in PHP mode with GCash enabled
    final preferPhWallets =
        PlatformConfig.activeDisplayCurrency == 'PHP' ||
        business.currency.toUpperCase() == 'PHP';
    if (preferPhWallets && cfg['gcash_enabled'] == true) return 'gcash';
    if (preferPhWallets && cfg['maya_enabled'] == true) return 'maya';
    if (cfg['stripe_enabled'] != false) return 'stripe_card';
    if (cfg['gcash_enabled'] == true) return 'gcash';
    if (cfg['maya_enabled'] == true) return 'maya';
    if (cfg['bank_enabled'] == true) return 'bank_transfer';
    return 'stripe_card';
  }

  static String _initialFulfillmentType(Business business) =>
      business.isHomeService ? 'home_service' : 'in_venue';

  static double _initialTravelFee(Business business) => business.isHomeService
      ? HomeServiceGeoHelper.calculateTravelFee(
          distanceKm: null,
          serviceAreaConfig: business.serviceArea,
        )
      : 0.0;

  /*
  BookingWizardNotifier(this.ref, this.business)
      : super(
          BookingWizardState(
            selectedPaymentMethod: _initialPaymentMethod(business),
          ),
        );
  */
  // Gene - Dec, 19, 2026: pick the next open weekday so slot-based clinics don't land on a closed day
  static DateTime findNextOpenDate(Business business, {DateTime? from}) {
    final base = from ?? DateTime.now();
    final start = DateTime(
      base.year,
      base.month,
      base.day,
    ).add(const Duration(days: 1));
    final hours = business.workingHours;
    if (business.bookingModel != BookingModelType.slotBased ||
        hours == null ||
        hours.isEmpty) {
      return start;
    }
    const weekdayKeys = [
      'monday',
      'tuesday',
      'wednesday',
      'thursday',
      'friday',
      'saturday',
      'sunday',
    ];
    for (int i = 0; i < 7; i++) {
      final candidate = start.add(Duration(days: i));
      final key = weekdayKeys[candidate.weekday - 1];
      final cfg = hours[key];
      if (cfg is Map && cfg['is_open'] == true) {
        return candidate;
      }
    }
    return start;
  }

  /*
  // Gene - Dec, 01, 2026: Initialize home-service fulfillmentType and baseline mobilization fee from business config
  BookingWizardNotifier(this.ref, this.business)
    : super(
        BookingWizardState(
          selectedPaymentMethod: _initialPaymentMethod(business),
          fulfillmentType: _initialFulfillmentType(business),
          travelFee: _initialTravelFee(business),
        ),
      );
  */
  // Gene - Dec, 19, 2026: default selectedDate to the next open business day
  BookingWizardNotifier(this.ref, this.business)
    : super(
        BookingWizardState(
          selectedDate: findNextOpenDate(business),
          selectedPaymentMethod: _initialPaymentMethod(business),
          fulfillmentType: _initialFulfillmentType(business),
          travelFee: _initialTravelFee(business),
        ),
      );

  void selectService(ServiceItem service) {
    state = state.copyWith(
      selectedService: service,
      selectedServices: [service],
      clearPromo: true,
      clearError: true,
    );
  }

  // Gene - Dec, 25, 2026: multi-service cart toggle, promo validation, recurring config, and waitlist claim prefill
  void toggleService(ServiceItem service) {
    final current = List<ServiceItem>.from(state.selectedServices);
    final idx = current.indexWhere((s) => s.id == service.id);
    if (idx != -1) {
      current.removeAt(idx);
    } else {
      current.add(service);
    }
    state = state.copyWith(
      selectedServices: current,
      clearSlot: true,
      clearPromo: true,
      clearError: true,
    );
  }

  void setRecurringFrequency(RecurringFrequency frequency) {
    state = state.copyWith(
      recurringFrequency: frequency,
      recurringCount: frequency == RecurringFrequency.none
          ? 4
          : state.recurringCount.clamp(2, 12),
      clearError: true,
    );
  }

  void setRecurringCount(int count) {
    state = state.copyWith(
      recurringCount: count.clamp(2, 12),
      clearError: true,
    );
  }

  Future<PromoValidationResult> applyPromoCode(String rawCode) async {
    final user = ref.read(authProvider).user;
    final res = await ref
        .read(promoCodesProvider.notifier)
        .validatePromoCode(
          businessId: business.id,
          code: rawCode,
          subtotal: state.serviceSubtotalAmount,
          serviceIds: state.selectedServices.map((s) => s.id).toList(),
          clientId: user?.id,
        );
    if (res.valid) {
      state = state.copyWith(appliedPromo: res, clearError: true);
    }
    return res;
  }

  void clearPromo() {
    state = state.copyWith(clearPromo: true, clearError: true);
  }

  void prefillFromWaitlistOffer({
    required WaitlistEntry offer,
    required ServiceItem service,
    BusinessStaff? staff,
  }) {
    final slot =
        (offer.offeredSlotStart != null && offer.offeredSlotEnd != null)
        ? TimeSlot(
            startTime: offer.offeredSlotStart!,
            endTime: offer.offeredSlotEnd!,
            isAvailable: true,
          )
        : null;
    state = state.copyWith(
      selectedService: service,
      selectedServices: [service],
      selectedStaff: staff,
      clearStaff: staff == null,
      selectedDate: offer.offeredSlotStart ?? offer.preferredDate,
      selectedSlot: slot,
      waitlistEntryId: offer.id,
      currentStep: slot != null ? 2 : 1,
      clearError: true,
    );
  }

  // Gene - Dec, 25, 2026: preload services, practitioner, and fulfillment mode from a past booking and jump to Schedule step
  void prefillFromPastBooking(BookAgainResolution resolution) {
    final services = resolution.matchedServices;
    final primaryService = services.isNotEmpty ? services.first : null;
    final useHome =
        resolution.fulfillmentType == 'home_service' &&
        business.supportsHomeService;

    state = state.copyWith(
      selectedService: primaryService,
      selectedServices: services,
      selectedStaff: resolution.matchedStaff,
      clearStaff: resolution.matchedStaff == null,
      fulfillmentType: useHome ? 'home_service' : 'in_venue',
      serviceAddress: useHome ? resolution.serviceAddress : null,
      clearSlot: true,
      currentStep: resolution.targetStep,
      errorMessage: resolution.notice,
      clearError: resolution.notice == null,
    );
  }

  void selectStaff(BusinessStaff? staff) {
    state = state.copyWith(
      selectedStaff: staff,
      clearStaff: staff == null,
      clearSlot: true,
      clearError: true,
    );
  }

  void selectDate(DateTime date) {
    state = state.copyWith(
      selectedDate: date,
      clearSlot: true,
      clearError: true,
    );
  }

  void selectSlot(TimeSlot slot) {
    state = state.copyWith(selectedSlot: slot, clearError: true);
  }

  void selectDateRange(DateTime start, DateTime end) {
    state = state.copyWith(
      dateRangeStart: start,
      dateRangeEnd: end,
      clearError: true,
    );
  }

  void updateNotes(String notes) {
    state = state.copyWith(clientNotes: notes);
  }

  // Gene - December, 2, 2026: Optional hasMissingRequired + dedicated updateIntakeValidation to eliminate stale-closure overwrites (#20)
  void updateIntakeResponses(
    Map<String, dynamic> responses, {
    bool? hasMissingRequired,
  }) {
    state = state.copyWith(
      intakeResponses: Map<String, dynamic>.unmodifiable(responses),
      hasMissingRequiredIntake:
          hasMissingRequired ?? state.hasMissingRequiredIntake,
    );
  }

  void updateIntakeValidation(bool hasMissingRequired) {
    state = state.copyWith(hasMissingRequiredIntake: hasMissingRequired);
  }

  // Gene - Nov 07, 2026: Added state updaters for hybrid payment method, reference number, and sender account
  void selectPaymentMethod(String method) {
    state = state.copyWith(selectedPaymentMethod: method, clearError: true);
  }

  void updatePaymentReference(String reference) {
    state = state.copyWith(paymentReference: reference, clearError: true);
  }

  void updatePaymentSender(String sender) {
    state = state.copyWith(paymentSender: sender, clearError: true);
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }

  // Gene - Nov, 7, 2026: Added setIntakeBlocker, goToStep, and reset helpers for wizard lifecycle and step navigation
  void setIntakeBlocker(bool value) {
    if (state.hasIntakeBlocker != value) {
      state = state.copyWith(hasIntakeBlocker: value);
    }
  }

  bool get canProceedToNextStep => state.canProceed(
    business.bookingModel,
    minDays: business.minDays,
    maxDays: business.maxDays,
  );

  void goToStep(int step) {
    if (step >= 0 && step < state.currentStep) {
      state = state.copyWith(currentStep: step, clearError: true);
    }
  }

  /*
  void reset() {
    state = BookingWizardState(
      selectedPaymentMethod: _initialPaymentMethod(business),
    );
  }
  */
  // Gene - Dec, 01, 2026: Added fulfillmentType, serviceAddress geo-calculation, genderFilter updaters, and preserved home-service defaults on reset
  void setFulfillmentType(String type) {
    final normalized = type == 'home_service' ? 'home_service' : 'in_venue';
    if (normalized == 'in_venue') {
      state = state.copyWith(
        fulfillmentType: 'in_venue',
        travelFee: 0.0,
        isOutOfCoverage: false,
        clearDistanceKm: true,
        clearError: true,
      );
      return;
    }
    state = state.copyWith(fulfillmentType: 'home_service', clearError: true);
    updateServiceAddress(state.serviceAddress);
  }

  void updateServiceAddress(ServiceAddress address) {
    double? distKm;
    if (address.latitude != null &&
        address.longitude != null &&
        business.latitude != null &&
        business.longitude != null) {
      distKm = HomeServiceGeoHelper.distanceKm(
        business.latitude!,
        business.longitude!,
        address.latitude!,
        address.longitude!,
      );
    }
    final inCoverage = HomeServiceGeoHelper.isWithinCoverage(
      distanceKm: distKm,
      city: address.city,
      serviceAreaConfig: business.serviceArea,
    );
    final fee = state.fulfillmentType == 'home_service'
        ? HomeServiceGeoHelper.calculateTravelFee(
            distanceKm: distKm,
            serviceAreaConfig: business.serviceArea,
          )
        : 0.0;
    state = state.copyWith(
      serviceAddress: address,
      distanceKm: distKm,
      clearDistanceKm: distKm == null,
      travelFee: fee,
      isOutOfCoverage: !inCoverage,
      clearError: true,
    );
  }

  void setGenderFilter(String? gender) {
    final normalized = (gender == null || gender.isEmpty) ? null : gender;
    final staffMismatch =
        normalized != null &&
        state.selectedStaff != null &&
        (state.selectedStaff!.gender?.toLowerCase() ?? '') !=
            normalized.toLowerCase();
    state = state.copyWith(
      genderFilter: normalized,
      clearGenderFilter: normalized == null,
      clearStaff: staffMismatch,
      clearSlot: staffMismatch,
      clearError: true,
    );
  }

  /*
  void reset() {
    state = BookingWizardState(
      selectedPaymentMethod: _initialPaymentMethod(business),
      fulfillmentType: _initialFulfillmentType(business),
      travelFee: _initialTravelFee(business),
    );
  }
  */
  // Gene - Dec, 19, 2026: keep next-open-day default when resetting the wizard
  void reset() {
    state = BookingWizardState(
      selectedDate: findNextOpenDate(business),
      selectedPaymentMethod: _initialPaymentMethod(business),
      fulfillmentType: _initialFulfillmentType(business),
      travelFee: _initialTravelFee(business),
    );
  }

  void nextStep() {
    if (canProceedToNextStep) {
      state = state.copyWith(
        currentStep: state.currentStep + 1,
        clearError: true,
      );
    }
  }

  void prevStep() {
    if (state.currentStep > 0) {
      state = state.copyWith(
        currentStep: state.currentStep - 1,
        clearError: true,
      );
    }
  }

  /*
  Future<bool> confirmBooking() async {
    state = state.copyWith(isSubmitting: true);
    try {
      final user = ref.read(authProvider).user;
      final clientId = user?.id ?? 'guest-client-${const Uuid().v4()}';
      final clientName = user?.fullName ?? 'Patient';

      final booking = Booking(
        id: const Uuid().v4(),
        businessId: business.id,
        clientId: clientId,
        serviceId: state.selectedService?.id,
        staffId: state.selectedStaff?.id,
        bookingModel: business.bookingModel.toDbString(),
        startTime: state.selectedSlot?.startTime,
        endTime: state.selectedSlot?.endTime,
        dateFrom: business.bookingModel == BookingModelType.slotBased
            ? null
            : (state.dateRangeStart ?? state.selectedDate),
        dateTo: business.bookingModel == BookingModelType.dateRange
            ? state.dateRangeEnd
            : null,
        status: business.requiresApproval ? 'pending' : 'confirmed',
        totalPrice: state.calculateTotalPrice(),
        clientNotes: state.clientNotes,
        createdAt: DateTime.now(),
        businessName: business.name,
        serviceName: state.selectedService?.name,
        staffName: state.selectedStaff?.name,
        clientName: clientName,
      );

      await ref.read(bookingsProvider.notifier).createBooking(booking);
      state = state.copyWith(isSubmitting: false, completedBooking: booking, currentStep: 3);
      return true;
    } catch (_) {
      state = state.copyWith(isSubmitting: false);
      return false;
    }
  }
  */

  // Gene - Nov, 22, 2026: Live auth guard, valid 'unpaid' paymentStatus, intakeResponses JSONB, dynamic currency & clientLabel, and actionable error messages
  Future<bool> confirmBooking() async {
    // Gene - Dec, 25, 2026: block duplicate submissions from rapid double-taps
    if (state.isSubmitting) return false;
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final user = ref.read(authProvider).user;
      final isLiveOrRelease =
          SupabaseService.client != null || !SupabaseConfig.isDemoModeEnabled;
      if (isLiveOrRelease && user == null) {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: 'Please sign in to complete your booking.',
        );
        return false;
      }

      final clientId = user?.id ?? 'guest-client-${const Uuid().v4()}';
      final clientName = user?.fullName ?? business.clientLabel;

      final booking = Booking(
        id: const Uuid().v4(),
        businessId: business.id,
        clientId: clientId,
        serviceId: state.selectedService?.id,
        staffId: state.selectedStaff?.id,
        bookingModel: business.bookingModel.toDbString(),
        startTime: state.selectedSlot?.startTime,
        endTime: state.selectedSlot?.endTime,
        dateFrom: business.bookingModel == BookingModelType.slotBased
            ? null
            : (state.dateRangeStart ?? state.selectedDate),
        dateTo: business.bookingModel == BookingModelType.dateRange
            ? state.dateRangeEnd
            : null,
        status: business.requiresApproval ? 'pending' : 'confirmed',
        totalPrice: state.calculateTotalPrice(),
        clientNotes: state.clientNotes,
        createdAt: DateTime.now(),
        businessName: business.name,
        serviceName: state.selectedService?.name,
        staffName: state.selectedStaff?.name,
        clientName: clientName,
        intakeResponses: state.intakeResponses,
        // currency: business.currency,
        // Gene - Dec, 30, 2026: record active PHP/USD display currency on new booking
        currency: PlatformConfig.resolveCurrencyCode(business.currency),
        // Gene - Dec, 01, 2026: Attach home-service fulfillment, structured PH address, travel fee, and doorstep Arrival PIN
        fulfillmentType: state.fulfillmentType,
        serviceAddress: state.fulfillmentType == 'home_service'
            ? state.serviceAddress.toJson()
            : const {},
        travelFee: state.fulfillmentType == 'home_service'
            ? state.travelFee
            : 0.0,
        arrivalPin: state.fulfillmentType == 'home_service'
            ? Booking.generateArrivalPin()
            : null,
      );

      // Gene - December, 2, 2026: Pass preserveDirectStatus: isPayAtVenue so pay_at_venue + requires_approval stays 'pending' (#19)
      final created = await ref
          .read(bookingsProvider.notifier)
          .createBooking(booking, preserveDirectStatus: true);
      state = state.copyWith(
        isSubmitting: false,
        completedBooking: created,
        currentStep: 4,
        clearError: true,
      );
      return true;
    } catch (e) {
      /*
      // Gene - Nov, 22, 2026: Raw error string leaked status codes & exception class names during booking confirmation
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
      */
      // Gene - Nov, 22, 2026: Format booking error into user-friendly message without status codes
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: AppErrorFormatter.format(
          e,
          context: AppErrorContext.booking,
        ),
      );
      return false;
    }
  }

  Future<bool> proceedToPaymentAndConfirm(PaymentService paymentService) async {
    // Gene - Dec, 25, 2026: block duplicate submissions from rapid double-taps
    if (state.isSubmitting) return false;
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final user = ref.read(authProvider).user;
      final isLiveOrRelease =
          SupabaseService.client != null || !SupabaseConfig.isDemoModeEnabled;
      if (isLiveOrRelease && user == null) {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: 'Please sign in to complete your booking.',
        );
        return false;
      }

      final clientId = user?.id ?? 'guest-client-${const Uuid().v4()}';
      final clientName = user?.fullName ?? business.clientLabel;

      final bookingId = const Uuid().v4();
      final total = state.calculateTotalPrice();
      final deposit = state.dueTodayAmount;
      final isFreeViaPromo = total <= 0 && state.discountAmount > 0;
      final isPayAtVenue = state.isPayAtVenue || deposit == 0.0;

      final method = state.selectedPaymentMethod;
      final refNum = state.paymentReference.trim().isNotEmpty
          ? state.paymentReference.trim()
          : null;
      final sender = state.paymentSender.trim().isNotEmpty
          ? state.paymentSender.trim()
          : null;

      if (!isPayAtVenue &&
          method != 'stripe_card' &&
          !SupabaseConfig.isDemoModeEnabled &&
          refNum == null) {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage:
              'Please enter the transaction reference number to proceed.',
        );
        return false;
      }

      // Gene - Dec, 25, 2026: build bundled booking_items, recurring series linkage, and promo metadata
      final bookingItems = <BookingItem>[
        for (int i = 0; i < state.selectedServices.length; i++)
          BookingItem.fromService(
            id: const Uuid().v4(),
            bookingId: bookingId,
            service: state.selectedServices[i],
            sortOrder: i,
          ),
      ];

      String? seriesId;
      List<RecurringOccurrencePreview> openFollowUps = const [];
      if (state.isRecurring && state.selectedSlot != null) {
        final previews = RecurringScheduleHelper.previewOccurrences(
          business: business,
          firstStart: state.selectedSlot!.startTime,
          durationMinutes: state.totalDurationMinutes,
          frequency: state.recurringFrequency,
          occurrenceCount: state.recurringCount,
          existingBookings: ref
              .read(bookingsProvider)
              .where((b) => b.businessId == business.id)
              .toList(),
          filterStaffId: state.selectedStaff?.id,
          staffMember: state.selectedStaff,
          blockouts: ref.read(businessBlockoutsProvider(business.id)),
        );
        openFollowUps = previews.skip(1).where((p) => p.isAvailable).toList();
        if (openFollowUps.isNotEmpty) {
          seriesId = const Uuid().v4();
          await ref
              .read(bookingsProvider.notifier)
              .createRecurringSeriesRecord(
                seriesId: seriesId,
                businessId: business.id,
                clientId: clientId,
                frequency: state.recurringFrequency,
                occurrenceCount: openFollowUps.length + 1,
              );
        }
      }

      final seriesTotal = seriesId != null ? openFollowUps.length + 1 : null;
      final seriesFreqDb = seriesId != null
          ? state.recurringFrequency.dbValue
          : null;

      final booking = Booking(
        id: bookingId,
        businessId: business.id,
        clientId: clientId,
        serviceId: state.selectedService?.id,
        staffId: state.selectedStaff?.id,
        bookingModel: business.bookingModel.toDbString(),
        startTime: state.selectedSlot?.startTime,
        endTime: state.selectedSlot?.endTime,
        dateFrom: business.bookingModel == BookingModelType.slotBased
            ? null
            : (state.dateRangeStart ?? state.selectedDate),
        dateTo: business.bookingModel == BookingModelType.dateRange
            ? state.dateRangeEnd
            : null,
        status: isPayAtVenue
            ? (business.requiresApproval ? 'pending' : 'confirmed')
            : 'awaiting_payment',
        totalPrice: total,
        clientNotes: state.clientNotes,
        createdAt: DateTime.now(),
        businessName: business.name,
        serviceName: state.selectedService?.name,
        staffName: state.selectedStaff?.name,
        clientName: clientName,
        paymentStatus: isFreeViaPromo ? 'paid_in_full' : 'unpaid',
        amountPaid: 0.0,
        amountDue: isFreeViaPromo ? 0.0 : total,
        intakeResponses: state.intakeResponses,
        // currency: business.currency,
        // Gene - Dec, 30, 2026: record active PHP/USD display currency on new booking
        currency: PlatformConfig.resolveCurrencyCode(business.currency),
        // Gene - Dec, 01, 2026: Attach home-service fulfillment, structured PH address, travel fee, and doorstep Arrival PIN
        fulfillmentType: state.fulfillmentType,
        serviceAddress: state.fulfillmentType == 'home_service'
            ? state.serviceAddress.toJson()
            : const {},
        travelFee: state.fulfillmentType == 'home_service'
            ? state.travelFee
            : 0.0,
        arrivalPin: state.fulfillmentType == 'home_service'
            ? Booking.generateArrivalPin()
            : null,
        items: bookingItems,
        subtotalAmount: state.subtotalAmount,
        discountAmount: state.discountAmount,
        promoCodeId: state.appliedPromo?.promoCodeId,
        promoCodeSnapshot: state.appliedPromo?.code,
        seriesId: seriesId,
        seriesIndex: seriesId != null ? 1 : null,
        seriesTotalCount: seriesTotal,
        seriesFrequency: seriesFreqDb,
      );

      // Gene - December, 2, 2026: Pass preserveDirectStatus: isPayAtVenue so pay_at_venue + requires_approval stays 'pending' (#19)
      final created = await ref
          .read(bookingsProvider.notifier)
          .createBooking(booking, preserveDirectStatus: isPayAtVenue);

      // Record promo redemption atomically when a voucher was applied
      if (state.appliedPromo != null &&
          state.appliedPromo!.valid &&
          state.appliedPromo!.code != null) {
        await ref
            .read(promoCodesProvider.notifier)
            .redeemPromoCode(
              businessId: business.id,
              bookingId: created.id,
              clientId: clientId,
              code: state.appliedPromo!.code!,
              subtotal: state.serviceSubtotalAmount,
              serviceIds: state.selectedServices.map((s) => s.id).toList(),
            );
      }

      // Create follow-up recurring visits (payable at venue per visit)
      if (seriesId != null && openFollowUps.isNotEmpty) {
        for (int idx = 0; idx < openFollowUps.length; idx++) {
          final occ = openFollowUps[idx];
          final childId = const Uuid().v4();
          final childItems = <BookingItem>[
            for (int i = 0; i < state.selectedServices.length; i++)
              BookingItem.fromService(
                id: const Uuid().v4(),
                bookingId: childId,
                service: state.selectedServices[i],
                sortOrder: i,
              ),
          ];
          await ref
              .read(bookingsProvider.notifier)
              .createBooking(
                Booking(
                  id: childId,
                  businessId: business.id,
                  clientId: clientId,
                  serviceId: state.selectedService?.id,
                  staffId: state.selectedStaff?.id,
                  bookingModel: business.bookingModel.toDbString(),
                  startTime: occ.startTime,
                  endTime: occ.endTime,
                  status: business.requiresApproval ? 'pending' : 'confirmed',
                  totalPrice: state.subtotalAmount,
                  subtotalAmount: state.subtotalAmount,
                  amountDue: state.subtotalAmount,
                  paymentStatus: 'unpaid',
                  clientNotes: state.clientNotes,
                  createdAt: DateTime.now(),
                  businessName: business.name,
                  serviceName: state.selectedService?.name,
                  staffName: state.selectedStaff?.name,
                  clientName: clientName,
                  // currency: business.currency,
                  // Gene - Dec, 30, 2026: record active PHP/USD display currency on recurring child booking
                  currency: PlatformConfig.resolveCurrencyCode(
                    business.currency,
                  ),
                  fulfillmentType: state.fulfillmentType,
                  serviceAddress: state.fulfillmentType == 'home_service'
                      ? state.serviceAddress.toJson()
                      : const {},
                  travelFee: state.fulfillmentType == 'home_service'
                      ? state.travelFee
                      : 0.0,
                  items: childItems,
                  seriesId: seriesId,
                  seriesIndex: idx + 2,
                  seriesTotalCount: seriesTotal,
                  seriesFrequency: seriesFreqDb,
                ),
                preserveDirectStatus: true,
              );
        }
      }

      // Mark claimed waitlist offer once booking is created
      if (state.waitlistEntryId != null && state.waitlistEntryId!.isNotEmpty) {
        try {
          await ref
              .read(waitlistProvider.notifier)
              .claimOffer(state.waitlistEntryId!, bookingId: created.id);
        } catch (_) {}
      }

      if (isPayAtVenue) {
        state = state.copyWith(
          isSubmitting: false,
          completedBooking: created,
          currentStep: 4,
          clearError: true,
        );
        return true;
      }

      final webOrigin = kIsWeb ? Uri.base.origin : '';
      /*
      final effectiveReturnUrl = kIsWeb && webOrigin.startsWith('http')
          ? '$webOrigin/my-bookings?booking_id=$bookingId&status=success'
          : 'bookit://booking-success?id=$bookingId';
      final effectiveCancelUrl = kIsWeb && webOrigin.startsWith('http')
          ? '$webOrigin/book/${business.id}?cancelled=true'
          : 'bookit://booking-cancel?id=$bookingId';
      */
      // Gene - Dec, 3, 2026: use HTTPS app base URL on iOS/Android so Stripe Checkout and Edge redirect validation accept mobile checkouts
      final baseOrigin = (kIsWeb && webOrigin.startsWith('http'))
          ? webOrigin
          : SupabaseConfig.normalizedAppBaseUrl;
      final effectiveReturnUrl =
          '$baseOrigin/my-bookings?booking_id=$bookingId&status=success';
      final effectiveCancelUrl =
          '$baseOrigin/book/${business.id}?cancelled=true';

      bool completedInline = false;
      await paymentService.initiateCheckout(
        bookingId: bookingId,
        returnUrl: effectiveReturnUrl,
        cancelUrl: effectiveCancelUrl,
        paymentMethod: method,
        referenceNumber: refNum,
        senderAccount: sender,
        onSuccess: (isMock) {
          completedInline = true;
          final updatedList = ref.read(bookingsProvider);
          /*
          final updated = updatedList.firstWhere(
            (b) => b.id == bookingId,
            orElse: () => created.copyWith(
              status: business.requiresApproval ? 'pending' : 'confirmed',
              paymentStatus: deposit < total ? 'deposit_paid' : 'paid_in_full',
              amountPaid: deposit,
              amountDue: total - deposit,
              paymentMethod: method,
              paymentReference: refNum,
              paymentSender: sender,
            ),
          );
          */
          // Gene - Dec, 01, 2026: Respect manual payment verification status in confirmation fallback
          final needsManualVerify =
              business.requiresManualPaymentVerification &&
              method != 'stripe_card' &&
              deposit > 0;
          final updated = updatedList.firstWhere(
            (b) => b.id == bookingId,
            orElse: () => created.copyWith(
              status: needsManualVerify
                  ? 'pending'
                  : (business.requiresApproval ? 'pending' : 'confirmed'),
              paymentStatus: needsManualVerify
                  ? 'pending_verification'
                  : (deposit < total ? 'deposit_paid' : 'paid_in_full'),
              amountPaid: needsManualVerify ? 0.0 : deposit,
              amountDue: needsManualVerify ? total : total - deposit,
              paymentMethod: method,
              paymentReference: refNum,
              paymentSender: sender,
            ),
          );
          state = state.copyWith(
            isSubmitting: false,
            completedBooking: updated,
            currentStep: 4,
            clearError: true,
          );
        },
      );
      // Gene - December, 2, 2026: Always clear isSubmitting when live Stripe Checkout launches externally so wizard never freezes (#10)
      if (!completedInline) {
        state = state.copyWith(isSubmitting: false, clearError: true);
      }
      return true;
    } catch (e) {
      /*
      // Gene - Nov, 22, 2026: Raw error string leaked status codes & exception class names during payment checkout
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
      */
      // Gene - Nov, 22, 2026: Format payment checkout error into user-friendly message without status codes
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: AppErrorFormatter.format(
          e,
          context: AppErrorContext.payment,
        ),
      );
      return false;
    }
  }
}

final bookingWizardProvider =
    StateNotifierProvider.family<
      BookingWizardNotifier,
      BookingWizardState,
      Business
    >((ref, business) {
      return BookingWizardNotifier(ref, business);
    });
