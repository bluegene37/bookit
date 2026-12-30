// Gene - Dec, 25, 2026: explicit clinic-vs-viewer timezone formatter so travelers never misread booking times
import 'package:intl/intl.dart';

import '../../models/business.dart';
// Gene - Dec, 30, 2026: resolve active PHP/USD currency override when deriving clinic timezone
import '../../models/platform_config.dart';

class ClinicTimezoneInfo {
  final String ianaName;
  final String shortLabel;
  final Duration utcOffset;

  const ClinicTimezoneInfo({
    required this.ianaName,
    required this.shortLabel,
    required this.utcOffset,
  });

  String get displayWithOffset {
    final hours = utcOffset.inHours;
    final sign = hours >= 0 ? '+' : '';
    return '$shortLabel (UTC$sign$hours)';
  }
}

class TimezoneDisplayHelper {
  TimezoneDisplayHelper._();

  static const Map<String, ClinicTimezoneInfo> _knownZones = {
    'Asia/Manila': ClinicTimezoneInfo(
      ianaName: 'Asia/Manila',
      shortLabel: 'PHT',
      utcOffset: Duration(hours: 8),
    ),
    'Asia/Singapore': ClinicTimezoneInfo(
      ianaName: 'Asia/Singapore',
      shortLabel: 'SGT',
      utcOffset: Duration(hours: 8),
    ),
    'Asia/Tokyo': ClinicTimezoneInfo(
      ianaName: 'Asia/Tokyo',
      shortLabel: 'JST',
      utcOffset: Duration(hours: 9),
    ),
    'America/Los_Angeles': ClinicTimezoneInfo(
      ianaName: 'America/Los_Angeles',
      shortLabel: 'PT',
      utcOffset: Duration(hours: -8),
    ),
    'America/New_York': ClinicTimezoneInfo(
      ianaName: 'America/New_York',
      shortLabel: 'ET',
      utcOffset: Duration(hours: -5),
    ),
    'Europe/London': ClinicTimezoneInfo(
      ianaName: 'Europe/London',
      shortLabel: 'GMT',
      utcOffset: Duration.zero,
    ),
    'UTC': ClinicTimezoneInfo(
      ianaName: 'UTC',
      shortLabel: 'UTC',
      utcOffset: Duration.zero,
    ),
  };

  static ClinicTimezoneInfo resolveForBusiness(Business business) {
    final configured = business.settings['timezone']?.toString().trim();
    if (configured != null && _knownZones.containsKey(configured)) {
      return _knownZones[configured]!;
    }
    /*
    final currency = business.currency.toUpperCase();
    final city = (business.city ?? '').toLowerCase();
    if (currency == 'PHP' ||
        city.contains('manila') ||
        city.contains('makati') ||
        city.contains('bgc') ||
        city.contains('taguig') ||
        city.contains('cebu')) {
      return _knownZones['Asia/Manila']!;
    }
    */
    // Gene - Dec, 30, 2026: use resolved currency and broader PH city matching so PH defaults show PHT (UTC+8)
    final currency = PlatformConfig.resolveCurrencyCode(business.currency);
    final city = (business.city ?? '').toLowerCase();
    if (currency == 'PHP' ||
        city.contains('manila') ||
        city.contains('makati') ||
        city.contains('bgc') ||
        city.contains('taguig') ||
        city.contains('quezon') ||
        city.contains('pasig') ||
        city.contains('ortigas') ||
        city.contains('mandaluyong') ||
        city.contains('alabang') ||
        city.contains('paranaque') ||
        city.contains('tagaytay') ||
        city.contains('davao') ||
        city.contains('cebu')) {
      return _knownZones['Asia/Manila']!;
    }
    if (currency == 'SGD' || city.contains('singapore')) {
      return _knownZones['Asia/Singapore']!;
    }
    if (currency == 'GBP' || city.contains('london')) {
      return _knownZones['Europe/London']!;
    }
    if (currency == 'USD') {
      return _knownZones['America/Los_Angeles']!;
    }
    return _knownZones['UTC']!;
  }

  static String formatSlotWithTimezone(
    DateTime clinicLocalSlot, {
    required Business business,
    Duration? viewerOffsetOverride,
  }) {
    final clinicTz = resolveForBusiness(business);
    final clinicFormatted =
        '${DateFormat('h:mm a').format(clinicLocalSlot)} ${clinicTz.shortLabel}';
    final viewerOffset = viewerOffsetOverride ?? DateTime.now().timeZoneOffset;

    if (viewerOffset == clinicTz.utcOffset) {
      return clinicFormatted;
    }

    final diff = viewerOffset - clinicTz.utcOffset;
    final viewerTime = clinicLocalSlot.add(diff);
    final viewerFormatted = DateFormat('h:mm a').format(viewerTime);
    return '$clinicFormatted ($viewerFormatted your time)';
  }
}
