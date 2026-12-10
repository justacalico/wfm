// coverage:ignore-file
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ga.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_zh.dart';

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

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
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
    Locale('en', 'GB'),
    Locale('ga'),
    Locale('ru'),
    Locale('zh')
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'WFM'**
  String get appTitle;

  /// No description provided for @tagline.
  ///
  /// In en, this message translates to:
  /// **'Film projects for a whole class, in one place.'**
  String get tagline;

  /// No description provided for @heroBody.
  ///
  /// In en, this message translates to:
  /// **'WFM is a self-hosted media manager for school film programs. Students upload footage, write scripts, plan storyboards, cut in a browser editor and queue renders. Teachers keep accounts, assignments and activity under control.'**
  String get heroBody;

  /// No description provided for @featureEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Write, board and cut'**
  String get featureEditTitle;

  /// No description provided for @featureEditBody.
  ///
  /// In en, this message translates to:
  /// **'ScriptCraft screenplays, DeckCraft storyboards and FilmCraft timelines, all in the browser.'**
  String get featureEditBody;

  /// No description provided for @featureMediaTitle.
  ///
  /// In en, this message translates to:
  /// **'Organized media'**
  String get featureMediaTitle;

  /// No description provided for @featureMediaBody.
  ///
  /// In en, this message translates to:
  /// **'Managed folders for footage, audio, images, scripts, boards and exports.'**
  String get featureMediaBody;

  /// No description provided for @featureRenderTitle.
  ///
  /// In en, this message translates to:
  /// **'Server renders'**
  String get featureRenderTitle;

  /// No description provided for @featureRenderBody.
  ///
  /// In en, this message translates to:
  /// **'Queue exports on the server or on remote render nodes.'**
  String get featureRenderBody;

  /// No description provided for @featureSchoolTitle.
  ///
  /// In en, this message translates to:
  /// **'Made for schools'**
  String get featureSchoolTitle;

  /// No description provided for @featureSchoolBody.
  ///
  /// In en, this message translates to:
  /// **'Student, mod, teacher and admin roles, assignments and an audit log.'**
  String get featureSchoolBody;

  /// No description provided for @downloadsTitle.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get downloadsTitle;

  /// No description provided for @downloadsBody.
  ///
  /// In en, this message translates to:
  /// **'Grab the latest release straight from GitLab. Desktop, web and mobile builds live here instead of cluttering the home page.'**
  String get downloadsBody;

  /// No description provided for @releasesError.
  ///
  /// In en, this message translates to:
  /// **'Could not load releases right now.'**
  String get releasesError;

  /// No description provided for @viewAllReleases.
  ///
  /// In en, this message translates to:
  /// **'All releases on GitLab'**
  String get viewAllReleases;

  /// No description provided for @licenseNote.
  ///
  /// In en, this message translates to:
  /// **'Free and open source (AGPL-3.0).'**
  String get licenseNote;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeOled.
  ///
  /// In en, this message translates to:
  /// **'OLED'**
  String get themeOled;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @langSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get langSystem;

  /// No description provided for @showcaseScript.
  ///
  /// In en, this message translates to:
  /// **'Draft the script before the shoot'**
  String get showcaseScript;

  /// No description provided for @showcaseTimeline.
  ///
  /// In en, this message translates to:
  /// **'Cut on a timeline in the browser'**
  String get showcaseTimeline;

  /// No description provided for @showcaseFiles.
  ///
  /// In en, this message translates to:
  /// **'Every project gets managed folders'**
  String get showcaseFiles;

  /// No description provided for @showcaseRenders.
  ///
  /// In en, this message translates to:
  /// **'Watch exports finish on the server'**
  String get showcaseRenders;

  /// No description provided for @screenshotsTitle.
  ///
  /// In en, this message translates to:
  /// **'Screenshots'**
  String get screenshotsTitle;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navInfo.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get navInfo;

  /// No description provided for @navServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get navServer;

  /// No description provided for @navClients.
  ///
  /// In en, this message translates to:
  /// **'Clients'**
  String get navClients;

  /// No description provided for @navDeployment.
  ///
  /// In en, this message translates to:
  /// **'Deployment'**
  String get navDeployment;

  /// No description provided for @navDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get navDownloads;

  /// No description provided for @heroEyebrow.
  ///
  /// In en, this message translates to:
  /// **'Self-hosted film production for schools'**
  String get heroEyebrow;

  /// No description provided for @heroPrimaryAction.
  ///
  /// In en, this message translates to:
  /// **'Create a server'**
  String get heroPrimaryAction;

  /// No description provided for @heroSecondaryAction.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get heroSecondaryAction;

  /// No description provided for @heroCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Built for the classroom'**
  String get heroCardTitle;

  /// No description provided for @heroCardBody.
  ///
  /// In en, this message translates to:
  /// **'One server keeps footage, scripts, boards, edits, renders and accounts together.'**
  String get heroCardBody;

  /// No description provided for @workflowTitle.
  ///
  /// In en, this message translates to:
  /// **'From first idea to final render'**
  String get workflowTitle;

  /// No description provided for @workflowBody.
  ///
  /// In en, this message translates to:
  /// **'Students move through writing, planning, shooting, editing and review without copying files between services.'**
  String get workflowBody;

  /// No description provided for @screenshotsBody.
  ///
  /// In en, this message translates to:
  /// **'Click a screenshot to inspect it closely.'**
  String get screenshotsBody;

  /// No description provided for @viewScreenshot.
  ///
  /// In en, this message translates to:
  /// **'View screenshot'**
  String get viewScreenshot;

  /// No description provided for @closeImageViewer.
  ///
  /// In en, this message translates to:
  /// **'Close image viewer'**
  String get closeImageViewer;

  /// No description provided for @footerSource.
  ///
  /// In en, this message translates to:
  /// **'Source code on GitLab'**
  String get footerSource;

  /// No description provided for @infoTitle.
  ///
  /// In en, this message translates to:
  /// **'A production system, not just storage'**
  String get infoTitle;

  /// No description provided for @infoIntro.
  ///
  /// In en, this message translates to:
  /// **'WFM gives a film class one place for the whole lifecycle, from script and storyboard to edit, review and final export.'**
  String get infoIntro;

  /// No description provided for @infoEditorsTitle.
  ///
  /// In en, this message translates to:
  /// **'Editors included'**
  String get infoEditorsTitle;

  /// No description provided for @infoEditorsBody.
  ///
  /// In en, this message translates to:
  /// **'ScriptCraft handles screenplays, DeckCraft handles boards and FilmCraft handles the timeline, all directly in the browser.'**
  String get infoEditorsBody;

  /// No description provided for @infoWorkflowTitle.
  ///
  /// In en, this message translates to:
  /// **'A class workflow'**
  String get infoWorkflowTitle;

  /// No description provided for @infoWorkflowBody.
  ///
  /// In en, this message translates to:
  /// **'Projects use managed folders and a shared structure, so students always know where footage, scripts, boards and exports belong.'**
  String get infoWorkflowBody;

  /// No description provided for @infoRolesTitle.
  ///
  /// In en, this message translates to:
  /// **'Roles that match a school'**
  String get infoRolesTitle;

  /// No description provided for @infoRolesBody.
  ///
  /// In en, this message translates to:
  /// **'Student, mod, teacher, admin and owner permissions are separate. Managers only see the branch of accounts they created.'**
  String get infoRolesBody;

  /// No description provided for @infoControlTitle.
  ///
  /// In en, this message translates to:
  /// **'Teacher control'**
  String get infoControlTitle;

  /// No description provided for @infoControlBody.
  ///
  /// In en, this message translates to:
  /// **'Assignments, accounts, announcements, quotas and activity are run by the school instead of an outside service.'**
  String get infoControlBody;

  /// No description provided for @serverTitle.
  ///
  /// In en, this message translates to:
  /// **'Create the server'**
  String get serverTitle;

  /// No description provided for @serverIntro.
  ///
  /// In en, this message translates to:
  /// **'A small Docker container is enough for a first install. The database and media stay in one persistent volume.'**
  String get serverIntro;

  /// No description provided for @serverStepDockerTitle.
  ///
  /// In en, this message translates to:
  /// **'Start the container'**
  String get serverStepDockerTitle;

  /// No description provided for @serverStepDockerBody.
  ///
  /// In en, this message translates to:
  /// **'Use the published image and keep the database and media in one volume.'**
  String get serverStepDockerBody;

  /// No description provided for @serverDockerCommand.
  ///
  /// In en, this message translates to:
  /// **'docker run -d --name wfm -p 8080:8080 -v wfm-data:/data registry.gitlab.com/httpanimations/wfm:latest'**
  String get serverDockerCommand;

  /// No description provided for @serverStepOwnerTitle.
  ///
  /// In en, this message translates to:
  /// **'Create the owner account'**
  String get serverStepOwnerTitle;

  /// No description provided for @serverStepOwnerBody.
  ///
  /// In en, this message translates to:
  /// **'Open the server in a browser and complete first-time setup. The first account becomes the owner.'**
  String get serverStepOwnerBody;

  /// No description provided for @serverStepStorageTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose storage'**
  String get serverStepStorageTitle;

  /// No description provided for @serverStepStorageBody.
  ///
  /// In en, this message translates to:
  /// **'SQLite and local storage work for small installs. Postgres and S3-compatible storage are available when the school needs them.'**
  String get serverStepStorageBody;

  /// No description provided for @serverStepRenderTitle.
  ///
  /// In en, this message translates to:
  /// **'Enable rendering'**
  String get serverStepRenderTitle;

  /// No description provided for @serverStepRenderBody.
  ///
  /// In en, this message translates to:
  /// **'Turn on the built-in render node or connect spare machines as remote render nodes.'**
  String get serverStepRenderBody;

  /// No description provided for @serverComposeTitle.
  ///
  /// In en, this message translates to:
  /// **'Prefer Compose?'**
  String get serverComposeTitle;

  /// No description provided for @serverComposeBody.
  ///
  /// In en, this message translates to:
  /// **'Use deploy/docker-compose.yaml, then update with:'**
  String get serverComposeBody;

  /// No description provided for @serverComposeCommand.
  ///
  /// In en, this message translates to:
  /// **'docker compose pull && docker compose up -d'**
  String get serverComposeCommand;

  /// No description provided for @serverTruenasTitle.
  ///
  /// In en, this message translates to:
  /// **'TrueNAS SCALE'**
  String get serverTruenasTitle;

  /// No description provided for @serverTruenasBody.
  ///
  /// In en, this message translates to:
  /// **'Install as a custom app, forward container port 8080 and mount a dataset at /data.'**
  String get serverTruenasBody;

  /// No description provided for @serverNextTitle.
  ///
  /// In en, this message translates to:
  /// **'After setup'**
  String get serverNextTitle;

  /// No description provided for @serverNextBody.
  ///
  /// In en, this message translates to:
  /// **'Create teacher and student accounts, then connect clients from each device.'**
  String get serverNextBody;

  /// No description provided for @clientsTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect clients'**
  String get clientsTitle;

  /// No description provided for @clientsIntro.
  ///
  /// In en, this message translates to:
  /// **'The web app is already built in. Desktop and mobile apps use the same accounts and server address.'**
  String get clientsIntro;

  /// No description provided for @clientsWebTitle.
  ///
  /// In en, this message translates to:
  /// **'Web browser'**
  String get clientsWebTitle;

  /// No description provided for @clientsWebBody.
  ///
  /// In en, this message translates to:
  /// **'Open the server address and sign in. The editors run in the browser, so there is nothing to install.'**
  String get clientsWebBody;

  /// No description provided for @clientsDesktopTitle.
  ///
  /// In en, this message translates to:
  /// **'Desktop'**
  String get clientsDesktopTitle;

  /// No description provided for @clientsDesktopBody.
  ///
  /// In en, this message translates to:
  /// **'Install the Windows, macOS or Linux package for a native client with desktop editor integration.'**
  String get clientsDesktopBody;

  /// No description provided for @clientsMobileTitle.
  ///
  /// In en, this message translates to:
  /// **'Mobile'**
  String get clientsMobileTitle;

  /// No description provided for @clientsMobileBody.
  ///
  /// In en, this message translates to:
  /// **'Android packages ship with each release. iOS is available as an unsigned build through the AltStore source.'**
  String get clientsMobileBody;

  /// No description provided for @clientsAccountsTitle.
  ///
  /// In en, this message translates to:
  /// **'Create accounts'**
  String get clientsAccountsTitle;

  /// No description provided for @clientsAccountsBody.
  ///
  /// In en, this message translates to:
  /// **'Owners create admins and teachers. Teachers can create students inside their own part of the school tree.'**
  String get clientsAccountsBody;

  /// No description provided for @clientsDownloadsAction.
  ///
  /// In en, this message translates to:
  /// **'Get client downloads'**
  String get clientsDownloadsAction;

  /// No description provided for @deploymentTitle.
  ///
  /// In en, this message translates to:
  /// **'Deploy for a school'**
  String get deploymentTitle;

  /// No description provided for @deploymentIntro.
  ///
  /// In en, this message translates to:
  /// **'Run WFM on a small server, NAS or virtual machine, then put HTTPS and backups around it.'**
  String get deploymentIntro;

  /// No description provided for @deploymentProxyTitle.
  ///
  /// In en, this message translates to:
  /// **'Put it behind HTTPS'**
  String get deploymentProxyTitle;

  /// No description provided for @deploymentProxyBody.
  ///
  /// In en, this message translates to:
  /// **'Use the school reverse proxy or a service such as Caddy or nginx. Enable secure cookies and configure trusted proxies.'**
  String get deploymentProxyBody;

  /// No description provided for @deploymentDatabaseTitle.
  ///
  /// In en, this message translates to:
  /// **'Pick a database'**
  String get deploymentDatabaseTitle;

  /// No description provided for @deploymentDatabaseBody.
  ///
  /// In en, this message translates to:
  /// **'Keep SQLite for a simple setup. Use Postgres when several staff manage the system or when the school already operates it.'**
  String get deploymentDatabaseBody;

  /// No description provided for @deploymentStorageTitle.
  ///
  /// In en, this message translates to:
  /// **'Plan media storage'**
  String get deploymentStorageTitle;

  /// No description provided for @deploymentStorageBody.
  ///
  /// In en, this message translates to:
  /// **'Local folders are simple. S3-compatible storage can spread or replicate media across nodes.'**
  String get deploymentStorageBody;

  /// No description provided for @deploymentBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Back up the right things'**
  String get deploymentBackupTitle;

  /// No description provided for @deploymentBackupBody.
  ///
  /// In en, this message translates to:
  /// **'Back up the database, media volume or bucket, and deployment environment. Together they are enough to rebuild the service.'**
  String get deploymentBackupBody;

  /// No description provided for @deploymentUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'Update safely'**
  String get deploymentUpdateTitle;

  /// No description provided for @deploymentUpdateBody.
  ///
  /// In en, this message translates to:
  /// **'Pull the new image, recreate the container, then check the server logs before telling students it is back.'**
  String get deploymentUpdateBody;

  /// No description provided for @deploymentUpdateCommand.
  ///
  /// In en, this message translates to:
  /// **'docker compose pull && docker compose up -d'**
  String get deploymentUpdateCommand;

  /// No description provided for @deploymentYoutubeTitle.
  ///
  /// In en, this message translates to:
  /// **'Optional YouTube uploads'**
  String get deploymentYoutubeTitle;

  /// No description provided for @deploymentYoutubeBody.
  ///
  /// In en, this message translates to:
  /// **'Add a Google OAuth client when finished renders should upload directly to student or school channels.'**
  String get deploymentYoutubeBody;

  /// No description provided for @deploymentChecklistTitle.
  ///
  /// In en, this message translates to:
  /// **'Launch checklist'**
  String get deploymentChecklistTitle;

  /// No description provided for @deploymentChecklistOne.
  ///
  /// In en, this message translates to:
  /// **'HTTPS is enabled and secure cookies are on'**
  String get deploymentChecklistOne;

  /// No description provided for @deploymentChecklistTwo.
  ///
  /// In en, this message translates to:
  /// **'The first owner account uses a strong password'**
  String get deploymentChecklistTwo;

  /// No description provided for @deploymentChecklistThree.
  ///
  /// In en, this message translates to:
  /// **'A backup copy of the database, media and configuration exists'**
  String get deploymentChecklistThree;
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
      <String>['en', 'ga', 'ru', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+country codes are specified.
  switch (locale.languageCode) {
    case 'en':
      {
        switch (locale.countryCode) {
          case 'GB':
            return AppLocalizationsEnGb();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ga':
      return AppLocalizationsGa();
    case 'ru':
      return AppLocalizationsRu();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
