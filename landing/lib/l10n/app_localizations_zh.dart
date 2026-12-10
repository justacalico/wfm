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
  String get tagline => '整个班级的影片项目，集中在一处。';

  @override
  String get heroBody =>
      'WFM 是一个自托管的媒体管理器，面向学校影视课程。学生上传素材、写剧本、画分镜，在浏览器编辑器中剪辑，并排队渲染。教师则掌控账户、作业和活动记录。';

  @override
  String get featureEditTitle => '编剧、分镜、剪辑';

  @override
  String get featureEditBody =>
      'ScriptCraft 剧本、DeckCraft 分镜和 FilmCraft 时间线，全部在浏览器中完成。';

  @override
  String get featureMediaTitle => '媒体井井有条';

  @override
  String get featureMediaBody => '每个项目都有素材、音频、图片、剧本、分镜和导出的托管文件夹。';

  @override
  String get featureRenderTitle => '服务器渲染';

  @override
  String get featureRenderBody => '在服务器或远程渲染节点上排队导出。';

  @override
  String get featureSchoolTitle => '为学校打造';

  @override
  String get featureSchoolBody => '学生、协管、教师和管理员角色，带作业布置和审计日志。';

  @override
  String get downloadsTitle => '下载';

  @override
  String get downloadsBody => '直接从 GitLab 获取最新版本。桌面端、网页端和移动端都集中在这里，不再挤占首页。';

  @override
  String get releasesError => '暂时无法加载版本列表。';

  @override
  String get viewAllReleases => '在 GitLab 上查看全部版本';

  @override
  String get licenseNote => '自由开源软件 (AGPL-3.0)。';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get themeOled => '纯黑';

  @override
  String get language => '语言';

  @override
  String get langSystem => '跟随系统';

  @override
  String get showcaseScript => '开拍前先写好剧本';

  @override
  String get showcaseTimeline => '在浏览器的时间线上剪辑';

  @override
  String get showcaseFiles => '每个项目都有托管文件夹';

  @override
  String get showcaseRenders => '在服务器上看着导出完成';

  @override
  String get screenshotsTitle => '界面截图';

  @override
  String get navHome => '首页';

  @override
  String get navInfo => '介绍';

  @override
  String get navServer => '服务器';

  @override
  String get navClients => '客户端';

  @override
  String get navDeployment => '部署';

  @override
  String get navDownloads => '下载';

  @override
  String get heroEyebrow => '面向学校的自托管影片制作';

  @override
  String get heroPrimaryAction => '创建服务器';

  @override
  String get heroSecondaryAction => '下载';

  @override
  String get heroCardTitle => '为课堂而生';

  @override
  String get heroCardBody => '一台服务器即可集中管理素材、剧本、分镜、剪辑、渲染和账户。';

  @override
  String get workflowTitle => '从最初构思到最终渲染';

  @override
  String get workflowBody => '学生无需在多个服务之间复制文件，就能完成写作、规划、拍摄、剪辑和审阅。';

  @override
  String get screenshotsBody => '点击截图可放大查看细节。';

  @override
  String get viewScreenshot => '查看截图';

  @override
  String get closeImageViewer => '关闭图片查看器';

  @override
  String get footerSource => 'GitLab 源代码';

  @override
  String get infoTitle => '不只是存储，更是一套制作系统';

  @override
  String get infoIntro => 'WFM 把影片课程的完整流程放在一个地方，从剧本和分镜到剪辑、审阅与最终导出。';

  @override
  String get infoEditorsTitle => '内置编辑器';

  @override
  String get infoEditorsBody =>
      'ScriptCraft 负责剧本，DeckCraft 负责分镜，FilmCraft 负责时间线剪辑，全部直接在浏览器中运行。';

  @override
  String get infoWorkflowTitle => '课堂工作流';

  @override
  String get infoWorkflowBody => '项目使用托管文件夹和统一结构，学生始终知道素材、剧本、分镜与导出文件的位置。';

  @override
  String get infoRolesTitle => '符合学校结构的角色';

  @override
  String get infoRolesBody => '学生、协管、教师、管理员和所有者的权限彼此分离，管理者只查看自己创建的账户分支。';

  @override
  String get infoControlTitle => '教师掌控';

  @override
  String get infoControlBody => '作业、账户、通知、配额和活动记录都由学校自行管理，而不是交给外部服务。';

  @override
  String get serverTitle => '创建服务器';

  @override
  String get serverIntro => '首次安装只需要一个很小的 Docker 容器。数据库和媒体文件保存在同一个持久卷中。';

  @override
  String get serverStepDockerTitle => '启动容器';

  @override
  String get serverStepDockerBody => '使用已发布的镜像，并把数据库和媒体文件保存在一个卷中。';

  @override
  String get serverDockerCommand =>
      'docker run -d --name wfm -p 8080:8080 -v wfm-data:/data registry.gitlab.com/httpanimations/wfm:latest';

  @override
  String get serverStepOwnerTitle => '创建所有者账户';

  @override
  String get serverStepOwnerBody => '在浏览器中打开服务器并完成初始设置。第一个账户会成为所有者。';

  @override
  String get serverStepStorageTitle => '选择存储';

  @override
  String get serverStepStorageBody =>
      '小型安装可以使用 SQLite 和本地存储。学校需要时也可以使用 Postgres 和兼容 S3 的存储。';

  @override
  String get serverStepRenderTitle => '启用渲染';

  @override
  String get serverStepRenderBody => '打开内置渲染节点，或把闲置机器连接为远程渲染节点。';

  @override
  String get serverComposeTitle => '更想用 Compose？';

  @override
  String get serverComposeBody => '使用 deploy/docker-compose.yaml，然后用下面的命令更新：';

  @override
  String get serverComposeCommand =>
      'docker compose pull && docker compose up -d';

  @override
  String get serverTruenasTitle => 'TrueNAS SCALE';

  @override
  String get serverTruenasBody => '作为自定义应用安装，转发容器端口 8080，并把数据集挂载到 /data。';

  @override
  String get serverNextTitle => '设置完成后';

  @override
  String get serverNextBody => '创建教师和学生账户，然后在每台设备上连接客户端。';

  @override
  String get clientsTitle => '连接客户端';

  @override
  String get clientsIntro => '网页应用已经内置。桌面端和移动端使用相同的账户与服务器地址。';

  @override
  String get clientsWebTitle => '网页浏览器';

  @override
  String get clientsWebBody => '打开服务器地址并登录。编辑器直接在浏览器中运行，因此无需安装任何东西。';

  @override
  String get clientsDesktopTitle => '桌面端';

  @override
  String get clientsDesktopBody =>
      '安装 Windows、macOS 或 Linux 软件包，即可获得带桌面编辑器集成的原生客户端。';

  @override
  String get clientsMobileTitle => '移动端';

  @override
  String get clientsMobileBody =>
      '每次发布都会附带 Android 软件包。iOS 可通过 AltStore 源安装未签名构建。';

  @override
  String get clientsAccountsTitle => '创建账户';

  @override
  String get clientsAccountsBody => '所有者创建管理员和教师。教师可以在自己负责的学校分支中创建学生。';

  @override
  String get clientsDownloadsAction => '获取客户端下载';

  @override
  String get deploymentTitle => '为学校部署';

  @override
  String get deploymentIntro => '把 WFM 运行在小型服务器、NAS 或虚拟机上，再为它加上 HTTPS 和备份。';

  @override
  String get deploymentProxyTitle => '放在 HTTPS 后面';

  @override
  String get deploymentProxyBody =>
      '使用学校的反向代理，或使用 Caddy、nginx 等服务。启用安全 Cookie 并配置可信代理。';

  @override
  String get deploymentDatabaseTitle => '选择数据库';

  @override
  String get deploymentDatabaseBody =>
      '简单部署可以继续使用 SQLite。如果有多名教职工管理系统，或学校本来就在运行 Postgres，则使用 Postgres。';

  @override
  String get deploymentStorageTitle => '规划媒体存储';

  @override
  String get deploymentStorageBody => '本地文件夹很简单。兼容 S3 的存储可以把媒体分散或复制到多个节点。';

  @override
  String get deploymentBackupTitle => '备份正确的数据';

  @override
  String get deploymentBackupBody => '备份数据库、媒体卷或存储桶，以及部署环境配置。加在一起就足以重建服务。';

  @override
  String get deploymentUpdateTitle => '安全更新';

  @override
  String get deploymentUpdateBody => '拉取新镜像并重建容器，然后检查服务器日志，再告诉学生服务已经恢复。';

  @override
  String get deploymentUpdateCommand =>
      'docker compose pull && docker compose up -d';

  @override
  String get deploymentYoutubeTitle => '可选的 YouTube 上传';

  @override
  String get deploymentYoutubeBody =>
      '如果完成渲染后要直接上传到学生或学校频道，可以添加 Google OAuth 客户端。';

  @override
  String get deploymentChecklistTitle => '上线检查清单';

  @override
  String get deploymentChecklistOne => 'HTTPS 已启用，安全 Cookie 已打开';

  @override
  String get deploymentChecklistTwo => '第一个所有者账户使用强密码';

  @override
  String get deploymentChecklistThree => '存在数据库、媒体和配置的备份副本';
}
