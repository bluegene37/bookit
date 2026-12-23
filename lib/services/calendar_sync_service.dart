// Gene - Nov, 05, 2026: Universal Calendar Sync Service generating RFC 5545 .ics files and Google/Outlook web deep links
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/booking.dart';
import '../models/business.dart';
import '../models/service_item.dart';
import '../models/business_staff.dart';
// Gene - Dec, 23, 2026: use configured public app base URL for calendar links
import '../core/constants/supabase_config.dart';
// Gene - Dec, 19, 2026: use blob download helper on web so browsers allow .ics files
import '../core/utils/web_file_download.dart';

class CalendarSyncService {
  CalendarSyncService._();

  /// Formats DateTime into RFC 5545 UTC compact format: YYYYMMDDTHHmmssZ
  static String formatIsoUtcCompact(DateTime dt) {
    final utc = dt.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    final h = utc.hour.toString().padLeft(2, '0');
    final min = utc.minute.toString().padLeft(2, '0');
    final s = utc.second.toString().padLeft(2, '0');
    return '$y$m${d}T$h$min${s}Z';
  }

  /// Formats Date into RFC 5545 DATE-only format: YYYYMMDD
  static String formatDateCompact(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  /*
  // Gene - December, 2, 2026: Sanitize newlines/carriage returns for RFC 5545 single-line ICS property safety
  static String _sanitizeIcsText(String value) {
    return value
        .replaceAll('\r\n', '\\n')
        .replaceAll('\n', '\\n')
        .replaceAll('\r', '');
  }
  */
  // Gene - Dec, 23, 2026: escape backslash, semicolon, comma, and newlines per RFC 5545 section 3.3.11
  static String _sanitizeIcsText(String value) {
    return value
        .replaceAll(r'\', r'\\')
        .replaceAll(';', r'\;')
        .replaceAll(',', r'\,')
        .replaceAll('\r\n', r'\n')
        .replaceAll('\n', r'\n')
        .replaceAll('\r', '');
  }

  // Gene - Dec, 3, 2026: resolve client home-service address first, then business address without printing ', null'
  static String _resolveBookingLocation(Booking booking, Business? business) {
    if (booking.isHomeService) {
      final homeSummary = booking.parsedServiceAddress.singleLineSummary;
      if (homeSummary.isNotEmpty) {
        return homeSummary;
      }
    }
    if (business?.address != null && business!.address!.trim().isNotEmpty) {
      final cityPart =
          (business.city != null && business.city!.trim().isNotEmpty)
          ? ', ${business.city!.trim()}'
          : '';
      return '${business.address!.trim()}$cityPart';
    }
    return 'Confirmed Location';
  }

  /// Generates a standard RFC 5545 iCalendar (.ics) string with alarm reminders
  static String generateIcsContent({
    required Booking booking,
    Business? business,
    ServiceItem? service,
    BusinessStaff? staff,
    String? publicBaseUrl,
  }) {
    final businessName = _sanitizeIcsText(
      business?.name ?? booking.businessName ?? 'BookIt Business',
    );
    final serviceName = _sanitizeIcsText(
      service?.name ?? booking.serviceName ?? 'Appointment',
    );
    final staffName = _sanitizeIcsText(
      staff?.name ?? booking.staffName ?? 'Specialist',
    );
    /*
    final address = _sanitizeIcsText(
      business?.address != null
          ? '${business!.address}${business.city != null && business.city!.isNotEmpty ? ', ${business.city}' : ''}'
          : 'Confirmed Location',
    );
    */
    final address = _sanitizeIcsText(
      _resolveBookingLocation(booking, business),
    );
    /*
    final baseUrl = (publicBaseUrl != null && publicBaseUrl.trim().isNotEmpty)
        ? publicBaseUrl.trim().replaceAll(RegExp(r'/+$'), '')
        : 'https://bookit.app';
    final uidHost = Uri.tryParse(baseUrl)?.host.isNotEmpty == true
        ? Uri.parse(baseUrl).host
        : 'bookit.app';
    */
    // Gene - Dec, 19, 2026: point default calendar links at bookit.genexis.dev
    // Gene - Dec, 23, 2026: default calendar links to SupabaseConfig.normalizedAppBaseUrl
    final baseUrl = (publicBaseUrl != null && publicBaseUrl.trim().isNotEmpty)
        ? publicBaseUrl.trim().replaceAll(RegExp(r'/+$'), '')
        : SupabaseConfig.normalizedAppBaseUrl;
    final uidHost = Uri.tryParse(baseUrl)?.host.isNotEmpty == true
        ? Uri.parse(baseUrl).host
        : 'bookit.genexis.dev';

    final nowUtc = formatIsoUtcCompact(DateTime.now());
    final isSlotBased =
        (booking.isSlotBased || booking.bookingModel == 'slot_based') &&
        booking.startTime != null &&
        booking.endTime != null;

    final startStr = isSlotBased
        ? 'DTSTART:${formatIsoUtcCompact(booking.startTime!)}'
        : (booking.dateFrom != null
              ? 'DTSTART;VALUE=DATE:${formatDateCompact(booking.dateFrom!)}'
              : 'DTSTART:$nowUtc');

    // Gene - December, 2, 2026: RFC 5545 DATE-only DTEND is exclusive; single-day events must end on dateFrom + 1 day
    final DateTime? effectiveDateEnd =
        booking.dateTo != null &&
            (booking.dateFrom == null ||
                booking.dateTo!.isAfter(booking.dateFrom!))
        ? booking.dateTo
        : booking.dateFrom?.add(const Duration(days: 1));

    final endStr = isSlotBased
        ? 'DTEND:${formatIsoUtcCompact(booking.endTime!)}'
        : (effectiveDateEnd != null
              ? 'DTEND;VALUE=DATE:${formatDateCompact(effectiveDateEnd)}'
              : 'DTEND:$nowUtc');

    final safeNotes = _sanitizeIcsText(booking.clientNotes ?? 'None');
    // Gene - Dec, 3, 2026: include doorstep Arrival PIN in ICS notes for home-service bookings
    final pinLine =
        (booking.isHomeService &&
            booking.arrivalPin != null &&
            booking.arrivalPin!.isNotEmpty)
        ? 'Arrival PIN: ${_sanitizeIcsText(booking.arrivalPin!)}\\n'
        : '';
    final description =
        'Reservation with $staffName at $businessName.\\n'
        'Booking Ref: #${booking.formattedId}\\n'
        '$pinLine'
        'Client Notes: $safeNotes\\n'
        '1-Tap Reschedule: $baseUrl/my-bookings?reschedule=${booking.id}';

    return [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//BookIt//Universal Booking Platform//EN',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
      'BEGIN:VEVENT',
      'UID:${booking.id}@$uidHost',
      'DTSTAMP:$nowUtc',
      startStr,
      endStr,
      'SUMMARY:$serviceName at $businessName',
      'DESCRIPTION:$description',
      'LOCATION:$address',
      'STATUS:CONFIRMED',
      'BEGIN:VALARM',
      'TRIGGER:-PT2H',
      'ACTION:DISPLAY',
      'DESCRIPTION:Reminder: Appointment in 2 hours',
      'END:VALARM',
      'END:VEVENT',
      'END:VCALENDAR',
    ].join('\r\n');
  }

  /// Generates 1-tap Google Calendar web composition URL
  static Uri generateGoogleCalendarUrl({
    required Booking booking,
    Business? business,
    ServiceItem? service,
    BusinessStaff? staff,
  }) {
    final businessName =
        business?.name ?? booking.businessName ?? 'Clinic / Practice';
    final serviceName = service?.name ?? booking.serviceName ?? 'Appointment';
    final staffName = staff?.name ?? booking.staffName ?? 'Specialist';
    /*
    final address = business?.address != null
        ? '${business!.address}, ${business.city}'
        : 'Confirmed Practice Address';
    */
    final address = _resolveBookingLocation(booking, business);

    final isSlotBased =
        (booking.isSlotBased || booking.bookingModel == 'slot_based') &&
        booking.startTime != null &&
        booking.endTime != null;

    /*
    final dateRange = isSlotBased
        ? '${formatIsoUtcCompact(booking.startTime!)}/${formatIsoUtcCompact(booking.endTime!)}'
        : (booking.dateFrom != null && booking.dateTo != null
              ? '${formatDateCompact(booking.dateFrom!)}/${formatDateCompact(booking.dateTo!)}'
              : '${formatIsoUtcCompact(DateTime.now())}/${formatIsoUtcCompact(DateTime.now().add(const Duration(hours: 1)))}');
    */
    // Gene - Dec, 23, 2026: handle single-day bookings without falling back to DateTime.now()
    final DateTime? effectiveDateEnd =
        booking.dateTo != null &&
            (booking.dateFrom == null ||
                booking.dateTo!.isAfter(booking.dateFrom!))
        ? booking.dateTo
        : booking.dateFrom?.add(const Duration(days: 1));
    final dateRange = isSlotBased
        ? '${formatIsoUtcCompact(booking.startTime!)}/${formatIsoUtcCompact(booking.endTime!)}'
        : (booking.dateFrom != null && effectiveDateEnd != null
              ? '${formatDateCompact(booking.dateFrom!)}/${formatDateCompact(effectiveDateEnd)}'
              : '${formatIsoUtcCompact(DateTime.now())}/${formatIsoUtcCompact(DateTime.now().add(const Duration(hours: 1)))}');

    final pinDetail =
        (booking.isHomeService &&
            booking.arrivalPin != null &&
            booking.arrivalPin!.isNotEmpty)
        ? 'Arrival PIN: ${booking.arrivalPin}\n'
        : '';
    final details =
        'Appointment with $staffName at $businessName.\n'
        'Booking Reference: #${booking.formattedId}\n'
        '$pinDetail'
        /*
        'Reschedule Link: https://bookit.app/my-bookings?reschedule=${booking.id}';
        */
        // Gene - Dec, 19, 2026: use live demo domain for reschedule links
        'Reschedule Link: ${SupabaseConfig.normalizedAppBaseUrl}/my-bookings?reschedule=${booking.id}';

    return Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE',
      'text': '$serviceName at $businessName',
      'dates': dateRange,
      'details': details,
      'location': address,
    });
  }

  /// Generates 1-tap Outlook web calendar composition URL
  static Uri generateOutlookCalendarUrl({
    required Booking booking,
    Business? business,
    ServiceItem? service,
    BusinessStaff? staff,
  }) {
    final businessName =
        business?.name ?? booking.businessName ?? 'Clinic / Practice';
    final serviceName = service?.name ?? booking.serviceName ?? 'Appointment';
    final staffName = staff?.name ?? booking.staffName ?? 'Specialist';
    /*
    final address = business?.address != null
        ? '${business!.address}, ${business.city}'
        : 'Confirmed Practice Address';
    */
    final address = _resolveBookingLocation(booking, business);

    /*
    final startIso = (booking.startTime ?? booking.dateFrom ?? DateTime.now())
        .toIso8601String();
    final endIso =
        (booking.endTime ??
                booking.dateTo ??
                DateTime.now().add(const Duration(hours: 1)))
            .toIso8601String();
    */
    // Gene - Dec, 23, 2026: serialize Outlook calendar timestamps in UTC
    final startIso = (booking.startTime ?? booking.dateFrom ?? DateTime.now())
        .toUtc()
        .toIso8601String();
    final endIso =
        (booking.endTime ??
                booking.dateTo ??
                booking.dateFrom?.add(const Duration(days: 1)) ??
                DateTime.now().add(const Duration(hours: 1)))
            .toUtc()
            .toIso8601String();

    final pinDetail =
        (booking.isHomeService &&
            booking.arrivalPin != null &&
            booking.arrivalPin!.isNotEmpty)
        ? 'Arrival PIN: ${booking.arrivalPin}\n'
        : '';
    final body =
        'Appointment with $staffName at $businessName.\n'
        'Booking Reference: #${booking.formattedId}\n'
        '$pinDetail'
        /*
        'Reschedule Link: https://bookit.app/my-bookings?reschedule=${booking.id}';
        */
        // Gene - Dec, 19, 2026: use live demo domain for reschedule links
        'Reschedule Link: ${SupabaseConfig.normalizedAppBaseUrl}/my-bookings?reschedule=${booking.id}';

    return Uri.https('outlook.live.com', '/calendar/0/deeplink/compose', {
      'subject': '$serviceName at $businessName',
      'startdt': startIso,
      'enddt': endIso,
      'body': body,
      'location': address,
    });
  }

  /// Launches Google Calendar web composer directly
  static Future<bool> openGoogleCalendar({
    required Booking booking,
    Business? business,
    ServiceItem? service,
    BusinessStaff? staff,
  }) async {
    final uri = generateGoogleCalendarUrl(
      booking: booking,
      business: business,
      service: service,
      staff: staff,
    );
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Launches Outlook Web calendar composer directly
  static Future<bool> openOutlookCalendar({
    required Booking booking,
    Business? business,
    ServiceItem? service,
    BusinessStaff? staff,
  }) async {
    final uri = generateOutlookCalendarUrl(
      booking: booking,
      business: business,
      service: service,
      staff: staff,
    );
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Triggers RFC 5545 .ics download via browser data URI link
  static Future<bool> downloadIcsFile({
    required Booking booking,
    Business? business,
    ServiceItem? service,
    BusinessStaff? staff,
  }) async {
    final icsContent = generateIcsContent(
      booking: booking,
      business: business,
      service: service,
      staff: staff,
    );

    /*
    final dataUri = Uri.dataFromString(
      icsContent,
      mimeType: 'text/calendar',
      encoding: Uri.encodeFull(icsContent).contains('%') ? null : null,
    );
    */
    // Gene - Dec, 19, 2026: trigger blob download on web instead of blocked data: URI navigation
    if (kIsWeb) {
      final downloaded = await triggerWebFileDownload(
        content: icsContent,
        filename: 'bookit-${booking.id}.ics',
        mimeType: 'text/calendar;charset=utf-8',
      );
      if (downloaded) return true;
    }

    // Gene - December, 2, 2026: Always encode .ics as UTF-8 so currency symbols (e.g., ₱) and Unicode names never corrupt
    final dataUri = Uri.dataFromString(
      icsContent,
      mimeType: 'text/calendar',
      encoding: utf8,
      parameters: const {'charset': 'utf-8'},
    );

    try {
      return await launchUrl(dataUri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Error downloading .ics calendar file: $e');
      return false;
    }
  }
}
