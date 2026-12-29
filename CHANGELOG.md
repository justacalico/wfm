# Changelog
All notable changes to this project will be documented in this file. See [conventional commits](https://www.conventionalcommits.org/) for commit guidelines.

- - -
## v0.104.1 - 2026-12-29
#### Bug Fixes
- (**ci**) 从 gh 输出读取已触发的平台构建 run - (c4297e5) - calico

- - -

## v0.104.0 - 2026-12-29
#### Features
- (**filmcraft**) 接入嵌入式编辑器会话 - (b405a85) - calico
- (**filmcraft**) 嵌入 iOS 原生编辑器 - (2e2f12f) - calico
- (**settings**) 添加原生 FilmCraft 实验开关 - (9f809a8) - calico
#### Bug Fixes
- (**craft**) 改用轮询同步标记 - (20706f8) - calico
- (**filmcraft**) 兼容新版 Xcode 路径接口 - (ea6d9a5) - calico
- (**filmcraft**) 修正 iOS 桥接编译 - (f438e80) - calico
- (**filmcraft**) 兼容 Xcode 音频选项 - (2c90b66) - calico
- (**filmcraft**) 统一嵌入代码格式 - (ea762d9) - calico
- (**filmcraft**) 处理嵌入窗口关闭状态 - (1602ee8) - calico
- (**ios**) 区分移动设备形态 - (ba0ff24) - calico
- (**ios**) 推迟重绘请求 - (98b703d) - calico
- (**ios**) 延迟重绘排队 - (1157ad1) - calico
- (**ios**) 保护嵌入事件循环 - (d05bc55) - calico
- (**ios**) 记录嵌入线程 panic - (5e77308) - calico
- (**ios**) 捕获嵌入界面 panic - (144034f) - calico
- (**ios**) 修正嵌入 panic 记录 - (2ec9f26) - calico
- (**ios**) 修正辅助功能启动崩溃 - (0c7593a) - calico
- (**ios**) 适配 Metal 着色器限制 - (a316d4a) - calico
- (**ios**) 修正嵌入补丁叠加 - (454f6bd) - calico
- (**ios**) 修正嵌入编辑器窗口显示 - (5f6da20) - calico
- (**ios**) 按设备显示原生编辑器入口 - (abdf58d) - calico
- (**ios**) 移除缺失的 AudioUnit 框架 - (3adaf95) - calico

- - -

## v0.103.3 - 2026-12-27
#### Bug Fixes
- (**filmcraft**) 修复配音同步路径 - (1c594fb) - calico

- - -

## v0.103.2 - 2026-12-23
#### Bug Fixes
- 支持拖动项目到文件夹路径上级位置 - (bab87f8) - 珍惜

- - -

## v0.103.1 - 2026-12-21
#### Bug Fixes
- 所有者项目列表隐藏未共享学生项目 - (faa8a50) - calico, *Devin*

- - -

## v0.103.0 - 2026-12-20
#### Features
- 本地一条命令启动带示例数据的开发服务器 - (0408d99) - calico

- - -

## v0.102.0 - 2026-12-16
#### Features
- 渲染结果支持播放和缺失检测 - (41ae95b) - calico

- - -

## v0.101.0 - 2026-12-16
#### Features
- 客户端渲染新增低影响模式 - (2c846c0) - calico, *Devin*

- - -

## v0.100.0 - 2026-12-15
#### Features
- 显示渲染节点导出格式 - (227d191) - calico

- - -

## v0.99.2 - 2026-12-15
#### Bug Fixes
- 增加项目标签栏间距 - (c61b582) - calico

- - -

## v0.99.1 - 2026-12-15
#### Bug Fixes
- (**ui**) 统一新建文件夹按钮样式 - (39354f7) - calico, *Devin*
- 修复项目同步版本基线 - (003d20b) - calico, *Devin*

- - -

## v0.99.0 - 2026-12-13
#### Features
- 新增内容管理页 - (10831ad) - calico

- - -

## v0.98.1 - 2026-12-12
#### Bug Fixes
- (**ui**) 移除底部渲染状态栏 - (031ab49) - calico

- - -

## v0.98.0 - 2026-12-11
#### Features
- 设置页账户与多平台上传目标 - (b949a2d) - calico
#### Bug Fixes
- 上传写入落盘后再校验文件类型 - (3ec658f) - calico

- - -

## v0.97.1 - 2026-12-11
#### Bug Fixes
- (**ui**) 提高界面对比度并修好被裁切的控件 - (7be49c7) - calico

- - -

## v0.97.0 - 2026-12-11
#### Features
- 所有者可以关闭除项目、通知、队列和设置以外的页面 - (0d346c8) - calico
#### Bug Fixes
- (**landing**) 去掉首页胶囊并固定顶栏 - (27f61a6) - calico

- - -

## v0.96.2 - 2026-12-11
#### Bug Fixes
- 只有一个审核标签时不显示标签栏 - (9a24e5b) - calico

- - -

## v0.96.1 - 2026-12-11
#### Bug Fixes
- (**theme**) 补齐 OLED 纯黑界面 - (abab988) - calico

- - -

## v0.96.0 - 2026-12-11
#### Features
- (**youtube**) 添加视频缩略图 - (d8a56d6) - calico
#### Bug Fixes
- (**youtube**) 修正缩略图上传和存储 - (0270b22) - calico

- - -

## v0.95.0 - 2026-12-10
#### Features
- (**landing**) 重做为多页面网站 - (037a66d) - calico

- - -

## v0.94.0 - 2026-12-10
#### Features
- 允许所有者停用视频标签页 - (f666ef1) - calico

- - -

## v0.93.4 - 2026-12-10
#### Bug Fixes
- 修正视频预览比例 - (ac52370) - calico

- - -

## v0.93.3 - 2026-12-10
#### Bug Fixes
- 修复大文件分块上传被误拒 - (8681859) - calico
- 允许同时上传多个 YouTube 视频 - (1f271fe) - calico

- - -

## v0.93.2 - 2026-12-09
#### Bug Fixes
- 修复上传中视频被提前清出队列 - (40b080a) - calico

- - -

## v0.93.1 - 2026-12-09
#### Bug Fixes
- 修复 YouTube 嵌入播放身份校验 - (2f8b9be) - calico

- - -

## v0.93.0 - 2026-12-09
#### Features
- 添加渲染状态接口 - (c3f583a) - calico

- - -

## v0.92.4 - 2026-12-09
#### Bug Fixes
- 仅教师显示已提交标签 - (9c82e29) - calico

- - -

## v0.92.3 - 2026-12-09
#### Bug Fixes
- 修正媒体令牌路由 - (01fd7ca) - calico

- - -

## v0.92.2 - 2026-12-09
#### Bug Fixes
- 桌面构建未发布时显示待发布状态 - (7c33f6e) - calico

- - -

## v0.92.1 - 2026-12-09
#### Bug Fixes
- 修复流媒体媒体恢复 - (c2039b7) - calico

- - -

## v0.92.0 - 2026-12-09
#### Features
- 支持上传账号选择 - (703d82a) - calico
- 重构视频提供商账号 - (7d39099) - calico

- - -

## v0.91.0 - 2026-12-09
#### Features
- 添加最终定稿审核流程 - (17ded63) - calico

- - -

## v0.90.1 - 2026-12-08
#### Bug Fixes
- 移动端队列改用底部面板 - (f0e3d5d) - calico

- - -

## v0.90.0 - 2026-12-08
#### Features
- 添加站内视频页面 - (8eab607) - calico
- 支持设置视频站内可见性 - (91e78d9) - calico
- 允许 YouTube 视频在站内显示 - (07c652a) - calico

- - -

## v0.89.0 - 2026-12-08
#### Features
- 删除账户时要求密码确认 - (b6dd96f) - calico

- - -

## v0.88.0 - 2026-12-08
#### Features
- 添加 YouTube 视频链接复制和编辑 - (06a5c18) - calico

- - -

## v0.87.2 - 2026-12-08
#### Bug Fixes
- (**ci**) 修复 Flutter 版本识别 - (0deacfa) - calico

- - -

## v0.87.1 - 2026-12-08
#### Bug Fixes
- 客户端渲染完成后再上传输出 - (5cf6431) - calico
- 移除 aarch64 RPM 的 Rockchip 硬依赖 - (83657fc) - calico

- - -

## v0.87.0 - 2026-12-08
#### Features
- 在队列中显示导出文件上传进度 - (fae2e71) - calico
- 在导出视频菜单中添加 YouTube 上传 - (b5cf5d5) - calico
- 支持客户端上传导出文件到 YouTube - (f6af559) - calico
- 添加导出文件 YouTube 上传接口 - (4baa549) - calico
- 添加清空未运行任务按钮 - (592118e) - calico
- 按最新渲染和 YouTube 活动排序队列 - (721d81d) - calico
- 为队列面板使用 OLED 黑色主题 - (724a6b8) - calico
- 将渲染队列重命名为队列 - (26f2fd1) - calico
#### Bug Fixes
- 未配置 YouTube 时隐藏队列上传按钮 - (cbdd2f9) - calico

- - -

## v0.86.2 - 2026-12-08
#### Bug Fixes
- (**ci**) 固定 ScriptCraft 标签提交 - (7c179e3) - calico
- 修复安全审计发现的问题 - (f855bba) - calico

- - -

## v0.86.1 - 2026-12-07
#### Bug Fixes
- (**server**) 跳过导出代理生成 - (041514f) - calico

- - -

## v0.86.0 - 2026-12-07
#### Features
- (**youtube**) 添加账号连接和上传 - (7e183d5) - calico
#### Bug Fixes
- (**ci**) 固定 Docker 构建的 Flutter 版本 - (f02373f) - calico, *Devin*

- - -

## v0.85.0 - 2026-12-07
#### Features
- 允许清除头像 - (2327a14) - calico

- - -

## v0.84.0 - 2026-12-07
#### Features
- (**notifications**) 添加全部删除按钮 - (5bc7048) - calico

- - -

## v0.83.0 - 2026-12-07
#### Features
- (**api**) 查询用户渲染任务 - (6fdca16) - calico
- (**l10n**) 添加渲染队列文案 - (f534f4e) - calico
- (**nav**) 添加渲染队列浮层 - (762e198) - calico
- (**server**) 添加用户渲染任务接口 - (7bb7f1a) - calico

- - -

## v0.82.1 - 2026-12-07
#### Bug Fixes
- (**app**) 调整窗口大小时保留项目状态 - (cda7d26) - calico

- - -

## v0.82.0 - 2026-12-07
#### Features
- (**app**) 添加原生媒体播放 - (09dcd64) - calico

- - -

## v0.81.0 - 2026-12-07
#### Features
- (**app**) 添加项目预加载 - (10f37ea) - calico

- - -

## v0.80.6 - 2026-12-07
#### Bug Fixes
- (**filmcraft**) 代理缺失时回退原始媒体 - (d54d79b) - HttpAnimations

- - -

## v0.80.5 - 2026-12-07
#### Bug Fixes
- (**filmcraft**) 修复原生导入目录路径 - (5665b1e) - calico

- - -

## v0.80.4 - 2026-12-06
#### Bug Fixes
- (**app**) 收紧链接和代理匹配 - (abefce7) - calico
- (**server**) 修复上传竞争和响应安全 - (dc2e418) - calico
- (**sync**) 校验未跟踪文件内容 - (29599ef) - calico

- - -

## v0.80.3 - 2026-12-06
#### Bug Fixes
- (**server**) 续传中断的 S3 下载 - (b9247b7) - calico

- - -

## v0.80.2 - 2026-12-06
#### Bug Fixes
- (**upload**) 允许重命名的安全媒体类型 - (c83e5d3) - calico

- - -

## v0.80.1 - 2026-12-06
#### Bug Fixes
- 调整 FilmCraft AI 提示 - (a0e3bde) - calico, *Devin*
- 直播模式保留项目名称 - (cf91c37) - calico

- - -

## v0.80.0 - 2026-12-06
#### Features
- 内容寻址媒体去重 - (783314b) - calico

- - -

## v0.79.0 - 2026-12-06
#### Features
- 改进服务器管理界面 - (ad0ac94) - calico
- 改进设置和本地存储清理 - (6d09664) - calico
- 添加通知已读控制 - (c90bf1d) - calico
- 改进项目卡片和编辑冲突处理 - (0d25917) - calico
- 添加客户端功能接口 - (ac5faf5) - calico
- 完善项目通知代理和节点后端 - (db6b1b1) - calico
- 添加清理功能所需文案 - (d7764b3) - calico
#### Bug Fixes
- 避免媒体下载提示闪烁 - (bd1633e) - calico
- 上传输出后立即完成渲染 - (578d5ec) - calico
- 加强隐私模式日志保护 - (c72c095) - calico

- - -

## v0.78.0 - 2026-12-05
#### Features
- 添加项目进度模板和清单 - (d440b4e) - calico
#### Bug Fixes
- 修复渲染进程诊断丢失 - (11d5e96) - calico

- - -

## v0.77.1 - 2026-12-05
#### Bug Fixes
- 降低服务器渲染内存占用 - (eef593f) - calico

- - -

## v0.77.0 - 2026-12-05
#### Features
- 重做批量上传进度界面 - (dfee310) - calico

- - -

## v0.76.0 - 2026-12-05
#### Features
- 区分共享项目和学生项目 - (9824054) - calico, *Devin*
- 支持项目子文件夹 - (c211341) - calico

- - -

## v0.75.0 - 2026-12-04
#### Features
- 代理策略控制与长片加载优化 - (941eefb) - calico
- 加速远程媒体代理加载 - (adb6c45) - calico

- - -

## v0.74.0 - 2026-12-04
#### Features
- 导出前明确选择序列 - (ff07f6d) - calico

- - -

## v0.73.0 - 2026-12-04
#### Features
- 添加按项目隔离的 FilmCraft 控制 - (8a6c9b6) - calico

- - -

## v0.72.0 - 2026-12-04
#### Features
- 内置服务器渲染节点 - (5b6ab18) - calico

- - -

## v0.71.0 - 2026-12-04
#### Features
- 桌面标题栏改为 macOS 样式 - (ca4badf) - calico

- - -

## v0.70.0 - 2026-12-04
#### Features
- 添加桌面自动更新 - (e24571c) - calico

- - -

## v0.69.0 - 2026-12-03
#### Features
- 增加跨设备直播隐私模式 - (2f84f98) - calico, *Devin*
- 支持教师账户级联停用 - (a98e857) - calico, *Devin*
#### Bug Fixes
- 串行化 Postgres 存储测试 - (4512147) - calico, *Devin*
- 降低例行请求日志级别 - (9dbc3ba) - calico, *Devin*
- 改进评论和账号表单显示 - (9257b38) - calico, *Devin*

- - -

## v0.68.0 - 2026-12-03
#### Features
- 自动共享用户名支持补全 - (7bb2129) - calico
#### Bug Fixes
- 支持缺失构建平台的发布 - (f8d8d5c) - calico

- - -

## v0.67.0 - 2026-12-03
#### Features
- 按平台管理过时客户端 - (19f2a14) - calico
#### Bug Fixes
- (**filmcraft**) 下载媒体显示占位画面 - (5af678c) - calico

- - -

## v0.66.1 - 2026-12-03
#### Bug Fixes
- (**filmcraft**) 原生播放缺少媒体块时不再卡死 - (c7eb044) - calico

- - -

## v0.66.0 - 2026-12-03
#### Features
- 下载页跟随服务器版本并加入移动端 - (3cc846f) - calico

- - -

## v0.65.0 - 2026-12-03
#### Features
- 项目文件夹可拖放，卡片收短，桌面管理页显示本地存储 - (02cc234) - calico
#### Bug Fixes
- (**filmcraft**) 编辑器退出后关掉启动对话框 - (9625754) - calico

- - -

## v0.64.0 - 2026-12-02
#### Features
- 界面偏好跟随账号同步 - (2cc7d89) - calico
#### Bug Fixes
- (**filmcraft**) 修好格式检查，网页构建不再依赖桌面 deferring - (1de7ac2) - calico
- (**filmcraft**) 播放头优先下载，视频不再整文件预取 - (e5aabfd) - calico

- - -

## v0.63.2 - 2026-12-02
#### Bug Fixes
- (**ci**) github-sync 改用 API 轮询避免日志超限和触发限流 - (6c48f99) - calico
- (**ios**) 重新生成纯黑的 AppIcon 图标 - (a19ec58) - calico

- - -

## v0.63.1 - 2026-12-02
#### Bug Fixes
- (**upload**) 原生上传改为短读流式发送，避免卡住界面 - (64760ec) - calico

- - -

## v0.63.0 - 2026-12-02
#### Features
- (**upload**) 各平台接受 MOV 视频 - (8214f1f) - calico
#### Bug Fixes
- (**upload**) 网页端补上照片选择标记 - (c9b2b81) - calico

- - -

## v0.62.0 - 2026-12-02
#### Features
- (**filmcraft**) 远程媒体按播放位置分块预取 - (a457867) - calico
#### Bug Fixes
- (**ci**) build mobile targets only for releases - (f08b90c) - calico
- (**filmcraft**) 大文件未下完也能播放并显示波形 - (886d8e9) - calico

- - -

## v0.61.0 - 2026-12-01
#### Features
- (**mobile**) 添加 Android 与 iOS 平台配置 - (9a2311f) - calico
- (**mobile**) 移动端隐藏编辑器入口并限制渲染模式 - (fc8f05f) - calico
#### Bug Fixes
- (**ci**) 镜像推送前检查远端是否已包含本地提交 - (6130f85) - calico
- (**ci**) 流水线被取代时跟随新运行而非误报失败 - (6c3b9c6) - calico
- (**projects**) 项目卡片与分组卡片等高 - (f2c49ef) - calico
- (**server**) 修复上传嗅探短读与测试共享临时目录竞态 - (5ade14a) - calico

- - -

## v0.60.0 - 2026-12-01
#### Features
- (**notifications**) 支持删除通知 - (8c618ad) - calico

- - -

## v0.59.0 - 2026-12-01
#### Features
- (**settings**) 上传分块大小支持自定义并新增 100MB 档位 - (5de1e27) - calico

- - -

## v0.58.0 - 2026-12-01
#### Features
- (**filmcraft**) web 端时间轴同样标灰未缓存的媒体部分 - (b488c26) - calico
- (**filmcraft**) 远程媒体分块缓存到本地,时间轴将未下载的片段部分标灰 - (5b4d6d2) - calico
- (**filmcraft**) 导入媒体改为后台暂存拷贝 - (f130214) - calico
#### Bug Fixes
- (**filmcraft**) 修复无法应用的原生补丁 - (ad360c8) - calico

- - -

## v0.57.3 - 2026-11-30
#### Bug Fixes
- (**docker**) 构建阶段缺少 filmcraft/VERSION 导致编译失败 - (e819e53) - calico
- (**scriptcraft**) 手机端完全隐藏导航面板 - (a464ebe) - calico
- (**ui**) 全站界面细节打磨 - (a90abad) - calico
- filmcraft-cli 只在服务器二进制旁解析，禁止 PATH 命中官方安装 - (b438dc9) - HttpAnimations
- 隔离 WFM FilmCraft 的数据目录与应用 ID，避免与官方安装冲突 - (cbdac96) - HttpAnimations

- - -

## v0.57.2 - 2026-11-30
#### Bug Fixes
- (**scriptcraft**) 手机端隐藏侧栏、纸张自适应宽度并修复屏幕键盘 - (34a7c3c) - calico

- - -

## v0.57.1 - 2026-11-30
#### Bug Fixes
- 阻止渲染输出残留被当作本地文件回传 - (580c3fd) - calico

- - -

## v0.57.0 - 2026-11-30
#### Features
- 新增免管理员权限的 Windows 安装程序 - (e14a854) - calico

- - -

## v0.56.0 - 2026-11-30
#### Features
- (**downloads**) 移除查看所有版本链接 - (614e726) - calico
- (**downloads**) 重做下载页为平台卡片 - (5017b8e) - calico
- (**filmcraft**) 网页版首次打开提示安装桌面应用 - (488c4f3) - calico
- (**ops**) 已完成的操作4秒后自动消失 - (d6cf333) - calico
- 新增允许旧版本客户端连接的服务端选项 - (5eabca2) - calico

- - -

## v0.55.1 - 2026-11-30
#### Bug Fixes
- (**files**) 修复S3存储下重命名误报文件已存在 - (98d62f1) - calico
- (**filmcraft**) Windows 上 /files/ 媒体显示为缺失 - (ff2c86a) - calico
- (**nav**) 失效链接自动跳回首页或登录页 - (d7730bb) - calico

- - -

## v0.55.0 - 2026-11-30
#### Features
- (**notifications**) 已读通知30天后删除,未读90天后删除 - (ca85f62) - calico

- - -

## v0.54.1 - 2026-11-30
#### Bug Fixes
- (**nav**) 原生应用隐藏下载页面 - (1fa3053) - calico

- - -

## v0.54.0 - 2026-11-30
#### Features
- (**render**) 输出上传阶段上报字节进度 - (155ac6a) - calico

- - -

## v0.53.1 - 2026-11-30
#### Bug Fixes
- (**render**) 清理器不再回收未上报进度的客户端渲染任务 - (90866cd) - calico
- (**render**) 客户端渲染隐藏 FilmCraft 窗口 - (4e7721f) - calico
- (**render**) 客户端渲染在 FilmCraft 启动期间重试控制请求 - (ffe5362) - calico

- - -

## v0.53.0 - 2026-11-29
#### Features
- (**craft**) 缺文档改由编辑器自建,删除合成的空项目 - (da96825) - calico
- (**logs**) 服务端请求与事件日志,新增仅所有者的日志页 - (ffca234) - calico
- (**manage**) Classes 标签仅教师可见 - (c90849c) - calico
- (**render**) 新增客户端渲染模式,桌面端由受控 FilmCraft 执行 - (f43af4e) - calico
- (**render**) 移除本地渲染,服务端渲染改由渲染节点执行 - (78bc96c) - calico
- (**render**) 渲染任务带状态文本与阶段,UI 显示 ETA - (4343b0d) - calico
- (**render**) 设备渲染改名网页渲染并标注不稳定 - (e3ff412) - calico
- (**security**) 移除 HTTP MCP 服务与令牌管理 - (2303a3b) - calico
- (**server**) 新增存储闸,低剩余空间时拒绝上传与渲染 - (382c1a2) - calico
- (**settings**) 设置页分节归类 - (41c4064) - calico
- (**ui**) 通用操作队列,批量与长任务显示进度 - (eb1959d) - calico
- 下载与设置移至侧栏底部 - (df64b7c) - calico
- 新增下载页与 /downloads 接口 - (45cba47) - calico
#### Bug Fixes
- (**landing**) 移除 Pages 上的 /app,替换 favicon 与 PWA 图标,截图跟随主题 - (7546ae3) - calico
- (**server**) 空代理时禁止开启强制 HTTPS - (042b664) - calico
- (**ui**) 完成与失败的操作改为手动关闭 - (2a8bdbb) - calico

- - -

## v0.52.0 - 2026-11-29
#### Features
- (**craft**) 打开工程后后台预取媒体到检出 - (62a3358) - calico
#### Bug Fixes
- (**craft**) 内置编辑器改用 WFM 命名空间的应用标识 - (a6df48f) - calico
- (**craft**) 自定义快捷键下发自带编辑器 - (e351f14) - calico
- (**manage**) 渲染节点创建改称渲染 API 密钥 - (62153bb) - calico

- - -

## v0.51.2 - 2026-11-29
#### Bug Fixes
- (**craft**) 编辑器自动保存快照不再上传 - (2b130b6) - calico
- (**craft**) 未跟踪文件按服务器版本认领,冲突副本不再回传 - (7fe1c7b) - calico
- (**craft**) 缺失工程文档时自动补齐并等待编辑器窗口就绪 - (ea56cac) - calico
- (**craft**) 打开编辑器时显示实时日志对话框 - (45e85b7) - calico
- (**filmcraft**) 打开工程时清除已在服务器删除的媒体条目 - (7634eec) - calico
- (**filmcraft**) 同步完成弹窗不再每次推送时自动弹出 - (6d79e6a) - calico
- (**filmcraft**) 首帧渲染后写入编辑器就绪标记 - (9dc5b95) - calico
- (**filmcraft**) 远程媒体读取加分块缓存与请求超时 - (a2bb466) - calico
- (**filmcraft**) 关闭启动时更新检查 - (a17f25b) - calico

- - -

## v0.51.1 - 2026-11-29
#### Bug Fixes
- (**craft**) avoid duplicate native recovery patch - (c49647a) - calico
- (**craft**) 去除 0007 补丁里与 0005 重复的 main.rs 和 menus.rs hunk - (8b33ab9) - calico

- - -

## v0.51.0 - 2026-11-28
#### Features
- (**craft**) 保存或导入后通知 shell 立即推送并在各入口打开同步弹窗 - (0b1512e) - HttpAnimations
- (**craft**) FilmCraft 状态栏显示同步进度并在上传期间延迟关闭 - (5eed25c) - HttpAnimations
#### Bug Fixes
- (**craft**) 关闭引擎后不再排入同步任务，测试排空运行后再删除目录 - (002d3ac) - HttpAnimations
- (**craft**) 检出目录被删除后不再重建 .wfm，测试改为轮询等待 - (4929351) - HttpAnimations
- (**craft**) 同步弹窗仅在上传时出现，保存走底部状态栏 - (c7bf101) - HttpAnimations
- (**craft**) 导入媒体暂存进检出目录并在保存导入时显示同步弹窗 - (f629a06) - HttpAnimations
- (**craft**) 原生 FilmCraft 打开项目时载入文档、分栏与媒体 - (ead8a2e) - HttpAnimations

- - -

## v0.50.0 - 2026-11-28
#### Features
- 桌面端打开工程只拉取文档，媒体按需远程读取 (#126) - (6e14c30) - calico
- 多存储节点（分散/复制模式、节点统计与重新同步） (#127) - (35ceaf0) - calico
- 公告页面（Markdown、表态和评论）(#130) - (3c04ce7) - calico
- 自动共享需受邀者同意并可退出 (#129) - (c909e51) - calico
#### Bug Fixes
- wfm-filmcraft 独立启动时提示从 WFM 打开并退出 - (a277bf0) - calico
- 全屏隐藏原生标题栏，返回项目时回到所在文件夹 - (fec46b0) - calico
- 文档缺失时跳过打开前备份，自动备份静默覆盖最旧备份 - (adf7868) - calico

- - -

## v0.49.0 - 2026-11-28
#### Features
- linux 桌面包新增 deb 与 rpm 格式 - (d5e379c) - calico
#### Bug Fixes
- gitlab 同步等桌面构件上传后再执行 - (d6d4d44) - calico

- - -

## v0.48.0 - 2026-11-28
#### Features
- 新增强制 HTTPS 设置项与部署锁定标志 - (13e9c8b) - calico

- - -

## v0.47.0 - 2026-11-28
#### Features
- 桌面端使用 wfm 图标替代 flutter 默认图标 - (5a3c102) - calico
#### Bug Fixes
- macos 放行网络请求并隐藏遮挡自绘标题栏的原生按钮 - (179a8ef) - calico
- filmcraft 补丁移除应用菜单 Discord 项 - (e581867) - calico
- 桌面端图片请求携带会话令牌 - (3f45fb6) - calico
- 原生编辑器打开前完整拉取项目文件 - (687e812) - calico

- - -

## v0.46.0 - 2026-11-28
#### Features
- 桌面端使用自绘标题栏替代原生窗口标题栏 - (b5cb459) - calico
- 原生桌面客户端：连接页、版本门禁、本地检出同步、原生编辑器与内嵌 webview - (e86cd09) - calico
- 添加 linux、macos、windows 桌面平台支持 - (5ff1cb9) - calico

- - -

## v0.45.0 - 2026-11-28
#### Features
- (**app**) 备份按钮移至项目管理页 - (ee3e619) - calico

- - -

## v0.44.2 - 2026-11-27
#### Bug Fixes
- (**settings**) avoid ambiguous backup limit dropdown in tests - (976c338) - HttpAnimations
- protect editor saves and add project backups - (0b92eac) - HttpAnimations

- - -

## v0.44.1 - 2026-11-25
#### Bug Fixes
- 修复时间线音频波形不生成 - (52b71c0) - calico

- - -

## v0.44.0 - 2026-11-24
#### Features
- 移除首页快捷卡片 - (6fe3ccf) - calico

- - -

## v0.43.0 - 2026-11-23
#### Features
- (**app**) 首页显示任务与动态 - (04b0498) - calico
- (**app**) 评论支持嵌套回复 - (9187467) - calico
- (**app**) 提交前弹出确认 - (1de31d7) - calico
- (**app**) 创建项目后停留当前页 - (607cea3) - calico
- (**app**) 用户项目页在应用壳内打开 - (c019040) - calico
- (**app**) 渲染节点加入设置说明 - (2432ec9) - calico
- (**server**) 项目提交需教师批准 - (64d4132) - calico
- (**server**) 新增存储用量统计 - (c4fbc02) - calico
- (**server**) 所有者可清空审计日志 - (2457e68) - calico
- (**server**) 撤销邀请直接删除并显示使用人 - (020e03e) - calico
- (**server**) 仅教师可创建学生和班级 - (3df6df2) - calico
#### Bug Fixes
- (**app**) 文件夹卡片支持单击并匹配高度 - (d43e5fd) - calico

- - -

## v0.42.0 - 2026-11-23
#### Features
- (**app**) 设置页添加 AI 助手令牌管理 - (fe284b4) - calico
- (**server**) 新增 MCP 远程接口与代理令牌 - (493d567) - calico

- - -

## v0.41.2 - 2026-11-23
#### Bug Fixes
- (**deckcraft**) 由 WFM 托管 DeckCraft 快捷键 - (a610685) - calico
- (**server**) docker 构建补上 deckcraft 快捷键目录 - (52cfea1) - calico

- - -

## v0.41.1 - 2026-11-23
#### Bug Fixes
- (**server**) docker 镜像构建时应用 deckcraft 补丁 - (aaf0f62) - calico

- - -

## v0.41.0 - 2026-11-22
#### Features
- (**app**) 渲染输出名冲突时确认覆盖或自动改名 - (0233d6b) - calico
- (**app**) 新建渲染默认在服务器上渲染 - (6950838) - calico
#### Bug Fixes
- (**app**) 通知跳转前检查项目是否仍存在 - (e3298de) - calico
- (**app**) 渲染通知点击后打开项目渲染页 - (98fdf18) - calico
- (**server**) 空 project.fcproj 不再运行 inspect；非 JSON 响应给出正常错误 - (806d771) - calico
- (**server**) S3 缺失对象按未找到处理 - (724a869) - calico

- - -

## v0.40.1 - 2026-11-22
#### Bug Fixes
- (**app**) 项目卡片显示上次编辑时间 - (6c113f8) - calico
- (**app**) 系统主题按平台亮度传给编辑器 - (b95ee02) - calico
- (**server**) 项目活动时间只在编辑操作时更新 - (036c3a2) - calico

- - -

## v0.40.0 - 2026-11-22
#### Features
- (**scriptcraft**) 移除打印与文件导出 - (709142f) - calico
#### Bug Fixes
- (**scriptcraft**) 脚本保存按文档格式写回原路径 - (2b15874) - calico

- - -

## v0.39.0 - 2026-11-22
#### Features
- (**app**) 原生编辑器模式与本地检出同步 - (c4fee53) - calico
- (**crafts**) 原生缺失文档补丁与构建脚本 - (4d9bcce) - calico
- (**server**) 文件修订号与写前置条件，支持桌面同步 - (657413a) - calico
#### Bug Fixes
- (**app**) 首次打开时创建文档父目录 - (eb075fe) - calico
- (**crafts**) 强制 LF 检出以修复 Windows 补丁应用 - (bb40f9e) - calico
- (**windows**) 兼容 MSVC 移除实验协程后的插件编译 - (1d4d894) - calico

- - -

## v0.38.0 - 2026-11-20
#### Features
- DeckCraft 故事板锁定为编辑器并托管文件生成 - (cae0738) - calico
- 班级协作教师，主讲教师可添加协作教师共同管理班级 - (ca56d5b) - calico

- - -

## v0.37.0 - 2026-11-20
#### Features
- craft 编辑器适配移动端布局 - (8fedcbd) - calico
- 班级功能，教师可建班并在班级内隔离学生分享可见性 - (16fb512) - calico

- - -

## v0.36.3 - 2026-11-20
#### Bug Fixes
- 项目页只显示自己的项目，他人项目从管理页查看 - (5e366fa) - calico

- - -

## v0.36.2 - 2026-11-20
#### Bug Fixes
- 修复窄屏项目页与分享对话框布局 - (8162600) - calico

- - -

## v0.36.1 - 2026-11-20
#### Bug Fixes
- 修复窄屏账号列表文字挤压换行 - (d274a01) - calico

- - -

## v0.36.0 - 2026-11-20
#### Features
- 落地页补齐编剧分镜应用与新截图 - (1375409) - calico

- - -

## v0.35.0 - 2026-11-20
#### Features
- craft 应用 OLED 纯黑主题 - (9e34010) - calico

- - -

## v0.34.0 - 2026-11-20
#### Features
- 新建项目后直接进入项目页 - (d679bdf) - calico

- - -

## v0.33.0 - 2026-11-20
#### Features
- 空状态补充提示文案 - (1904a83) - calico

- - -

## v0.32.0 - 2026-11-20
#### Features
- 卡片按钮改为动词优先标签 - (4aa67c6) - calico

- - -

## v0.31.2 - 2026-11-20
#### Bug Fixes
- 项目卡片只在服务端允许时显示接管入口 - (bc1f645) - calico

- - -

## v0.31.1 - 2026-11-20
#### Bug Fixes
- 渲染媒体暂存名与客户端注册名一致 - (5ffccb0) - calico

- - -

## v0.31.0 - 2026-11-20
#### Features
- FilmCraft 打开后实时同步项目媒体列表 - (c9e3345) - calico

- - -

## v0.30.1 - 2026-11-20
#### Bug Fixes
- FilmCraft 宿主模式禁止本地文件导入 - (9740655) - calico

- - -

## v0.30.0 - 2026-11-20
#### Features
- 首页展示布置给我的作业 - (67cdbeb) - calico

- - -

## v0.29.0 - 2026-11-20
#### Features
- 作业布置与学生提交策略 - (f9224b2) - calico

- - -

## v0.28.0 - 2026-11-20
#### Features
- 按可见范围限制分享与账号树 - (91f4d11) - calico

- - -

## v0.27.0 - 2026-11-20
#### Features
- 锁定 DeckCraft 宿主模式 - (cbdba87) - calico

- - -

## v0.26.0 - 2026-11-20
#### Features
- ScriptCraft 快捷键由 WFM 设置管理 - (538d777) - calico
#### Bug Fixes
- Docker 构建包含 ScriptCraft 快捷键目录 - (67668eb) - calico

- - -

## v0.25.0 - 2026-11-20
#### Features
- 锁定 ScriptCraft 宿主模式 - (b2336ed) - calico

- - -

## v0.24.0 - 2026-11-20
#### Features
- 限制项目上传文件类型并校验文件内容 - (4287b2c) - calico

- - -

## v0.23.0 - 2026-11-20
#### Features
- allow only one active render per project - (5f9afaa) - calico
#### Bug Fixes
- 项目模板标记仅限教职工设置 - (afbfad3) - calico
- retry media bin restore while remote chunks load - (18902ea) - calico

- - -

## v0.22.2 - 2026-11-20
#### Bug Fixes
- block renames that change a file's extension - (87de79e) - calico

- - -

## v0.22.1 - 2026-11-20
#### Bug Fixes
- friendly rename errors and same-path no-ops - (f991d7f) - calico

- - -

## v0.22.0 - 2026-11-20
#### Features
- navigate to the renders tab after queuing a render - (37f02a4) - calico
#### Bug Fixes
- drop the worker name from render job status lines - (4cd40e9) - calico

- - -

## v0.21.2 - 2026-11-19
#### Bug Fixes
- keep the files tab's folder across project tab switches - (05cbc50) - calico
- bound remote media range fetches in FilmCraft - (f850131) - calico

- - -

## v0.21.1 - 2026-11-19
#### Bug Fixes
- run the update check through the server - (b430d78) - calico

- - -

## v0.21.0 - 2026-11-19
#### Features
- make ScriptCraft and DeckCraft follow the WFM theme - (d6f1336) - calico

- - -

## v0.20.0 - 2026-11-19
#### Features
- give ScriptCraft and DeckCraft their own document lock kinds - (7f9eb16) - calico

- - -

## v0.19.0 - 2026-11-19
#### Features
- in-app media preview modal for files - (078a0d4) - calico

- - -

## v0.18.0 - 2026-11-19
#### Features
- relative comment timestamps and author avatars - (f56d345) - calico
- slim project cards to three actions and move render/share to the menu - (6ad4a34) - calico
- group FilmCraft shortcuts under an Editors settings section - (e666933) - calico

- - -

## v0.17.0 - 2026-11-19
#### Features
- default new renders to the device and reorder advanced options - (bc408d8) - calico

- - -

## v0.16.0 - 2026-11-19
#### Features
- show Loading media while FilmCraft restores host media - (54faf33) - calico, *Devin*

- - -

## v0.15.0 - 2026-11-19
#### Features
- move the sessions list into its own settings sub-page - (3bea9aa) - calico, *Devin*
#### Bug Fixes
- send web upload chunks as Blob slices to avoid UI-thread copies - (2035683) - calico, *Devin*

- - -

## v0.14.1 - 2026-11-19
#### Bug Fixes
- throttle upload progress notifications - (c772198) - calico, *Devin*

- - -

## v0.14.0 - 2026-11-19
#### Features
- rename project card Open action to Edit - (9fb2a0b) - calico, *Devin*

- - -

## v0.13.1 - 2026-11-19
#### Bug Fixes
- read filmcraft:open names before the host crate's basename clean - (d5f8477) - calico, *Devin*

- - -

## v0.13.0 - 2026-11-19
#### Features
- 集成 DeckCraft 故事板 - (8c56f0c) - calico
- 集成 ScriptCraft 剧本编辑器 - (9773ea8) - calico
- 管理界面的 Windows/macOS/Linux 桌面端 - (1504b34) - calico
- 设置页管理 FilmCraft 快捷键 - (8e7016b) - calico
- 项目评论与送审状态 - (4561868) - calico
- 项目复制与教师模板 - (595be52) - calico
- 项目只读分享链接 - (30af54b) - calico
- 应用内通知收件箱 - (617d929) - calico
- 存储用量与配额 - (b1295b2) - calico
- 教师自动共享列表 - (6380fbf) - calico
- “与我共享”页面与导航角标 - (7a3d409) - calico
- 按用户名邀请共享项目 - (865fc3e) - calico
- 邀请码自助注册 - (c0737cc) - calico
- 分块上传与可配置块大小 - (f64944a) - calico
- 审计日志保留期、筛选与分页 - (f2b5673) - calico
- 项目页在壳布局内打开 - (e70dbb3) - calico
- 用户头像上传与展示 - (ee7b355) - calico
- 批量文件操作与目录打包下载 - (334d94c) - calico
- 文件拖拽上传与逐文件进度 - (4a2d233) - calico
- 文件页媒体缩略图与预览 - (3715ab2) - calico
- 教师可查看学生项目并接管 - (695d06f) - calico
- 会话管理列表与撤销 - (db15307) - calico
- FilmCraft 移除本地项目入口 - (ba049ef) - calico
- FilmCraft 移除项目设置本地路径页 - (566d1fc) - calico
- FilmCraft 移除另存为模板 - (0f363d5) - calico
- FilmCraft 图形菜单改名 - (637ea7a) - calico
- 渲染列表重试删除与分页 - (50f3918) - calico
- FilmCraft 只保留编辑模式 - (f1143e4) - calico
- 精简 FilmCraft 关于对话框 - (5b36f10) - calico
- 去掉 FilmCraft 顶栏音量和全屏按钮 - (8ea69a7) - calico
- 设置页显示许可证和 GitLab 链接 - (b96dcd6) - calico
#### Bug Fixes
- 移除未跟踪的补丁目录复制 - (9e507c9) - calico
- 修复 Docker 镜像构建 - (82b2945) - calico
- 快捷键补丁改为基于最新补丁序列生成 - (2d3e1f8) - calico
- 补齐 postgres 测试 User 字段 - (d42fbb3) - calico
- postgres 测试补 avatar 字段 - (9ee9d78) - calico
- 打开项目时按需拉取媒体 - (ba273a6) - calico
- 编辑锁丢失时阻止写入并提示 - (ca12c09) - calico
- FilmCraft 宿主传输改用无歧义格式 - (f09be29) - calico
- 渲染任务校验缺失媒体与输出文件 - (6bd76da) - calico
- FilmCraft 仅限宿主模式并校验消息来源 - (c4ec882) - calico
- FilmCraft 跟随应用主题 - (0878d2f) - calico
- 隐藏 FilmCraft 项目管理器入口 - (25b467b) - calico
- 设置页移除上次登录时间 - (9f88460) - calico
- 补齐测试格式 - (beecfea) - calico

- - -

## v0.12.0 - 2026-11-18
#### Features
- (**projects**) 支持置顶项目 - (dd17a85) - calico
- 支持删除账号 - (fa1f943) - calico

- - -

## v0.11.0 - 2026-11-18
#### Features
- (**projects**) 记录项目最近访问时间 - (8b500b2) - calico

- - -

## v0.10.0 - 2026-11-18
#### Features
- (**projects**) 项目页支持搜索和排序 - (a87ae38) - calico
#### Bug Fixes
- (**ui**) 清理控制器泄漏、提示条位置与错误重试 - (383a0f3) - calico

- - -

## v0.9.0 - 2026-11-18
#### Features
- (**files**) 文件页增加列表/网格视图切换 - (991b140) - calico

- - -

## v0.8.0 - 2026-11-18
#### Features
- (**projects**) 项目页增加列表/网格视图切换 - (0f286f2) - calico
#### Bug Fixes
- (**accounts**) 对话框提交前做本地校验 - (cfbd5b9) - calico

- - -

## v0.7.1 - 2026-11-18
#### Bug Fixes
- (**l10n**) 补上英语语言选项并修正语言偏好存储 - (2971406) - calico

- - -

## v0.7.0 - 2026-11-18
#### Features
- (**projects**) 卡片添加渲染按钮 - (2183a67) - calico
- (**projects**) 卡片按可用宽度自适应排列 - (b8d8733) - calico

- - -

## v0.6.4 - 2026-11-18
#### Bug Fixes
- (**projects**) 打开按钮移到卡片右下角 - (6297ff4) - calico

- - -

## v0.6.3 - 2026-11-18
#### Bug Fixes
- (**manage**) 账号列表为空时显示占位提示 - (b13e2cb) - calico

- - -

## v0.6.2 - 2026-11-18
#### Bug Fixes
- (**theme**) 主题选择器改为下拉框 - (49ba226) - calico

- - -

## v0.6.1 - 2026-11-18
#### Bug Fixes
- (**theme**) 默认主题改为跟随系统 - (35a9ac0) - calico

- - -

## v0.6.0 - 2026-11-18
#### Features
- (**shell**) show app icon in nav sidebar title - (b294d24) - calico

- - -

## v0.5.18 - 2026-11-18
#### Bug Fixes
- (**settings**) keep proxies edits across rebuilds - (e74c8d9) - calico

- - -

## v0.5.17 - 2026-11-18
#### Bug Fixes
- distinct auth and server-error states in the app shell - (fbaea7d) - Devin

- - -

## v0.5.16 - 2026-11-18
#### Bug Fixes
- stream large file transfers instead of buffering in memory - (d7dd534) - Devin

- - -

## v0.5.15 - 2026-11-18
#### Bug Fixes
- server config and api polish nits - (c4382fd) - Devin
- enforce unique render node names and reserve synthetic worker identities - (0932dbc) - Devin

- - -

## v0.5.14 - 2026-11-18
#### Bug Fixes
- 修复 Postgres 后端迁移与用户名大小写并纳入持续集成 - (efc7441) - calico

- - -

## v0.5.13 - 2026-11-18
#### Bug Fixes
- S3 后端时间戳、对象大小与 Range 边界及默认密钥修正 - (74d4ff1) - calico
- 过期渲染任务不再重复发布输出并清理取消标记 - (b4029cd) - calico

- - -

## v0.5.12 - 2026-11-18
#### Bug Fixes
- 补齐审计日志缺失的目录创建渲染取消与节点管理记录 - (24fb7ae) - calico

- - -

## v0.5.11 - 2026-11-18
#### Bug Fixes
- 限制渲染节点仅能操作自己认领的任务 - (737fe43) - calico

- - -

## v0.5.10 - 2026-11-18
#### Bug Fixes
- 未知角色值映射为学生而非所有者防止提权 - (88f7fae) - calico, *Devin*

- - -

## v0.5.9 - 2026-11-18
#### Bug Fixes
- 原子化初始化防止并发请求创建两个所有者账户 - (c1886cd) - calico, *Devin*
- 定期清理残留的临时与暂存目录防止磁盘泄漏 - (1bc3cba) - calico, *Devin*

- - -

## v0.5.8 - 2026-11-17
#### Bug Fixes
- 容器内以非 root 运行并添加健康检查 - (51a78fa) - calico, *Devin*

- - -

## v0.5.7 - 2026-11-17
#### Bug Fixes
- 修改密码后仅保留当前会话其余全部注销 - (0548997) - calico, *Devin*

- - -

## v0.5.6 - 2026-11-17
#### Bug Fixes
- 定期清理登录节流表防止其无限增长 - (4cac605) - calico, *Devin*

- - -

## v0.5.5 - 2026-11-17
#### Bug Fixes
- 发布脚本同步 server crate 版本使 /api/version 跟随发布标签 - (ee69ec3) - calico, *Devin*

- - -

## v0.5.4 - 2026-11-17
#### Bug Fixes
- FilmCraft 包装页在非安全上下文下生成 UUID 并可诊断加载错误 - (5abb5f4) - calico, *Devin*

- - -

## v0.5.3 - 2026-11-17
#### Bug Fixes
- 窄屏管理页去掉重复标题仅保留标签栏 - (4c43506) - calico, *Devin*

- - -

## v0.5.2 - 2026-11-17
#### Bug Fixes
- 渲染对话框对畸形 JSON 参数提示而非崩溃 - (bd13862) - calico, *Devin*

- - -

## v0.5.1 - 2026-11-17
#### Bug Fixes
- 发布卡片链接到 GitLab 发布页面而非 API JSON - (4589dc3) - calico, *Devin*

- - -

## v0.5.0 - 2026-11-17
#### Features
- 用 FilmCraft 引擎替换自定义渲染 - (68ac0a4) - calico
- 移除媒体浏览器导入入口并显示上传进度 - (e1d9756) - calico
- 支持编辑已有账号 - (c985d5e) - calico
#### Bug Fixes
- FilmCraft 加载失败时提示返回 WFM - (6dc86b6) - Devin

- - -

## v0.4.3 - 2026-11-17
#### Bug Fixes
- 修复文件上传与 FilmCraft 存储同步 - (df2eebd) - calico

- - -

## v0.4.2 - 2026-11-17
#### Bug Fixes
- 发布产物按名下载避免缓存工件干扰 - (5f7a895) - calico

- - -

## v0.4.1 - 2026-11-17
#### Bug Fixes
- 镜像同步允许强制推送 - (faf8027) - calico
- 修复发布产物校验步骤 - (7806ca4) - calico

- - -

## v0.4.0 - 2026-11-17
#### Features
- 发布 GitLab 注册表镜像与一键部署 - (8a8fa37) - calico
- 精简 FilmCraft 界面并改用打开按钮 - (44b08d4) - calico

- - -

## v0.3.0 - 2026-11-17
#### Features
- FilmCraft 源码补丁与项目媒体集成 - (ff79110) - calico
#### Bug Fixes
- filmcraft 路由放行内联脚本 - (cb714c5) - calico

- - -

## v0.2.0 - 2026-11-17
#### Features
- 项目分组与标签 - (d0b2d7a) - calico
#### Bug Fixes
- 窄屏设置页布局修正 - (c85c2d5) - calico
- 移动端首页卡片铺满宽度 - (bd6c137) - calico
- 窄屏下主题切换改为弹出菜单 - (8f1d14a) - calico
- 修复主题切换与通知样式 - (9c37f4e) - calico
- 登录前界面与通知提示优化 - (8ad7608) - calico

- - -

## v0.1.2 - 2026-11-16
#### Bug Fixes
- 前端资源全部改为同源加载 - (ae127cd) - calico

- - -

## v0.1.1 - 2026-11-16
#### Bug Fixes
- Pages 根域名下使用根资源路径 - (c3be4c3) - calico, *Devin*

- - -

## v0.1.0 - 2026-11-16
#### Features
- 落地页截图区块与代码格式化 - (424116a) - calico
- 落地页：本地化、主题、发布与展示图形 - (9e2c21d) - calico
- 完整本地化、OLED 主题与更新检查 - (6fd437d) - calico
- 受信代理与所有者服务器设置 - (1269659) - calico
- 落地页与项目文档 - (ec69ab4) - calico
- 应用界面：项目文件、渲染队列、账号管理与静态资源压缩 - (ec318fb) - calico
- Flutter 界面：登录、项目、管理、设置 - (b367a1c) - calico
- 后端：Rust 服务、数据库层与 S3 媒体存储 - (73da5a8) - calico
#### Bug Fixes
- 修复发布构建的 FilmCraft 拉取与 arm64 Flutter - (0e2d7fe) - calico, *Devin*
- SSH 密钥脚本兼容 sh - (bb09083) - calico
- CI 验证顺序与测试导入 - (ab67129) - calico
- 编辑器页面：修复会话解析与关闭时释放锁 - (46f2f9b) - calico
- 初始化后自动登录、渲染上传改为落盘、ffprobe 补齐时长 - (b7e928c) - calico

- - -

Changelog generated by [cocogitto](https://github.com/cocogitto/cocogitto).