import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fil.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fil'),
  ];

  /// Application window title
  ///
  /// In en, this message translates to:
  /// **'BookIt - Universal Booking Platform'**
  String get appTitle;

  /// Discovery directory section title
  ///
  /// In en, this message translates to:
  /// **'Available Businesses & Services'**
  String get exploreTitle;

  /// Discovery header subtitle
  ///
  /// In en, this message translates to:
  /// **'Discover businesses, specialists & services'**
  String get discoverySubtitle;

  /// Discovery search input hint
  ///
  /// In en, this message translates to:
  /// **'Search businesses, services, or specialists...'**
  String get searchPlaceholder;

  /// Quick repeat booking label
  ///
  /// In en, this message translates to:
  /// **'Book Again'**
  String get bookAgain;

  /// Primary booking CTA on business cards
  ///
  /// In en, this message translates to:
  /// **'Book Now'**
  String get bookNow;

  /// Filter chip for businesses with open slots today
  ///
  /// In en, this message translates to:
  /// **'Available Today'**
  String get availableToday;

  /// Filter chip for home-service providers
  ///
  /// In en, this message translates to:
  /// **'Home Service'**
  String get homeService;

  /// Filter chip for top-rated businesses
  ///
  /// In en, this message translates to:
  /// **'4.5+ Rated'**
  String get rated45Plus;

  /// Filter chip for saved favorites
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get savedLabel;

  /// List view toggle label
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get listLabel;

  /// Map view toggle label
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get mapLabel;

  /// Bottom navigation Explore tab
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get navExplore;

  /// Bottom navigation Appointments tab
  ///
  /// In en, this message translates to:
  /// **'Appointments'**
  String get navAppointments;

  /// Bottom navigation Alerts tab
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get navAlerts;

  /// Bottom navigation Profile tab
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// Client bookings screen title
  ///
  /// In en, this message translates to:
  /// **'My Appointments'**
  String get myAppointments;

  /// Upcoming appointments tab label
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get upcomingLabel;

  /// Past and cancelled appointments tab label
  ///
  /// In en, this message translates to:
  /// **'Past & Cancelled'**
  String get pastAndCancelledLabel;

  /// Banner text showing queued offline reception actions
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 offline update queued} other{{count} offline updates queued}}'**
  String offlineSyncQueued(int count);

  /// Button to replay queued offline mutations
  ///
  /// In en, this message translates to:
  /// **'Sync Now'**
  String get syncNow;

  /// Progress label while replaying offline queue
  ///
  /// In en, this message translates to:
  /// **'Syncing...'**
  String get syncing;

  /// Explicit clinic timezone banner above booking time slots
  ///
  /// In en, this message translates to:
  /// **'All times shown in {timezone}'**
  String clinicTimezoneNote(String timezone);

  /// Language selector tooltip
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageLabel;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fil'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fil':
      return AppLocalizationsFil();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
