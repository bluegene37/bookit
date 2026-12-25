// Gene - Dec, 25, 2026: resolves a past booking into active services, practitioner, and fulfillment prefill for 1-tap Book Again
import '../../../models/booking.dart';
import '../../../models/business_staff.dart';
import '../../../models/service_address.dart';
import '../../../models/service_item.dart';

class BookAgainResolution {
  final Booking pastBooking;
  final List<ServiceItem> matchedServices;
  final BusinessStaff? matchedStaff;
  final String fulfillmentType;
  final ServiceAddress? serviceAddress;
  final int targetStep;
  final String? notice;

  const BookAgainResolution({
    required this.pastBooking,
    required this.matchedServices,
    this.matchedStaff,
    required this.fulfillmentType,
    this.serviceAddress,
    required this.targetStep,
    this.notice,
  });
}

class BookAgainHelper {
  BookAgainHelper._();

  static BookAgainResolution resolve({
    required Booking pastBooking,
    required List<ServiceItem> activeServices,
    required List<BusinessStaff> activeStaff,
  }) {
    final availableServices = activeServices.where((s) => s.isActive).toList();
    final availableStaff = activeStaff.where((s) => s.isActive).toList();

    final requestedIds = <String>[
      if (pastBooking.items.isNotEmpty)
        ...pastBooking.items.map((item) => item.serviceId)
      else if (pastBooking.serviceId != null &&
          pastBooking.serviceId!.isNotEmpty)
        pastBooking.serviceId!,
    ];

    final matched = <ServiceItem>[];
    for (final id in requestedIds) {
      final hit = availableServices.where((s) => s.id == id).firstOrNull;
      if (hit != null && !matched.any((m) => m.id == hit.id)) {
        matched.add(hit);
      }
    }

    // Fallback: match by service name if IDs changed across seed refreshes
    if (matched.isEmpty &&
        pastBooking.serviceName != null &&
        pastBooking.serviceName!.trim().isNotEmpty) {
      final lower = pastBooking.serviceName!.trim().toLowerCase();
      final byName = availableServices
          .where((s) => s.name.trim().toLowerCase() == lower)
          .firstOrNull;
      if (byName != null) {
        matched.add(byName);
      }
    }

    final matchedStaff = pastBooking.staffId != null
        ? availableStaff.where((s) => s.id == pastBooking.staffId).firstOrNull
        : null;

    final savedAddress = pastBooking.isHomeService
        ? pastBooking.parsedServiceAddress
        : null;

    if (matched.isEmpty) {
      return BookAgainResolution(
        pastBooking: pastBooking,
        matchedServices: const [],
        matchedStaff: matchedStaff,
        fulfillmentType: pastBooking.fulfillmentType,
        serviceAddress: savedAddress,
        targetStep: 0,
        notice: 'Your previous service is no longer active. Please pick a current service below.',
      );
    }

    final partialNotice =
        (requestedIds.length > matched.length && requestedIds.isNotEmpty)
        ? 'Some previous services are unavailable. Available items were pre-selected.'
        : null;

    return BookAgainResolution(
      pastBooking: pastBooking,
      matchedServices: matched,
      matchedStaff: matchedStaff,
      fulfillmentType: pastBooking.fulfillmentType,
      serviceAddress: savedAddress,
      targetStep: 1,
      notice: partialNotice,
    );
  }
}
