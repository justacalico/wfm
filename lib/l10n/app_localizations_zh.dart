// coverage:ignore-file

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'WFM';

  @override
  String get cancel => '取消';

  @override
  String get ok => '确定';

  @override
  String get confirm => '确认';

  @override
  String get done => '完成';

  @override
  String get save => '保存';

  @override
  String get delete => '删除';

  @override
  String get rename => '重命名';

  @override
  String get fileExists => '同名文件已存在。';

  @override
  String get extensionLocked => '更改文件扩展名会破坏文件，此操作已被阻止。';

  @override
  String get renameFailed => '重命名文件失败。';

  @override
  String get download => '下载';

  @override
  String get close => '关闭';

  @override
  String get windowMinimize => '最小化';

  @override
  String get windowZoom => '缩放';

  @override
  String get openExternally => '在外部打开';

  @override
  String get playbackError => '无法播放此文件。';

  @override
  String get play => '播放';

  @override
  String get pause => '暂停';

  @override
  String get mute => '静音';

  @override
  String get unmute => '取消静音';

  @override
  String get create => '创建';

  @override
  String get refresh => '刷新';

  @override
  String get uploadingFiles => '正在上传文件';

  @override
  String uploadProgress(Object done, Object total) {
    return '已上传 $done/$total 个文件';
  }

  @override
  String get uploadQueued => '排队中';

  @override
  String get uploadFinished => '上传完成';

  @override
  String get uploadFinishedWithErrors => '上传完成，但有错误';

  @override
  String uploadsFailed(Object count) {
    return '$count 个失败';
  }

  @override
  String get uploadsContinue => '关闭此面板后上传仍会继续。';

  @override
  String get upload => '上传';

  @override
  String get enable => '启用';

  @override
  String get disable => '禁用';

  @override
  String get logout => '退出登录';

  @override
  String get welcomeTitle => '欢迎使用 WFM';

  @override
  String get setupSubtitle => '创建所有者账户以开始使用。';

  @override
  String get yourName => '你的姓名';

  @override
  String get username => '用户名';

  @override
  String get password => '密码';

  @override
  String get creating => '正在创建…';

  @override
  String get createOwner => '创建所有者';

  @override
  String get signIn => '登录';

  @override
  String get signingIn => '正在登录…';

  @override
  String signInFailed(Object error) {
    return '登录失败：$error';
  }

  @override
  String get trustedProxies => '受信任的代理';

  @override
  String get trustedProxiesHint =>
      '以逗号分隔的 IP 或 CIDR 网段，例如 10.0.0.1, 172.16.0.0/12';

  @override
  String get navHome => '首页';

  @override
  String get navProjects => '项目';

  @override
  String get navManage => '管理';

  @override
  String get navSettings => '设置';

  @override
  String greeting(Object name) {
    return '你好，$name';
  }

  @override
  String get projects => '项目';

  @override
  String get newProject => '新建项目';

  @override
  String get projectName => '项目名称';

  @override
  String get noProjects => '还没有项目，创建一个开始使用。';

  @override
  String editedAgo(Object when) {
    return '编辑于 $when';
  }

  @override
  String get editInFilmcraft => '编辑';

  @override
  String get openScript => '写剧本';

  @override
  String get openBoards => '画故事板';

  @override
  String get renameProject => '重命名项目';

  @override
  String get displayName => '显示名称';

  @override
  String get deleteProject => '删除项目';

  @override
  String deleteAccountBody(Object name) {
    return '删除“$name”？此操作无法撤销。请输入你的密码以确认。';
  }

  @override
  String deleteProjectBody(Object name) {
    return '删除“$name”及其所有媒体？此操作无法撤销。';
  }

  @override
  String get back => '返回';

  @override
  String get addToFolder => '添加到文件夹';

  @override
  String get moveToFolder => '移动到文件夹';

  @override
  String get noFolder => '无文件夹';

  @override
  String get renameFolder => '重命名文件夹';

  @override
  String deleteFolderBody(Object name) {
    return '删除文件夹“$name”？其中的项目和子文件夹会保留并移出。';
  }

  @override
  String get noMatchingProjects => '没有符合搜索条件的项目。';

  @override
  String get noMatchingShortcuts => '没有匹配的快捷键。';

  @override
  String get files => '文件';

  @override
  String get renders => '渲染';

  @override
  String get emptyFolder => '空文件夹';

  @override
  String get emptyFolderUpload => '空文件夹。点击“上传”添加文件。';

  @override
  String get newFolder => '新建文件夹';

  @override
  String get folderName => '文件夹名称';

  @override
  String get newName => '新名称';

  @override
  String deleteFileBody(Object path) {
    return '删除“$path”？';
  }

  @override
  String get noRenders => '还没有渲染任务。';

  @override
  String get renderOutputMissing => '输出缺失';

  @override
  String get renderQueue => '队列';

  @override
  String get renderQueueEmpty => '还没有渲染任务。';

  @override
  String get renderQueueLoadError => '无法加载渲染任务。';

  @override
  String get clearQueue => '清空队列';

  @override
  String clearQueueBody(Object count) {
    return '从队列中移除 $count 个未运行的渲染任务？导出的文件会保留。';
  }

  @override
  String get openProject => '打开项目';

  @override
  String get renderStatusQueued => '排队中';

  @override
  String get renderStatusRunning => '渲染中';

  @override
  String get renderStatusDone => '已完成';

  @override
  String get renderStatusFailed => '失败';

  @override
  String get renderStatusCanceled => '已取消';

  @override
  String get newRender => '新建渲染';

  @override
  String get render => '渲染';

  @override
  String get queuing => '正在排队…';

  @override
  String renderStatus(Object status, Object when) {
    return '$status  ·  $when';
  }

  @override
  String get renderAlreadyActive => '该项目已有一个正在进行的渲染。';

  @override
  String get outputName => '输出名称';

  @override
  String get resolution => '分辨率';

  @override
  String get addClips => '从浏览器中添加片段';

  @override
  String clipsCount(Object count) {
    return '片段 ($count)';
  }

  @override
  String browseFolder(Object folder) {
    return '浏览：$folder';
  }

  @override
  String get manage => '管理';

  @override
  String get nothingToManage => '没有可管理的内容。';

  @override
  String get accounts => '账户';

  @override
  String get classes => '班级';

  @override
  String get schoolClass => '班级';

  @override
  String get newClass => '新建班级';

  @override
  String get className => '班级名称';

  @override
  String get renameClass => '重命名班级';

  @override
  String get noClasses => '还没有班级';

  @override
  String get unmanagedClass => '未分班';

  @override
  String memberCount(Object count) {
    return '$count 名成员';
  }

  @override
  String get moveToClass => '移到班级';

  @override
  String deleteClassBody(Object name) {
    return '删除班级“$name”？其中成员将移入未分班。';
  }

  @override
  String get add => '添加';

  @override
  String get remove => '移除';

  @override
  String get coTeachers => '协作教师';

  @override
  String coTeacherCount(Object count) {
    return '$count 位协作教师';
  }

  @override
  String get addCoTeacher => '添加协作教师';

  @override
  String get coTeacherNew => '创建新账号';

  @override
  String removeCoTeacherBody(Object name) {
    return '将 $name 移出协作教师？其账号将保留。';
  }

  @override
  String get activity => '动态';

  @override
  String get renderNodes => '渲染节点';

  @override
  String get newAccount => '新建账户';

  @override
  String get editAccount => '编辑账户';

  @override
  String get name => '姓名';

  @override
  String get role => '角色';

  @override
  String get studentIdOptional => 'ID（可选）';

  @override
  String get noteOptional => '备注（最多 20 个字符）';

  @override
  String get resetPassword => '重置密码';

  @override
  String resetPasswordTitle(Object username) {
    return '重置密码：$username';
  }

  @override
  String get newPassword => '新密码';

  @override
  String get passwordReset => '密码已重置';

  @override
  String get disabledSuffix => '（已禁用）';

  @override
  String userLine(Object username, Object when) {
    return '@$username  ·  上次登录 $when';
  }

  @override
  String get gridView => '网格视图';

  @override
  String get searchProjects => '搜索项目';

  @override
  String get sortProjects => '项目排序';

  @override
  String get sortCreated => '创建时间';

  @override
  String get sortActivity => '最近活动';

  @override
  String get pinProject => '置顶项目';

  @override
  String get unpinProject => '取消置顶';

  @override
  String get preload => '预加载';

  @override
  String get listView => '列表视图';

  @override
  String get noAccounts => '暂无账号。';

  @override
  String get nothingRecorded => '暂无记录。';

  @override
  String get newNode => '新建渲染 API 密钥';

  @override
  String get nodeName => '密钥名称';

  @override
  String nodeCreatedTitle(Object name) {
    return '渲染 API 密钥“$name”已创建';
  }

  @override
  String get nodeTokenNote => '请保存此 API 密钥，它只显示一次。启动节点：';

  @override
  String get internalNodeName => '此服务器';

  @override
  String get internalNodeSubtitle => '在此服务器上运行';

  @override
  String get noNodes => '暂无渲染节点。';

  @override
  String lastSeen(Object when) {
    return '最近在线 $when';
  }

  @override
  String get deleteNode => '删除节点';

  @override
  String deleteNodeBody(Object name) {
    return '删除节点“$name”？';
  }

  @override
  String get settings => '设置';

  @override
  String get language => '语言';

  @override
  String get langSystem => '跟随系统';

  @override
  String get theme => '主题';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get themeOled => '纯黑';

  @override
  String get changePassword => '修改密码';

  @override
  String get currentPassword => '当前密码';

  @override
  String get passwordChanged => '密码已修改';

  @override
  String get serverSection => '服务器';

  @override
  String get videosEnabled => '视频标签页';

  @override
  String get videosEnabledHint => '允许所有人浏览共享视频，并选择是否在 WFM 上显示。';

  @override
  String get pagesSection => '页面';

  @override
  String get pagesSectionHint => '选择大家可以打开的页面。项目、通知、队列和设置始终保留。';

  @override
  String get homeEnabled => '首页标签页';

  @override
  String get homeEnabledHint => '显示首页。';

  @override
  String get sharedEnabled => '与我共享标签页';

  @override
  String get sharedEnabledHint => '显示分享给别人的项目。';

  @override
  String get announcementsEnabled => '公告标签页';

  @override
  String get announcementsEnabledHint => '显示公告。';

  @override
  String get manageEnabled => '管理标签页';

  @override
  String get manageEnabledHint => '显示账号和服务器管理。';

  @override
  String get logsPageEnabled => '服务器日志标签页';

  @override
  String get logsPageEnabledHint => '显示服务器日志页面。';

  @override
  String get downloadsEnabled => '下载标签页';

  @override
  String get downloadsEnabledHint => '显示桌面和移动端下载。';

  @override
  String get trustedProxiesHelp =>
      '仅信任来自这些地址的 X-Forwarded-For。除非服务器位于反向代理之后，否则请留空。';

  @override
  String get enforceHttps => '强制 HTTPS';

  @override
  String get enforceHttpsHint =>
      '将所有 HTTP 流量重定向到 HTTPS。若位于反向代理之后，请先将代理加入受信任的代理列表。';

  @override
  String get enforceHttpsLocked => '由服务器配置锁定（WFM_ENFORCE_HTTPS）。';

  @override
  String get allowOutdatedWebClients => '允许旧版本网页客户端';

  @override
  String get allowOutdatedDesktopClients => '允许旧版本桌面客户端';

  @override
  String get allowOutdatedMobileClients => '允许旧版本移动客户端';

  @override
  String get allowOutdatedClientsHint => '允许运行旧版本的应用连接。所有人更新完成后请关闭此选项。';

  @override
  String get backupLimit => '每个项目的备份上限（默认 5）';

  @override
  String get createBackup => '创建备份';

  @override
  String get backupCreated => '备份已创建';

  @override
  String get backupNothingToSave => '还没有可备份的内容。';

  @override
  String backupLimitReached(Object limit) {
    return '已达到备份上限（$limit）。覆盖最旧的备份？';
  }

  @override
  String get settingsSaved => '设置已保存';

  @override
  String get checkUpdates => '检查更新';

  @override
  String get checking => '正在检查…';

  @override
  String upToDate(Object version) {
    return 'WFM 已是最新版本 (v$version)';
  }

  @override
  String updateAvailable(Object version) {
    return '发现新版本：$version';
  }

  @override
  String get checkFailed => '检查更新失败';

  @override
  String get viewRelease => '查看版本';

  @override
  String versionLabel(Object version) {
    return '版本 $version';
  }

  @override
  String get never => '从未';

  @override
  String get justNow => '刚刚';

  @override
  String minutesAgo(Object count) {
    return '$count 分钟前';
  }

  @override
  String hoursAgo(Object count) {
    return '$count 小时前';
  }

  @override
  String daysAgo(Object count) {
    return '$count 天前';
  }

  @override
  String weeksAgo(Object count) {
    return '$count 周前';
  }

  @override
  String monthsAgo(Object count) {
    return '$count 个月前';
  }

  @override
  String yearsAgo(Object count) {
    return '$count 年前';
  }

  @override
  String get renderMode => '渲染位置';

  @override
  String get renderLowImpact => '低影响模式';

  @override
  String get renderLowImpactHint => '使用较少的 CPU 核心，让电脑保持流畅。渲染需要更长时间。';

  @override
  String get renderOnServer => '服务器渲染';

  @override
  String get renderNameTaken => '名称已被使用';

  @override
  String renderNameTakenBody(Object name) {
    return '已存在名为“$name”的渲染，覆盖将清除旧渲染。';
  }

  @override
  String get overwrite => '覆盖';

  @override
  String useOtherName(Object name) {
    return '使用“$name”';
  }

  @override
  String get sequence => '序列';

  @override
  String get chooseSequence => '选择序列';

  @override
  String get matchSource => '匹配源';

  @override
  String get outputFormat => '格式';

  @override
  String get exportFormats => '导出格式';

  @override
  String renderFormatsFor(Object node) {
    return '$node 的导出格式';
  }

  @override
  String get renderFormatsUnknown => '尚无导出格式检测报告。';

  @override
  String renderFormatsProbeError(Object error) {
    return '无法检测导出格式：$error';
  }

  @override
  String renderFormatsAvailableCount(Object available, Object total) {
    return '$total 种导出格式中 $available 种可用';
  }

  @override
  String get availableFormats => '可用';

  @override
  String get unavailableFormats => '不可用';

  @override
  String get renderFormatVideoAudio => '视频和音频';

  @override
  String get renderFormatVideo => '视频';

  @override
  String get renderFormatAudio => '音频';

  @override
  String get renderFormatImageSequence => '图像序列';

  @override
  String get serverExportFormats => '服务器导出格式';

  @override
  String renderServerFormatUnavailable(Object format) {
    return '没有在线服务器渲染节点报告支持 $format。';
  }

  @override
  String get exportRange => '范围';

  @override
  String get rangeEntire => '整个序列';

  @override
  String rangeEntireSequence(Object name) {
    return '整个序列：$name';
  }

  @override
  String get rangeInOut => '入点/出点';

  @override
  String get rangeWorkArea => '工作区域';

  @override
  String get rangeCustom => '自定义';

  @override
  String get rangeStart => '开始（秒）';

  @override
  String get rangeEnd => '结束（秒）';

  @override
  String get rangeNeedTimes => '请输入以秒为单位的起止时间';

  @override
  String get renderAudio => '音频';

  @override
  String get preset => '预设（可选）';

  @override
  String get advancedOptions => '高级选项';

  @override
  String get openInFilmcraftFirst => '请先在 FilmCraft 中打开一次该项目后再渲染。';

  @override
  String get noSequences => '该项目没有可导出的序列。';

  @override
  String get quality => '质量（0-100）';

  @override
  String get bitrateKbps => '码率（kbps）';

  @override
  String get crf => 'CRF';

  @override
  String get bitrateMode => '码率模式';

  @override
  String get audioCodec => '音频编码';

  @override
  String get flacLevel => 'FLAC 级别';

  @override
  String get hardwareEncoding => '硬件编码';

  @override
  String get renderScale => '缩放';

  @override
  String get loudnessLufs => '响度（LUFS）';

  @override
  String get h264Profile => 'H.264 档次';

  @override
  String get h264IntraOnly => 'H.264 仅帧内';

  @override
  String get proresProfile => 'ProRes 档次';

  @override
  String get dnxProfile => 'DNx 档次';

  @override
  String get apvProfile => 'APV 档次';

  @override
  String get mxfVideoCodec => 'MXF 视频编码';

  @override
  String get burnCaptions => '烧录字幕';

  @override
  String get alphaChannel => 'Alpha 通道';

  @override
  String get exrCompression => 'EXR 压缩';

  @override
  String get captionSidecar => '字幕旁挂文件';

  @override
  String get extraParams => '额外导出参数（JSON）';

  @override
  String get invalidJson => 'JSON 无效';

  @override
  String get defaultOption => '默认';

  @override
  String serverUnreachable(Object error) {
    return '无法连接服务器:$error';
  }

  @override
  String get retry => '重试';

  @override
  String get license => '许可证';

  @override
  String get licenseAgpl => '基于 AGPL-3.0 许可';

  @override
  String get viewOnGitlab => '在 GitLab 上查看';

  @override
  String get loadMore => '加载更多';

  @override
  String deleteRenderBody(Object name) {
    return '删除“$name”的渲染记录？导出的文件会保留在项目中。';
  }

  @override
  String get sessions => '登录设备';

  @override
  String get currentSession => '当前会话';

  @override
  String get revoke => '撤销';

  @override
  String get revokeSessionBody => '退出此会话？';

  @override
  String sessionLastSeen(Object time) {
    return '最近活动 $time';
  }

  @override
  String get readOnly => '只读';

  @override
  String get takeOver => '取得所有权';

  @override
  String takeOverBody(Object name) {
    return '接管项目 $name？';
  }

  @override
  String ownedBy(Object name) {
    return '$name 的项目';
  }

  @override
  String userProjects(Object name) {
    return '$name 的项目';
  }

  @override
  String get userProjectsEmpty => '还没有项目。';

  @override
  String get selectFiles => '选择';

  @override
  String get selectAll => '全选';

  @override
  String get moveSelected => '移动所选';

  @override
  String get deleteSelected => '删除所选';

  @override
  String get downloadZip => '打包下载';

  @override
  String get destFolder => '目标文件夹';

  @override
  String selectedCount(Object n) {
    return '已选 $n 项';
  }

  @override
  String get changePhoto => '更换头像';

  @override
  String get photoOptions => '头像选项';

  @override
  String get removePhoto => '移除头像';

  @override
  String get action => '操作';

  @override
  String get actor => '操作者';

  @override
  String get from => '开始';

  @override
  String get to => '结束';

  @override
  String get applyFilters => '应用筛选';

  @override
  String get clearFilters => '清除筛选';

  @override
  String get chunkSize => '上传分块大小';

  @override
  String get chunkSizeCustom => '自定义…';

  @override
  String get chunkSizeMb => '大小（MB）';

  @override
  String get account => '账户';

  @override
  String get invite => '邀请';

  @override
  String get newInvite => '新建邀请';

  @override
  String get inviteReady => '邀请已创建';

  @override
  String get inviteUrl => '邀请链接';

  @override
  String get inviteCode => '邀请码';

  @override
  String get inviteEmail => '邮件内容';

  @override
  String inviteEmailBody(Object url) {
    return '你已被邀请加入 WFM。点此注册：$url';
  }

  @override
  String get copy => '复制';

  @override
  String get copied => '已复制';

  @override
  String get invites => '邀请';

  @override
  String get used => '已使用';

  @override
  String get expired => '已过期';

  @override
  String get pending => '待使用';

  @override
  String get usernameOptional => '用户名（可选）';

  @override
  String get nameOptional => '姓名（可选）';

  @override
  String get inviteSignup => '创建你的账户';

  @override
  String get signUp => '注册';

  @override
  String get confirmPassword => '确认密码';

  @override
  String get passwordsMismatch => '两次输入的密码不一致';

  @override
  String get revoked => '已撤销';

  @override
  String get share => '分享';

  @override
  String get shareProject => '分享项目';

  @override
  String get send => '发送';

  @override
  String get canView => '可查看';

  @override
  String get canEdit => '可编辑';

  @override
  String get accepted => '已接受';

  @override
  String get declined => '已拒绝';

  @override
  String get accept => '接受';

  @override
  String get decline => '拒绝';

  @override
  String shareInviteFrom(Object level, Object user) {
    return '$user 邀请你 · $level';
  }

  @override
  String get navShared => '与我共享';

  @override
  String get pendingInvites => '待处理邀请';

  @override
  String get sharedProjects => '共享的项目';

  @override
  String get sharedWithYou => '共享给你';

  @override
  String get studentProject => '学生项目';

  @override
  String get noShares => '还没有人共享项目给你。别人共享给你的项目会出现在这里。';

  @override
  String get autoShares => '自动共享';

  @override
  String get autoSharesHint => '你的学生创建的每个新项目都会自动邀请这些人。';

  @override
  String get autoShareAdd => '添加自动共享';

  @override
  String get quotaMb => '存储配额（MB）';

  @override
  String get quotaMbHint => '留空表示不限制';

  @override
  String storageUsed(Object used, Object quota) {
    return '已使用 $used / $quota';
  }

  @override
  String get navNotifications => '通知';

  @override
  String get noNotifications => '暂无通知';

  @override
  String get noSessions => '没有其他会话。';

  @override
  String get markAllRead => '全部标为已读';

  @override
  String get deleteAllNotifications => '全部删除';

  @override
  String get deleteAllNotificationsConfirm => '删除所有通知？此操作无法撤销。';

  @override
  String get dismissNotification => '清除';

  @override
  String notifShareInvite(Object from, Object project) {
    return '$from 邀请你加入 $project';
  }

  @override
  String notifShareAuto(Object from, Object project) {
    return '$from 已将 $project 共享给你';
  }

  @override
  String notifShareAccepted(Object from, Object project) {
    return '$from 接受了你发出的 $project 邀请';
  }

  @override
  String notifShareDeclined(Object from, Object project) {
    return '$from 拒绝了你的 $project 邀请';
  }

  @override
  String notifRenderDone(Object name, Object project) {
    return '渲染完成: $name ($project)';
  }

  @override
  String notifRenderFailed(Object name, Object project) {
    return '渲染失败: $name ($project)';
  }

  @override
  String notifNodeOffline(Object name) {
    return '渲染节点 $name 已离线';
  }

  @override
  String get shareLinks => '分享链接';

  @override
  String get createLink => '创建链接';

  @override
  String get scopeProject => '整个项目';

  @override
  String get scopeRenders => '仅渲染成品';

  @override
  String get expiryNever => '永不过期';

  @override
  String get expiryDay => '1 天';

  @override
  String get expiryWeek => '7 天';

  @override
  String get expiryMonth => '30 天';

  @override
  String linkExpires(Object when) {
    return '$when 过期';
  }

  @override
  String get linkEmpty => '暂无内容';

  @override
  String get linkRendersOnly => '仅渲染成品';

  @override
  String get duplicate => '创建副本';

  @override
  String get saveCopy => '保存副本';

  @override
  String get useTemplate => '使用模板';

  @override
  String get template => '模板';

  @override
  String get markTemplate => '标记为模板';

  @override
  String get unmarkTemplate => '取消模板标记';

  @override
  String get projectDuplicated => '已创建副本';

  @override
  String get projectPreloaded => '项目已预加载';

  @override
  String get preloadBusy => '预加载前请关闭编辑器。';

  @override
  String get projectGone => '该项目已不存在。';

  @override
  String get comments => '评论';

  @override
  String get noComments => '还没有评论';

  @override
  String get writeComment => '写评论';

  @override
  String get editComment => '编辑评论';

  @override
  String get edited => '已编辑';

  @override
  String get submitForReview => '提交审核';

  @override
  String get withdrawSubmission => '撤回提交';

  @override
  String get markReviewed => '标记已审核';

  @override
  String get returnToDraft => '退回草稿';

  @override
  String get statusSubmitted => '已提交';

  @override
  String get statusReviewed => '已审核';

  @override
  String notifCoTeacher(Object from, Object name) {
    return '$from 已将你添加为“$name”的协作教师';
  }

  @override
  String notifComment(Object from, Object project) {
    return '$from 评论了 $project';
  }

  @override
  String notifSubmitted(Object from, Object project) {
    return '$from 提交了 $project 待审核';
  }

  @override
  String notifReviewed(Object from, Object project) {
    return '$from 已将 $project 标记为已审核';
  }

  @override
  String notifReturned(Object from, Object project) {
    return '$from 将 $project 退回草稿';
  }

  @override
  String get editors => '编辑器';

  @override
  String get filmcraftShortcuts => 'FilmCraft 快捷键';

  @override
  String get scriptcraftShortcuts => 'ScriptCraft 快捷键';

  @override
  String get deckcraftShortcuts => 'DeckCraft 快捷键';

  @override
  String get searchShortcuts => '搜索操作';

  @override
  String get pressShortcut => '按下新的快捷键';

  @override
  String shortcutConflict(Object action) {
    return '已被 $action 使用';
  }

  @override
  String get clearShortcut => '清除';

  @override
  String get unbound => '未绑定';

  @override
  String get resetToDefault => '恢复默认';

  @override
  String get resetAllShortcuts => '重置所有快捷键';

  @override
  String get resetAllShortcutsBody => '将所有快捷键恢复为默认？';

  @override
  String unsupportedUploadType(Object names) {
    return '不允许的文件类型：$names';
  }

  @override
  String get uploadFrom => '上传来源';

  @override
  String get photoLibrary => '照片图库';

  @override
  String get browseFiles => '浏览文件';

  @override
  String get assign => '分配';

  @override
  String get assignProject => '分配给学生';

  @override
  String get assignment => '作业';

  @override
  String get dueDate => '截止日期';

  @override
  String get noDueDate => '无截止日期';

  @override
  String get allowWithdraw => '允许撤回提交';

  @override
  String get maxSubmissions => '最大提交次数（0 为不限）';

  @override
  String get hiddenFromStudents => '对学生隐藏';

  @override
  String get lockedForStudents => '锁定';

  @override
  String get submissions => '提交情况';

  @override
  String attemptsUsed(Object max, Object used) {
    return '已用 $used/$max 次';
  }

  @override
  String get overdue => '已逾期';

  @override
  String get unassign => '移除作业';

  @override
  String get unassignBody => '移除该作业？学生的副本将保留为普通项目。';

  @override
  String get noStudents => '没有可分配的学生';

  @override
  String get lateSubmission => '迟交';

  @override
  String get assignedToYou => '布置给你的作业';

  @override
  String get dueNow => '已到期';

  @override
  String inMinutes(Object count) {
    return '$count 分钟后';
  }

  @override
  String inHours(Object count) {
    return '$count 小时后';
  }

  @override
  String inDays(Object count) {
    return '$count 天后';
  }

  @override
  String get notStarted => '未开始';

  @override
  String get inProgress => '进行中';

  @override
  String inviteUsedBy(Object name) {
    return '已被 $name 使用';
  }

  @override
  String get wipeAudit => '清空日志';

  @override
  String get wipeAuditBody => '删除此活动日志中的所有条目？此操作无法撤销。';

  @override
  String get nodeSetupHint =>
      '在另一台机器上安装 WFM，在此创建渲染 API 密钥，然后运行显示的命令。节点会轮询此服务器获取渲染任务。';

  @override
  String get nodeGuide => '配置指南';

  @override
  String get storage => '存储';

  @override
  String get storageMedia => '媒体存储';

  @override
  String get storageDatabase => '数据库';

  @override
  String get storageNoUsers => '暂无用户使用存储。';

  @override
  String get storageResync => '重新同步节点';

  @override
  String storageResyncDone(Object checked, Object copied) {
    return '已检查 $checked 个对象，复制 $copied 个。';
  }

  @override
  String get openSubmissions => '开放提交';

  @override
  String get closeSubmissions => '关闭提交';

  @override
  String submitConfirmBody(Object name) {
    return '提交 $name 以供审核？';
  }

  @override
  String get reply => '回复';

  @override
  String replyingTo(Object name) {
    return '回复 $name';
  }

  @override
  String get writeReply => '写下回复';

  @override
  String notifReply(Object from, Object project) {
    return '$from 在 $project 中回复了你';
  }

  @override
  String get recentProjects => '最近的项目';

  @override
  String get latestActivity => '最新动态';

  @override
  String get connect => '连接';

  @override
  String get connecting => '连接中…';

  @override
  String get connectSubtitle => '输入你所在学校的 WFM 服务器地址。';

  @override
  String get serverAddress => '服务器地址';

  @override
  String get notAWfmServer => '无法在该地址连接到 WFM 服务器。';

  @override
  String get updateRequired => '需要更新';

  @override
  String updateRequiredBody(Object server, Object app) {
    return '服务器运行的是 WFM $server，而此应用版本为 $app。请更新应用后继续。';
  }

  @override
  String updateAutomatic(Object version) {
    return '正在下载并检查 WFM $version。应用将关闭并重新打开以完成更新。';
  }

  @override
  String get updateWorking => '正在准备更新。请保持此窗口打开。';

  @override
  String get updateReadyRestart => '更新已就绪。WFM 将关闭、安装更新并重新打开。';

  @override
  String get updateAutomaticUnavailable => '此安装无法自动更新。请改为手动下载更新。';

  @override
  String get updateAutomaticFailed => '自动更新失败。请改为手动下载更新。';

  @override
  String updateNewerClientBody(Object server, Object app) {
    return '服务器运行的是 WFM $server，而此应用版本较新（$app）。较新的应用不能连接到较旧的服务器。请更新服务器或更换服务器。';
  }

  @override
  String get downloadUpdate => '下载更新';

  @override
  String get checkAgain => '重新检查';

  @override
  String get updateStillRequired => '应用版本仍与服务器版本不一致。';

  @override
  String get changeServer => '更换服务器';

  @override
  String get editorsInBrowser => '在浏览器中打开编辑器';

  @override
  String get editorsInBrowserHint =>
      '在默认浏览器中打开 ScriptCraft 和 DeckCraft，而不是应用窗口。';

  @override
  String get webEditorNoticeTitle => '在浏览器中使用 FilmCraft';

  @override
  String get webEditorNoticeBody =>
      '网页版编辑器在大型项目上可能较慢。要获得最佳性能，请从“下载”页面安装免费的 WFM 桌面应用。';

  @override
  String get webEditorNoticeOpen => '在浏览器中打开';

  @override
  String get editPreparing => '正在准备项目…';

  @override
  String get editLaunching => '正在启动编辑器…';

  @override
  String editPulling(Object done, Object total) {
    return '正在下载项目文件（$done/$total）';
  }

  @override
  String get editLockTitle => '项目正在编辑中';

  @override
  String editLockHeld(Object holder) {
    return '$holder 正在编辑此项目。要接管编辑吗？';
  }

  @override
  String get editLockLost => '编辑锁已丢失。重新打开项目以继续同步更改。';

  @override
  String get editAlreadyOpen => '该项目已在编辑器中打开。';

  @override
  String get editDeclined => '该项目已被其他编辑器锁定。';

  @override
  String get editMissing => '此应用未安装原生编辑器。';

  @override
  String get autoShareInvites => '自动共享邀请';

  @override
  String autoShareInviteFrom(Object who, Object level) {
    return '$who 希望自动与你共享其新项目（$level）';
  }

  @override
  String get activeAutoShares => '自动共享列表';

  @override
  String autoShareActiveHint(Object who, Object level) {
    return '$who 及其学生的新项目会与你共享（$level）';
  }

  @override
  String get leaveAutoShare => '退出';

  @override
  String get leaveAutoShareConfirm => '退出此自动共享列表？新项目将不再与你共享。';

  @override
  String get leaveShare => '退出';

  @override
  String get leaveShareConfirm => '将此共享项目从你的列表中移除？所有者将收到通知。';

  @override
  String get autoSharePending => '待处理';

  @override
  String get autoShareAccepted => '已接受';

  @override
  String get autoShareDeclined => '已拒绝';

  @override
  String notifAutoShareInvite(Object from) {
    return '$from 希望自动与你共享其项目';
  }

  @override
  String notifAutoShareAccepted(Object from) {
    return '$from 接受了你的自动共享邀请';
  }

  @override
  String notifAutoShareDeclined(Object from) {
    return '$from 拒绝了你的自动共享邀请';
  }

  @override
  String notifShareLeft(Object from, Object project) {
    return '$from 退出了 $project';
  }

  @override
  String get navAnnouncements => '公告';

  @override
  String get newAnnouncement => '发布公告';

  @override
  String get editAnnouncement => '编辑公告';

  @override
  String get deleteAnnouncement => '删除公告';

  @override
  String get deleteAnnouncementConfirm => '删除此公告及其全部评论？';

  @override
  String get announcementTitle => '标题';

  @override
  String get announcementBody => '公告内容';

  @override
  String get markdownHint => '支持 Markdown 格式。';

  @override
  String get allowComments => '允许评论';

  @override
  String get allowReactions => '允许表态';

  @override
  String get noAnnouncements => '暂无公告。';

  @override
  String get addReaction => '添加表态';

  @override
  String commentCount(Object count) {
    return '$count 条评论';
  }

  @override
  String get commentsOff => '评论已关闭';

  @override
  String get editedMark => '已编辑';

  @override
  String get deleteComment => '删除评论';

  @override
  String get deleteCommentConfirm => '删除此评论？';

  @override
  String get confirmDeleteComment => '确定要删除此评论吗？';

  @override
  String get edit => '编辑';

  @override
  String get post => '发布';

  @override
  String notifAnnouncement(Object from, Object name) {
    return '$from 发布了公告：$name';
  }

  @override
  String notifAnnComment(Object from, Object name) {
    return '$from 评论了 $name';
  }

  @override
  String get preferencesSection => '偏好';

  @override
  String get aboutSection => '关于';

  @override
  String get navDownloads => '下载';

  @override
  String downloadsIntro(Object tag) {
    return '下载 WFM 应用($tag)。桌面版已打包编辑器和辅助工具。';
  }

  @override
  String downloadsDesktopPending(Object tag) {
    return '$tag 的桌面构建尚不可用。构建通常会在发布后不久提供，请稍后再查看。';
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
  String get downloadsChooseBuild => '选择构建版本';

  @override
  String get renderWeb => '网页渲染';

  @override
  String get unstable => '不稳定';

  @override
  String get renderWebUnstable => '网页渲染在当前浏览器标签页中运行。在大型项目上不稳定,渲染完成前请勿关闭标签页。';

  @override
  String get storageGate => '存储闸';

  @override
  String get storageGateHint => '当剩余空间低于阈值时拒绝上传与渲染。';

  @override
  String get storageGateMode => '模式';

  @override
  String get storageGateOff => '关闭';

  @override
  String get storageGatePercent => '按剩余百分比';

  @override
  String get storageGateGb => '按剩余 GB';

  @override
  String get storageGateBelowPercent => '剩余低于 % 时阻止';

  @override
  String get storageGateBelowGb => '剩余低于 GB 时阻止';

  @override
  String get storageGateQuota => '对象存储池配额(GB)';

  @override
  String get storageGateQuotaHint => '对象存储不报告容量,百分比模式以此容量为基准。';

  @override
  String storageFree(Object size) {
    return '剩余 $size';
  }

  @override
  String storageGateThresholdPct(Object value) {
    return '剩余空间低于 $value% 时阻止上传与渲染。';
  }

  @override
  String storageGateThresholdGb(Object value) {
    return '剩余空间低于 $value GB 时阻止上传与渲染。';
  }

  @override
  String get storageGateTripped => '已触发:当前已阻止上传与渲染。';

  @override
  String storageGateQuotaLine(Object gb) {
    return '对象存储池配额 $gb GB。';
  }

  @override
  String etaLeft(Object time) {
    return '剩余 $time';
  }

  @override
  String get renderNoNode => '没有已签到的渲染节点。在“渲染节点”里登记一个节点后才能用服务端渲染。';

  @override
  String get renderClient => '客户端';

  @override
  String get renderClientNote => '客户端渲染只能在桌面应用中使用。';

  @override
  String get navLogs => '服务器日志';

  @override
  String get logLevel => '级别';

  @override
  String get logAll => '全部';

  @override
  String get logError => '错误';

  @override
  String get logWarn => '警告';

  @override
  String get logInfo => '信息';

  @override
  String get logDebug => '调试';

  @override
  String get noLogs => '暂无日志';

  @override
  String get search => '搜索';

  @override
  String get localStorage => '本地存储';

  @override
  String get localStorageEmpty => '此设备上没有本地项目文件。';

  @override
  String localStorageUsing(Object size) {
    return '此设备占用 $size';
  }

  @override
  String get localStorageUnknown => '未知项目';

  @override
  String deleteLocalBody(Object name) {
    return '删除“$name”的本地文件？服务器上的项目会保留。';
  }

  @override
  String get clearLocalStorage => '全部清除';

  @override
  String get clearLocalBody => '删除此设备上的全部本地项目文件？服务器上的项目会保留。';

  @override
  String get teacherCascadeDisableTitle => '禁用教师？';

  @override
  String get teacherCascadeEnableTitle => '启用教师？';

  @override
  String teacherCascadeDisableBody(Object count) {
    return '该教师关联 $count 个学生账户。';
  }

  @override
  String teacherCascadeEnableBody(Object count) {
    return '有 $count 个学生账户是随该教师一起禁用的。';
  }

  @override
  String get teacherCascadeDisableOnly => '仅禁用教师';

  @override
  String get teacherCascadeEnableOnly => '仅启用教师';

  @override
  String teacherCascadeDisableAll(Object count) {
    return '禁用教师和 $count 个学生账户';
  }

  @override
  String teacherCascadeEnableAll(Object count) {
    return '启用教师和 $count 个学生账户';
  }

  @override
  String get streamerMode => '直播模式';

  @override
  String get streamerModeHint => '共享屏幕时隐藏姓名、头像和个人信息。';

  @override
  String hiddenUser(Object number) {
    return '用户 $number';
  }

  @override
  String hiddenClass(Object number) {
    return '班级 $number';
  }

  @override
  String hiddenDevice(Object number) {
    return '设备 $number';
  }

  @override
  String get hiddenText => '已隐藏文本';

  @override
  String get proxiesSection => '代理';

  @override
  String get proxiesHint => '视频的低分辨率副本,剪辑更快。';

  @override
  String get proxyJobs => '同时进行代理任务数';

  @override
  String get proxyPolicy => '播放媒体';

  @override
  String get proxyPolicyUser => '由用户选择';

  @override
  String get proxyPolicyForceProxy => '强制使用代理';

  @override
  String get proxyPolicyForceRaw => '强制使用原始媒体';

  @override
  String get proxyProcessing => '处理中';

  @override
  String get progress => '进度';

  @override
  String get progressEmpty => '还没有进度阶段';

  @override
  String get progressEmptyBody => '使用你的模板开始，或为这个项目创建清单。';

  @override
  String get useMyTemplate => '使用我的模板';

  @override
  String get editStages => '编辑阶段';

  @override
  String get progressEditorTitle => '进度阶段';

  @override
  String get progressEditorHint => '每行一个阶段。缩进两个空格创建子任务。';

  @override
  String get progressStages => '阶段';

  @override
  String get progressTemplate => '项目进度模板';

  @override
  String get progressTemplateEditorHint => '新项目会使用这些阶段开始。每行一个阶段，缩进两个空格创建子任务。';

  @override
  String progressCount(Object done, Object total) {
    return '已完成 $done/$total';
  }

  @override
  String get progressTemplateHint => '选择新项目开始时使用的阶段。';

  @override
  String get markRead => '标记为已读';

  @override
  String get markUnread => '标记为未读';

  @override
  String get exportConflictTitle => '导出正在进行';

  @override
  String exportConflictBody(Object name) {
    return '$name 正在导出。不能同时编辑和导出。';
  }

  @override
  String get cancelExportOpen => '取消导出并打开';

  @override
  String get confirmNewPassword => '确认新密码';

  @override
  String nodeDeletesIn(Object time) {
    return '将于 $time 后删除';
  }

  @override
  String get proxyQueue => '代理队列';

  @override
  String proxyQueueCount(Object count) {
    return '$count 个正在进行';
  }

  @override
  String get serverLogs => '服务器日志';

  @override
  String get serverLogsHint => '为所有者保留诊断服务器日志。';

  @override
  String get localAutoClear => '自动清理本地存储';

  @override
  String get localAutoClearHint => '在选定时间后移除未使用的项目副本。保留有未同步更改的项目。';

  @override
  String get localAutoClearAge => '移除未使用时间达到';

  @override
  String localAgeDays(Object count) {
    return '$count 天的副本';
  }

  @override
  String get youTube => 'YouTube';

  @override
  String get youTubeSettingsHint => '连接你的账号以上传完成的渲染。';

  @override
  String get youTubeNotConfigured => '此服务器未配置 YouTube 上传。';

  @override
  String get youTubeNotConnected => '连接你的 YouTube 账号以上传视频。';

  @override
  String get youTubeConnected => '已连接';

  @override
  String youTubeConnectedAs(Object channel) {
    return '已连接为 $channel';
  }

  @override
  String youTubeAccountsConnected(Object count) {
    return '已连接 $count 个账号';
  }

  @override
  String get youTubeAddAccount => '添加账号';

  @override
  String get youTubeUnnamedAccount => 'YouTube 账号';

  @override
  String get youTubeAccount => '账号';

  @override
  String get youTubeLoadError => '无法加载 YouTube 连接。';

  @override
  String get youTubeDisconnect => '断开连接';

  @override
  String get youTubeUpload => '上传到 YouTube';

  @override
  String get youTubeEditVideo => '编辑视频';

  @override
  String get youTubeCopyLink => '复制链接';

  @override
  String get youTubeVideoUpdated => 'YouTube 视频已更新';

  @override
  String get youTubeTitle => '标题';

  @override
  String get youTubeTitleRequired => '请输入标题。';

  @override
  String get youTubeDescription => '简介';

  @override
  String get youTubePrivacy => '隐私';

  @override
  String get youTubePrivacyPrivate => '不公开';

  @override
  String get youTubePrivacyUnlisted => '不公开列出';

  @override
  String get youTubePrivacyPublic => '公开';

  @override
  String get youTubeUploadStarted => 'YouTube 上传已排队';

  @override
  String get youTubeStatusQueued => '已加入 YouTube 队列';

  @override
  String get youTubeStatusUploading => '正在上传到 YouTube';

  @override
  String get youTubeStatusProcessing => 'YouTube 正在处理';

  @override
  String get youTubeStatusPublished => '已在 YouTube 发布';

  @override
  String get youTubeStatusFailed => 'YouTube 上传失败';

  @override
  String get youTubeReconnect => '重新连接 YouTube';

  @override
  String get youTubeErrorAuth => 'YouTube 授权已过期。请重新连接账号。';

  @override
  String get youTubeErrorQuota => 'YouTube 上传配额已用完。请稍后重试。';

  @override
  String get youTubeErrorMetadata => 'YouTube 拒绝了视频信息。';

  @override
  String get youTubeErrorNetwork => '上传中断。系统会自动继续。';

  @override
  String get youTubeErrorExport => '导出的文件已不在项目中。';

  @override
  String get youTubeErrorUnsupported => '此导出类型无法上传到 YouTube。';

  @override
  String get youTubeThumbnail => '缩略图';

  @override
  String get youTubeThumbnailNone => '未选择自定义缩略图';

  @override
  String get youTubeThumbnailCurrent => '已设置自定义缩略图';

  @override
  String get youTubeThumbnailLocal => '本地文件';

  @override
  String get youTubeThumbnailProject => '项目文件';

  @override
  String get youTubeThumbnailInvalid => '请选择不超过 2 MB 的 PNG 或 JPEG 图片。';

  @override
  String get youTubeThumbnailPickerTitle => '选择项目图片';

  @override
  String get youTubeThumbnailSearch => '搜索图片';

  @override
  String get youTubeThumbnailEmpty => '此项目中没有 PNG 或 JPEG 图片';

  @override
  String get youTubeErrorThumbnail => '缩略图上传失败。请选择不超过 2 MB 的 PNG 或 JPEG 图片。';

  @override
  String get youTubeErrorApi => 'YouTube 上传失败。请稍后重试。';

  @override
  String get uploadWhere => '上传到哪里';

  @override
  String get uploadedTo => '已上传到';

  @override
  String get chooseDestinations => '请选择账户。';

  @override
  String providerNotReady(String name) {
    return '暂时无法上传到$name。';
  }

  @override
  String get uploadStarted => '上传已排队';

  @override
  String get videoUpdated => '视频已更新';

  @override
  String get youTubeShorts => 'YouTube Shorts';

  @override
  String get tikTok => 'TikTok';

  @override
  String get instagram => 'Instagram';

  @override
  String get roleStudent => '学生';

  @override
  String get roleModerator => '协管员';

  @override
  String get roleTeacher => '教师';

  @override
  String get roleAdministrator => '管理员';

  @override
  String get roleOwner => '所有者';

  @override
  String get needsReview => '待审核';

  @override
  String get approveFinalCut => '批准最终定稿';

  @override
  String get navPublishing => '发布';

  @override
  String get finalCut => '最终定稿';

  @override
  String get finalCutApproved => '最终已通过';

  @override
  String get markFinalCut => '标为最终定稿';

  @override
  String get removeFinalCut => '取消最终定稿';

  @override
  String removeFinalCutBody(String name) {
    return '要取消“$name”的最终定稿吗？';
  }

  @override
  String finalCutConfirmBody(String name) {
    return '要将“$name”标为最终定稿吗？';
  }

  @override
  String get noReviewItems => '没有待审核内容';

  @override
  String get noClass => '无班级';

  @override
  String get noExportsToSend => '还没有导出。请先渲染项目。';

  @override
  String notifFinalCut(String from, String project) {
    return '$from 将 $project 标为了最终定稿';
  }

  @override
  String notifFinalApproved(String from, String project) {
    return '$from 通过了 $project 的最终定稿';
  }

  @override
  String notifFinalReturned(String from, String project) {
    return '$from 退回了 $project 的最终定稿';
  }

  @override
  String get navVideos => '视频';

  @override
  String get showOnWfm => '在 WFM 上显示';

  @override
  String get showOnWfmHint => '此服务器上的人可以找到并观看它。需要使用不公开列出或公开的 YouTube 隐私设置。';

  @override
  String get searchVideos => '搜索视频';

  @override
  String get noVideos => '还没有视频';

  @override
  String get noVideosFound => '没有匹配搜索的视频';

  @override
  String get noYourVideos => '你还没有上传视频';

  @override
  String get watchVideo => '观看视频';

  @override
  String get openInYouTube => '在 YouTube 中打开';

  @override
  String get videoPlaybackExternal => '打开 YouTube 播放器观看此视频。';

  @override
  String get videoShownOnWfm => '已在 WFM 上显示';

  @override
  String get videoHiddenOnWfm => '已在 WFM 上隐藏';

  @override
  String get videoVisibilityUpdated => '视频可见性已更新';

  @override
  String get videoPrivateShareHint => '要显示此视频，请选择不公开列出或公开的 YouTube 隐私设置。';

  @override
  String get contentProvider => '提供商';

  @override
  String get contentAllProviders => '所有提供商';

  @override
  String get contentAllAccounts => '所有账户';

  @override
  String get contentEmpty => '还没有内容';

  @override
  String get contentEmptyHint => '在设置中连接平台账户，然后刷新。';

  @override
  String get contentNoMatches => '没有符合这些筛选条件的内容';

  @override
  String get contentExternal => '在 WFM 之外上传';

  @override
  String get viewOnPlatform => '在平台上查看';

  @override
  String get reupload => '重新上传';

  @override
  String get experimentalSection => '实验功能';

  @override
  String get nativeFilmcraftIpadOS => '适用于 iPadOS 的原生 FilmCraft';

  @override
  String get nativeFilmcraftIpadOSHint => '在 iPad 上使用内置原生编辑器。更改后请重新打开编辑器。';

  @override
  String get nativeFilmcraftIOS => '适用于 iOS 的原生 FilmCraft';

  @override
  String get nativeFilmcraftIOSHint => '在 iPhone 上使用内置原生编辑器。此布局仍处于实验阶段。';

  @override
  String get reuploadVideo => '重新上传视频';
}
