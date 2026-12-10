// coverage:ignore-file

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'WFM';

  @override
  String get tagline => 'Film projects for a whole class, in one place.';

  @override
  String get heroBody =>
      'WFM is a self-hosted media manager for school film programs. Students upload footage, write scripts, plan storyboards, cut in a browser editor and queue renders. Teachers keep accounts, assignments and activity under control.';

  @override
  String get featureEditTitle => 'Write, board and cut';

  @override
  String get featureEditBody =>
      'ScriptCraft screenplays, DeckCraft storyboards and FilmCraft timelines, all in the browser.';

  @override
  String get featureMediaTitle => 'Organized media';

  @override
  String get featureMediaBody =>
      'Managed folders for footage, audio, images, scripts, boards and exports.';

  @override
  String get featureRenderTitle => 'Server renders';

  @override
  String get featureRenderBody =>
      'Queue exports on the server or on remote render nodes.';

  @override
  String get featureSchoolTitle => 'Made for schools';

  @override
  String get featureSchoolBody =>
      'Student, mod, teacher and admin roles, assignments and an audit log.';

  @override
  String get downloadsTitle => 'Downloads';

  @override
  String get downloadsBody =>
      'Grab the latest release straight from GitLab. Desktop, web and mobile builds live here instead of cluttering the home page.';

  @override
  String get releasesError => 'Could not load releases right now.';

  @override
  String get viewAllReleases => 'All releases on GitLab';

  @override
  String get licenseNote => 'Free and open source (AGPL-3.0).';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeOled => 'OLED';

  @override
  String get language => 'Language';

  @override
  String get langSystem => 'System';

  @override
  String get showcaseScript => 'Draft the script before the shoot';

  @override
  String get showcaseTimeline => 'Cut on a timeline in the browser';

  @override
  String get showcaseFiles => 'Every project gets managed folders';

  @override
  String get showcaseRenders => 'Watch exports finish on the server';

  @override
  String get screenshotsTitle => 'Screenshots';

  @override
  String get navHome => 'Home';

  @override
  String get navInfo => 'Info';

  @override
  String get navServer => 'Server';

  @override
  String get navClients => 'Clients';

  @override
  String get navDeployment => 'Deployment';

  @override
  String get navDownloads => 'Downloads';

  @override
  String get heroEyebrow => 'Self-hosted film production for schools';

  @override
  String get heroPrimaryAction => 'Create a server';

  @override
  String get heroSecondaryAction => 'Downloads';

  @override
  String get heroCardTitle => 'Built for the classroom';

  @override
  String get heroCardBody =>
      'One server keeps footage, scripts, boards, edits, renders and accounts together.';

  @override
  String get workflowTitle => 'From first idea to final render';

  @override
  String get workflowBody =>
      'Students move through writing, planning, shooting, editing and review without copying files between services.';

  @override
  String get screenshotsBody => 'Click a screenshot to inspect it closely.';

  @override
  String get viewScreenshot => 'View screenshot';

  @override
  String get closeImageViewer => 'Close image viewer';

  @override
  String get footerSource => 'Source code on GitLab';

  @override
  String get infoTitle => 'A production system, not just storage';

  @override
  String get infoIntro =>
      'WFM gives a film class one place for the whole lifecycle, from script and storyboard to edit, review and final export.';

  @override
  String get infoEditorsTitle => 'Editors included';

  @override
  String get infoEditorsBody =>
      'ScriptCraft handles screenplays, DeckCraft handles boards and FilmCraft handles the timeline, all directly in the browser.';

  @override
  String get infoWorkflowTitle => 'A class workflow';

  @override
  String get infoWorkflowBody =>
      'Projects use managed folders and a shared structure, so students always know where footage, scripts, boards and exports belong.';

  @override
  String get infoRolesTitle => 'Roles that match a school';

  @override
  String get infoRolesBody =>
      'Student, mod, teacher, admin and owner permissions are separate. Managers only see the branch of accounts they created.';

  @override
  String get infoControlTitle => 'Teacher control';

  @override
  String get infoControlBody =>
      'Assignments, accounts, announcements, quotas and activity are run by the school instead of an outside service.';

  @override
  String get serverTitle => 'Create the server';

  @override
  String get serverIntro =>
      'A small Docker container is enough for a first install. The database and media stay in one persistent volume.';

  @override
  String get serverStepDockerTitle => 'Start the container';

  @override
  String get serverStepDockerBody =>
      'Use the published image and keep the database and media in one volume.';

  @override
  String get serverDockerCommand =>
      'docker run -d --name wfm -p 8080:8080 -v wfm-data:/data registry.gitlab.com/httpanimations/wfm:latest';

  @override
  String get serverStepOwnerTitle => 'Create the owner account';

  @override
  String get serverStepOwnerBody =>
      'Open the server in a browser and complete first-time setup. The first account becomes the owner.';

  @override
  String get serverStepStorageTitle => 'Choose storage';

  @override
  String get serverStepStorageBody =>
      'SQLite and local storage work for small installs. Postgres and S3-compatible storage are available when the school needs them.';

  @override
  String get serverStepRenderTitle => 'Enable rendering';

  @override
  String get serverStepRenderBody =>
      'Turn on the built-in render node or connect spare machines as remote render nodes.';

  @override
  String get serverComposeTitle => 'Prefer Compose?';

  @override
  String get serverComposeBody =>
      'Use deploy/docker-compose.yaml, then update with:';

  @override
  String get serverComposeCommand =>
      'docker compose pull && docker compose up -d';

  @override
  String get serverTruenasTitle => 'TrueNAS SCALE';

  @override
  String get serverTruenasBody =>
      'Install as a custom app, forward container port 8080 and mount a dataset at /data.';

  @override
  String get serverNextTitle => 'After setup';

  @override
  String get serverNextBody =>
      'Create teacher and student accounts, then connect clients from each device.';

  @override
  String get clientsTitle => 'Connect clients';

  @override
  String get clientsIntro =>
      'The web app is already built in. Desktop and mobile apps use the same accounts and server address.';

  @override
  String get clientsWebTitle => 'Web browser';

  @override
  String get clientsWebBody =>
      'Open the server address and sign in. The editors run in the browser, so there is nothing to install.';

  @override
  String get clientsDesktopTitle => 'Desktop';

  @override
  String get clientsDesktopBody =>
      'Install the Windows, macOS or Linux package for a native client with desktop editor integration.';

  @override
  String get clientsMobileTitle => 'Mobile';

  @override
  String get clientsMobileBody =>
      'Android packages ship with each release. iOS is available as an unsigned build through the AltStore source.';

  @override
  String get clientsAccountsTitle => 'Create accounts';

  @override
  String get clientsAccountsBody =>
      'Owners create admins and teachers. Teachers can create students inside their own part of the school tree.';

  @override
  String get clientsDownloadsAction => 'Get client downloads';

  @override
  String get deploymentTitle => 'Deploy for a school';

  @override
  String get deploymentIntro =>
      'Run WFM on a small server, NAS or virtual machine, then put HTTPS and backups around it.';

  @override
  String get deploymentProxyTitle => 'Put it behind HTTPS';

  @override
  String get deploymentProxyBody =>
      'Use the school reverse proxy or a service such as Caddy or nginx. Enable secure cookies and configure trusted proxies.';

  @override
  String get deploymentDatabaseTitle => 'Pick a database';

  @override
  String get deploymentDatabaseBody =>
      'Keep SQLite for a simple setup. Use Postgres when several staff manage the system or when the school already operates it.';

  @override
  String get deploymentStorageTitle => 'Plan media storage';

  @override
  String get deploymentStorageBody =>
      'Local folders are simple. S3-compatible storage can spread or replicate media across nodes.';

  @override
  String get deploymentBackupTitle => 'Back up the right things';

  @override
  String get deploymentBackupBody =>
      'Back up the database, media volume or bucket, and deployment environment. Together they are enough to rebuild the service.';

  @override
  String get deploymentUpdateTitle => 'Update safely';

  @override
  String get deploymentUpdateBody =>
      'Pull the new image, recreate the container, then check the server logs before telling students it is back.';

  @override
  String get deploymentUpdateCommand =>
      'docker compose pull && docker compose up -d';

  @override
  String get deploymentYoutubeTitle => 'Optional YouTube uploads';

  @override
  String get deploymentYoutubeBody =>
      'Add a Google OAuth client when finished renders should upload directly to student or school channels.';

  @override
  String get deploymentChecklistTitle => 'Launch checklist';

  @override
  String get deploymentChecklistOne =>
      'HTTPS is enabled and secure cookies are on';

  @override
  String get deploymentChecklistTwo =>
      'The first owner account uses a strong password';

  @override
  String get deploymentChecklistThree =>
      'A backup copy of the database, media and configuration exists';
}

/// The translations for English, as used in the United Kingdom (`en_GB`).
class AppLocalizationsEnGb extends AppLocalizationsEn {
  AppLocalizationsEnGb() : super('en_GB');

  @override
  String get featureMediaTitle => 'Organised media';

  @override
  String get screenshotsTitle => 'Screenshots';
}
