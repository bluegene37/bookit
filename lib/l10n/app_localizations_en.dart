// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'BookIt - Universal Booking Platform';

  @override
  String get exploreTitle => 'Available Businesses & Services';

  @override
  String get discoverySubtitle => 'Discover businesses, specialists & services';

  @override
  String get searchPlaceholder =>
      'Search businesses, services, or specialists...';

  @override
  String get bookAgain => 'Book Again';

  @override
  String get bookNow => 'Book Now';

  @override
  String get availableToday => 'Available Today';

  @override
  String get homeService => 'Home Service';

  @override
  String get rated45Plus => '4.5+ Rated';

  @override
  String get savedLabel => 'Saved';

  @override
  String get listLabel => 'List';

  @override
  String get mapLabel => 'Map';

  @override
  String get navExplore => 'Explore';

  @override
  String get navAppointments => 'Appointments';

  @override
  String get navAlerts => 'Alerts';

  @override
  String get navProfile => 'Profile';

  @override
  String get myAppointments => 'My Appointments';

  @override
  String get upcomingLabel => 'Upcoming';

  @override
  String get pastAndCancelledLabel => 'Past & Cancelled';

  @override
  String offlineSyncQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count offline updates queued',
      one: '1 offline update queued',
    );
    return '$_temp0';
  }

  @override
  String get syncNow => 'Sync Now';

  @override
  String get syncing => 'Syncing...';

  @override
  String clinicTimezoneNote(String timezone) {
    return 'All times shown in $timezone';
  }

  @override
  String get languageLabel => 'Language';
}
