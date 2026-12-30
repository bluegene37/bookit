// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Filipino Pilipino (`fil`).
class AppLocalizationsFil extends AppLocalizations {
  AppLocalizationsFil([String locale = 'fil']) : super(locale);

  @override
  String get appTitle => 'BookIt - Pandaigdigang Platform ng Booking';

  @override
  String get exploreTitle => 'Mga Available na Negosyo at Serbisyo';

  @override
  String get discoverySubtitle =>
      'Maghanap ng mga klinika, espesyalista at serbisyo';

  @override
  String get searchPlaceholder =>
      'Maghanap ng negosyo, serbisyo, o espesyalista...';

  @override
  String get bookAgain => 'Mag-book Muli';

  @override
  String get bookNow => 'Mag-book Na';

  @override
  String get availableToday => 'Available Ngayon';

  @override
  String get homeService => 'Home Service';

  @override
  String get rated45Plus => '4.5+ ang Rating';

  @override
  String get savedLabel => 'Naka-save';

  @override
  String get listLabel => 'Listahan';

  @override
  String get mapLabel => 'Mapa';

  @override
  String get navExplore => 'Tuklasin';

  @override
  String get navAppointments => 'Appointment';

  @override
  String get navAlerts => 'Abiso';

  @override
  String get navProfile => 'Profile';

  @override
  String get myAppointments => 'Mga Appointment Ko';

  @override
  String get upcomingLabel => 'Susunod';

  @override
  String get pastAndCancelledLabel => 'Tapos at Kanselado';

  @override
  String offlineSyncQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count offline na update ang nakapila',
      one: '$count offline na update ang nakapila',
    );
    return '$_temp0';
  }

  @override
  String get syncNow => 'I-sync Ngayon';

  @override
  String get syncing => 'Nagsi-sync...';

  @override
  String clinicTimezoneNote(String timezone) {
    return 'Lahat ng oras ay nasa $timezone';
  }

  @override
  String get languageLabel => 'Wika';
}
