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

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @fileExists.
  ///
  /// In en, this message translates to:
  /// **'A file with that name already exists.'**
  String get fileExists;

  /// No description provided for @extensionLocked.
  ///
  /// In en, this message translates to:
  /// **'Changing the file extension would break the file, so this action is blocked.'**
  String get extensionLocked;

  /// No description provided for @renameFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t rename the file.'**
  String get renameFailed;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @windowMinimize.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get windowMinimize;

  /// No description provided for @windowZoom.
  ///
  /// In en, this message translates to:
  /// **'Zoom'**
  String get windowZoom;

  /// No description provided for @openExternally.
  ///
  /// In en, this message translates to:
  /// **'Open externally'**
  String get openExternally;

  /// No description provided for @playbackError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t play this file.'**
  String get playbackError;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @mute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get mute;

  /// No description provided for @unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get unmute;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @uploadingFiles.
  ///
  /// In en, this message translates to:
  /// **'Uploading files'**
  String get uploadingFiles;

  /// No description provided for @uploadProgress.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} uploaded'**
  String uploadProgress(Object done, Object total);

  /// No description provided for @uploadQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get uploadQueued;

  /// No description provided for @uploadFinished.
  ///
  /// In en, this message translates to:
  /// **'Upload complete'**
  String get uploadFinished;

  /// No description provided for @uploadFinishedWithErrors.
  ///
  /// In en, this message translates to:
  /// **'Uploads finished with errors'**
  String get uploadFinishedWithErrors;

  /// No description provided for @uploadsFailed.
  ///
  /// In en, this message translates to:
  /// **'{count} failed'**
  String uploadsFailed(Object count);

  /// No description provided for @uploadsContinue.
  ///
  /// In en, this message translates to:
  /// **'Uploads keep running if you close this.'**
  String get uploadsContinue;

  /// No description provided for @upload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get upload;

  /// No description provided for @enable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get enable;

  /// No description provided for @disable.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get disable;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logout;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to WFM'**
  String get welcomeTitle;

  /// No description provided for @setupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create the owner account to get started.'**
  String get setupSubtitle;

  /// No description provided for @yourName.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get yourName;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @creating.
  ///
  /// In en, this message translates to:
  /// **'Creating…'**
  String get creating;

  /// No description provided for @createOwner.
  ///
  /// In en, this message translates to:
  /// **'Create owner'**
  String get createOwner;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @signingIn.
  ///
  /// In en, this message translates to:
  /// **'Signing in…'**
  String get signingIn;

  /// No description provided for @signInFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign in failed: {error}'**
  String signInFailed(Object error);

  /// No description provided for @trustedProxies.
  ///
  /// In en, this message translates to:
  /// **'Trusted proxies'**
  String get trustedProxies;

  /// No description provided for @trustedProxiesHint.
  ///
  /// In en, this message translates to:
  /// **'Comma-separated IPs or CIDR ranges, e.g. 10.0.0.1, 172.16.0.0/12'**
  String get trustedProxiesHint;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navProjects.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get navProjects;

  /// No description provided for @navManage.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get navManage;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @greeting.
  ///
  /// In en, this message translates to:
  /// **'Hi, {name}'**
  String greeting(Object name);

  /// No description provided for @projects.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get projects;

  /// No description provided for @newProject.
  ///
  /// In en, this message translates to:
  /// **'New project'**
  String get newProject;

  /// No description provided for @projectName.
  ///
  /// In en, this message translates to:
  /// **'Project name'**
  String get projectName;

  /// No description provided for @noProjects.
  ///
  /// In en, this message translates to:
  /// **'No projects yet. Create one to get started.'**
  String get noProjects;

  /// No description provided for @editedAgo.
  ///
  /// In en, this message translates to:
  /// **'Edited {when}'**
  String editedAgo(Object when);

  /// No description provided for @editInFilmcraft.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editInFilmcraft;

  /// No description provided for @openScript.
  ///
  /// In en, this message translates to:
  /// **'Write'**
  String get openScript;

  /// No description provided for @openBoards.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get openBoards;

  /// No description provided for @renameProject.
  ///
  /// In en, this message translates to:
  /// **'Rename project'**
  String get renameProject;

  /// No description provided for @displayName.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get displayName;

  /// No description provided for @deleteProject.
  ///
  /// In en, this message translates to:
  /// **'Delete project'**
  String get deleteProject;

  /// No description provided for @deleteAccountBody.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"? This cannot be undone. Enter your password to confirm.'**
  String deleteAccountBody(Object name);

  /// No description provided for @deleteProjectBody.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\" and all of its media? This cannot be undone.'**
  String deleteProjectBody(Object name);

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @addToFolder.
  ///
  /// In en, this message translates to:
  /// **'Add to folder'**
  String get addToFolder;

  /// No description provided for @moveToFolder.
  ///
  /// In en, this message translates to:
  /// **'Move to folder'**
  String get moveToFolder;

  /// No description provided for @noFolder.
  ///
  /// In en, this message translates to:
  /// **'No folder'**
  String get noFolder;

  /// No description provided for @renameFolder.
  ///
  /// In en, this message translates to:
  /// **'Rename folder'**
  String get renameFolder;

  /// No description provided for @deleteFolderBody.
  ///
  /// In en, this message translates to:
  /// **'Delete folder \"{name}\"? Its projects and subfolders are kept and moved out.'**
  String deleteFolderBody(Object name);

  /// No description provided for @noMatchingProjects.
  ///
  /// In en, this message translates to:
  /// **'No projects match your search.'**
  String get noMatchingProjects;

  /// No description provided for @noMatchingShortcuts.
  ///
  /// In en, this message translates to:
  /// **'No shortcuts match your search.'**
  String get noMatchingShortcuts;

  /// No description provided for @files.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get files;

  /// No description provided for @renders.
  ///
  /// In en, this message translates to:
  /// **'Renders'**
  String get renders;

  /// No description provided for @emptyFolder.
  ///
  /// In en, this message translates to:
  /// **'Empty folder'**
  String get emptyFolder;

  /// No description provided for @emptyFolderUpload.
  ///
  /// In en, this message translates to:
  /// **'Empty folder. Tap Upload to add files.'**
  String get emptyFolderUpload;

  /// No description provided for @newFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get newFolder;

  /// No description provided for @folderName.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get folderName;

  /// No description provided for @newName.
  ///
  /// In en, this message translates to:
  /// **'New name'**
  String get newName;

  /// No description provided for @deleteFileBody.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{path}\"?'**
  String deleteFileBody(Object path);

  /// No description provided for @noRenders.
  ///
  /// In en, this message translates to:
  /// **'No renders yet.'**
  String get noRenders;

  /// No description provided for @renderOutputMissing.
  ///
  /// In en, this message translates to:
  /// **'Output missing'**
  String get renderOutputMissing;

  /// No description provided for @renderQueue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get renderQueue;

  /// No description provided for @renderQueueEmpty.
  ///
  /// In en, this message translates to:
  /// **'No render jobs yet.'**
  String get renderQueueEmpty;

  /// No description provided for @renderQueueLoadError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load render jobs.'**
  String get renderQueueLoadError;

  /// No description provided for @clearQueue.
  ///
  /// In en, this message translates to:
  /// **'Clear queue'**
  String get clearQueue;

  /// No description provided for @clearQueueBody.
  ///
  /// In en, this message translates to:
  /// **'Remove {count} non-running render jobs from the queue? Exported files are kept.'**
  String clearQueueBody(Object count);

  /// No description provided for @openProject.
  ///
  /// In en, this message translates to:
  /// **'Open project'**
  String get openProject;

  /// No description provided for @renderStatusQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get renderStatusQueued;

  /// No description provided for @renderStatusRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get renderStatusRunning;

  /// No description provided for @renderStatusDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get renderStatusDone;

  /// No description provided for @renderStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get renderStatusFailed;

  /// No description provided for @renderStatusCanceled.
  ///
  /// In en, this message translates to:
  /// **'Canceled'**
  String get renderStatusCanceled;

  /// No description provided for @newRender.
  ///
  /// In en, this message translates to:
  /// **'New render'**
  String get newRender;

  /// No description provided for @render.
  ///
  /// In en, this message translates to:
  /// **'Render'**
  String get render;

  /// No description provided for @queuing.
  ///
  /// In en, this message translates to:
  /// **'Queuing…'**
  String get queuing;

  /// No description provided for @renderStatus.
  ///
  /// In en, this message translates to:
  /// **'{status}  ·  {when}'**
  String renderStatus(Object status, Object when);

  /// No description provided for @renderAlreadyActive.
  ///
  /// In en, this message translates to:
  /// **'A render is already in progress for this project.'**
  String get renderAlreadyActive;

  /// No description provided for @outputName.
  ///
  /// In en, this message translates to:
  /// **'Output name'**
  String get outputName;

  /// No description provided for @resolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get resolution;

  /// No description provided for @addClips.
  ///
  /// In en, this message translates to:
  /// **'Add clips from the browser'**
  String get addClips;

  /// No description provided for @clipsCount.
  ///
  /// In en, this message translates to:
  /// **'Clips ({count})'**
  String clipsCount(Object count);

  /// No description provided for @browseFolder.
  ///
  /// In en, this message translates to:
  /// **'Browse: {folder}'**
  String browseFolder(Object folder);

  /// No description provided for @manage.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get manage;

  /// No description provided for @nothingToManage.
  ///
  /// In en, this message translates to:
  /// **'Nothing to manage.'**
  String get nothingToManage;

  /// No description provided for @accounts.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get accounts;

  /// No description provided for @classes.
  ///
  /// In en, this message translates to:
  /// **'Classes'**
  String get classes;

  /// No description provided for @schoolClass.
  ///
  /// In en, this message translates to:
  /// **'Class'**
  String get schoolClass;

  /// No description provided for @newClass.
  ///
  /// In en, this message translates to:
  /// **'New class'**
  String get newClass;

  /// No description provided for @className.
  ///
  /// In en, this message translates to:
  /// **'Class name'**
  String get className;

  /// No description provided for @renameClass.
  ///
  /// In en, this message translates to:
  /// **'Rename class'**
  String get renameClass;

  /// No description provided for @noClasses.
  ///
  /// In en, this message translates to:
  /// **'No classes yet'**
  String get noClasses;

  /// No description provided for @unmanagedClass.
  ///
  /// In en, this message translates to:
  /// **'Unmanaged'**
  String get unmanagedClass;

  /// No description provided for @memberCount.
  ///
  /// In en, this message translates to:
  /// **'{count} members'**
  String memberCount(Object count);

  /// No description provided for @moveToClass.
  ///
  /// In en, this message translates to:
  /// **'Move to class'**
  String get moveToClass;

  /// No description provided for @deleteClassBody.
  ///
  /// In en, this message translates to:
  /// **'Delete class \"{name}\"? Its members move to Unmanaged.'**
  String deleteClassBody(Object name);

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @coTeachers.
  ///
  /// In en, this message translates to:
  /// **'Co-teachers'**
  String get coTeachers;

  /// No description provided for @coTeacherCount.
  ///
  /// In en, this message translates to:
  /// **'{count} co-teachers'**
  String coTeacherCount(Object count);

  /// No description provided for @addCoTeacher.
  ///
  /// In en, this message translates to:
  /// **'Add co-teacher'**
  String get addCoTeacher;

  /// No description provided for @coTeacherNew.
  ///
  /// In en, this message translates to:
  /// **'Create a new account'**
  String get coTeacherNew;

  /// No description provided for @removeCoTeacherBody.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} as a co-teacher? Their account stays.'**
  String removeCoTeacherBody(Object name);

  /// No description provided for @activity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activity;

  /// No description provided for @renderNodes.
  ///
  /// In en, this message translates to:
  /// **'Render nodes'**
  String get renderNodes;

  /// No description provided for @newAccount.
  ///
  /// In en, this message translates to:
  /// **'New account'**
  String get newAccount;

  /// No description provided for @editAccount.
  ///
  /// In en, this message translates to:
  /// **'Edit account'**
  String get editAccount;

  /// No description provided for @name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// No description provided for @role.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get role;

  /// No description provided for @studentIdOptional.
  ///
  /// In en, this message translates to:
  /// **'ID (optional)'**
  String get studentIdOptional;

  /// No description provided for @noteOptional.
  ///
  /// In en, this message translates to:
  /// **'Note (max 20 chars)'**
  String get noteOptional;

  /// No description provided for @resetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get resetPassword;

  /// No description provided for @resetPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset password: {username}'**
  String resetPasswordTitle(Object username);

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// No description provided for @passwordReset.
  ///
  /// In en, this message translates to:
  /// **'Password reset'**
  String get passwordReset;

  /// No description provided for @disabledSuffix.
  ///
  /// In en, this message translates to:
  /// **'  (disabled)'**
  String get disabledSuffix;

  /// No description provided for @userLine.
  ///
  /// In en, this message translates to:
  /// **'@{username}  ·  last login {when}'**
  String userLine(Object username, Object when);

  /// No description provided for @gridView.
  ///
  /// In en, this message translates to:
  /// **'Grid view'**
  String get gridView;

  /// No description provided for @searchProjects.
  ///
  /// In en, this message translates to:
  /// **'Search projects'**
  String get searchProjects;

  /// No description provided for @sortProjects.
  ///
  /// In en, this message translates to:
  /// **'Sort projects'**
  String get sortProjects;

  /// No description provided for @sortCreated.
  ///
  /// In en, this message translates to:
  /// **'Created date'**
  String get sortCreated;

  /// No description provided for @sortActivity.
  ///
  /// In en, this message translates to:
  /// **'Last activity'**
  String get sortActivity;

  /// No description provided for @pinProject.
  ///
  /// In en, this message translates to:
  /// **'Pin project'**
  String get pinProject;

  /// No description provided for @unpinProject.
  ///
  /// In en, this message translates to:
  /// **'Unpin project'**
  String get unpinProject;

  /// No description provided for @preload.
  ///
  /// In en, this message translates to:
  /// **'Preload'**
  String get preload;

  /// No description provided for @listView.
  ///
  /// In en, this message translates to:
  /// **'List view'**
  String get listView;

  /// No description provided for @noAccounts.
  ///
  /// In en, this message translates to:
  /// **'No accounts'**
  String get noAccounts;

  /// No description provided for @nothingRecorded.
  ///
  /// In en, this message translates to:
  /// **'Nothing recorded yet.'**
  String get nothingRecorded;

  /// No description provided for @newNode.
  ///
  /// In en, this message translates to:
  /// **'New render API key'**
  String get newNode;

  /// No description provided for @nodeName.
  ///
  /// In en, this message translates to:
  /// **'API key name'**
  String get nodeName;

  /// No description provided for @nodeCreatedTitle.
  ///
  /// In en, this message translates to:
  /// **'Render API key \"{name}\" created'**
  String nodeCreatedTitle(Object name);

  /// No description provided for @nodeTokenNote.
  ///
  /// In en, this message translates to:
  /// **'Save this API key, it is shown once. Start the node with:'**
  String get nodeTokenNote;

  /// No description provided for @internalNodeName.
  ///
  /// In en, this message translates to:
  /// **'This server'**
  String get internalNodeName;

  /// No description provided for @internalNodeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Runs on this server'**
  String get internalNodeSubtitle;

  /// No description provided for @noNodes.
  ///
  /// In en, this message translates to:
  /// **'No render nodes.'**
  String get noNodes;

  /// No description provided for @lastSeen.
  ///
  /// In en, this message translates to:
  /// **'last seen {when}'**
  String lastSeen(Object when);

  /// No description provided for @deleteNode.
  ///
  /// In en, this message translates to:
  /// **'Delete node'**
  String get deleteNode;

  /// No description provided for @deleteNodeBody.
  ///
  /// In en, this message translates to:
  /// **'Delete node \"{name}\"?'**
  String deleteNodeBody(Object name);

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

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

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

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

  /// No description provided for @changePassword.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get changePassword;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPassword;

  /// No description provided for @passwordChanged.
  ///
  /// In en, this message translates to:
  /// **'Password changed'**
  String get passwordChanged;

  /// No description provided for @serverSection.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get serverSection;

  /// No description provided for @videosEnabled.
  ///
  /// In en, this message translates to:
  /// **'Videos tab'**
  String get videosEnabled;

  /// No description provided for @videosEnabledHint.
  ///
  /// In en, this message translates to:
  /// **'Let everyone browse shared videos and choose whether to show them on WFM.'**
  String get videosEnabledHint;

  /// No description provided for @pagesSection.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get pagesSection;

  /// No description provided for @pagesSectionHint.
  ///
  /// In en, this message translates to:
  /// **'Choose which pages people can open. Projects, notifications, queue, and settings stay available.'**
  String get pagesSectionHint;

  /// No description provided for @homeEnabled.
  ///
  /// In en, this message translates to:
  /// **'Home tab'**
  String get homeEnabled;

  /// No description provided for @homeEnabledHint.
  ///
  /// In en, this message translates to:
  /// **'Show the Home page.'**
  String get homeEnabledHint;

  /// No description provided for @sharedEnabled.
  ///
  /// In en, this message translates to:
  /// **'Shared tab'**
  String get sharedEnabled;

  /// No description provided for @sharedEnabledHint.
  ///
  /// In en, this message translates to:
  /// **'Show projects that were shared with people.'**
  String get sharedEnabledHint;

  /// No description provided for @announcementsEnabled.
  ///
  /// In en, this message translates to:
  /// **'Announcements tab'**
  String get announcementsEnabled;

  /// No description provided for @announcementsEnabledHint.
  ///
  /// In en, this message translates to:
  /// **'Show announcements.'**
  String get announcementsEnabledHint;

  /// No description provided for @manageEnabled.
  ///
  /// In en, this message translates to:
  /// **'Manage tab'**
  String get manageEnabled;

  /// No description provided for @manageEnabledHint.
  ///
  /// In en, this message translates to:
  /// **'Show account and server management.'**
  String get manageEnabledHint;

  /// No description provided for @logsPageEnabled.
  ///
  /// In en, this message translates to:
  /// **'Server logs tab'**
  String get logsPageEnabled;

  /// No description provided for @logsPageEnabledHint.
  ///
  /// In en, this message translates to:
  /// **'Show the server logs page.'**
  String get logsPageEnabledHint;

  /// No description provided for @downloadsEnabled.
  ///
  /// In en, this message translates to:
  /// **'Downloads tab'**
  String get downloadsEnabled;

  /// No description provided for @downloadsEnabledHint.
  ///
  /// In en, this message translates to:
  /// **'Show desktop and mobile downloads.'**
  String get downloadsEnabledHint;

  /// No description provided for @trustedProxiesHelp.
  ///
  /// In en, this message translates to:
  /// **'X-Forwarded-For is only trusted from these addresses. Leave empty unless the server sits behind a reverse proxy.'**
  String get trustedProxiesHelp;

  /// No description provided for @enforceHttps.
  ///
  /// In en, this message translates to:
  /// **'Require HTTPS'**
  String get enforceHttps;

  /// No description provided for @enforceHttpsHint.
  ///
  /// In en, this message translates to:
  /// **'Redirect all HTTP traffic to HTTPS. Behind a reverse proxy, add it to trusted proxies first.'**
  String get enforceHttpsHint;

  /// No description provided for @enforceHttpsLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked by the server configuration (WFM_ENFORCE_HTTPS).'**
  String get enforceHttpsLocked;

  /// No description provided for @allowOutdatedWebClients.
  ///
  /// In en, this message translates to:
  /// **'Allow outdated web clients'**
  String get allowOutdatedWebClients;

  /// No description provided for @allowOutdatedDesktopClients.
  ///
  /// In en, this message translates to:
  /// **'Allow outdated desktop clients'**
  String get allowOutdatedDesktopClients;

  /// No description provided for @allowOutdatedMobileClients.
  ///
  /// In en, this message translates to:
  /// **'Allow outdated mobile clients'**
  String get allowOutdatedMobileClients;

  /// No description provided for @allowOutdatedClientsHint.
  ///
  /// In en, this message translates to:
  /// **'Let apps running an older release connect anyway. Turn this off once everyone has updated.'**
  String get allowOutdatedClientsHint;

  /// No description provided for @backupLimit.
  ///
  /// In en, this message translates to:
  /// **'Maximum project backups per project (default 5)'**
  String get backupLimit;

  /// No description provided for @createBackup.
  ///
  /// In en, this message translates to:
  /// **'Create backup'**
  String get createBackup;

  /// No description provided for @backupCreated.
  ///
  /// In en, this message translates to:
  /// **'Backup created'**
  String get backupCreated;

  /// No description provided for @backupNothingToSave.
  ///
  /// In en, this message translates to:
  /// **'Nothing to back up yet.'**
  String get backupNothingToSave;

  /// No description provided for @backupLimitReached.
  ///
  /// In en, this message translates to:
  /// **'The backup limit ({limit}) has been reached. Overwrite the oldest backup?'**
  String backupLimitReached(Object limit);

  /// No description provided for @settingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Settings saved'**
  String get settingsSaved;

  /// No description provided for @checkUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkUpdates;

  /// No description provided for @checking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get checking;

  /// No description provided for @upToDate.
  ///
  /// In en, this message translates to:
  /// **'WFM is up to date (v{version})'**
  String upToDate(Object version);

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available: {version}'**
  String updateAvailable(Object version);

  /// No description provided for @checkFailed.
  ///
  /// In en, this message translates to:
  /// **'Update check failed'**
  String get checkFailed;

  /// No description provided for @viewRelease.
  ///
  /// In en, this message translates to:
  /// **'View release'**
  String get viewRelease;

  /// No description provided for @versionLabel.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String versionLabel(Object version);

  /// No description provided for @never.
  ///
  /// In en, this message translates to:
  /// **'never'**
  String get never;

  /// No description provided for @justNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get justNow;

  /// No description provided for @minutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}m ago'**
  String minutesAgo(Object count);

  /// No description provided for @hoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}h ago'**
  String hoursAgo(Object count);

  /// No description provided for @daysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}d ago'**
  String daysAgo(Object count);

  /// No description provided for @weeksAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}w ago'**
  String weeksAgo(Object count);

  /// No description provided for @monthsAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}mo ago'**
  String monthsAgo(Object count);

  /// No description provided for @yearsAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}y ago'**
  String yearsAgo(Object count);

  /// No description provided for @renderMode.
  ///
  /// In en, this message translates to:
  /// **'Render on'**
  String get renderMode;

  /// No description provided for @renderLowImpact.
  ///
  /// In en, this message translates to:
  /// **'Low impact mode'**
  String get renderLowImpact;

  /// No description provided for @renderLowImpactHint.
  ///
  /// In en, this message translates to:
  /// **'Uses fewer CPU cores so your PC stays responsive. Rendering takes longer.'**
  String get renderLowImpactHint;

  /// No description provided for @renderOnServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get renderOnServer;

  /// No description provided for @renderNameTaken.
  ///
  /// In en, this message translates to:
  /// **'Name already in use'**
  String get renderNameTaken;

  /// No description provided for @renderNameTakenBody.
  ///
  /// In en, this message translates to:
  /// **'A render named \"{name}\" already exists. Overwriting it will wipe the old render.'**
  String renderNameTakenBody(Object name);

  /// No description provided for @overwrite.
  ///
  /// In en, this message translates to:
  /// **'Overwrite'**
  String get overwrite;

  /// No description provided for @useOtherName.
  ///
  /// In en, this message translates to:
  /// **'Use \"{name}\"'**
  String useOtherName(Object name);

  /// No description provided for @sequence.
  ///
  /// In en, this message translates to:
  /// **'Sequence'**
  String get sequence;

  /// No description provided for @chooseSequence.
  ///
  /// In en, this message translates to:
  /// **'Choose a sequence'**
  String get chooseSequence;

  /// No description provided for @matchSource.
  ///
  /// In en, this message translates to:
  /// **'Match source'**
  String get matchSource;

  /// No description provided for @outputFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get outputFormat;

  /// No description provided for @exportFormats.
  ///
  /// In en, this message translates to:
  /// **'Export formats'**
  String get exportFormats;

  /// No description provided for @renderFormatsFor.
  ///
  /// In en, this message translates to:
  /// **'Export formats for {node}'**
  String renderFormatsFor(Object node);

  /// No description provided for @renderFormatsUnknown.
  ///
  /// In en, this message translates to:
  /// **'No export format report is available yet.'**
  String get renderFormatsUnknown;

  /// No description provided for @renderFormatsProbeError.
  ///
  /// In en, this message translates to:
  /// **'Could not probe export formats: {error}'**
  String renderFormatsProbeError(Object error);

  /// No description provided for @renderFormatsAvailableCount.
  ///
  /// In en, this message translates to:
  /// **'{available} of {total} export formats available'**
  String renderFormatsAvailableCount(Object available, Object total);

  /// No description provided for @availableFormats.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get availableFormats;

  /// No description provided for @unavailableFormats.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get unavailableFormats;

  /// No description provided for @renderFormatVideoAudio.
  ///
  /// In en, this message translates to:
  /// **'Video and audio'**
  String get renderFormatVideoAudio;

  /// No description provided for @renderFormatVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get renderFormatVideo;

  /// No description provided for @renderFormatAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get renderFormatAudio;

  /// No description provided for @renderFormatImageSequence.
  ///
  /// In en, this message translates to:
  /// **'Image sequence'**
  String get renderFormatImageSequence;

  /// No description provided for @serverExportFormats.
  ///
  /// In en, this message translates to:
  /// **'Server export formats'**
  String get serverExportFormats;

  /// No description provided for @renderServerFormatUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No active server render node reports {format} as available.'**
  String renderServerFormatUnavailable(Object format);

  /// No description provided for @exportRange.
  ///
  /// In en, this message translates to:
  /// **'Range'**
  String get exportRange;

  /// No description provided for @rangeEntire.
  ///
  /// In en, this message translates to:
  /// **'Entire sequence'**
  String get rangeEntire;

  /// No description provided for @rangeEntireSequence.
  ///
  /// In en, this message translates to:
  /// **'Entire sequence: {name}'**
  String rangeEntireSequence(Object name);

  /// No description provided for @rangeInOut.
  ///
  /// In en, this message translates to:
  /// **'In/out'**
  String get rangeInOut;

  /// No description provided for @rangeWorkArea.
  ///
  /// In en, this message translates to:
  /// **'Work area'**
  String get rangeWorkArea;

  /// No description provided for @rangeCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get rangeCustom;

  /// No description provided for @rangeStart.
  ///
  /// In en, this message translates to:
  /// **'Start (seconds)'**
  String get rangeStart;

  /// No description provided for @rangeEnd.
  ///
  /// In en, this message translates to:
  /// **'End (seconds)'**
  String get rangeEnd;

  /// No description provided for @rangeNeedTimes.
  ///
  /// In en, this message translates to:
  /// **'Enter the range start and end in seconds'**
  String get rangeNeedTimes;

  /// No description provided for @renderAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get renderAudio;

  /// No description provided for @preset.
  ///
  /// In en, this message translates to:
  /// **'Preset (optional)'**
  String get preset;

  /// No description provided for @advancedOptions.
  ///
  /// In en, this message translates to:
  /// **'Advanced options'**
  String get advancedOptions;

  /// No description provided for @openInFilmcraftFirst.
  ///
  /// In en, this message translates to:
  /// **'Open this project in FilmCraft once so it can be rendered.'**
  String get openInFilmcraftFirst;

  /// No description provided for @noSequences.
  ///
  /// In en, this message translates to:
  /// **'This project has no sequences to export.'**
  String get noSequences;

  /// No description provided for @quality.
  ///
  /// In en, this message translates to:
  /// **'Quality (0-100)'**
  String get quality;

  /// No description provided for @bitrateKbps.
  ///
  /// In en, this message translates to:
  /// **'Bitrate (kbps)'**
  String get bitrateKbps;

  /// No description provided for @crf.
  ///
  /// In en, this message translates to:
  /// **'CRF'**
  String get crf;

  /// No description provided for @bitrateMode.
  ///
  /// In en, this message translates to:
  /// **'Bitrate mode'**
  String get bitrateMode;

  /// No description provided for @audioCodec.
  ///
  /// In en, this message translates to:
  /// **'Audio codec'**
  String get audioCodec;

  /// No description provided for @flacLevel.
  ///
  /// In en, this message translates to:
  /// **'FLAC level'**
  String get flacLevel;

  /// No description provided for @hardwareEncoding.
  ///
  /// In en, this message translates to:
  /// **'Hardware encoding'**
  String get hardwareEncoding;

  /// No description provided for @renderScale.
  ///
  /// In en, this message translates to:
  /// **'Scale'**
  String get renderScale;

  /// No description provided for @loudnessLufs.
  ///
  /// In en, this message translates to:
  /// **'Loudness (LUFS)'**
  String get loudnessLufs;

  /// No description provided for @h264Profile.
  ///
  /// In en, this message translates to:
  /// **'H.264 profile'**
  String get h264Profile;

  /// No description provided for @h264IntraOnly.
  ///
  /// In en, this message translates to:
  /// **'H.264 intra-only'**
  String get h264IntraOnly;

  /// No description provided for @proresProfile.
  ///
  /// In en, this message translates to:
  /// **'ProRes profile'**
  String get proresProfile;

  /// No description provided for @dnxProfile.
  ///
  /// In en, this message translates to:
  /// **'DNx profile'**
  String get dnxProfile;

  /// No description provided for @apvProfile.
  ///
  /// In en, this message translates to:
  /// **'APV profile'**
  String get apvProfile;

  /// No description provided for @mxfVideoCodec.
  ///
  /// In en, this message translates to:
  /// **'MXF video codec'**
  String get mxfVideoCodec;

  /// No description provided for @burnCaptions.
  ///
  /// In en, this message translates to:
  /// **'Burn captions'**
  String get burnCaptions;

  /// No description provided for @alphaChannel.
  ///
  /// In en, this message translates to:
  /// **'Alpha channel'**
  String get alphaChannel;

  /// No description provided for @exrCompression.
  ///
  /// In en, this message translates to:
  /// **'EXR compression'**
  String get exrCompression;

  /// No description provided for @captionSidecar.
  ///
  /// In en, this message translates to:
  /// **'Caption sidecar'**
  String get captionSidecar;

  /// No description provided for @extraParams.
  ///
  /// In en, this message translates to:
  /// **'Extra export params (JSON)'**
  String get extraParams;

  /// No description provided for @invalidJson.
  ///
  /// In en, this message translates to:
  /// **'Invalid JSON'**
  String get invalidJson;

  /// No description provided for @defaultOption.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get defaultOption;

  /// No description provided for @serverUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the server: {error}'**
  String serverUnreachable(Object error);

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @license.
  ///
  /// In en, this message translates to:
  /// **'License'**
  String get license;

  /// No description provided for @licenseAgpl.
  ///
  /// In en, this message translates to:
  /// **'Licensed under AGPL-3.0'**
  String get licenseAgpl;

  /// No description provided for @viewOnGitlab.
  ///
  /// In en, this message translates to:
  /// **'View on GitLab'**
  String get viewOnGitlab;

  /// No description provided for @loadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get loadMore;

  /// No description provided for @deleteRenderBody.
  ///
  /// In en, this message translates to:
  /// **'Delete the \"{name}\" render? Its exported files stay in the project.'**
  String deleteRenderBody(Object name);

  /// No description provided for @sessions.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get sessions;

  /// No description provided for @currentSession.
  ///
  /// In en, this message translates to:
  /// **'This session'**
  String get currentSession;

  /// No description provided for @revoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get revoke;

  /// No description provided for @revokeSessionBody.
  ///
  /// In en, this message translates to:
  /// **'Sign out this session?'**
  String get revokeSessionBody;

  /// No description provided for @sessionLastSeen.
  ///
  /// In en, this message translates to:
  /// **'Last seen {time}'**
  String sessionLastSeen(Object time);

  /// No description provided for @readOnly.
  ///
  /// In en, this message translates to:
  /// **'Read only'**
  String get readOnly;

  /// No description provided for @takeOver.
  ///
  /// In en, this message translates to:
  /// **'Take ownership'**
  String get takeOver;

  /// No description provided for @takeOverBody.
  ///
  /// In en, this message translates to:
  /// **'Take ownership of {name}?'**
  String takeOverBody(Object name);

  /// No description provided for @ownedBy.
  ///
  /// In en, this message translates to:
  /// **'by {name}'**
  String ownedBy(Object name);

  /// No description provided for @userProjects.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s projects'**
  String userProjects(Object name);

  /// No description provided for @userProjectsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No projects yet.'**
  String get userProjectsEmpty;

  /// No description provided for @selectFiles.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get selectFiles;

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @moveSelected.
  ///
  /// In en, this message translates to:
  /// **'Move selected'**
  String get moveSelected;

  /// No description provided for @deleteSelected.
  ///
  /// In en, this message translates to:
  /// **'Delete selected'**
  String get deleteSelected;

  /// No description provided for @downloadZip.
  ///
  /// In en, this message translates to:
  /// **'Download zip'**
  String get downloadZip;

  /// No description provided for @destFolder.
  ///
  /// In en, this message translates to:
  /// **'Destination folder'**
  String get destFolder;

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{n} selected'**
  String selectedCount(Object n);

  /// No description provided for @changePhoto.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get changePhoto;

  /// No description provided for @photoOptions.
  ///
  /// In en, this message translates to:
  /// **'Photo options'**
  String get photoOptions;

  /// No description provided for @removePhoto.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get removePhoto;

  /// No description provided for @action.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get action;

  /// No description provided for @actor.
  ///
  /// In en, this message translates to:
  /// **'Actor'**
  String get actor;

  /// No description provided for @from.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get from;

  /// No description provided for @to.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get to;

  /// No description provided for @applyFilters.
  ///
  /// In en, this message translates to:
  /// **'Apply filters'**
  String get applyFilters;

  /// No description provided for @clearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get clearFilters;

  /// No description provided for @chunkSize.
  ///
  /// In en, this message translates to:
  /// **'Upload chunk size'**
  String get chunkSize;

  /// No description provided for @chunkSizeCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom…'**
  String get chunkSizeCustom;

  /// No description provided for @chunkSizeMb.
  ///
  /// In en, this message translates to:
  /// **'Size in MB'**
  String get chunkSizeMb;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @invite.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get invite;

  /// No description provided for @newInvite.
  ///
  /// In en, this message translates to:
  /// **'New invite'**
  String get newInvite;

  /// No description provided for @inviteReady.
  ///
  /// In en, this message translates to:
  /// **'Invite ready'**
  String get inviteReady;

  /// No description provided for @inviteUrl.
  ///
  /// In en, this message translates to:
  /// **'Invite link'**
  String get inviteUrl;

  /// No description provided for @inviteCode.
  ///
  /// In en, this message translates to:
  /// **'Invite code'**
  String get inviteCode;

  /// No description provided for @inviteEmail.
  ///
  /// In en, this message translates to:
  /// **'Email body'**
  String get inviteEmail;

  /// No description provided for @inviteEmailBody.
  ///
  /// In en, this message translates to:
  /// **'You have been invited to WFM. Sign up here: {url}'**
  String inviteEmailBody(Object url);

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @invites.
  ///
  /// In en, this message translates to:
  /// **'Invites'**
  String get invites;

  /// No description provided for @used.
  ///
  /// In en, this message translates to:
  /// **'Used'**
  String get used;

  /// No description provided for @expired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get expired;

  /// No description provided for @pending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get pending;

  /// No description provided for @usernameOptional.
  ///
  /// In en, this message translates to:
  /// **'Username (optional)'**
  String get usernameOptional;

  /// No description provided for @nameOptional.
  ///
  /// In en, this message translates to:
  /// **'Name (optional)'**
  String get nameOptional;

  /// No description provided for @inviteSignup.
  ///
  /// In en, this message translates to:
  /// **'Create your account'**
  String get inviteSignup;

  /// No description provided for @signUp.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get signUp;

  /// No description provided for @confirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPassword;

  /// No description provided for @passwordsMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordsMismatch;

  /// No description provided for @revoked.
  ///
  /// In en, this message translates to:
  /// **'Revoked'**
  String get revoked;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @shareProject.
  ///
  /// In en, this message translates to:
  /// **'Share project'**
  String get shareProject;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @canView.
  ///
  /// In en, this message translates to:
  /// **'Can view'**
  String get canView;

  /// No description provided for @canEdit.
  ///
  /// In en, this message translates to:
  /// **'Can edit'**
  String get canEdit;

  /// No description provided for @accepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get accepted;

  /// No description provided for @declined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get declined;

  /// No description provided for @accept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get accept;

  /// No description provided for @decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get decline;

  /// No description provided for @shareInviteFrom.
  ///
  /// In en, this message translates to:
  /// **'Invited by {user} · {level}'**
  String shareInviteFrom(Object level, Object user);

  /// No description provided for @navShared.
  ///
  /// In en, this message translates to:
  /// **'Shared with me'**
  String get navShared;

  /// No description provided for @pendingInvites.
  ///
  /// In en, this message translates to:
  /// **'Pending invites'**
  String get pendingInvites;

  /// No description provided for @sharedProjects.
  ///
  /// In en, this message translates to:
  /// **'Shared projects'**
  String get sharedProjects;

  /// No description provided for @sharedWithYou.
  ///
  /// In en, this message translates to:
  /// **'Shared with you'**
  String get sharedWithYou;

  /// No description provided for @studentProject.
  ///
  /// In en, this message translates to:
  /// **'Student project'**
  String get studentProject;

  /// No description provided for @noShares.
  ///
  /// In en, this message translates to:
  /// **'Nothing shared with you yet. Projects others share with you appear here.'**
  String get noShares;

  /// No description provided for @autoShares.
  ///
  /// In en, this message translates to:
  /// **'Auto-share'**
  String get autoShares;

  /// No description provided for @autoSharesHint.
  ///
  /// In en, this message translates to:
  /// **'These people are invited to every new project your students create.'**
  String get autoSharesHint;

  /// No description provided for @autoShareAdd.
  ///
  /// In en, this message translates to:
  /// **'Add auto-share'**
  String get autoShareAdd;

  /// No description provided for @quotaMb.
  ///
  /// In en, this message translates to:
  /// **'Storage quota (MB)'**
  String get quotaMb;

  /// No description provided for @quotaMbHint.
  ///
  /// In en, this message translates to:
  /// **'Leave empty for unlimited'**
  String get quotaMbHint;

  /// No description provided for @storageUsed.
  ///
  /// In en, this message translates to:
  /// **'{used} of {quota} used'**
  String storageUsed(Object used, Object quota);

  /// No description provided for @navNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get navNotifications;

  /// No description provided for @noNotifications.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet'**
  String get noNotifications;

  /// No description provided for @noSessions.
  ///
  /// In en, this message translates to:
  /// **'No sessions yet.'**
  String get noSessions;

  /// No description provided for @markAllRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get markAllRead;

  /// No description provided for @deleteAllNotifications.
  ///
  /// In en, this message translates to:
  /// **'Delete all'**
  String get deleteAllNotifications;

  /// No description provided for @deleteAllNotificationsConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete all notifications? This cannot be undone.'**
  String get deleteAllNotificationsConfirm;

  /// No description provided for @dismissNotification.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismissNotification;

  /// No description provided for @notifShareInvite.
  ///
  /// In en, this message translates to:
  /// **'{from} invited you to {project}'**
  String notifShareInvite(Object from, Object project);

  /// No description provided for @notifShareAuto.
  ///
  /// In en, this message translates to:
  /// **'{from} shared {project} with you'**
  String notifShareAuto(Object from, Object project);

  /// No description provided for @notifShareAccepted.
  ///
  /// In en, this message translates to:
  /// **'{from} accepted your invite to {project}'**
  String notifShareAccepted(Object from, Object project);

  /// No description provided for @notifShareDeclined.
  ///
  /// In en, this message translates to:
  /// **'{from} declined your invite to {project}'**
  String notifShareDeclined(Object from, Object project);

  /// No description provided for @notifRenderDone.
  ///
  /// In en, this message translates to:
  /// **'Render finished: {name} in {project}'**
  String notifRenderDone(Object name, Object project);

  /// No description provided for @notifRenderFailed.
  ///
  /// In en, this message translates to:
  /// **'Render failed: {name} in {project}'**
  String notifRenderFailed(Object name, Object project);

  /// No description provided for @notifNodeOffline.
  ///
  /// In en, this message translates to:
  /// **'Render node {name} went offline'**
  String notifNodeOffline(Object name);

  /// No description provided for @shareLinks.
  ///
  /// In en, this message translates to:
  /// **'Share links'**
  String get shareLinks;

  /// No description provided for @createLink.
  ///
  /// In en, this message translates to:
  /// **'Create link'**
  String get createLink;

  /// No description provided for @scopeProject.
  ///
  /// In en, this message translates to:
  /// **'Whole project'**
  String get scopeProject;

  /// No description provided for @scopeRenders.
  ///
  /// In en, this message translates to:
  /// **'Renders only'**
  String get scopeRenders;

  /// No description provided for @expiryNever.
  ///
  /// In en, this message translates to:
  /// **'Never expires'**
  String get expiryNever;

  /// No description provided for @expiryDay.
  ///
  /// In en, this message translates to:
  /// **'1 day'**
  String get expiryDay;

  /// No description provided for @expiryWeek.
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get expiryWeek;

  /// No description provided for @expiryMonth.
  ///
  /// In en, this message translates to:
  /// **'30 days'**
  String get expiryMonth;

  /// No description provided for @linkExpires.
  ///
  /// In en, this message translates to:
  /// **'Expires {when}'**
  String linkExpires(Object when);

  /// No description provided for @linkEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing to show'**
  String get linkEmpty;

  /// No description provided for @linkRendersOnly.
  ///
  /// In en, this message translates to:
  /// **'Renders only'**
  String get linkRendersOnly;

  /// No description provided for @duplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicate;

  /// No description provided for @saveCopy.
  ///
  /// In en, this message translates to:
  /// **'Save a copy'**
  String get saveCopy;

  /// No description provided for @useTemplate.
  ///
  /// In en, this message translates to:
  /// **'Use template'**
  String get useTemplate;

  /// No description provided for @template.
  ///
  /// In en, this message translates to:
  /// **'Template'**
  String get template;

  /// No description provided for @markTemplate.
  ///
  /// In en, this message translates to:
  /// **'Mark as template'**
  String get markTemplate;

  /// No description provided for @unmarkTemplate.
  ///
  /// In en, this message translates to:
  /// **'Unmark template'**
  String get unmarkTemplate;

  /// No description provided for @projectDuplicated.
  ///
  /// In en, this message translates to:
  /// **'Copy created'**
  String get projectDuplicated;

  /// No description provided for @projectPreloaded.
  ///
  /// In en, this message translates to:
  /// **'Project preloaded'**
  String get projectPreloaded;

  /// No description provided for @preloadBusy.
  ///
  /// In en, this message translates to:
  /// **'Close the editor before preloading this project.'**
  String get preloadBusy;

  /// No description provided for @projectGone.
  ///
  /// In en, this message translates to:
  /// **'This project no longer exists.'**
  String get projectGone;

  /// No description provided for @comments.
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get comments;

  /// No description provided for @noComments.
  ///
  /// In en, this message translates to:
  /// **'No comments yet'**
  String get noComments;

  /// No description provided for @writeComment.
  ///
  /// In en, this message translates to:
  /// **'Write a comment'**
  String get writeComment;

  /// No description provided for @editComment.
  ///
  /// In en, this message translates to:
  /// **'Edit comment'**
  String get editComment;

  /// No description provided for @edited.
  ///
  /// In en, this message translates to:
  /// **'edited'**
  String get edited;

  /// No description provided for @submitForReview.
  ///
  /// In en, this message translates to:
  /// **'Submit for review'**
  String get submitForReview;

  /// No description provided for @withdrawSubmission.
  ///
  /// In en, this message translates to:
  /// **'Withdraw submission'**
  String get withdrawSubmission;

  /// No description provided for @markReviewed.
  ///
  /// In en, this message translates to:
  /// **'Mark reviewed'**
  String get markReviewed;

  /// No description provided for @returnToDraft.
  ///
  /// In en, this message translates to:
  /// **'Return to draft'**
  String get returnToDraft;

  /// No description provided for @statusSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Submitted'**
  String get statusSubmitted;

  /// No description provided for @statusReviewed.
  ///
  /// In en, this message translates to:
  /// **'Reviewed'**
  String get statusReviewed;

  /// No description provided for @notifCoTeacher.
  ///
  /// In en, this message translates to:
  /// **'{from} added you as a co-teacher of {name}'**
  String notifCoTeacher(Object from, Object name);

  /// No description provided for @notifComment.
  ///
  /// In en, this message translates to:
  /// **'{from} commented on {project}'**
  String notifComment(Object from, Object project);

  /// No description provided for @notifSubmitted.
  ///
  /// In en, this message translates to:
  /// **'{from} submitted {project} for review'**
  String notifSubmitted(Object from, Object project);

  /// No description provided for @notifReviewed.
  ///
  /// In en, this message translates to:
  /// **'{from} marked {project} reviewed'**
  String notifReviewed(Object from, Object project);

  /// No description provided for @notifReturned.
  ///
  /// In en, this message translates to:
  /// **'{from} returned {project} to draft'**
  String notifReturned(Object from, Object project);

  /// No description provided for @editors.
  ///
  /// In en, this message translates to:
  /// **'Editors'**
  String get editors;

  /// No description provided for @filmcraftShortcuts.
  ///
  /// In en, this message translates to:
  /// **'FilmCraft shortcuts'**
  String get filmcraftShortcuts;

  /// No description provided for @scriptcraftShortcuts.
  ///
  /// In en, this message translates to:
  /// **'ScriptCraft shortcuts'**
  String get scriptcraftShortcuts;

  /// No description provided for @deckcraftShortcuts.
  ///
  /// In en, this message translates to:
  /// **'DeckCraft shortcuts'**
  String get deckcraftShortcuts;

  /// No description provided for @searchShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Search actions'**
  String get searchShortcuts;

  /// No description provided for @pressShortcut.
  ///
  /// In en, this message translates to:
  /// **'Press the new shortcut'**
  String get pressShortcut;

  /// No description provided for @shortcutConflict.
  ///
  /// In en, this message translates to:
  /// **'Already used by {action}'**
  String shortcutConflict(Object action);

  /// No description provided for @clearShortcut.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearShortcut;

  /// No description provided for @unbound.
  ///
  /// In en, this message translates to:
  /// **'Unbound'**
  String get unbound;

  /// No description provided for @resetToDefault.
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get resetToDefault;

  /// No description provided for @resetAllShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Reset all shortcuts'**
  String get resetAllShortcuts;

  /// No description provided for @resetAllShortcutsBody.
  ///
  /// In en, this message translates to:
  /// **'Restore every shortcut to its default?'**
  String get resetAllShortcutsBody;

  /// No description provided for @unsupportedUploadType.
  ///
  /// In en, this message translates to:
  /// **'File type isn\'t allowed: {names}'**
  String unsupportedUploadType(Object names);

  /// No description provided for @uploadFrom.
  ///
  /// In en, this message translates to:
  /// **'Upload from'**
  String get uploadFrom;

  /// No description provided for @photoLibrary.
  ///
  /// In en, this message translates to:
  /// **'Photo library'**
  String get photoLibrary;

  /// No description provided for @browseFiles.
  ///
  /// In en, this message translates to:
  /// **'Browse files'**
  String get browseFiles;

  /// No description provided for @assign.
  ///
  /// In en, this message translates to:
  /// **'Assign'**
  String get assign;

  /// No description provided for @assignProject.
  ///
  /// In en, this message translates to:
  /// **'Assign to students'**
  String get assignProject;

  /// No description provided for @assignment.
  ///
  /// In en, this message translates to:
  /// **'Assignment'**
  String get assignment;

  /// No description provided for @dueDate.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get dueDate;

  /// No description provided for @noDueDate.
  ///
  /// In en, this message translates to:
  /// **'No due date'**
  String get noDueDate;

  /// No description provided for @allowWithdraw.
  ///
  /// In en, this message translates to:
  /// **'Allow unsubmission'**
  String get allowWithdraw;

  /// No description provided for @maxSubmissions.
  ///
  /// In en, this message translates to:
  /// **'Max submissions (0 = unlimited)'**
  String get maxSubmissions;

  /// No description provided for @hiddenFromStudents.
  ///
  /// In en, this message translates to:
  /// **'Hidden from students'**
  String get hiddenFromStudents;

  /// No description provided for @lockedForStudents.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get lockedForStudents;

  /// No description provided for @submissions.
  ///
  /// In en, this message translates to:
  /// **'Submissions'**
  String get submissions;

  /// No description provided for @attemptsUsed.
  ///
  /// In en, this message translates to:
  /// **'{used} of {max} attempts'**
  String attemptsUsed(Object max, Object used);

  /// No description provided for @overdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get overdue;

  /// No description provided for @unassign.
  ///
  /// In en, this message translates to:
  /// **'Remove assignment'**
  String get unassign;

  /// No description provided for @unassignBody.
  ///
  /// In en, this message translates to:
  /// **'Remove this assignment? Student copies stay as ordinary projects.'**
  String get unassignBody;

  /// No description provided for @noStudents.
  ///
  /// In en, this message translates to:
  /// **'No students to assign'**
  String get noStudents;

  /// No description provided for @lateSubmission.
  ///
  /// In en, this message translates to:
  /// **'late'**
  String get lateSubmission;

  /// No description provided for @assignedToYou.
  ///
  /// In en, this message translates to:
  /// **'Assigned to you'**
  String get assignedToYou;

  /// No description provided for @dueNow.
  ///
  /// In en, this message translates to:
  /// **'due now'**
  String get dueNow;

  /// No description provided for @inMinutes.
  ///
  /// In en, this message translates to:
  /// **'in {count}m'**
  String inMinutes(Object count);

  /// No description provided for @inHours.
  ///
  /// In en, this message translates to:
  /// **'in {count}h'**
  String inHours(Object count);

  /// No description provided for @inDays.
  ///
  /// In en, this message translates to:
  /// **'in {count}d'**
  String inDays(Object count);

  /// No description provided for @notStarted.
  ///
  /// In en, this message translates to:
  /// **'Not started'**
  String get notStarted;

  /// No description provided for @inProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get inProgress;

  /// No description provided for @inviteUsedBy.
  ///
  /// In en, this message translates to:
  /// **'Used by {name}'**
  String inviteUsedBy(Object name);

  /// No description provided for @wipeAudit.
  ///
  /// In en, this message translates to:
  /// **'Wipe logs'**
  String get wipeAudit;

  /// No description provided for @wipeAuditBody.
  ///
  /// In en, this message translates to:
  /// **'Delete every entry in this activity log? This cannot be undone.'**
  String get wipeAuditBody;

  /// No description provided for @nodeSetupHint.
  ///
  /// In en, this message translates to:
  /// **'Install WFM on another machine, create a render API key here, then run the command it shows. The node polls this server for render jobs.'**
  String get nodeSetupHint;

  /// No description provided for @nodeGuide.
  ///
  /// In en, this message translates to:
  /// **'Setup guide'**
  String get nodeGuide;

  /// No description provided for @storage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get storage;

  /// No description provided for @storageMedia.
  ///
  /// In en, this message translates to:
  /// **'Media storage'**
  String get storageMedia;

  /// No description provided for @storageDatabase.
  ///
  /// In en, this message translates to:
  /// **'Database'**
  String get storageDatabase;

  /// No description provided for @storageNoUsers.
  ///
  /// In en, this message translates to:
  /// **'No one is using storage yet.'**
  String get storageNoUsers;

  /// No description provided for @storageResync.
  ///
  /// In en, this message translates to:
  /// **'Resync nodes'**
  String get storageResync;

  /// No description provided for @storageResyncDone.
  ///
  /// In en, this message translates to:
  /// **'Checked {checked} objects, copied {copied}.'**
  String storageResyncDone(Object checked, Object copied);

  /// No description provided for @openSubmissions.
  ///
  /// In en, this message translates to:
  /// **'Open submissions'**
  String get openSubmissions;

  /// No description provided for @closeSubmissions.
  ///
  /// In en, this message translates to:
  /// **'Close submissions'**
  String get closeSubmissions;

  /// No description provided for @submitConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Submit {name} for review?'**
  String submitConfirmBody(Object name);

  /// No description provided for @reply.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get reply;

  /// No description provided for @replyingTo.
  ///
  /// In en, this message translates to:
  /// **'Replying to {name}'**
  String replyingTo(Object name);

  /// No description provided for @writeReply.
  ///
  /// In en, this message translates to:
  /// **'Write a reply'**
  String get writeReply;

  /// No description provided for @notifReply.
  ///
  /// In en, this message translates to:
  /// **'{from} replied to you in {project}'**
  String notifReply(Object from, Object project);

  /// No description provided for @recentProjects.
  ///
  /// In en, this message translates to:
  /// **'Recent projects'**
  String get recentProjects;

  /// No description provided for @latestActivity.
  ///
  /// In en, this message translates to:
  /// **'Latest activity'**
  String get latestActivity;

  /// No description provided for @connect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// No description provided for @connecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get connecting;

  /// No description provided for @connectSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the address of your school\'s WFM server.'**
  String get connectSubtitle;

  /// No description provided for @serverAddress.
  ///
  /// In en, this message translates to:
  /// **'Server address'**
  String get serverAddress;

  /// No description provided for @notAWfmServer.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach a WFM server at that address.'**
  String get notAWfmServer;

  /// No description provided for @updateRequired.
  ///
  /// In en, this message translates to:
  /// **'Update required'**
  String get updateRequired;

  /// No description provided for @updateRequiredBody.
  ///
  /// In en, this message translates to:
  /// **'This server runs WFM {server} but this app is {app}. Update the app to continue.'**
  String updateRequiredBody(Object server, Object app);

  /// No description provided for @updateAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Downloading and checking WFM {version}. The app will close and reopen to finish the update.'**
  String updateAutomatic(Object version);

  /// No description provided for @updateWorking.
  ///
  /// In en, this message translates to:
  /// **'The update is being prepared. Keep this window open.'**
  String get updateWorking;

  /// No description provided for @updateReadyRestart.
  ///
  /// In en, this message translates to:
  /// **'The update is ready. WFM will close, install it, and reopen.'**
  String get updateReadyRestart;

  /// No description provided for @updateAutomaticUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Automatic updating is not available for this installation. Download the update manually instead.'**
  String get updateAutomaticUnavailable;

  /// No description provided for @updateAutomaticFailed.
  ///
  /// In en, this message translates to:
  /// **'Automatic update failed. Download the update manually instead.'**
  String get updateAutomaticFailed;

  /// No description provided for @updateNewerClientBody.
  ///
  /// In en, this message translates to:
  /// **'This server runs WFM {server}, but this app is newer ({app}). Newer apps cannot connect to older servers. Update the server or use a different server.'**
  String updateNewerClientBody(Object server, Object app);

  /// No description provided for @downloadUpdate.
  ///
  /// In en, this message translates to:
  /// **'Download update'**
  String get downloadUpdate;

  /// No description provided for @checkAgain.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get checkAgain;

  /// No description provided for @updateStillRequired.
  ///
  /// In en, this message translates to:
  /// **'The app still doesn\'t match the server\'s version.'**
  String get updateStillRequired;

  /// No description provided for @changeServer.
  ///
  /// In en, this message translates to:
  /// **'Change server'**
  String get changeServer;

  /// No description provided for @editorsInBrowser.
  ///
  /// In en, this message translates to:
  /// **'Open editors in the browser'**
  String get editorsInBrowser;

  /// No description provided for @editorsInBrowserHint.
  ///
  /// In en, this message translates to:
  /// **'Open ScriptCraft and DeckCraft in your default browser instead of an app window.'**
  String get editorsInBrowserHint;

  /// No description provided for @webEditorNoticeTitle.
  ///
  /// In en, this message translates to:
  /// **'FilmCraft in the browser'**
  String get webEditorNoticeTitle;

  /// No description provided for @webEditorNoticeBody.
  ///
  /// In en, this message translates to:
  /// **'The web editor can be slow on bigger projects. For full performance, install the free WFM desktop app from the Downloads page.'**
  String get webEditorNoticeBody;

  /// No description provided for @webEditorNoticeOpen.
  ///
  /// In en, this message translates to:
  /// **'Open in browser'**
  String get webEditorNoticeOpen;

  /// No description provided for @editPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing project…'**
  String get editPreparing;

  /// No description provided for @editLaunching.
  ///
  /// In en, this message translates to:
  /// **'Starting the editor…'**
  String get editLaunching;

  /// No description provided for @editPulling.
  ///
  /// In en, this message translates to:
  /// **'Downloading project files ({done} of {total})'**
  String editPulling(Object done, Object total);

  /// No description provided for @editLockTitle.
  ///
  /// In en, this message translates to:
  /// **'Project is being edited'**
  String get editLockTitle;

  /// No description provided for @editLockHeld.
  ///
  /// In en, this message translates to:
  /// **'{holder} is editing this project right now. Take over editing?'**
  String editLockHeld(Object holder);

  /// No description provided for @editLockLost.
  ///
  /// In en, this message translates to:
  /// **'Editing lock lost. Reopen the project to keep syncing changes.'**
  String get editLockLost;

  /// No description provided for @editAlreadyOpen.
  ///
  /// In en, this message translates to:
  /// **'That project is already open in an editor.'**
  String get editAlreadyOpen;

  /// No description provided for @editDeclined.
  ///
  /// In en, this message translates to:
  /// **'The project is locked by another editor.'**
  String get editDeclined;

  /// No description provided for @editMissing.
  ///
  /// In en, this message translates to:
  /// **'The native editor isn\'t installed with this app.'**
  String get editMissing;

  /// No description provided for @autoShareInvites.
  ///
  /// In en, this message translates to:
  /// **'Auto-share invites'**
  String get autoShareInvites;

  /// No description provided for @autoShareInviteFrom.
  ///
  /// In en, this message translates to:
  /// **'{who} wants to automatically share their new projects with you ({level})'**
  String autoShareInviteFrom(Object who, Object level);

  /// No description provided for @activeAutoShares.
  ///
  /// In en, this message translates to:
  /// **'Auto-share lists'**
  String get activeAutoShares;

  /// No description provided for @autoShareActiveHint.
  ///
  /// In en, this message translates to:
  /// **'New projects by {who} and their students are shared with you ({level})'**
  String autoShareActiveHint(Object who, Object level);

  /// No description provided for @leaveAutoShare.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leaveAutoShare;

  /// No description provided for @leaveAutoShareConfirm.
  ///
  /// In en, this message translates to:
  /// **'Leave this auto-share list? New projects will stop being shared with you.'**
  String get leaveAutoShareConfirm;

  /// No description provided for @leaveShare.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leaveShare;

  /// No description provided for @leaveShareConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove this shared project from your list? The owner will be notified.'**
  String get leaveShareConfirm;

  /// No description provided for @autoSharePending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get autoSharePending;

  /// No description provided for @autoShareAccepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get autoShareAccepted;

  /// No description provided for @autoShareDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get autoShareDeclined;

  /// No description provided for @notifAutoShareInvite.
  ///
  /// In en, this message translates to:
  /// **'{from} wants to automatically share their projects with you'**
  String notifAutoShareInvite(Object from);

  /// No description provided for @notifAutoShareAccepted.
  ///
  /// In en, this message translates to:
  /// **'{from} accepted your auto-share invite'**
  String notifAutoShareAccepted(Object from);

  /// No description provided for @notifAutoShareDeclined.
  ///
  /// In en, this message translates to:
  /// **'{from} declined your auto-share invite'**
  String notifAutoShareDeclined(Object from);

  /// No description provided for @notifShareLeft.
  ///
  /// In en, this message translates to:
  /// **'{from} left {project}'**
  String notifShareLeft(Object from, Object project);

  /// No description provided for @navAnnouncements.
  ///
  /// In en, this message translates to:
  /// **'Announcements'**
  String get navAnnouncements;

  /// No description provided for @newAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'New announcement'**
  String get newAnnouncement;

  /// No description provided for @editAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Edit announcement'**
  String get editAnnouncement;

  /// No description provided for @deleteAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Delete announcement'**
  String get deleteAnnouncement;

  /// No description provided for @deleteAnnouncementConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this announcement and all its comments?'**
  String get deleteAnnouncementConfirm;

  /// No description provided for @announcementTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get announcementTitle;

  /// No description provided for @announcementBody.
  ///
  /// In en, this message translates to:
  /// **'Announcement'**
  String get announcementBody;

  /// No description provided for @markdownHint.
  ///
  /// In en, this message translates to:
  /// **'Markdown formatting is supported.'**
  String get markdownHint;

  /// No description provided for @allowComments.
  ///
  /// In en, this message translates to:
  /// **'Allow comments'**
  String get allowComments;

  /// No description provided for @allowReactions.
  ///
  /// In en, this message translates to:
  /// **'Allow reactions'**
  String get allowReactions;

  /// No description provided for @noAnnouncements.
  ///
  /// In en, this message translates to:
  /// **'No announcements yet.'**
  String get noAnnouncements;

  /// No description provided for @addReaction.
  ///
  /// In en, this message translates to:
  /// **'Add reaction'**
  String get addReaction;

  /// No description provided for @commentCount.
  ///
  /// In en, this message translates to:
  /// **'{count} comments'**
  String commentCount(Object count);

  /// No description provided for @commentsOff.
  ///
  /// In en, this message translates to:
  /// **'Comments are off'**
  String get commentsOff;

  /// No description provided for @editedMark.
  ///
  /// In en, this message translates to:
  /// **'edited'**
  String get editedMark;

  /// No description provided for @deleteComment.
  ///
  /// In en, this message translates to:
  /// **'Delete comment'**
  String get deleteComment;

  /// No description provided for @deleteCommentConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this comment?'**
  String get deleteCommentConfirm;

  /// No description provided for @confirmDeleteComment.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you would like to delete this comment?'**
  String get confirmDeleteComment;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @post.
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get post;

  /// No description provided for @notifAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'{from} posted an announcement: {name}'**
  String notifAnnouncement(Object from, Object name);

  /// No description provided for @notifAnnComment.
  ///
  /// In en, this message translates to:
  /// **'{from} commented on {name}'**
  String notifAnnComment(Object from, Object name);

  /// No description provided for @preferencesSection.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get preferencesSection;

  /// No description provided for @aboutSection.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutSection;

  /// No description provided for @navDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get navDownloads;

  /// No description provided for @downloadsIntro.
  ///
  /// In en, this message translates to:
  /// **'Get the WFM apps ({tag}). Desktop downloads include the craft editors and helper tools.'**
  String downloadsIntro(Object tag);

  /// No description provided for @downloadsDesktopPending.
  ///
  /// In en, this message translates to:
  /// **'Desktop builds for {tag} are not available yet. They usually appear shortly after a release. Check back soon.'**
  String downloadsDesktopPending(Object tag);

  /// No description provided for @downloadsLinux.
  ///
  /// In en, this message translates to:
  /// **'Linux'**
  String get downloadsLinux;

  /// No description provided for @downloadsMacos.
  ///
  /// In en, this message translates to:
  /// **'macOS'**
  String get downloadsMacos;

  /// No description provided for @downloadsWindows.
  ///
  /// In en, this message translates to:
  /// **'Windows'**
  String get downloadsWindows;

  /// No description provided for @downloadsAndroid.
  ///
  /// In en, this message translates to:
  /// **'Android'**
  String get downloadsAndroid;

  /// No description provided for @downloadsIos.
  ///
  /// In en, this message translates to:
  /// **'iOS'**
  String get downloadsIos;

  /// No description provided for @downloadsChooseBuild.
  ///
  /// In en, this message translates to:
  /// **'Choose a build'**
  String get downloadsChooseBuild;

  /// No description provided for @renderWeb.
  ///
  /// In en, this message translates to:
  /// **'Web render'**
  String get renderWeb;

  /// No description provided for @unstable.
  ///
  /// In en, this message translates to:
  /// **'unstable'**
  String get unstable;

  /// No description provided for @renderWebUnstable.
  ///
  /// In en, this message translates to:
  /// **'Web render runs in this browser tab. It is unstable on large projects and the tab must stay open until the render finishes.'**
  String get renderWebUnstable;

  /// No description provided for @storageGate.
  ///
  /// In en, this message translates to:
  /// **'Storage gate'**
  String get storageGate;

  /// No description provided for @storageGateHint.
  ///
  /// In en, this message translates to:
  /// **'Refuse uploads and renders when free space drops below the threshold.'**
  String get storageGateHint;

  /// No description provided for @storageGateMode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get storageGateMode;

  /// No description provided for @storageGateOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get storageGateOff;

  /// No description provided for @storageGatePercent.
  ///
  /// In en, this message translates to:
  /// **'Percentage free'**
  String get storageGatePercent;

  /// No description provided for @storageGateGb.
  ///
  /// In en, this message translates to:
  /// **'Gigabytes free'**
  String get storageGateGb;

  /// No description provided for @storageGateBelowPercent.
  ///
  /// In en, this message translates to:
  /// **'Block under % free'**
  String get storageGateBelowPercent;

  /// No description provided for @storageGateBelowGb.
  ///
  /// In en, this message translates to:
  /// **'Block under GB free'**
  String get storageGateBelowGb;

  /// No description provided for @storageGateQuota.
  ///
  /// In en, this message translates to:
  /// **'Object pool quota (GB)'**
  String get storageGateQuota;

  /// No description provided for @storageGateQuotaHint.
  ///
  /// In en, this message translates to:
  /// **'Object stores report no capacity; the percentage gate is measured against this size.'**
  String get storageGateQuotaHint;

  /// No description provided for @storageFree.
  ///
  /// In en, this message translates to:
  /// **'{size} free'**
  String storageFree(Object size);

  /// No description provided for @storageGateThresholdPct.
  ///
  /// In en, this message translates to:
  /// **'Blocks uploads and renders under {value}% free space.'**
  String storageGateThresholdPct(Object value);

  /// No description provided for @storageGateThresholdGb.
  ///
  /// In en, this message translates to:
  /// **'Blocks uploads and renders under {value} GB free space.'**
  String storageGateThresholdGb(Object value);

  /// No description provided for @storageGateTripped.
  ///
  /// In en, this message translates to:
  /// **'Tripped: uploads and renders are currently blocked.'**
  String get storageGateTripped;

  /// No description provided for @storageGateQuotaLine.
  ///
  /// In en, this message translates to:
  /// **'Object pool quota {gb} GB.'**
  String storageGateQuotaLine(Object gb);

  /// No description provided for @etaLeft.
  ///
  /// In en, this message translates to:
  /// **'{time} left'**
  String etaLeft(Object time);

  /// No description provided for @renderNoNode.
  ///
  /// In en, this message translates to:
  /// **'No render node connected. Check one in under Render nodes to enable server renders.'**
  String get renderNoNode;

  /// No description provided for @renderClient.
  ///
  /// In en, this message translates to:
  /// **'Client'**
  String get renderClient;

  /// No description provided for @renderClientNote.
  ///
  /// In en, this message translates to:
  /// **'Client render is only available in the desktop app.'**
  String get renderClientNote;

  /// No description provided for @navLogs.
  ///
  /// In en, this message translates to:
  /// **'Server logs'**
  String get navLogs;

  /// No description provided for @logLevel.
  ///
  /// In en, this message translates to:
  /// **'Level'**
  String get logLevel;

  /// No description provided for @logAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get logAll;

  /// No description provided for @logError.
  ///
  /// In en, this message translates to:
  /// **'Errors'**
  String get logError;

  /// No description provided for @logWarn.
  ///
  /// In en, this message translates to:
  /// **'Warnings'**
  String get logWarn;

  /// No description provided for @logInfo.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get logInfo;

  /// No description provided for @logDebug.
  ///
  /// In en, this message translates to:
  /// **'Debug'**
  String get logDebug;

  /// No description provided for @noLogs.
  ///
  /// In en, this message translates to:
  /// **'No log entries yet'**
  String get noLogs;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @localStorage.
  ///
  /// In en, this message translates to:
  /// **'Local storage'**
  String get localStorage;

  /// No description provided for @localStorageEmpty.
  ///
  /// In en, this message translates to:
  /// **'No local project files on this device.'**
  String get localStorageEmpty;

  /// No description provided for @localStorageUsing.
  ///
  /// In en, this message translates to:
  /// **'Using {size} on this device'**
  String localStorageUsing(Object size);

  /// No description provided for @localStorageUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown project'**
  String get localStorageUnknown;

  /// No description provided for @deleteLocalBody.
  ///
  /// In en, this message translates to:
  /// **'Delete local files for \"{name}\"? The project on the server is kept.'**
  String deleteLocalBody(Object name);

  /// No description provided for @clearLocalStorage.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get clearLocalStorage;

  /// No description provided for @clearLocalBody.
  ///
  /// In en, this message translates to:
  /// **'Delete all local project files on this device? Projects on the server are kept.'**
  String get clearLocalBody;

  /// No description provided for @teacherCascadeDisableTitle.
  ///
  /// In en, this message translates to:
  /// **'Disable teacher?'**
  String get teacherCascadeDisableTitle;

  /// No description provided for @teacherCascadeEnableTitle.
  ///
  /// In en, this message translates to:
  /// **'Enable teacher?'**
  String get teacherCascadeEnableTitle;

  /// No description provided for @teacherCascadeDisableBody.
  ///
  /// In en, this message translates to:
  /// **'{count} student accounts are linked to this teacher.'**
  String teacherCascadeDisableBody(Object count);

  /// No description provided for @teacherCascadeEnableBody.
  ///
  /// In en, this message translates to:
  /// **'{count} student accounts were disabled with this teacher.'**
  String teacherCascadeEnableBody(Object count);

  /// No description provided for @teacherCascadeDisableOnly.
  ///
  /// In en, this message translates to:
  /// **'Disable teacher only'**
  String get teacherCascadeDisableOnly;

  /// No description provided for @teacherCascadeEnableOnly.
  ///
  /// In en, this message translates to:
  /// **'Enable teacher only'**
  String get teacherCascadeEnableOnly;

  /// No description provided for @teacherCascadeDisableAll.
  ///
  /// In en, this message translates to:
  /// **'Disable teacher and {count} student accounts'**
  String teacherCascadeDisableAll(Object count);

  /// No description provided for @teacherCascadeEnableAll.
  ///
  /// In en, this message translates to:
  /// **'Enable teacher and {count} student accounts'**
  String teacherCascadeEnableAll(Object count);

  /// No description provided for @streamerMode.
  ///
  /// In en, this message translates to:
  /// **'Streamer mode'**
  String get streamerMode;

  /// No description provided for @streamerModeHint.
  ///
  /// In en, this message translates to:
  /// **'Hide names, avatars and personal details while sharing your screen.'**
  String get streamerModeHint;

  /// No description provided for @hiddenUser.
  ///
  /// In en, this message translates to:
  /// **'User {number}'**
  String hiddenUser(Object number);

  /// No description provided for @hiddenClass.
  ///
  /// In en, this message translates to:
  /// **'Class {number}'**
  String hiddenClass(Object number);

  /// No description provided for @hiddenDevice.
  ///
  /// In en, this message translates to:
  /// **'Device {number}'**
  String hiddenDevice(Object number);

  /// No description provided for @hiddenText.
  ///
  /// In en, this message translates to:
  /// **'Hidden text'**
  String get hiddenText;

  /// No description provided for @proxiesSection.
  ///
  /// In en, this message translates to:
  /// **'Proxies'**
  String get proxiesSection;

  /// No description provided for @proxiesHint.
  ///
  /// In en, this message translates to:
  /// **'Lower resolution copies of videos for faster editing.'**
  String get proxiesHint;

  /// No description provided for @proxyJobs.
  ///
  /// In en, this message translates to:
  /// **'Proxy jobs at once'**
  String get proxyJobs;

  /// No description provided for @proxyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Playback media'**
  String get proxyPolicy;

  /// No description provided for @proxyPolicyUser.
  ///
  /// In en, this message translates to:
  /// **'Let users choose'**
  String get proxyPolicyUser;

  /// No description provided for @proxyPolicyForceProxy.
  ///
  /// In en, this message translates to:
  /// **'Force proxy'**
  String get proxyPolicyForceProxy;

  /// No description provided for @proxyPolicyForceRaw.
  ///
  /// In en, this message translates to:
  /// **'Force raw'**
  String get proxyPolicyForceRaw;

  /// No description provided for @proxyProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing'**
  String get proxyProcessing;

  /// No description provided for @progress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get progress;

  /// No description provided for @progressEmpty.
  ///
  /// In en, this message translates to:
  /// **'No progress stages yet'**
  String get progressEmpty;

  /// No description provided for @progressEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Start with your template or build a checklist for this project.'**
  String get progressEmptyBody;

  /// No description provided for @useMyTemplate.
  ///
  /// In en, this message translates to:
  /// **'Use my template'**
  String get useMyTemplate;

  /// No description provided for @editStages.
  ///
  /// In en, this message translates to:
  /// **'Edit stages'**
  String get editStages;

  /// No description provided for @progressEditorTitle.
  ///
  /// In en, this message translates to:
  /// **'Progress stages'**
  String get progressEditorTitle;

  /// No description provided for @progressEditorHint.
  ///
  /// In en, this message translates to:
  /// **'One stage per line. Indent with two spaces for sub-tasks.'**
  String get progressEditorHint;

  /// No description provided for @progressStages.
  ///
  /// In en, this message translates to:
  /// **'Stages'**
  String get progressStages;

  /// No description provided for @progressTemplate.
  ///
  /// In en, this message translates to:
  /// **'Project progress template'**
  String get progressTemplate;

  /// No description provided for @progressTemplateEditorHint.
  ///
  /// In en, this message translates to:
  /// **'New projects start with these stages. One stage per line; indent with two spaces for sub-tasks.'**
  String get progressTemplateEditorHint;

  /// No description provided for @progressCount.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} complete'**
  String progressCount(Object done, Object total);

  /// No description provided for @progressTemplateHint.
  ///
  /// In en, this message translates to:
  /// **'Choose the stages new projects start with.'**
  String get progressTemplateHint;

  /// No description provided for @markRead.
  ///
  /// In en, this message translates to:
  /// **'Mark read'**
  String get markRead;

  /// No description provided for @markUnread.
  ///
  /// In en, this message translates to:
  /// **'Mark unread'**
  String get markUnread;

  /// No description provided for @exportConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Export in progress'**
  String get exportConflictTitle;

  /// No description provided for @exportConflictBody.
  ///
  /// In en, this message translates to:
  /// **'{name} is exporting. You cannot edit and export at the same time.'**
  String exportConflictBody(Object name);

  /// No description provided for @cancelExportOpen.
  ///
  /// In en, this message translates to:
  /// **'Cancel export and open'**
  String get cancelExportOpen;

  /// No description provided for @confirmNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm new password'**
  String get confirmNewPassword;

  /// No description provided for @nodeDeletesIn.
  ///
  /// In en, this message translates to:
  /// **'Deletes in {time}'**
  String nodeDeletesIn(Object time);

  /// No description provided for @proxyQueue.
  ///
  /// In en, this message translates to:
  /// **'Proxy queue'**
  String get proxyQueue;

  /// No description provided for @proxyQueueCount.
  ///
  /// In en, this message translates to:
  /// **'{count} in progress'**
  String proxyQueueCount(Object count);

  /// No description provided for @serverLogs.
  ///
  /// In en, this message translates to:
  /// **'Server logs'**
  String get serverLogs;

  /// No description provided for @serverLogsHint.
  ///
  /// In en, this message translates to:
  /// **'Keep diagnostic server logs available to the owner.'**
  String get serverLogsHint;

  /// No description provided for @localAutoClear.
  ///
  /// In en, this message translates to:
  /// **'Auto-clear local storage'**
  String get localAutoClear;

  /// No description provided for @localAutoClearHint.
  ///
  /// In en, this message translates to:
  /// **'Remove unused project copies after the chosen time. Projects with unsynced changes are kept.'**
  String get localAutoClearHint;

  /// No description provided for @localAutoClearAge.
  ///
  /// In en, this message translates to:
  /// **'Remove copies unused for'**
  String get localAutoClearAge;

  /// No description provided for @localAgeDays.
  ///
  /// In en, this message translates to:
  /// **'{count} days'**
  String localAgeDays(Object count);

  /// No description provided for @youTube.
  ///
  /// In en, this message translates to:
  /// **'YouTube'**
  String get youTube;

  /// No description provided for @youTubeSettingsHint.
  ///
  /// In en, this message translates to:
  /// **'Connect your account to upload finished renders.'**
  String get youTubeSettingsHint;

  /// No description provided for @youTubeNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'YouTube uploads are not configured on this server.'**
  String get youTubeNotConfigured;

  /// No description provided for @youTubeNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Connect your YouTube account to enable uploads.'**
  String get youTubeNotConnected;

  /// No description provided for @youTubeConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get youTubeConnected;

  /// No description provided for @youTubeConnectedAs.
  ///
  /// In en, this message translates to:
  /// **'Connected as {channel}'**
  String youTubeConnectedAs(Object channel);

  /// No description provided for @youTubeAccountsConnected.
  ///
  /// In en, this message translates to:
  /// **'{count} accounts connected'**
  String youTubeAccountsConnected(Object count);

  /// No description provided for @youTubeAddAccount.
  ///
  /// In en, this message translates to:
  /// **'Add account'**
  String get youTubeAddAccount;

  /// No description provided for @youTubeUnnamedAccount.
  ///
  /// In en, this message translates to:
  /// **'YouTube account'**
  String get youTubeUnnamedAccount;

  /// No description provided for @youTubeAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get youTubeAccount;

  /// No description provided for @youTubeLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load the YouTube connection.'**
  String get youTubeLoadError;

  /// No description provided for @youTubeDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get youTubeDisconnect;

  /// No description provided for @youTubeUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload to YouTube'**
  String get youTubeUpload;

  /// No description provided for @youTubeEditVideo.
  ///
  /// In en, this message translates to:
  /// **'Edit video'**
  String get youTubeEditVideo;

  /// No description provided for @youTubeCopyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get youTubeCopyLink;

  /// No description provided for @youTubeVideoUpdated.
  ///
  /// In en, this message translates to:
  /// **'YouTube video updated'**
  String get youTubeVideoUpdated;

  /// No description provided for @youTubeTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get youTubeTitle;

  /// No description provided for @youTubeTitleRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a title.'**
  String get youTubeTitleRequired;

  /// No description provided for @youTubeDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get youTubeDescription;

  /// No description provided for @youTubePrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get youTubePrivacy;

  /// No description provided for @youTubePrivacyPrivate.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get youTubePrivacyPrivate;

  /// No description provided for @youTubePrivacyUnlisted.
  ///
  /// In en, this message translates to:
  /// **'Unlisted'**
  String get youTubePrivacyUnlisted;

  /// No description provided for @youTubePrivacyPublic.
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get youTubePrivacyPublic;

  /// No description provided for @youTubeUploadStarted.
  ///
  /// In en, this message translates to:
  /// **'YouTube upload queued'**
  String get youTubeUploadStarted;

  /// No description provided for @youTubeStatusQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued for YouTube'**
  String get youTubeStatusQueued;

  /// No description provided for @youTubeStatusUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading to YouTube'**
  String get youTubeStatusUploading;

  /// No description provided for @youTubeStatusProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing on YouTube'**
  String get youTubeStatusProcessing;

  /// No description provided for @youTubeStatusPublished.
  ///
  /// In en, this message translates to:
  /// **'Published on YouTube'**
  String get youTubeStatusPublished;

  /// No description provided for @youTubeStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'YouTube upload failed'**
  String get youTubeStatusFailed;

  /// No description provided for @youTubeReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect YouTube'**
  String get youTubeReconnect;

  /// No description provided for @youTubeErrorAuth.
  ///
  /// In en, this message translates to:
  /// **'YouTube authorization expired. Reconnect the account.'**
  String get youTubeErrorAuth;

  /// No description provided for @youTubeErrorQuota.
  ///
  /// In en, this message translates to:
  /// **'The YouTube upload quota is exhausted. Try again later.'**
  String get youTubeErrorQuota;

  /// No description provided for @youTubeErrorMetadata.
  ///
  /// In en, this message translates to:
  /// **'YouTube rejected the video details.'**
  String get youTubeErrorMetadata;

  /// No description provided for @youTubeErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'The upload was interrupted. It will resume automatically.'**
  String get youTubeErrorNetwork;

  /// No description provided for @youTubeErrorExport.
  ///
  /// In en, this message translates to:
  /// **'The exported file is no longer in the project.'**
  String get youTubeErrorExport;

  /// No description provided for @youTubeErrorUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This export type cannot be uploaded to YouTube.'**
  String get youTubeErrorUnsupported;

  /// No description provided for @youTubeThumbnail.
  ///
  /// In en, this message translates to:
  /// **'Thumbnail'**
  String get youTubeThumbnail;

  /// No description provided for @youTubeThumbnailNone.
  ///
  /// In en, this message translates to:
  /// **'No custom thumbnail'**
  String get youTubeThumbnailNone;

  /// No description provided for @youTubeThumbnailCurrent.
  ///
  /// In en, this message translates to:
  /// **'Custom thumbnail set'**
  String get youTubeThumbnailCurrent;

  /// No description provided for @youTubeThumbnailLocal.
  ///
  /// In en, this message translates to:
  /// **'Local file'**
  String get youTubeThumbnailLocal;

  /// No description provided for @youTubeThumbnailProject.
  ///
  /// In en, this message translates to:
  /// **'Project file'**
  String get youTubeThumbnailProject;

  /// No description provided for @youTubeThumbnailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Choose a PNG or JPEG image up to 2 MB.'**
  String get youTubeThumbnailInvalid;

  /// No description provided for @youTubeThumbnailPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a project image'**
  String get youTubeThumbnailPickerTitle;

  /// No description provided for @youTubeThumbnailSearch.
  ///
  /// In en, this message translates to:
  /// **'Search images'**
  String get youTubeThumbnailSearch;

  /// No description provided for @youTubeThumbnailEmpty.
  ///
  /// In en, this message translates to:
  /// **'No PNG or JPEG images in this project'**
  String get youTubeThumbnailEmpty;

  /// No description provided for @youTubeErrorThumbnail.
  ///
  /// In en, this message translates to:
  /// **'The thumbnail could not be uploaded. Choose a PNG or JPEG image up to 2 MB.'**
  String get youTubeErrorThumbnail;

  /// No description provided for @youTubeErrorApi.
  ///
  /// In en, this message translates to:
  /// **'The YouTube upload failed. Try again later.'**
  String get youTubeErrorApi;

  /// No description provided for @uploadWhere.
  ///
  /// In en, this message translates to:
  /// **'Where to upload'**
  String get uploadWhere;

  /// No description provided for @uploadedTo.
  ///
  /// In en, this message translates to:
  /// **'Uploaded to'**
  String get uploadedTo;

  /// No description provided for @chooseDestinations.
  ///
  /// In en, this message translates to:
  /// **'Choose accounts.'**
  String get chooseDestinations;

  /// No description provided for @providerNotReady.
  ///
  /// In en, this message translates to:
  /// **'{name} uploads are not available yet.'**
  String providerNotReady(String name);

  /// No description provided for @uploadStarted.
  ///
  /// In en, this message translates to:
  /// **'Upload queued'**
  String get uploadStarted;

  /// No description provided for @videoUpdated.
  ///
  /// In en, this message translates to:
  /// **'Video updated'**
  String get videoUpdated;

  /// No description provided for @youTubeShorts.
  ///
  /// In en, this message translates to:
  /// **'YouTube Shorts'**
  String get youTubeShorts;

  /// No description provided for @tikTok.
  ///
  /// In en, this message translates to:
  /// **'TikTok'**
  String get tikTok;

  /// No description provided for @instagram.
  ///
  /// In en, this message translates to:
  /// **'Instagram'**
  String get instagram;

  /// No description provided for @roleStudent.
  ///
  /// In en, this message translates to:
  /// **'Student'**
  String get roleStudent;

  /// No description provided for @roleModerator.
  ///
  /// In en, this message translates to:
  /// **'Moderator'**
  String get roleModerator;

  /// No description provided for @roleTeacher.
  ///
  /// In en, this message translates to:
  /// **'Teacher'**
  String get roleTeacher;

  /// No description provided for @roleAdministrator.
  ///
  /// In en, this message translates to:
  /// **'Administrator'**
  String get roleAdministrator;

  /// No description provided for @roleOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get roleOwner;

  /// No description provided for @needsReview.
  ///
  /// In en, this message translates to:
  /// **'Needs review'**
  String get needsReview;

  /// No description provided for @approveFinalCut.
  ///
  /// In en, this message translates to:
  /// **'Approve final cut'**
  String get approveFinalCut;

  /// No description provided for @navPublishing.
  ///
  /// In en, this message translates to:
  /// **'Publishing'**
  String get navPublishing;

  /// No description provided for @finalCut.
  ///
  /// In en, this message translates to:
  /// **'Final cut'**
  String get finalCut;

  /// No description provided for @finalCutApproved.
  ///
  /// In en, this message translates to:
  /// **'Final approved'**
  String get finalCutApproved;

  /// No description provided for @markFinalCut.
  ///
  /// In en, this message translates to:
  /// **'Mark as final cut'**
  String get markFinalCut;

  /// No description provided for @removeFinalCut.
  ///
  /// In en, this message translates to:
  /// **'Remove final cut'**
  String get removeFinalCut;

  /// No description provided for @removeFinalCutBody.
  ///
  /// In en, this message translates to:
  /// **'Remove the final cut mark from {name}?'**
  String removeFinalCutBody(String name);

  /// No description provided for @finalCutConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Mark {name} as the final cut?'**
  String finalCutConfirmBody(String name);

  /// No description provided for @noReviewItems.
  ///
  /// In en, this message translates to:
  /// **'Nothing waiting for review'**
  String get noReviewItems;

  /// No description provided for @noClass.
  ///
  /// In en, this message translates to:
  /// **'No class'**
  String get noClass;

  /// No description provided for @noExportsToSend.
  ///
  /// In en, this message translates to:
  /// **'No exports yet. Render the project first.'**
  String get noExportsToSend;

  /// No description provided for @notifFinalCut.
  ///
  /// In en, this message translates to:
  /// **'{from} marked {project} as a final cut'**
  String notifFinalCut(String from, String project);

  /// No description provided for @notifFinalApproved.
  ///
  /// In en, this message translates to:
  /// **'{from} approved the final cut of {project}'**
  String notifFinalApproved(String from, String project);

  /// No description provided for @notifFinalReturned.
  ///
  /// In en, this message translates to:
  /// **'{from} returned the final cut of {project}'**
  String notifFinalReturned(String from, String project);

  /// No description provided for @navVideos.
  ///
  /// In en, this message translates to:
  /// **'Videos'**
  String get navVideos;

  /// No description provided for @showOnWfm.
  ///
  /// In en, this message translates to:
  /// **'Show on WFM'**
  String get showOnWfm;

  /// No description provided for @showOnWfmHint.
  ///
  /// In en, this message translates to:
  /// **'People on this server can find and watch it. Uses unlisted or public YouTube privacy.'**
  String get showOnWfmHint;

  /// No description provided for @searchVideos.
  ///
  /// In en, this message translates to:
  /// **'Search videos'**
  String get searchVideos;

  /// No description provided for @noVideos.
  ///
  /// In en, this message translates to:
  /// **'No videos yet'**
  String get noVideos;

  /// No description provided for @noVideosFound.
  ///
  /// In en, this message translates to:
  /// **'No videos match your search'**
  String get noVideosFound;

  /// No description provided for @noYourVideos.
  ///
  /// In en, this message translates to:
  /// **'You have not uploaded any videos yet'**
  String get noYourVideos;

  /// No description provided for @watchVideo.
  ///
  /// In en, this message translates to:
  /// **'Watch video'**
  String get watchVideo;

  /// No description provided for @openInYouTube.
  ///
  /// In en, this message translates to:
  /// **'Open in YouTube'**
  String get openInYouTube;

  /// No description provided for @videoPlaybackExternal.
  ///
  /// In en, this message translates to:
  /// **'Open the YouTube player to watch this video.'**
  String get videoPlaybackExternal;

  /// No description provided for @videoShownOnWfm.
  ///
  /// In en, this message translates to:
  /// **'Shown on WFM'**
  String get videoShownOnWfm;

  /// No description provided for @videoHiddenOnWfm.
  ///
  /// In en, this message translates to:
  /// **'Hidden from WFM'**
  String get videoHiddenOnWfm;

  /// No description provided for @videoVisibilityUpdated.
  ///
  /// In en, this message translates to:
  /// **'Video visibility updated'**
  String get videoVisibilityUpdated;

  /// No description provided for @videoPrivateShareHint.
  ///
  /// In en, this message translates to:
  /// **'Choose unlisted or public YouTube privacy to show this video.'**
  String get videoPrivateShareHint;

  /// No description provided for @contentProvider.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get contentProvider;

  /// No description provided for @contentAllProviders.
  ///
  /// In en, this message translates to:
  /// **'All providers'**
  String get contentAllProviders;

  /// No description provided for @contentAllAccounts.
  ///
  /// In en, this message translates to:
  /// **'All accounts'**
  String get contentAllAccounts;

  /// No description provided for @contentEmpty.
  ///
  /// In en, this message translates to:
  /// **'No content yet'**
  String get contentEmpty;

  /// No description provided for @contentEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Connect a platform account in Settings, then refresh.'**
  String get contentEmptyHint;

  /// No description provided for @contentNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No content matches these filters'**
  String get contentNoMatches;

  /// No description provided for @contentExternal.
  ///
  /// In en, this message translates to:
  /// **'Uploaded outside WFM'**
  String get contentExternal;

  /// No description provided for @viewOnPlatform.
  ///
  /// In en, this message translates to:
  /// **'View on platform'**
  String get viewOnPlatform;

  /// No description provided for @reupload.
  ///
  /// In en, this message translates to:
  /// **'Reupload'**
  String get reupload;

  /// No description provided for @experimentalSection.
  ///
  /// In en, this message translates to:
  /// **'Experimental'**
  String get experimentalSection;

  /// No description provided for @nativeFilmcraftIpadOS.
  ///
  /// In en, this message translates to:
  /// **'Native FilmCraft for iPadOS'**
  String get nativeFilmcraftIpadOS;

  /// No description provided for @nativeFilmcraftIpadOSHint.
  ///
  /// In en, this message translates to:
  /// **'Use the built-in native editor on iPad. Reopen the editor after changing this.'**
  String get nativeFilmcraftIpadOSHint;

  /// No description provided for @nativeFilmcraftIOS.
  ///
  /// In en, this message translates to:
  /// **'Native FilmCraft for iOS'**
  String get nativeFilmcraftIOS;

  /// No description provided for @nativeFilmcraftIOSHint.
  ///
  /// In en, this message translates to:
  /// **'Use the built-in native editor on iPhone. This layout is experimental.'**
  String get nativeFilmcraftIOSHint;

  /// No description provided for @reuploadVideo.
  ///
  /// In en, this message translates to:
  /// **'Reupload video'**
  String get reuploadVideo;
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
