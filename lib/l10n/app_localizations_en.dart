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
  String get cancel => 'Cancel';

  @override
  String get ok => 'OK';

  @override
  String get confirm => 'Confirm';

  @override
  String get done => 'Done';

  @override
  String get save => 'Save';

  @override
  String get delete => 'Delete';

  @override
  String get rename => 'Rename';

  @override
  String get fileExists => 'A file with that name already exists.';

  @override
  String get extensionLocked =>
      'Changing the file extension would break the file, so this action is blocked.';

  @override
  String get renameFailed => 'Couldn\'t rename the file.';

  @override
  String get download => 'Download';

  @override
  String get close => 'Close';

  @override
  String get windowMinimize => 'Minimize';

  @override
  String get windowZoom => 'Zoom';

  @override
  String get openExternally => 'Open externally';

  @override
  String get playbackError => 'Couldn\'t play this file.';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';

  @override
  String get mute => 'Mute';

  @override
  String get unmute => 'Unmute';

  @override
  String get create => 'Create';

  @override
  String get refresh => 'Refresh';

  @override
  String get uploadingFiles => 'Uploading files';

  @override
  String uploadProgress(Object done, Object total) {
    return '$done of $total uploaded';
  }

  @override
  String get uploadQueued => 'Queued';

  @override
  String get uploadFinished => 'Upload complete';

  @override
  String get uploadFinishedWithErrors => 'Uploads finished with errors';

  @override
  String uploadsFailed(Object count) {
    return '$count failed';
  }

  @override
  String get uploadsContinue => 'Uploads keep running if you close this.';

  @override
  String get upload => 'Upload';

  @override
  String get enable => 'Enable';

  @override
  String get disable => 'Disable';

  @override
  String get logout => 'Log out';

  @override
  String get welcomeTitle => 'Welcome to WFM';

  @override
  String get setupSubtitle => 'Create the owner account to get started.';

  @override
  String get yourName => 'Your name';

  @override
  String get username => 'Username';

  @override
  String get password => 'Password';

  @override
  String get creating => 'Creating…';

  @override
  String get createOwner => 'Create owner';

  @override
  String get signIn => 'Sign in';

  @override
  String get signingIn => 'Signing in…';

  @override
  String signInFailed(Object error) {
    return 'Sign in failed: $error';
  }

  @override
  String get trustedProxies => 'Trusted proxies';

  @override
  String get trustedProxiesHint =>
      'Comma-separated IPs or CIDR ranges, e.g. 10.0.0.1, 172.16.0.0/12';

  @override
  String get navHome => 'Home';

  @override
  String get navProjects => 'Projects';

  @override
  String get navManage => 'Manage';

  @override
  String get navSettings => 'Settings';

  @override
  String greeting(Object name) {
    return 'Hi, $name';
  }

  @override
  String get projects => 'Projects';

  @override
  String get newProject => 'New project';

  @override
  String get projectName => 'Project name';

  @override
  String get noProjects => 'No projects yet. Create one to get started.';

  @override
  String editedAgo(Object when) {
    return 'Edited $when';
  }

  @override
  String get editInFilmcraft => 'Edit';

  @override
  String get openScript => 'Write';

  @override
  String get openBoards => 'Plan';

  @override
  String get renameProject => 'Rename project';

  @override
  String get displayName => 'Display name';

  @override
  String get deleteProject => 'Delete project';

  @override
  String deleteAccountBody(Object name) {
    return 'Delete \"$name\"? This cannot be undone. Enter your password to confirm.';
  }

  @override
  String deleteProjectBody(Object name) {
    return 'Delete \"$name\" and all of its media? This cannot be undone.';
  }

  @override
  String get back => 'Back';

  @override
  String get addToFolder => 'Add to folder';

  @override
  String get moveToFolder => 'Move to folder';

  @override
  String get noFolder => 'No folder';

  @override
  String get renameFolder => 'Rename folder';

  @override
  String deleteFolderBody(Object name) {
    return 'Delete folder \"$name\"? Its projects and subfolders are kept and moved out.';
  }

  @override
  String get noMatchingProjects => 'No projects match your search.';

  @override
  String get noMatchingShortcuts => 'No shortcuts match your search.';

  @override
  String get files => 'Files';

  @override
  String get renders => 'Renders';

  @override
  String get emptyFolder => 'Empty folder';

  @override
  String get emptyFolderUpload => 'Empty folder. Tap Upload to add files.';

  @override
  String get newFolder => 'New folder';

  @override
  String get folderName => 'Folder name';

  @override
  String get newName => 'New name';

  @override
  String deleteFileBody(Object path) {
    return 'Delete \"$path\"?';
  }

  @override
  String get noRenders => 'No renders yet.';

  @override
  String get renderOutputMissing => 'Output missing';

  @override
  String get renderQueue => 'Queue';

  @override
  String get renderQueueEmpty => 'No render jobs yet.';

  @override
  String get renderQueueLoadError => 'Couldn\'t load render jobs.';

  @override
  String get clearQueue => 'Clear queue';

  @override
  String clearQueueBody(Object count) {
    return 'Remove $count non-running render jobs from the queue? Exported files are kept.';
  }

  @override
  String get openProject => 'Open project';

  @override
  String get renderStatusQueued => 'Queued';

  @override
  String get renderStatusRunning => 'Running';

  @override
  String get renderStatusDone => 'Done';

  @override
  String get renderStatusFailed => 'Failed';

  @override
  String get renderStatusCanceled => 'Canceled';

  @override
  String get newRender => 'New render';

  @override
  String get render => 'Render';

  @override
  String get queuing => 'Queuing…';

  @override
  String renderStatus(Object status, Object when) {
    return '$status  ·  $when';
  }

  @override
  String get renderAlreadyActive =>
      'A render is already in progress for this project.';

  @override
  String get outputName => 'Output name';

  @override
  String get resolution => 'Resolution';

  @override
  String get addClips => 'Add clips from the browser';

  @override
  String clipsCount(Object count) {
    return 'Clips ($count)';
  }

  @override
  String browseFolder(Object folder) {
    return 'Browse: $folder';
  }

  @override
  String get manage => 'Manage';

  @override
  String get nothingToManage => 'Nothing to manage.';

  @override
  String get accounts => 'Accounts';

  @override
  String get classes => 'Classes';

  @override
  String get schoolClass => 'Class';

  @override
  String get newClass => 'New class';

  @override
  String get className => 'Class name';

  @override
  String get renameClass => 'Rename class';

  @override
  String get noClasses => 'No classes yet';

  @override
  String get unmanagedClass => 'Unmanaged';

  @override
  String memberCount(Object count) {
    return '$count members';
  }

  @override
  String get moveToClass => 'Move to class';

  @override
  String deleteClassBody(Object name) {
    return 'Delete class \"$name\"? Its members move to Unmanaged.';
  }

  @override
  String get add => 'Add';

  @override
  String get remove => 'Remove';

  @override
  String get coTeachers => 'Co-teachers';

  @override
  String coTeacherCount(Object count) {
    return '$count co-teachers';
  }

  @override
  String get addCoTeacher => 'Add co-teacher';

  @override
  String get coTeacherNew => 'Create a new account';

  @override
  String removeCoTeacherBody(Object name) {
    return 'Remove $name as a co-teacher? Their account stays.';
  }

  @override
  String get activity => 'Activity';

  @override
  String get renderNodes => 'Render nodes';

  @override
  String get newAccount => 'New account';

  @override
  String get editAccount => 'Edit account';

  @override
  String get name => 'Name';

  @override
  String get role => 'Role';

  @override
  String get studentIdOptional => 'ID (optional)';

  @override
  String get noteOptional => 'Note (max 20 chars)';

  @override
  String get resetPassword => 'Reset password';

  @override
  String resetPasswordTitle(Object username) {
    return 'Reset password: $username';
  }

  @override
  String get newPassword => 'New password';

  @override
  String get passwordReset => 'Password reset';

  @override
  String get disabledSuffix => '  (disabled)';

  @override
  String userLine(Object username, Object when) {
    return '@$username  ·  last login $when';
  }

  @override
  String get gridView => 'Grid view';

  @override
  String get searchProjects => 'Search projects';

  @override
  String get sortProjects => 'Sort projects';

  @override
  String get sortCreated => 'Created date';

  @override
  String get sortActivity => 'Last activity';

  @override
  String get pinProject => 'Pin project';

  @override
  String get unpinProject => 'Unpin project';

  @override
  String get preload => 'Preload';

  @override
  String get listView => 'List view';

  @override
  String get noAccounts => 'No accounts';

  @override
  String get nothingRecorded => 'Nothing recorded yet.';

  @override
  String get newNode => 'New render API key';

  @override
  String get nodeName => 'API key name';

  @override
  String nodeCreatedTitle(Object name) {
    return 'Render API key \"$name\" created';
  }

  @override
  String get nodeTokenNote =>
      'Save this API key, it is shown once. Start the node with:';

  @override
  String get internalNodeName => 'This server';

  @override
  String get internalNodeSubtitle => 'Runs on this server';

  @override
  String get noNodes => 'No render nodes.';

  @override
  String lastSeen(Object when) {
    return 'last seen $when';
  }

  @override
  String get deleteNode => 'Delete node';

  @override
  String deleteNodeBody(Object name) {
    return 'Delete node \"$name\"?';
  }

  @override
  String get settings => 'Settings';

  @override
  String get language => 'Language';

  @override
  String get langSystem => 'System';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeOled => 'OLED';

  @override
  String get changePassword => 'Change password';

  @override
  String get currentPassword => 'Current password';

  @override
  String get passwordChanged => 'Password changed';

  @override
  String get serverSection => 'Server';

  @override
  String get videosEnabled => 'Videos tab';

  @override
  String get videosEnabledHint =>
      'Let everyone browse shared videos and choose whether to show them on WFM.';

  @override
  String get pagesSection => 'Pages';

  @override
  String get pagesSectionHint =>
      'Choose which pages people can open. Projects, notifications, queue, and settings stay available.';

  @override
  String get homeEnabled => 'Home tab';

  @override
  String get homeEnabledHint => 'Show the Home page.';

  @override
  String get sharedEnabled => 'Shared tab';

  @override
  String get sharedEnabledHint => 'Show projects that were shared with people.';

  @override
  String get announcementsEnabled => 'Announcements tab';

  @override
  String get announcementsEnabledHint => 'Show announcements.';

  @override
  String get manageEnabled => 'Manage tab';

  @override
  String get manageEnabledHint => 'Show account and server management.';

  @override
  String get logsPageEnabled => 'Server logs tab';

  @override
  String get logsPageEnabledHint => 'Show the server logs page.';

  @override
  String get downloadsEnabled => 'Downloads tab';

  @override
  String get downloadsEnabledHint => 'Show desktop and mobile downloads.';

  @override
  String get trustedProxiesHelp =>
      'X-Forwarded-For is only trusted from these addresses. Leave empty unless the server sits behind a reverse proxy.';

  @override
  String get enforceHttps => 'Require HTTPS';

  @override
  String get enforceHttpsHint =>
      'Redirect all HTTP traffic to HTTPS. Behind a reverse proxy, add it to trusted proxies first.';

  @override
  String get enforceHttpsLocked =>
      'Locked by the server configuration (WFM_ENFORCE_HTTPS).';

  @override
  String get allowOutdatedWebClients => 'Allow outdated web clients';

  @override
  String get allowOutdatedDesktopClients => 'Allow outdated desktop clients';

  @override
  String get allowOutdatedMobileClients => 'Allow outdated mobile clients';

  @override
  String get allowOutdatedClientsHint =>
      'Let apps running an older release connect anyway. Turn this off once everyone has updated.';

  @override
  String get backupLimit => 'Maximum project backups per project (default 5)';

  @override
  String get createBackup => 'Create backup';

  @override
  String get backupCreated => 'Backup created';

  @override
  String get backupNothingToSave => 'Nothing to back up yet.';

  @override
  String backupLimitReached(Object limit) {
    return 'The backup limit ($limit) has been reached. Overwrite the oldest backup?';
  }

  @override
  String get settingsSaved => 'Settings saved';

  @override
  String get checkUpdates => 'Check for updates';

  @override
  String get checking => 'Checking…';

  @override
  String upToDate(Object version) {
    return 'WFM is up to date (v$version)';
  }

  @override
  String updateAvailable(Object version) {
    return 'Update available: $version';
  }

  @override
  String get checkFailed => 'Update check failed';

  @override
  String get viewRelease => 'View release';

  @override
  String versionLabel(Object version) {
    return 'Version $version';
  }

  @override
  String get never => 'never';

  @override
  String get justNow => 'just now';

  @override
  String minutesAgo(Object count) {
    return '${count}m ago';
  }

  @override
  String hoursAgo(Object count) {
    return '${count}h ago';
  }

  @override
  String daysAgo(Object count) {
    return '${count}d ago';
  }

  @override
  String weeksAgo(Object count) {
    return '${count}w ago';
  }

  @override
  String monthsAgo(Object count) {
    return '${count}mo ago';
  }

  @override
  String yearsAgo(Object count) {
    return '${count}y ago';
  }

  @override
  String get renderMode => 'Render on';

  @override
  String get renderLowImpact => 'Low impact mode';

  @override
  String get renderLowImpactHint =>
      'Uses fewer CPU cores so your PC stays responsive. Rendering takes longer.';

  @override
  String get renderOnServer => 'Server';

  @override
  String get renderNameTaken => 'Name already in use';

  @override
  String renderNameTakenBody(Object name) {
    return 'A render named \"$name\" already exists. Overwriting it will wipe the old render.';
  }

  @override
  String get overwrite => 'Overwrite';

  @override
  String useOtherName(Object name) {
    return 'Use \"$name\"';
  }

  @override
  String get sequence => 'Sequence';

  @override
  String get chooseSequence => 'Choose a sequence';

  @override
  String get matchSource => 'Match source';

  @override
  String get outputFormat => 'Format';

  @override
  String get exportFormats => 'Export formats';

  @override
  String renderFormatsFor(Object node) {
    return 'Export formats for $node';
  }

  @override
  String get renderFormatsUnknown =>
      'No export format report is available yet.';

  @override
  String renderFormatsProbeError(Object error) {
    return 'Could not probe export formats: $error';
  }

  @override
  String renderFormatsAvailableCount(Object available, Object total) {
    return '$available of $total export formats available';
  }

  @override
  String get availableFormats => 'Available';

  @override
  String get unavailableFormats => 'Unavailable';

  @override
  String get renderFormatVideoAudio => 'Video and audio';

  @override
  String get renderFormatVideo => 'Video';

  @override
  String get renderFormatAudio => 'Audio';

  @override
  String get renderFormatImageSequence => 'Image sequence';

  @override
  String get serverExportFormats => 'Server export formats';

  @override
  String renderServerFormatUnavailable(Object format) {
    return 'No active server render node reports $format as available.';
  }

  @override
  String get exportRange => 'Range';

  @override
  String get rangeEntire => 'Entire sequence';

  @override
  String rangeEntireSequence(Object name) {
    return 'Entire sequence: $name';
  }

  @override
  String get rangeInOut => 'In/out';

  @override
  String get rangeWorkArea => 'Work area';

  @override
  String get rangeCustom => 'Custom';

  @override
  String get rangeStart => 'Start (seconds)';

  @override
  String get rangeEnd => 'End (seconds)';

  @override
  String get rangeNeedTimes => 'Enter the range start and end in seconds';

  @override
  String get renderAudio => 'Audio';

  @override
  String get preset => 'Preset (optional)';

  @override
  String get advancedOptions => 'Advanced options';

  @override
  String get openInFilmcraftFirst =>
      'Open this project in FilmCraft once so it can be rendered.';

  @override
  String get noSequences => 'This project has no sequences to export.';

  @override
  String get quality => 'Quality (0-100)';

  @override
  String get bitrateKbps => 'Bitrate (kbps)';

  @override
  String get crf => 'CRF';

  @override
  String get bitrateMode => 'Bitrate mode';

  @override
  String get audioCodec => 'Audio codec';

  @override
  String get flacLevel => 'FLAC level';

  @override
  String get hardwareEncoding => 'Hardware encoding';

  @override
  String get renderScale => 'Scale';

  @override
  String get loudnessLufs => 'Loudness (LUFS)';

  @override
  String get h264Profile => 'H.264 profile';

  @override
  String get h264IntraOnly => 'H.264 intra-only';

  @override
  String get proresProfile => 'ProRes profile';

  @override
  String get dnxProfile => 'DNx profile';

  @override
  String get apvProfile => 'APV profile';

  @override
  String get mxfVideoCodec => 'MXF video codec';

  @override
  String get burnCaptions => 'Burn captions';

  @override
  String get alphaChannel => 'Alpha channel';

  @override
  String get exrCompression => 'EXR compression';

  @override
  String get captionSidecar => 'Caption sidecar';

  @override
  String get extraParams => 'Extra export params (JSON)';

  @override
  String get invalidJson => 'Invalid JSON';

  @override
  String get defaultOption => 'Default';

  @override
  String serverUnreachable(Object error) {
    return 'Can\'t reach the server: $error';
  }

  @override
  String get retry => 'Retry';

  @override
  String get license => 'License';

  @override
  String get licenseAgpl => 'Licensed under AGPL-3.0';

  @override
  String get viewOnGitlab => 'View on GitLab';

  @override
  String get loadMore => 'Load more';

  @override
  String deleteRenderBody(Object name) {
    return 'Delete the \"$name\" render? Its exported files stay in the project.';
  }

  @override
  String get sessions => 'Sessions';

  @override
  String get currentSession => 'This session';

  @override
  String get revoke => 'Revoke';

  @override
  String get revokeSessionBody => 'Sign out this session?';

  @override
  String sessionLastSeen(Object time) {
    return 'Last seen $time';
  }

  @override
  String get readOnly => 'Read only';

  @override
  String get takeOver => 'Take ownership';

  @override
  String takeOverBody(Object name) {
    return 'Take ownership of $name?';
  }

  @override
  String ownedBy(Object name) {
    return 'by $name';
  }

  @override
  String userProjects(Object name) {
    return '$name\'s projects';
  }

  @override
  String get userProjectsEmpty => 'No projects yet.';

  @override
  String get selectFiles => 'Select';

  @override
  String get selectAll => 'Select all';

  @override
  String get moveSelected => 'Move selected';

  @override
  String get deleteSelected => 'Delete selected';

  @override
  String get downloadZip => 'Download zip';

  @override
  String get destFolder => 'Destination folder';

  @override
  String selectedCount(Object n) {
    return '$n selected';
  }

  @override
  String get changePhoto => 'Change photo';

  @override
  String get photoOptions => 'Photo options';

  @override
  String get removePhoto => 'Remove photo';

  @override
  String get action => 'Action';

  @override
  String get actor => 'Actor';

  @override
  String get from => 'From';

  @override
  String get to => 'To';

  @override
  String get applyFilters => 'Apply filters';

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get chunkSize => 'Upload chunk size';

  @override
  String get chunkSizeCustom => 'Custom…';

  @override
  String get chunkSizeMb => 'Size in MB';

  @override
  String get account => 'Account';

  @override
  String get invite => 'Invite';

  @override
  String get newInvite => 'New invite';

  @override
  String get inviteReady => 'Invite ready';

  @override
  String get inviteUrl => 'Invite link';

  @override
  String get inviteCode => 'Invite code';

  @override
  String get inviteEmail => 'Email body';

  @override
  String inviteEmailBody(Object url) {
    return 'You have been invited to WFM. Sign up here: $url';
  }

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get invites => 'Invites';

  @override
  String get used => 'Used';

  @override
  String get expired => 'Expired';

  @override
  String get pending => 'Pending';

  @override
  String get usernameOptional => 'Username (optional)';

  @override
  String get nameOptional => 'Name (optional)';

  @override
  String get inviteSignup => 'Create your account';

  @override
  String get signUp => 'Sign up';

  @override
  String get confirmPassword => 'Confirm password';

  @override
  String get passwordsMismatch => 'Passwords do not match';

  @override
  String get revoked => 'Revoked';

  @override
  String get share => 'Share';

  @override
  String get shareProject => 'Share project';

  @override
  String get send => 'Send';

  @override
  String get canView => 'Can view';

  @override
  String get canEdit => 'Can edit';

  @override
  String get accepted => 'Accepted';

  @override
  String get declined => 'Declined';

  @override
  String get accept => 'Accept';

  @override
  String get decline => 'Decline';

  @override
  String shareInviteFrom(Object level, Object user) {
    return 'Invited by $user · $level';
  }

  @override
  String get navShared => 'Shared with me';

  @override
  String get pendingInvites => 'Pending invites';

  @override
  String get sharedProjects => 'Shared projects';

  @override
  String get sharedWithYou => 'Shared with you';

  @override
  String get studentProject => 'Student project';

  @override
  String get noShares =>
      'Nothing shared with you yet. Projects others share with you appear here.';

  @override
  String get autoShares => 'Auto-share';

  @override
  String get autoSharesHint =>
      'These people are invited to every new project your students create.';

  @override
  String get autoShareAdd => 'Add auto-share';

  @override
  String get quotaMb => 'Storage quota (MB)';

  @override
  String get quotaMbHint => 'Leave empty for unlimited';

  @override
  String storageUsed(Object used, Object quota) {
    return '$used of $quota used';
  }

  @override
  String get navNotifications => 'Notifications';

  @override
  String get noNotifications => 'No notifications yet';

  @override
  String get noSessions => 'No sessions yet.';

  @override
  String get markAllRead => 'Mark all read';

  @override
  String get deleteAllNotifications => 'Delete all';

  @override
  String get deleteAllNotificationsConfirm =>
      'Delete all notifications? This cannot be undone.';

  @override
  String get dismissNotification => 'Dismiss';

  @override
  String notifShareInvite(Object from, Object project) {
    return '$from invited you to $project';
  }

  @override
  String notifShareAuto(Object from, Object project) {
    return '$from shared $project with you';
  }

  @override
  String notifShareAccepted(Object from, Object project) {
    return '$from accepted your invite to $project';
  }

  @override
  String notifShareDeclined(Object from, Object project) {
    return '$from declined your invite to $project';
  }

  @override
  String notifRenderDone(Object name, Object project) {
    return 'Render finished: $name in $project';
  }

  @override
  String notifRenderFailed(Object name, Object project) {
    return 'Render failed: $name in $project';
  }

  @override
  String notifNodeOffline(Object name) {
    return 'Render node $name went offline';
  }

  @override
  String get shareLinks => 'Share links';

  @override
  String get createLink => 'Create link';

  @override
  String get scopeProject => 'Whole project';

  @override
  String get scopeRenders => 'Renders only';

  @override
  String get expiryNever => 'Never expires';

  @override
  String get expiryDay => '1 day';

  @override
  String get expiryWeek => '7 days';

  @override
  String get expiryMonth => '30 days';

  @override
  String linkExpires(Object when) {
    return 'Expires $when';
  }

  @override
  String get linkEmpty => 'Nothing to show';

  @override
  String get linkRendersOnly => 'Renders only';

  @override
  String get duplicate => 'Duplicate';

  @override
  String get saveCopy => 'Save a copy';

  @override
  String get useTemplate => 'Use template';

  @override
  String get template => 'Template';

  @override
  String get markTemplate => 'Mark as template';

  @override
  String get unmarkTemplate => 'Unmark template';

  @override
  String get projectDuplicated => 'Copy created';

  @override
  String get projectPreloaded => 'Project preloaded';

  @override
  String get preloadBusy => 'Close the editor before preloading this project.';

  @override
  String get projectGone => 'This project no longer exists.';

  @override
  String get comments => 'Comments';

  @override
  String get noComments => 'No comments yet';

  @override
  String get writeComment => 'Write a comment';

  @override
  String get editComment => 'Edit comment';

  @override
  String get edited => 'edited';

  @override
  String get submitForReview => 'Submit for review';

  @override
  String get withdrawSubmission => 'Withdraw submission';

  @override
  String get markReviewed => 'Mark reviewed';

  @override
  String get returnToDraft => 'Return to draft';

  @override
  String get statusSubmitted => 'Submitted';

  @override
  String get statusReviewed => 'Reviewed';

  @override
  String notifCoTeacher(Object from, Object name) {
    return '$from added you as a co-teacher of $name';
  }

  @override
  String notifComment(Object from, Object project) {
    return '$from commented on $project';
  }

  @override
  String notifSubmitted(Object from, Object project) {
    return '$from submitted $project for review';
  }

  @override
  String notifReviewed(Object from, Object project) {
    return '$from marked $project reviewed';
  }

  @override
  String notifReturned(Object from, Object project) {
    return '$from returned $project to draft';
  }

  @override
  String get editors => 'Editors';

  @override
  String get filmcraftShortcuts => 'FilmCraft shortcuts';

  @override
  String get scriptcraftShortcuts => 'ScriptCraft shortcuts';

  @override
  String get deckcraftShortcuts => 'DeckCraft shortcuts';

  @override
  String get searchShortcuts => 'Search actions';

  @override
  String get pressShortcut => 'Press the new shortcut';

  @override
  String shortcutConflict(Object action) {
    return 'Already used by $action';
  }

  @override
  String get clearShortcut => 'Clear';

  @override
  String get unbound => 'Unbound';

  @override
  String get resetToDefault => 'Reset to default';

  @override
  String get resetAllShortcuts => 'Reset all shortcuts';

  @override
  String get resetAllShortcutsBody => 'Restore every shortcut to its default?';

  @override
  String unsupportedUploadType(Object names) {
    return 'File type isn\'t allowed: $names';
  }

  @override
  String get uploadFrom => 'Upload from';

  @override
  String get photoLibrary => 'Photo library';

  @override
  String get browseFiles => 'Browse files';

  @override
  String get assign => 'Assign';

  @override
  String get assignProject => 'Assign to students';

  @override
  String get assignment => 'Assignment';

  @override
  String get dueDate => 'Due date';

  @override
  String get noDueDate => 'No due date';

  @override
  String get allowWithdraw => 'Allow unsubmission';

  @override
  String get maxSubmissions => 'Max submissions (0 = unlimited)';

  @override
  String get hiddenFromStudents => 'Hidden from students';

  @override
  String get lockedForStudents => 'Locked';

  @override
  String get submissions => 'Submissions';

  @override
  String attemptsUsed(Object max, Object used) {
    return '$used of $max attempts';
  }

  @override
  String get overdue => 'Overdue';

  @override
  String get unassign => 'Remove assignment';

  @override
  String get unassignBody =>
      'Remove this assignment? Student copies stay as ordinary projects.';

  @override
  String get noStudents => 'No students to assign';

  @override
  String get lateSubmission => 'late';

  @override
  String get assignedToYou => 'Assigned to you';

  @override
  String get dueNow => 'due now';

  @override
  String inMinutes(Object count) {
    return 'in ${count}m';
  }

  @override
  String inHours(Object count) {
    return 'in ${count}h';
  }

  @override
  String inDays(Object count) {
    return 'in ${count}d';
  }

  @override
  String get notStarted => 'Not started';

  @override
  String get inProgress => 'In progress';

  @override
  String inviteUsedBy(Object name) {
    return 'Used by $name';
  }

  @override
  String get wipeAudit => 'Wipe logs';

  @override
  String get wipeAuditBody =>
      'Delete every entry in this activity log? This cannot be undone.';

  @override
  String get nodeSetupHint =>
      'Install WFM on another machine, create a render API key here, then run the command it shows. The node polls this server for render jobs.';

  @override
  String get nodeGuide => 'Setup guide';

  @override
  String get storage => 'Storage';

  @override
  String get storageMedia => 'Media storage';

  @override
  String get storageDatabase => 'Database';

  @override
  String get storageNoUsers => 'No one is using storage yet.';

  @override
  String get storageResync => 'Resync nodes';

  @override
  String storageResyncDone(Object checked, Object copied) {
    return 'Checked $checked objects, copied $copied.';
  }

  @override
  String get openSubmissions => 'Open submissions';

  @override
  String get closeSubmissions => 'Close submissions';

  @override
  String submitConfirmBody(Object name) {
    return 'Submit $name for review?';
  }

  @override
  String get reply => 'Reply';

  @override
  String replyingTo(Object name) {
    return 'Replying to $name';
  }

  @override
  String get writeReply => 'Write a reply';

  @override
  String notifReply(Object from, Object project) {
    return '$from replied to you in $project';
  }

  @override
  String get recentProjects => 'Recent projects';

  @override
  String get latestActivity => 'Latest activity';

  @override
  String get connect => 'Connect';

  @override
  String get connecting => 'Connecting…';

  @override
  String get connectSubtitle =>
      'Enter the address of your school\'s WFM server.';

  @override
  String get serverAddress => 'Server address';

  @override
  String get notAWfmServer => 'Couldn\'t reach a WFM server at that address.';

  @override
  String get updateRequired => 'Update required';

  @override
  String updateRequiredBody(Object server, Object app) {
    return 'This server runs WFM $server but this app is $app. Update the app to continue.';
  }

  @override
  String updateAutomatic(Object version) {
    return 'Downloading and checking WFM $version. The app will close and reopen to finish the update.';
  }

  @override
  String get updateWorking =>
      'The update is being prepared. Keep this window open.';

  @override
  String get updateReadyRestart =>
      'The update is ready. WFM will close, install it, and reopen.';

  @override
  String get updateAutomaticUnavailable =>
      'Automatic updating is not available for this installation. Download the update manually instead.';

  @override
  String get updateAutomaticFailed =>
      'Automatic update failed. Download the update manually instead.';

  @override
  String updateNewerClientBody(Object server, Object app) {
    return 'This server runs WFM $server, but this app is newer ($app). Newer apps cannot connect to older servers. Update the server or use a different server.';
  }

  @override
  String get downloadUpdate => 'Download update';

  @override
  String get checkAgain => 'Check again';

  @override
  String get updateStillRequired =>
      'The app still doesn\'t match the server\'s version.';

  @override
  String get changeServer => 'Change server';

  @override
  String get editorsInBrowser => 'Open editors in the browser';

  @override
  String get editorsInBrowserHint =>
      'Open ScriptCraft and DeckCraft in your default browser instead of an app window.';

  @override
  String get webEditorNoticeTitle => 'FilmCraft in the browser';

  @override
  String get webEditorNoticeBody =>
      'The web editor can be slow on bigger projects. For full performance, install the free WFM desktop app from the Downloads page.';

  @override
  String get webEditorNoticeOpen => 'Open in browser';

  @override
  String get editPreparing => 'Preparing project…';

  @override
  String get editLaunching => 'Starting the editor…';

  @override
  String editPulling(Object done, Object total) {
    return 'Downloading project files ($done of $total)';
  }

  @override
  String get editLockTitle => 'Project is being edited';

  @override
  String editLockHeld(Object holder) {
    return '$holder is editing this project right now. Take over editing?';
  }

  @override
  String get editLockLost =>
      'Editing lock lost. Reopen the project to keep syncing changes.';

  @override
  String get editAlreadyOpen => 'That project is already open in an editor.';

  @override
  String get editDeclined => 'The project is locked by another editor.';

  @override
  String get editMissing => 'The native editor isn\'t installed with this app.';

  @override
  String get autoShareInvites => 'Auto-share invites';

  @override
  String autoShareInviteFrom(Object who, Object level) {
    return '$who wants to automatically share their new projects with you ($level)';
  }

  @override
  String get activeAutoShares => 'Auto-share lists';

  @override
  String autoShareActiveHint(Object who, Object level) {
    return 'New projects by $who and their students are shared with you ($level)';
  }

  @override
  String get leaveAutoShare => 'Leave';

  @override
  String get leaveAutoShareConfirm =>
      'Leave this auto-share list? New projects will stop being shared with you.';

  @override
  String get leaveShare => 'Leave';

  @override
  String get leaveShareConfirm =>
      'Remove this shared project from your list? The owner will be notified.';

  @override
  String get autoSharePending => 'Pending';

  @override
  String get autoShareAccepted => 'Accepted';

  @override
  String get autoShareDeclined => 'Declined';

  @override
  String notifAutoShareInvite(Object from) {
    return '$from wants to automatically share their projects with you';
  }

  @override
  String notifAutoShareAccepted(Object from) {
    return '$from accepted your auto-share invite';
  }

  @override
  String notifAutoShareDeclined(Object from) {
    return '$from declined your auto-share invite';
  }

  @override
  String notifShareLeft(Object from, Object project) {
    return '$from left $project';
  }

  @override
  String get navAnnouncements => 'Announcements';

  @override
  String get newAnnouncement => 'New announcement';

  @override
  String get editAnnouncement => 'Edit announcement';

  @override
  String get deleteAnnouncement => 'Delete announcement';

  @override
  String get deleteAnnouncementConfirm =>
      'Delete this announcement and all its comments?';

  @override
  String get announcementTitle => 'Title';

  @override
  String get announcementBody => 'Announcement';

  @override
  String get markdownHint => 'Markdown formatting is supported.';

  @override
  String get allowComments => 'Allow comments';

  @override
  String get allowReactions => 'Allow reactions';

  @override
  String get noAnnouncements => 'No announcements yet.';

  @override
  String get addReaction => 'Add reaction';

  @override
  String commentCount(Object count) {
    return '$count comments';
  }

  @override
  String get commentsOff => 'Comments are off';

  @override
  String get editedMark => 'edited';

  @override
  String get deleteComment => 'Delete comment';

  @override
  String get deleteCommentConfirm => 'Delete this comment?';

  @override
  String get confirmDeleteComment =>
      'Are you sure you would like to delete this comment?';

  @override
  String get edit => 'Edit';

  @override
  String get post => 'Post';

  @override
  String notifAnnouncement(Object from, Object name) {
    return '$from posted an announcement: $name';
  }

  @override
  String notifAnnComment(Object from, Object name) {
    return '$from commented on $name';
  }

  @override
  String get preferencesSection => 'Preferences';

  @override
  String get aboutSection => 'About';

  @override
  String get navDownloads => 'Downloads';

  @override
  String downloadsIntro(Object tag) {
    return 'Get the WFM apps ($tag). Desktop downloads include the craft editors and helper tools.';
  }

  @override
  String downloadsDesktopPending(Object tag) {
    return 'Desktop builds for $tag are not available yet. They usually appear shortly after a release. Check back soon.';
  }

  @override
  String get downloadsLinux => 'Linux';

  @override
  String get downloadsMacos => 'macOS';

  @override
  String get downloadsWindows => 'Windows';

  @override
  String get downloadsAndroid => 'Android';

  @override
  String get downloadsIos => 'iOS';

  @override
  String get downloadsChooseBuild => 'Choose a build';

  @override
  String get renderWeb => 'Web render';

  @override
  String get unstable => 'unstable';

  @override
  String get renderWebUnstable =>
      'Web render runs in this browser tab. It is unstable on large projects and the tab must stay open until the render finishes.';

  @override
  String get storageGate => 'Storage gate';

  @override
  String get storageGateHint =>
      'Refuse uploads and renders when free space drops below the threshold.';

  @override
  String get storageGateMode => 'Mode';

  @override
  String get storageGateOff => 'Off';

  @override
  String get storageGatePercent => 'Percentage free';

  @override
  String get storageGateGb => 'Gigabytes free';

  @override
  String get storageGateBelowPercent => 'Block under % free';

  @override
  String get storageGateBelowGb => 'Block under GB free';

  @override
  String get storageGateQuota => 'Object pool quota (GB)';

  @override
  String get storageGateQuotaHint =>
      'Object stores report no capacity; the percentage gate is measured against this size.';

  @override
  String storageFree(Object size) {
    return '$size free';
  }

  @override
  String storageGateThresholdPct(Object value) {
    return 'Blocks uploads and renders under $value% free space.';
  }

  @override
  String storageGateThresholdGb(Object value) {
    return 'Blocks uploads and renders under $value GB free space.';
  }

  @override
  String get storageGateTripped =>
      'Tripped: uploads and renders are currently blocked.';

  @override
  String storageGateQuotaLine(Object gb) {
    return 'Object pool quota $gb GB.';
  }

  @override
  String etaLeft(Object time) {
    return '$time left';
  }

  @override
  String get renderNoNode =>
      'No render node connected. Check one in under Render nodes to enable server renders.';

  @override
  String get renderClient => 'Client';

  @override
  String get renderClientNote =>
      'Client render is only available in the desktop app.';

  @override
  String get navLogs => 'Server logs';

  @override
  String get logLevel => 'Level';

  @override
  String get logAll => 'All';

  @override
  String get logError => 'Errors';

  @override
  String get logWarn => 'Warnings';

  @override
  String get logInfo => 'Info';

  @override
  String get logDebug => 'Debug';

  @override
  String get noLogs => 'No log entries yet';

  @override
  String get search => 'Search';

  @override
  String get localStorage => 'Local storage';

  @override
  String get localStorageEmpty => 'No local project files on this device.';

  @override
  String localStorageUsing(Object size) {
    return 'Using $size on this device';
  }

  @override
  String get localStorageUnknown => 'Unknown project';

  @override
  String deleteLocalBody(Object name) {
    return 'Delete local files for \"$name\"? The project on the server is kept.';
  }

  @override
  String get clearLocalStorage => 'Clear all';

  @override
  String get clearLocalBody =>
      'Delete all local project files on this device? Projects on the server are kept.';

  @override
  String get teacherCascadeDisableTitle => 'Disable teacher?';

  @override
  String get teacherCascadeEnableTitle => 'Enable teacher?';

  @override
  String teacherCascadeDisableBody(Object count) {
    return '$count student accounts are linked to this teacher.';
  }

  @override
  String teacherCascadeEnableBody(Object count) {
    return '$count student accounts were disabled with this teacher.';
  }

  @override
  String get teacherCascadeDisableOnly => 'Disable teacher only';

  @override
  String get teacherCascadeEnableOnly => 'Enable teacher only';

  @override
  String teacherCascadeDisableAll(Object count) {
    return 'Disable teacher and $count student accounts';
  }

  @override
  String teacherCascadeEnableAll(Object count) {
    return 'Enable teacher and $count student accounts';
  }

  @override
  String get streamerMode => 'Streamer mode';

  @override
  String get streamerModeHint =>
      'Hide names, avatars and personal details while sharing your screen.';

  @override
  String hiddenUser(Object number) {
    return 'User $number';
  }

  @override
  String hiddenClass(Object number) {
    return 'Class $number';
  }

  @override
  String hiddenDevice(Object number) {
    return 'Device $number';
  }

  @override
  String get hiddenText => 'Hidden text';

  @override
  String get proxiesSection => 'Proxies';

  @override
  String get proxiesHint =>
      'Lower resolution copies of videos for faster editing.';

  @override
  String get proxyJobs => 'Proxy jobs at once';

  @override
  String get proxyPolicy => 'Playback media';

  @override
  String get proxyPolicyUser => 'Let users choose';

  @override
  String get proxyPolicyForceProxy => 'Force proxy';

  @override
  String get proxyPolicyForceRaw => 'Force raw';

  @override
  String get proxyProcessing => 'Processing';

  @override
  String get progress => 'Progress';

  @override
  String get progressEmpty => 'No progress stages yet';

  @override
  String get progressEmptyBody =>
      'Start with your template or build a checklist for this project.';

  @override
  String get useMyTemplate => 'Use my template';

  @override
  String get editStages => 'Edit stages';

  @override
  String get progressEditorTitle => 'Progress stages';

  @override
  String get progressEditorHint =>
      'One stage per line. Indent with two spaces for sub-tasks.';

  @override
  String get progressStages => 'Stages';

  @override
  String get progressTemplate => 'Project progress template';

  @override
  String get progressTemplateEditorHint =>
      'New projects start with these stages. One stage per line; indent with two spaces for sub-tasks.';

  @override
  String progressCount(Object done, Object total) {
    return '$done of $total complete';
  }

  @override
  String get progressTemplateHint =>
      'Choose the stages new projects start with.';

  @override
  String get markRead => 'Mark read';

  @override
  String get markUnread => 'Mark unread';

  @override
  String get exportConflictTitle => 'Export in progress';

  @override
  String exportConflictBody(Object name) {
    return '$name is exporting. You cannot edit and export at the same time.';
  }

  @override
  String get cancelExportOpen => 'Cancel export and open';

  @override
  String get confirmNewPassword => 'Confirm new password';

  @override
  String nodeDeletesIn(Object time) {
    return 'Deletes in $time';
  }

  @override
  String get proxyQueue => 'Proxy queue';

  @override
  String proxyQueueCount(Object count) {
    return '$count in progress';
  }

  @override
  String get serverLogs => 'Server logs';

  @override
  String get serverLogsHint =>
      'Keep diagnostic server logs available to the owner.';

  @override
  String get localAutoClear => 'Auto-clear local storage';

  @override
  String get localAutoClearHint =>
      'Remove unused project copies after the chosen time. Projects with unsynced changes are kept.';

  @override
  String get localAutoClearAge => 'Remove copies unused for';

  @override
  String localAgeDays(Object count) {
    return '$count days';
  }

  @override
  String get youTube => 'YouTube';

  @override
  String get youTubeSettingsHint =>
      'Connect your account to upload finished renders.';

  @override
  String get youTubeNotConfigured =>
      'YouTube uploads are not configured on this server.';

  @override
  String get youTubeNotConnected =>
      'Connect your YouTube account to enable uploads.';

  @override
  String get youTubeConnected => 'Connected';

  @override
  String youTubeConnectedAs(Object channel) {
    return 'Connected as $channel';
  }

  @override
  String youTubeAccountsConnected(Object count) {
    return '$count accounts connected';
  }

  @override
  String get youTubeAddAccount => 'Add account';

  @override
  String get youTubeUnnamedAccount => 'YouTube account';

  @override
  String get youTubeAccount => 'Account';

  @override
  String get youTubeLoadError => 'Could not load the YouTube connection.';

  @override
  String get youTubeDisconnect => 'Disconnect';

  @override
  String get youTubeUpload => 'Upload to YouTube';

  @override
  String get youTubeEditVideo => 'Edit video';

  @override
  String get youTubeCopyLink => 'Copy link';

  @override
  String get youTubeVideoUpdated => 'YouTube video updated';

  @override
  String get youTubeTitle => 'Title';

  @override
  String get youTubeTitleRequired => 'Enter a title.';

  @override
  String get youTubeDescription => 'Description';

  @override
  String get youTubePrivacy => 'Privacy';

  @override
  String get youTubePrivacyPrivate => 'Private';

  @override
  String get youTubePrivacyUnlisted => 'Unlisted';

  @override
  String get youTubePrivacyPublic => 'Public';

  @override
  String get youTubeUploadStarted => 'YouTube upload queued';

  @override
  String get youTubeStatusQueued => 'Queued for YouTube';

  @override
  String get youTubeStatusUploading => 'Uploading to YouTube';

  @override
  String get youTubeStatusProcessing => 'Processing on YouTube';

  @override
  String get youTubeStatusPublished => 'Published on YouTube';

  @override
  String get youTubeStatusFailed => 'YouTube upload failed';

  @override
  String get youTubeReconnect => 'Reconnect YouTube';

  @override
  String get youTubeErrorAuth =>
      'YouTube authorization expired. Reconnect the account.';

  @override
  String get youTubeErrorQuota =>
      'The YouTube upload quota is exhausted. Try again later.';

  @override
  String get youTubeErrorMetadata => 'YouTube rejected the video details.';

  @override
  String get youTubeErrorNetwork =>
      'The upload was interrupted. It will resume automatically.';

  @override
  String get youTubeErrorExport =>
      'The exported file is no longer in the project.';

  @override
  String get youTubeErrorUnsupported =>
      'This export type cannot be uploaded to YouTube.';

  @override
  String get youTubeThumbnail => 'Thumbnail';

  @override
  String get youTubeThumbnailNone => 'No custom thumbnail';

  @override
  String get youTubeThumbnailCurrent => 'Custom thumbnail set';

  @override
  String get youTubeThumbnailLocal => 'Local file';

  @override
  String get youTubeThumbnailProject => 'Project file';

  @override
  String get youTubeThumbnailInvalid =>
      'Choose a PNG or JPEG image up to 2 MB.';

  @override
  String get youTubeThumbnailPickerTitle => 'Choose a project image';

  @override
  String get youTubeThumbnailSearch => 'Search images';

  @override
  String get youTubeThumbnailEmpty => 'No PNG or JPEG images in this project';

  @override
  String get youTubeErrorThumbnail =>
      'The thumbnail could not be uploaded. Choose a PNG or JPEG image up to 2 MB.';

  @override
  String get youTubeErrorApi => 'The YouTube upload failed. Try again later.';

  @override
  String get uploadWhere => 'Where to upload';

  @override
  String get uploadedTo => 'Uploaded to';

  @override
  String get chooseDestinations => 'Choose accounts.';

  @override
  String providerNotReady(String name) {
    return '$name uploads are not available yet.';
  }

  @override
  String get uploadStarted => 'Upload queued';

  @override
  String get videoUpdated => 'Video updated';

  @override
  String get youTubeShorts => 'YouTube Shorts';

  @override
  String get tikTok => 'TikTok';

  @override
  String get instagram => 'Instagram';

  @override
  String get roleStudent => 'Student';

  @override
  String get roleModerator => 'Moderator';

  @override
  String get roleTeacher => 'Teacher';

  @override
  String get roleAdministrator => 'Administrator';

  @override
  String get roleOwner => 'Owner';

  @override
  String get needsReview => 'Needs review';

  @override
  String get approveFinalCut => 'Approve final cut';

  @override
  String get navPublishing => 'Publishing';

  @override
  String get finalCut => 'Final cut';

  @override
  String get finalCutApproved => 'Final approved';

  @override
  String get markFinalCut => 'Mark as final cut';

  @override
  String get removeFinalCut => 'Remove final cut';

  @override
  String removeFinalCutBody(String name) {
    return 'Remove the final cut mark from $name?';
  }

  @override
  String finalCutConfirmBody(String name) {
    return 'Mark $name as the final cut?';
  }

  @override
  String get noReviewItems => 'Nothing waiting for review';

  @override
  String get noClass => 'No class';

  @override
  String get noExportsToSend => 'No exports yet. Render the project first.';

  @override
  String notifFinalCut(String from, String project) {
    return '$from marked $project as a final cut';
  }

  @override
  String notifFinalApproved(String from, String project) {
    return '$from approved the final cut of $project';
  }

  @override
  String notifFinalReturned(String from, String project) {
    return '$from returned the final cut of $project';
  }

  @override
  String get navVideos => 'Videos';

  @override
  String get showOnWfm => 'Show on WFM';

  @override
  String get showOnWfmHint =>
      'People on this server can find and watch it. Uses unlisted or public YouTube privacy.';

  @override
  String get searchVideos => 'Search videos';

  @override
  String get noVideos => 'No videos yet';

  @override
  String get noVideosFound => 'No videos match your search';

  @override
  String get noYourVideos => 'You have not uploaded any videos yet';

  @override
  String get watchVideo => 'Watch video';

  @override
  String get openInYouTube => 'Open in YouTube';

  @override
  String get videoPlaybackExternal =>
      'Open the YouTube player to watch this video.';

  @override
  String get videoShownOnWfm => 'Shown on WFM';

  @override
  String get videoHiddenOnWfm => 'Hidden from WFM';

  @override
  String get videoVisibilityUpdated => 'Video visibility updated';

  @override
  String get videoPrivateShareHint =>
      'Choose unlisted or public YouTube privacy to show this video.';

  @override
  String get contentProvider => 'Provider';

  @override
  String get contentAllProviders => 'All providers';

  @override
  String get contentAllAccounts => 'All accounts';

  @override
  String get contentEmpty => 'No content yet';

  @override
  String get contentEmptyHint =>
      'Connect a platform account in Settings, then refresh.';

  @override
  String get contentNoMatches => 'No content matches these filters';

  @override
  String get contentExternal => 'Uploaded outside WFM';

  @override
  String get viewOnPlatform => 'View on platform';

  @override
  String get reupload => 'Reupload';

  @override
  String get experimentalSection => 'Experimental';

  @override
  String get nativeFilmcraftIpadOS => 'Native FilmCraft for iPadOS';

  @override
  String get nativeFilmcraftIpadOSHint =>
      'Use the built-in native editor on iPad. Reopen the editor after changing this.';

  @override
  String get nativeFilmcraftIOS => 'Native FilmCraft for iOS';

  @override
  String get nativeFilmcraftIOSHint =>
      'Use the built-in native editor on iPhone. This layout is experimental.';

  @override
  String get reuploadVideo => 'Reupload video';
}

/// The translations for English, as used in the United Kingdom (`en_GB`).
class AppLocalizationsEnGb extends AppLocalizationsEn {
  AppLocalizationsEnGb() : super('en_GB');

  @override
  String get windowMinimize => 'Minimise';

  @override
  String get uploadingFiles => 'Uploading files';

  @override
  String uploadProgress(Object done, Object total) {
    return '$done of $total uploaded';
  }

  @override
  String get uploadQueued => 'Queued';

  @override
  String get uploadFinished => 'Upload complete';

  @override
  String get uploadFinishedWithErrors => 'Uploads finished with errors';

  @override
  String uploadsFailed(Object count) {
    return '$count failed';
  }

  @override
  String get uploadsContinue => 'Uploads keep running if you close this.';

  @override
  String deleteAccountBody(Object name) {
    return 'Delete \"$name\"? This cannot be undone. Enter your password to confirm.';
  }

  @override
  String get renderStatusCanceled => 'Cancelled';

  @override
  String get gridView => 'Grid view';

  @override
  String get searchProjects => 'Search projects';

  @override
  String get sortProjects => 'Sort projects';

  @override
  String get sortCreated => 'Created date';

  @override
  String get sortActivity => 'Last activity';

  @override
  String get pinProject => 'Pin project';

  @override
  String get unpinProject => 'Unpin project';

  @override
  String get preload => 'Preload';

  @override
  String get listView => 'List view';

  @override
  String get noAccounts => 'No accounts';

  @override
  String get videosEnabled => 'Videos tab';

  @override
  String get videosEnabledHint =>
      'Let everyone browse shared videos and choose whether to show them on WFM.';

  @override
  String get pagesSection => 'Pages';

  @override
  String get pagesSectionHint =>
      'Choose which pages people can open. Projects, notifications, queue, and settings stay available.';

  @override
  String get homeEnabled => 'Home tab';

  @override
  String get homeEnabledHint => 'Show the Home page.';

  @override
  String get sharedEnabled => 'Shared tab';

  @override
  String get sharedEnabledHint => 'Show projects that were shared with people.';

  @override
  String get announcementsEnabled => 'Announcements tab';

  @override
  String get announcementsEnabledHint => 'Show announcements.';

  @override
  String get manageEnabled => 'Manage tab';

  @override
  String get manageEnabledHint => 'Show account and server management.';

  @override
  String get logsPageEnabled => 'Server logs tab';

  @override
  String get logsPageEnabledHint => 'Show the server logs page.';

  @override
  String get downloadsEnabled => 'Downloads tab';

  @override
  String get downloadsEnabledHint => 'Show desktop and mobile downloads.';

  @override
  String get allowOutdatedWebClients => 'Allow outdated web clients';

  @override
  String get allowOutdatedDesktopClients => 'Allow outdated desktop clients';

  @override
  String get allowOutdatedMobileClients => 'Allow outdated mobile clients';

  @override
  String get renderLowImpact => 'Low impact mode';

  @override
  String get renderLowImpactHint =>
      'Uses fewer CPU cores so your PC stays responsive. Rendering takes longer.';

  @override
  String get license => 'Licence';

  @override
  String get licenseAgpl => 'Licensed under AGPL-3.0';

  @override
  String get viewOnGitlab => 'View on GitLab';

  @override
  String get loadMore => 'Load more';

  @override
  String deleteRenderBody(Object name) {
    return 'Delete the \"$name\" render? Its exported files stay in the project.';
  }

  @override
  String get sessions => 'Sessions';

  @override
  String get revoke => 'Revoke';

  @override
  String get changePhoto => 'Change photo';

  @override
  String get photoOptions => 'Photo options';

  @override
  String get removePhoto => 'Remove photo';

  @override
  String get action => 'Action';

  @override
  String get actor => 'Actor';

  @override
  String get from => 'From';

  @override
  String get to => 'To';

  @override
  String get applyFilters => 'Apply filters';

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get chunkSize => 'Upload chunk size';

  @override
  String get account => 'Account';

  @override
  String get invite => 'Invite';

  @override
  String get newInvite => 'New invite';

  @override
  String get inviteReady => 'Invite ready';

  @override
  String get inviteUrl => 'Invite link';

  @override
  String get inviteCode => 'Invite code';

  @override
  String get inviteEmail => 'Email body';

  @override
  String inviteEmailBody(Object url) {
    return 'You have been invited to WFM. Sign up here: $url';
  }

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get invites => 'Invites';

  @override
  String get used => 'Used';

  @override
  String get expired => 'Expired';

  @override
  String get pending => 'Pending';

  @override
  String get usernameOptional => 'Username (optional)';

  @override
  String get nameOptional => 'Name (optional)';

  @override
  String get inviteSignup => 'Create your account';

  @override
  String get signUp => 'Sign up';

  @override
  String get confirmPassword => 'Confirm password';

  @override
  String get passwordsMismatch => 'Passwords do not match';

  @override
  String get revoked => 'Revoked';

  @override
  String get share => 'Share';

  @override
  String get shareProject => 'Share project';

  @override
  String get send => 'Send';

  @override
  String get canView => 'Can view';

  @override
  String get canEdit => 'Can edit';

  @override
  String get accepted => 'Accepted';

  @override
  String get declined => 'Declined';

  @override
  String get accept => 'Accept';

  @override
  String get decline => 'Decline';

  @override
  String shareInviteFrom(Object level, Object user) {
    return 'Invited by $user · $level';
  }

  @override
  String get navShared => 'Shared with me';

  @override
  String get pendingInvites => 'Pending invites';

  @override
  String get sharedProjects => 'Shared projects';

  @override
  String get sharedWithYou => 'Shared with you';

  @override
  String get studentProject => 'Student project';

  @override
  String get noShares =>
      'Nothing shared with you yet. Projects others share with you appear here.';

  @override
  String get autoShares => 'Auto-share';

  @override
  String get autoSharesHint =>
      'These people are invited to every new project your students create.';

  @override
  String get autoShareAdd => 'Add auto-share';

  @override
  String get quotaMb => 'Storage quota (MB)';

  @override
  String get quotaMbHint => 'Leave empty for unlimited';

  @override
  String storageUsed(Object used, Object quota) {
    return '$used of $quota used';
  }

  @override
  String get navNotifications => 'Notifications';

  @override
  String get noNotifications => 'No notifications yet';

  @override
  String get markAllRead => 'Mark all read';

  @override
  String get deleteAllNotifications => 'Delete all';

  @override
  String get deleteAllNotificationsConfirm =>
      'Delete all notifications? This cannot be undone.';

  @override
  String notifShareInvite(Object from, Object project) {
    return '$from invited you to $project';
  }

  @override
  String notifShareAuto(Object from, Object project) {
    return '$from shared $project with you';
  }

  @override
  String notifShareAccepted(Object from, Object project) {
    return '$from accepted your invite to $project';
  }

  @override
  String notifShareDeclined(Object from, Object project) {
    return '$from declined your invite to $project';
  }

  @override
  String notifRenderDone(Object name, Object project) {
    return 'Render finished: $name in $project';
  }

  @override
  String notifRenderFailed(Object name, Object project) {
    return 'Render failed: $name in $project';
  }

  @override
  String notifNodeOffline(Object name) {
    return 'Render node $name went offline';
  }

  @override
  String get shareLinks => 'Share links';

  @override
  String get createLink => 'Create link';

  @override
  String get scopeProject => 'Whole project';

  @override
  String get scopeRenders => 'Renders only';

  @override
  String get expiryNever => 'Never expires';

  @override
  String get expiryDay => '1 day';

  @override
  String get expiryWeek => '7 days';

  @override
  String get expiryMonth => '30 days';

  @override
  String linkExpires(Object when) {
    return 'Expires $when';
  }

  @override
  String get linkEmpty => 'Nothing to show';

  @override
  String get linkRendersOnly => 'Renders only';

  @override
  String get duplicate => 'Duplicate';

  @override
  String get saveCopy => 'Save a copy';

  @override
  String get useTemplate => 'Use template';

  @override
  String get template => 'Template';

  @override
  String get markTemplate => 'Mark as template';

  @override
  String get unmarkTemplate => 'Unmark template';

  @override
  String get projectDuplicated => 'Copy created';

  @override
  String get projectPreloaded => 'Project preloaded';

  @override
  String get preloadBusy => 'Close the editor before preloading this project.';

  @override
  String get comments => 'Comments';

  @override
  String get noComments => 'No comments yet';

  @override
  String get writeComment => 'Write a comment';

  @override
  String get editComment => 'Edit comment';

  @override
  String get edited => 'edited';

  @override
  String get submitForReview => 'Submit for review';

  @override
  String get withdrawSubmission => 'Withdraw submission';

  @override
  String get markReviewed => 'Mark reviewed';

  @override
  String get returnToDraft => 'Return to draft';

  @override
  String get statusSubmitted => 'Submitted';

  @override
  String get statusReviewed => 'Reviewed';

  @override
  String notifComment(Object from, Object project) {
    return '$from commented on $project';
  }

  @override
  String notifSubmitted(Object from, Object project) {
    return '$from submitted $project for review';
  }

  @override
  String notifReviewed(Object from, Object project) {
    return '$from marked $project reviewed';
  }

  @override
  String notifReturned(Object from, Object project) {
    return '$from returned $project to draft';
  }

  @override
  String get editors => 'Editors';

  @override
  String get filmcraftShortcuts => 'FilmCraft shortcuts';

  @override
  String get scriptcraftShortcuts => 'ScriptCraft shortcuts';

  @override
  String get deckcraftShortcuts => 'DeckCraft shortcuts';

  @override
  String get searchShortcuts => 'Search actions';

  @override
  String get pressShortcut => 'Press the new shortcut';

  @override
  String shortcutConflict(Object action) {
    return 'Already used by $action';
  }

  @override
  String get clearShortcut => 'Clear';

  @override
  String get unbound => 'Unbound';

  @override
  String get resetToDefault => 'Reset to default';

  @override
  String get resetAllShortcuts => 'Reset all shortcuts';

  @override
  String get resetAllShortcutsBody => 'Restore every shortcut to its default?';

  @override
  String inviteUsedBy(Object name) {
    return 'Used by $name';
  }

  @override
  String get wipeAudit => 'Wipe logs';

  @override
  String get wipeAuditBody =>
      'Delete every entry in this activity log? This cannot be undone.';

  @override
  String get nodeSetupHint =>
      'Install WFM on another machine, create a render API key here, then run the command it shows. The node polls this server for render jobs.';

  @override
  String get nodeGuide => 'Setup guide';

  @override
  String get storage => 'Storage';

  @override
  String get storageMedia => 'Media storage';

  @override
  String get storageDatabase => 'Database';

  @override
  String get storageNoUsers => 'No one is using storage yet.';

  @override
  String get storageResync => 'Resync nodes';

  @override
  String storageResyncDone(Object checked, Object copied) {
    return 'Checked $checked objects, copied $copied.';
  }

  @override
  String get openSubmissions => 'Open submissions';

  @override
  String get closeSubmissions => 'Close submissions';

  @override
  String submitConfirmBody(Object name) {
    return 'Submit $name for review?';
  }

  @override
  String get reply => 'Reply';

  @override
  String replyingTo(Object name) {
    return 'Replying to $name';
  }

  @override
  String get writeReply => 'Write a reply';

  @override
  String notifReply(Object from, Object project) {
    return '$from replied to you in $project';
  }

  @override
  String get recentProjects => 'Recent projects';

  @override
  String get latestActivity => 'Latest activity';

  @override
  String get connect => 'Connect';

  @override
  String get connecting => 'Connecting…';

  @override
  String get connectSubtitle =>
      'Enter the address of your school\'s WFM server.';

  @override
  String get serverAddress => 'Server address';

  @override
  String get notAWfmServer => 'Couldn\'t reach a WFM server at that address.';

  @override
  String get updateRequired => 'Update required';

  @override
  String updateRequiredBody(Object server, Object app) {
    return 'This server runs WFM $server but this app is $app. Update the app to continue.';
  }

  @override
  String updateAutomatic(Object version) {
    return 'Downloading and checking WFM $version. The app will close and reopen to finish the update.';
  }

  @override
  String get updateWorking =>
      'The update is being prepared. Keep this window open.';

  @override
  String get updateReadyRestart =>
      'The update is ready. WFM will close, install it, and reopen.';

  @override
  String get updateAutomaticUnavailable =>
      'Automatic updating is not available for this installation. Download the update manually instead.';

  @override
  String get updateAutomaticFailed =>
      'Automatic update failed. Download the update manually instead.';

  @override
  String updateNewerClientBody(Object server, Object app) {
    return 'This server runs WFM $server, but this app is newer ($app). Newer apps cannot connect to older servers. Update the server or use a different server.';
  }

  @override
  String get downloadUpdate => 'Download update';

  @override
  String get checkAgain => 'Check again';

  @override
  String get updateStillRequired =>
      'The app still doesn\'t match the server\'s version.';

  @override
  String get changeServer => 'Change server';

  @override
  String get editorsInBrowser => 'Open editors in the browser';

  @override
  String get editorsInBrowserHint =>
      'Open ScriptCraft and DeckCraft in your default browser instead of an app window.';

  @override
  String get webEditorNoticeTitle => 'FilmCraft in the browser';

  @override
  String get webEditorNoticeBody =>
      'The web editor can be slow on bigger projects. For full performance, install the free WFM desktop app from the Downloads page.';

  @override
  String get webEditorNoticeOpen => 'Open in browser';

  @override
  String get editPreparing => 'Preparing project…';

  @override
  String get editLaunching => 'Starting the editor…';

  @override
  String editPulling(Object done, Object total) {
    return 'Downloading project files ($done of $total)';
  }

  @override
  String get editLockTitle => 'Project is being edited';

  @override
  String editLockHeld(Object holder) {
    return '$holder is editing this project right now. Take over editing?';
  }

  @override
  String get editLockLost =>
      'Editing lock lost. Reopen the project to keep syncing changes.';

  @override
  String get editAlreadyOpen => 'That project is already open in an editor.';

  @override
  String get editDeclined => 'The project is locked by another editor.';

  @override
  String get editMissing => 'The native editor isn\'t installed with this app.';

  @override
  String get autoShareInvites => 'Auto-share invites';

  @override
  String autoShareInviteFrom(Object who, Object level) {
    return '$who wants to automatically share their new projects with you ($level)';
  }

  @override
  String get activeAutoShares => 'Auto-share lists';

  @override
  String autoShareActiveHint(Object who, Object level) {
    return 'New projects by $who and their students are shared with you ($level)';
  }

  @override
  String get leaveAutoShare => 'Leave';

  @override
  String get leaveAutoShareConfirm =>
      'Leave this auto-share list? New projects will stop being shared with you.';

  @override
  String get leaveShare => 'Leave';

  @override
  String get leaveShareConfirm =>
      'Remove this shared project from your list? The owner will be notified.';

  @override
  String get autoSharePending => 'Pending';

  @override
  String get autoShareAccepted => 'Accepted';

  @override
  String get autoShareDeclined => 'Declined';

  @override
  String notifAutoShareInvite(Object from) {
    return '$from wants to automatically share their projects with you';
  }

  @override
  String notifAutoShareAccepted(Object from) {
    return '$from accepted your auto-share invite';
  }

  @override
  String notifAutoShareDeclined(Object from) {
    return '$from declined your auto-share invite';
  }

  @override
  String notifShareLeft(Object from, Object project) {
    return '$from left $project';
  }

  @override
  String get navAnnouncements => 'Announcements';

  @override
  String get newAnnouncement => 'New announcement';

  @override
  String get editAnnouncement => 'Edit announcement';

  @override
  String get deleteAnnouncement => 'Delete announcement';

  @override
  String get deleteAnnouncementConfirm =>
      'Delete this announcement and all its comments?';

  @override
  String get announcementTitle => 'Title';

  @override
  String get announcementBody => 'Announcement';

  @override
  String get markdownHint => 'Markdown formatting is supported.';

  @override
  String get allowComments => 'Allow comments';

  @override
  String get allowReactions => 'Allow reactions';

  @override
  String get noAnnouncements => 'No announcements yet.';

  @override
  String get addReaction => 'Add reaction';

  @override
  String commentCount(Object count) {
    return '$count comments';
  }

  @override
  String get commentsOff => 'Comments are off';

  @override
  String get editedMark => 'edited';

  @override
  String get deleteComment => 'Delete comment';

  @override
  String get deleteCommentConfirm => 'Delete this comment?';

  @override
  String get confirmDeleteComment =>
      'Are you sure you would like to delete this comment?';

  @override
  String get edit => 'Edit';

  @override
  String get post => 'Post';

  @override
  String notifAnnouncement(Object from, Object name) {
    return '$from posted an announcement: $name';
  }

  @override
  String notifAnnComment(Object from, Object name) {
    return '$from commented on $name';
  }

  @override
  String get preferencesSection => 'Preferences';

  @override
  String get aboutSection => 'About';

  @override
  String get navDownloads => 'Downloads';

  @override
  String downloadsIntro(Object tag) {
    return 'Get the WFM apps ($tag). Desktop downloads include the craft editors and helper tools.';
  }

  @override
  String downloadsDesktopPending(Object tag) {
    return 'Desktop builds for $tag are not available yet. They usually appear shortly after a release. Check back soon.';
  }

  @override
  String get downloadsLinux => 'Linux';

  @override
  String get downloadsMacos => 'macOS';

  @override
  String get downloadsWindows => 'Windows';

  @override
  String get downloadsAndroid => 'Android';

  @override
  String get downloadsIos => 'iOS';

  @override
  String get downloadsChooseBuild => 'Choose a build';

  @override
  String get renderWeb => 'Web render';

  @override
  String get unstable => 'unstable';

  @override
  String get renderWebUnstable =>
      'Web render runs in this browser tab. It is unstable on large projects and the tab must stay open until the render finishes.';

  @override
  String get storageGate => 'Storage gate';

  @override
  String get storageGateHint =>
      'Refuse uploads and renders when free space drops below the threshold.';

  @override
  String get storageGateMode => 'Mode';

  @override
  String get storageGateOff => 'Off';

  @override
  String get storageGatePercent => 'Percentage free';

  @override
  String get storageGateGb => 'Gigabytes free';

  @override
  String get storageGateBelowPercent => 'Block under % free';

  @override
  String get storageGateBelowGb => 'Block under GB free';

  @override
  String get storageGateQuota => 'Object pool quota (GB)';

  @override
  String get storageGateQuotaHint =>
      'Object stores report no capacity; the percentage gate is measured against this size.';

  @override
  String storageFree(Object size) {
    return '$size free';
  }

  @override
  String storageGateThresholdPct(Object value) {
    return 'Blocks uploads and renders under $value% free space.';
  }

  @override
  String storageGateThresholdGb(Object value) {
    return 'Blocks uploads and renders under $value GB free space.';
  }

  @override
  String get storageGateTripped =>
      'Tripped: uploads and renders are currently blocked.';

  @override
  String storageGateQuotaLine(Object gb) {
    return 'Object pool quota $gb GB.';
  }

  @override
  String etaLeft(Object time) {
    return '$time left';
  }

  @override
  String get renderNoNode =>
      'No render node connected. Check one in under Render nodes to enable server renders.';

  @override
  String get renderClient => 'Client';

  @override
  String get renderClientNote =>
      'Client render is only available in the desktop app.';

  @override
  String get navLogs => 'Server logs';

  @override
  String get logLevel => 'Level';

  @override
  String get logAll => 'All';

  @override
  String get logError => 'Errors';

  @override
  String get logWarn => 'Warnings';

  @override
  String get logInfo => 'Info';

  @override
  String get logDebug => 'Debug';

  @override
  String get noLogs => 'No log entries yet';

  @override
  String get search => 'Search';

  @override
  String get teacherCascadeDisableTitle => 'Disable teacher?';

  @override
  String get teacherCascadeEnableTitle => 'Enable teacher?';

  @override
  String teacherCascadeDisableBody(Object count) {
    return '$count student accounts are linked to this teacher.';
  }

  @override
  String teacherCascadeEnableBody(Object count) {
    return '$count student accounts were disabled with this teacher.';
  }

  @override
  String get teacherCascadeDisableOnly => 'Disable teacher only';

  @override
  String get teacherCascadeEnableOnly => 'Enable teacher only';

  @override
  String teacherCascadeDisableAll(Object count) {
    return 'Disable teacher and $count student accounts';
  }

  @override
  String teacherCascadeEnableAll(Object count) {
    return 'Enable teacher and $count student accounts';
  }

  @override
  String get streamerMode => 'Streamer mode';

  @override
  String get streamerModeHint =>
      'Hide names, avatars and personal details while sharing your screen.';

  @override
  String hiddenUser(Object number) {
    return 'User $number';
  }

  @override
  String hiddenClass(Object number) {
    return 'Class $number';
  }

  @override
  String hiddenDevice(Object number) {
    return 'Device $number';
  }

  @override
  String get hiddenText => 'Hidden text';

  @override
  String get proxiesSection => 'Proxies';

  @override
  String get proxiesHint =>
      'Lower resolution copies of videos for faster editing.';

  @override
  String get proxyJobs => 'Proxy jobs at once';

  @override
  String get proxyPolicy => 'Playback media';

  @override
  String get proxyPolicyUser => 'Let users choose';

  @override
  String get proxyPolicyForceProxy => 'Force proxy';

  @override
  String get proxyPolicyForceRaw => 'Force raw';

  @override
  String get proxyProcessing => 'Processing';

  @override
  String get progress => 'Progress';

  @override
  String get progressEmpty => 'No progress stages yet';

  @override
  String get progressEmptyBody =>
      'Start with your template or build a checklist for this project.';

  @override
  String get useMyTemplate => 'Use my template';

  @override
  String get editStages => 'Edit stages';

  @override
  String get progressEditorTitle => 'Progress stages';

  @override
  String get progressEditorHint =>
      'One stage per line. Indent with two spaces for sub-tasks.';

  @override
  String get progressStages => 'Stages';

  @override
  String get progressTemplate => 'Project progress template';

  @override
  String get progressTemplateEditorHint =>
      'New projects start with these stages. One stage per line; indent with two spaces for sub-tasks.';

  @override
  String progressCount(Object done, Object total) {
    return '$done of $total complete';
  }

  @override
  String get progressTemplateHint =>
      'Choose the stages new projects start with.';

  @override
  String get markRead => 'Mark read';

  @override
  String get markUnread => 'Mark unread';

  @override
  String get exportConflictTitle => 'Export in progress';

  @override
  String exportConflictBody(Object name) {
    return '$name is exporting. You cannot edit and export at the same time.';
  }

  @override
  String get cancelExportOpen => 'Cancel export and open';

  @override
  String get confirmNewPassword => 'Confirm new password';

  @override
  String nodeDeletesIn(Object time) {
    return 'Deletes in $time';
  }

  @override
  String get proxyQueue => 'Proxy queue';

  @override
  String proxyQueueCount(Object count) {
    return '$count in progress';
  }

  @override
  String get serverLogs => 'Server logs';

  @override
  String get serverLogsHint =>
      'Keep diagnostic server logs available to the owner.';

  @override
  String get localAutoClear => 'Auto-clear local storage';

  @override
  String get localAutoClearHint =>
      'Remove unused project copies after the chosen time. Projects with unsynced changes are kept.';

  @override
  String get localAutoClearAge => 'Remove copies unused for';

  @override
  String localAgeDays(Object count) {
    return '$count days';
  }

  @override
  String get youTube => 'YouTube';

  @override
  String get youTubeSettingsHint =>
      'Connect your account to upload finished renders.';

  @override
  String get youTubeNotConfigured =>
      'YouTube uploads are not configured on this server.';

  @override
  String get youTubeNotConnected =>
      'Connect your YouTube account to enable uploads.';

  @override
  String get youTubeConnected => 'Connected';

  @override
  String youTubeConnectedAs(Object channel) {
    return 'Connected as $channel';
  }

  @override
  String youTubeAccountsConnected(Object count) {
    return '$count accounts connected';
  }

  @override
  String get youTubeAddAccount => 'Add account';

  @override
  String get youTubeUnnamedAccount => 'YouTube account';

  @override
  String get youTubeAccount => 'Account';

  @override
  String get youTubeLoadError => 'Could not load the YouTube connection.';

  @override
  String get youTubeDisconnect => 'Disconnect';

  @override
  String get youTubeUpload => 'Upload to YouTube';

  @override
  String get youTubeEditVideo => 'Edit video';

  @override
  String get youTubeCopyLink => 'Copy link';

  @override
  String get youTubeVideoUpdated => 'YouTube video updated';

  @override
  String get youTubeTitle => 'Title';

  @override
  String get youTubeTitleRequired => 'Enter a title.';

  @override
  String get youTubeDescription => 'Description';

  @override
  String get youTubePrivacy => 'Privacy';

  @override
  String get youTubePrivacyPrivate => 'Private';

  @override
  String get youTubePrivacyUnlisted => 'Unlisted';

  @override
  String get youTubePrivacyPublic => 'Public';

  @override
  String get youTubeUploadStarted => 'YouTube upload queued';

  @override
  String get youTubeStatusQueued => 'Queued for YouTube';

  @override
  String get youTubeStatusUploading => 'Uploading to YouTube';

  @override
  String get youTubeStatusProcessing => 'Processing on YouTube';

  @override
  String get youTubeStatusPublished => 'Published on YouTube';

  @override
  String get youTubeStatusFailed => 'YouTube upload failed';

  @override
  String get youTubeReconnect => 'Reconnect YouTube';

  @override
  String get youTubeErrorAuth =>
      'YouTube authorization expired. Reconnect the account.';

  @override
  String get youTubeErrorQuota =>
      'The YouTube upload quota is exhausted. Try again later.';

  @override
  String get youTubeErrorMetadata => 'YouTube rejected the video details.';

  @override
  String get youTubeErrorNetwork =>
      'The upload was interrupted. It will resume automatically.';

  @override
  String get youTubeErrorExport =>
      'The exported file is no longer in the project.';

  @override
  String get youTubeErrorUnsupported =>
      'This export type cannot be uploaded to YouTube.';

  @override
  String get youTubeThumbnail => 'Thumbnail';

  @override
  String get youTubeThumbnailNone => 'No custom thumbnail';

  @override
  String get youTubeThumbnailCurrent => 'Custom thumbnail set';

  @override
  String get youTubeThumbnailLocal => 'Local file';

  @override
  String get youTubeThumbnailProject => 'Project file';

  @override
  String get youTubeThumbnailInvalid =>
      'Choose a PNG or JPEG image up to 2 MB.';

  @override
  String get youTubeThumbnailPickerTitle => 'Choose a project image';

  @override
  String get youTubeThumbnailSearch => 'Search images';

  @override
  String get youTubeThumbnailEmpty => 'No PNG or JPEG images in this project';

  @override
  String get youTubeErrorThumbnail =>
      'The thumbnail could not be uploaded. Choose a PNG or JPEG image up to 2 MB.';

  @override
  String get youTubeErrorApi => 'The YouTube upload failed. Try again later.';

  @override
  String get uploadWhere => 'Where to upload';

  @override
  String get uploadedTo => 'Uploaded to';

  @override
  String get chooseDestinations => 'Choose accounts.';

  @override
  String providerNotReady(String name) {
    return '$name uploads are not available yet.';
  }

  @override
  String get uploadStarted => 'Upload queued';

  @override
  String get videoUpdated => 'Video updated';

  @override
  String get youTubeShorts => 'YouTube Shorts';

  @override
  String get tikTok => 'TikTok';

  @override
  String get instagram => 'Instagram';

  @override
  String get roleStudent => 'Student';

  @override
  String get roleModerator => 'Moderator';

  @override
  String get roleTeacher => 'Teacher';

  @override
  String get roleAdministrator => 'Administrator';

  @override
  String get roleOwner => 'Owner';

  @override
  String get needsReview => 'Needs review';

  @override
  String get approveFinalCut => 'Approve final cut';

  @override
  String get navPublishing => 'Publishing';

  @override
  String get finalCut => 'Final cut';

  @override
  String get finalCutApproved => 'Final approved';

  @override
  String get markFinalCut => 'Mark as final cut';

  @override
  String get removeFinalCut => 'Remove final cut';

  @override
  String removeFinalCutBody(String name) {
    return 'Remove the final cut mark from $name?';
  }

  @override
  String finalCutConfirmBody(String name) {
    return 'Mark $name as the final cut?';
  }

  @override
  String get noReviewItems => 'Nothing waiting for review';

  @override
  String get noClass => 'No class';

  @override
  String get noExportsToSend => 'No exports yet. Render the project first.';

  @override
  String notifFinalCut(String from, String project) {
    return '$from marked $project as a final cut';
  }

  @override
  String notifFinalApproved(String from, String project) {
    return '$from approved the final cut of $project';
  }

  @override
  String notifFinalReturned(String from, String project) {
    return '$from returned the final cut of $project';
  }

  @override
  String get navVideos => 'Videos';

  @override
  String get showOnWfm => 'Show on WFM';

  @override
  String get showOnWfmHint =>
      'People on this server can find and watch it. Uses unlisted or public YouTube privacy.';

  @override
  String get searchVideos => 'Search videos';

  @override
  String get noVideos => 'No videos yet';

  @override
  String get noVideosFound => 'No videos match your search';

  @override
  String get noYourVideos => 'You have not uploaded any videos yet';

  @override
  String get watchVideo => 'Watch video';

  @override
  String get openInYouTube => 'Open in YouTube';

  @override
  String get videoPlaybackExternal =>
      'Open the YouTube player to watch this video.';

  @override
  String get videoShownOnWfm => 'Shown on WFM';

  @override
  String get videoHiddenOnWfm => 'Hidden from WFM';

  @override
  String get videoVisibilityUpdated => 'Video visibility updated';

  @override
  String get videoPrivateShareHint =>
      'Choose unlisted or public YouTube privacy to show this video.';

  @override
  String get contentProvider => 'Provider';

  @override
  String get contentAllProviders => 'All providers';

  @override
  String get contentAllAccounts => 'All accounts';

  @override
  String get contentEmpty => 'No content yet';

  @override
  String get contentEmptyHint =>
      'Connect a platform account in Settings, then refresh.';

  @override
  String get contentNoMatches => 'No content matches these filters';

  @override
  String get contentExternal => 'Uploaded outside WFM';

  @override
  String get viewOnPlatform => 'View on platform';

  @override
  String get reupload => 'Reupload';

  @override
  String get experimentalSection => 'Experimental';

  @override
  String get nativeFilmcraftIpadOS => 'Native FilmCraft for iPadOS';

  @override
  String get nativeFilmcraftIpadOSHint =>
      'Use the built-in native editor on iPad. Reopen the editor after changing this.';

  @override
  String get nativeFilmcraftIOS => 'Native FilmCraft for iOS';

  @override
  String get nativeFilmcraftIOSHint =>
      'Use the built-in native editor on iPhone. This layout is experimental.';

  @override
  String get reuploadVideo => 'Reupload video';
}
