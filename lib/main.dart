import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'announcements.dart';
import 'api.dart';
import 'connect.dart';
import 'content.dart';
import 'downloads.dart';
import 'l10n/app_localizations.dart';
import 'notifications.dart';
import 'ops.dart';
import 'platform.dart';
import 'prefs.dart';
import 'privacy.dart';
import 'render_queue.dart';
import 'review.dart';
import 'projects.dart';
import 'shared.dart';
import 'invite.dart';
import 'link.dart';
import 'logs.dart';
import 'manage.dart';
import 'settings.dart';
import 'theme.dart';
import 'util.dart';
import 'videos.dart';

void main() {
  if (isDesktop) unawaited(initNativeWindow());
  runApp(const WfmApp());
}

extension L10n on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

enum AppTheme { system, light, dark, oled }

const appLocales = [
  Locale('en'),
  Locale('en', 'GB'),
  Locale('zh'),
  Locale('ru'),
  Locale('ga'),
];

class WfmApp extends StatefulWidget {
  final Uri? uri;
  const WfmApp({super.key, this.uri});
  @override
  State<WfmApp> createState() => WfmAppState();
}

class WfmAppState extends State<WfmApp> {
  final themeCtl = ValueNotifier<AppTheme>(AppTheme.system);
  final localeCtl = ValueNotifier<Locale?>(null);
  final userCtl = ValueNotifier(0);
  final navKey = GlobalKey<NavigatorState>();
  bool _prefsReady = false;

  AppTheme get appTheme => themeCtl.value;
  Locale? get appLocale => localeCtl.value;

  @override
  void initState() {
    super.initState();
    // A real sign-out (401 while logged in) returns to the gate from one
    // place instead of letting every Api.i.user! unwrap crash mid-build.
    Api.i.onSignedOut = () {
      Prefs.i.dropPending();
      navKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const Gate()),
        (_) => false,
      );
    };
    Api.i.sessionChanged = (t) {
      if (!isNativeApp) return;
      SharedPreferences.getInstance().then((p) => p.setString('session', t));
    };
    Prefs.i.onLoaded = _applyServerPrefs;
    SharedPreferences.getInstance().then((p) {
      if (!mounted || _prefsReady) return;
      setState(() {
        themeCtl.value =
            AppTheme.values[p.getInt('theme') ?? AppTheme.system.index];
        final mb = p.getInt('chunkMb');
        if (mb != null && mb > 0) Api.i.chunkSize = mb * 1048576;
        Privacy.enabled = p.getBool('streamerMode') ?? false;
        final code = p.getString('locale');
        if (code != null && code.isNotEmpty) {
          final parts = code.split('_');
          localeCtl.value = Locale(
            parts[0],
            parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null,
          );
        }
      });
    });
  }

  void _applyServerPrefs() {
    if (!mounted) return;
    _prefsReady = true;
    Privacy.enabled = Prefs.i.getBool('streamerMode') ?? false;
    unawaited(autoClearLocalStorage(Api.i));
    final theme = Prefs.i.getInt('theme');
    themeCtl.value =
        theme != null && theme >= 0 && theme < AppTheme.values.length
            ? AppTheme.values[theme]
            : AppTheme.system;
    final code = Prefs.i.getString('locale');
    if (code != null && code.isNotEmpty) {
      final parts = code.split('_');
      localeCtl.value = Locale(
        parts[0],
        parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null,
      );
    } else {
      localeCtl.value = null;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final dark = appTheme == AppTheme.oled
        ? wfmThemeData(Brightness.dark, oled: true)
        : wfmThemeData(Brightness.dark);
    return MaterialApp(
      navigatorKey: navKey,
      title: 'WFM',
      theme: wfmThemeData(Brightness.light),
      darkTheme: dark,
      themeMode: switch (appTheme) {
        AppTheme.system => ThemeMode.system,
        AppTheme.light => ThemeMode.light,
        _ => ThemeMode.dark,
      },
      locale: appLocale,
      supportedLocales: appLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Gate(uri: widget.uri),
      builder: (context, child) => isDesktop
          ? Column(
              children: [
                nativeTitleBar(),
                Expanded(child: child ?? const SizedBox.shrink()),
              ],
            )
          : child ?? const SizedBox.shrink(),
      debugShowCheckedModeBanner: false,
    );
  }

  void setTheme(AppTheme t) {
    setState(() => themeCtl.value = t);
    Prefs.i.set('theme', t.index);
  }

  void setLocale(Locale? l) {
    setState(() => localeCtl.value = l);
    Prefs.i.set(
      'locale',
      l == null
          ? null
          : l.countryCode == null
              ? l.languageCode
              : '${l.languageCode}_${l.countryCode}',
    );
  }

  void setStreamerMode(bool enabled) {
    setState(() => Privacy.enabled = enabled);
    Prefs.i.set('streamerMode', enabled);
  }
}

InputDecoration dec(String label, [String? hint]) => InputDecoration(
      labelText: label,
      hintText: hint,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      border: const OutlineInputBorder(),
    );

Widget authForm(List<Widget> children) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            children: children,
          ),
        ),
      ),
    );

final _toasts = <OverlayEntry>[];
final _toastGen = ValueNotifier(0);

void snack(BuildContext context, Object e, {bool good = false}) {
  if (!context.mounted) return;
  late OverlayEntry entry;
  void dismiss() {
    if (entry.mounted) entry.remove();
    _toasts.remove(entry);
    _toastGen.value++;
  }

  _toasts.removeWhere((t) => !t.mounted);
  entry = OverlayEntry(
    builder: (_) => ValueListenableBuilder<int>(
      valueListenable: _toastGen,
      builder: (_, __, ___) => Positioned(
        top: 12 + _toasts.indexOf(entry) * 64,
        left: 12,
        child: Notice('$e', good: good, onClose: dismiss),
      ),
    ),
  );
  _toasts.add(entry);
  Overlay.of(context).insert(entry);
}

Widget errorView(BuildContext context, Object err, VoidCallback onRetry) =>
    Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 32),
            const SizedBox(height: 12),
            Text('$err', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onRetry,
              child: Text(context.l10n.retry),
            ),
          ],
        ),
      ),
    );

class Notice extends StatefulWidget {
  final String message;
  final bool good;
  final VoidCallback onClose;
  const Notice(
    this.message, {
    super.key,
    this.good = false,
    required this.onClose,
  });

  @override
  State<Notice> createState() => _NoticeState();
}

class _NoticeState extends State<Notice> with SingleTickerProviderStateMixin {
  Timer? _timer;
  bool _closing = false;
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  )..forward();

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 6), dismiss);
  }

  void dismiss() {
    if (_closing) return;
    _closing = true;
    _anim.reverse().then((_) {
      if (mounted) widget.onClose();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final curved = CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: curved.drive(
          Tween(begin: const Offset(-1, 0), end: Offset.zero),
        ),
        child: Stack(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Card(
                elevation: 6,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 10, 10, 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        widget.good
                            ? Icons.check_circle_outline
                            : Icons.error_outline,
                        size: 18,
                        color: widget.good ? cs.primary : cs.error,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          widget.message,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              top: 0,
              start: 0,
              child: IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 22,
                  height: 22,
                ),
                iconSize: 13,
                icon: const Icon(Icons.close),
                onPressed: dismiss,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

IconData themeIcon(AppTheme t) => switch (t) {
      AppTheme.system => Icons.brightness_auto,
      AppTheme.light => Icons.light_mode,
      AppTheme.dark => Icons.dark_mode,
      AppTheme.oled => Icons.brightness_2,
    };

Widget themeMenu(WfmAppState app, AppLocalizations l10n) =>
    PopupMenuButton<AppTheme>(
      icon: Icon(themeIcon(app.appTheme)),
      tooltip: l10n.theme,
      initialValue: app.appTheme,
      onSelected: (t) {
        app.setTheme(t);
        FocusManager.instance.primaryFocus?.unfocus();
      },
      itemBuilder: (context) => [
        for (final (t, label) in [
          (AppTheme.system, l10n.themeSystem),
          (AppTheme.light, l10n.themeLight),
          (AppTheme.dark, l10n.themeDark),
          (AppTheme.oled, l10n.themeOled),
        ])
          PopupMenuItem(
            value: t,
            child: Row(
              children: [
                Icon(themeIcon(t), size: 16),
                const SizedBox(width: 8),
                Text(label),
              ],
            ),
          ),
      ],
    );

class AuthPickers extends StatelessWidget {
  const AuthPickers({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.findAncestorStateOfType<WfmAppState>();
    final l10n = context.l10n;
    if (app == null) return const SizedBox.shrink();
    final tight = MediaQuery.sizeOf(context).width < 480;
    return AnimatedBuilder(
      animation: Listenable.merge([app.themeCtl, app.localeCtl]),
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonHideUnderline(
            child: DropdownButton<Locale?>(
              value: app.appLocale,
              icon: const Icon(Icons.language),
              items: [
                for (final e in langNames.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(e.key == null ? l10n.langSystem : e.value),
                  ),
              ],
              onChanged: (v) {
                app.setLocale(v);
                FocusManager.instance.primaryFocus?.unfocus();
              },
            ),
          ),
          const SizedBox(width: 8),
          if (tight)
            themeMenu(app, l10n)
          else
            SegmentedButton<AppTheme>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                ButtonSegment(
                  value: AppTheme.system,
                  icon: const Icon(Icons.brightness_auto, size: 16),
                  tooltip: l10n.themeSystem,
                ),
                ButtonSegment(
                  value: AppTheme.light,
                  icon: const Icon(Icons.light_mode, size: 16),
                  tooltip: l10n.themeLight,
                ),
                ButtonSegment(
                  value: AppTheme.dark,
                  icon: const Icon(Icons.dark_mode, size: 16),
                  tooltip: l10n.themeDark,
                ),
                ButtonSegment(
                  value: AppTheme.oled,
                  icon: const Icon(Icons.brightness_2, size: 16),
                  tooltip: l10n.themeOled,
                ),
              ],
              selected: {app.appTheme},
              onSelectionChanged: (s) {
                app.setTheme(s.first);
                FocusManager.instance.primaryFocus?.unfocus();
              },
            ),
        ],
      ),
    );
  }
}

Future<String?> promptText(
  BuildContext context,
  String title,
  String label, [
  String initial = '',
  bool Function(String)? valid,
]) =>
    showDialog<String>(
      context: context,
      builder: (_) => _PromptDialog(title, label, initial, valid),
    );

class _PromptDialog extends StatefulWidget {
  final String title, label, initial;
  final bool Function(String)? valid;
  const _PromptDialog(this.title, this.label, this.initial, this.valid);
  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _c,
        decoration: dec(widget.label),
        autofocus: true,
        onChanged: (_) => setState(() {}),
        onSubmitted: (v) {
          if (widget.valid == null || widget.valid!(v.trim())) {
            Navigator.pop(context, v.trim());
          }
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: widget.valid == null || widget.valid!(_c.text.trim())
              ? () => Navigator.pop(context, _c.text.trim())
              : null,
          child: Text(context.l10n.ok),
        ),
      ],
    );
  }
}

Future<bool> confirm(BuildContext context, String title, String body) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.l10n.confirm),
          ),
        ],
      ),
    ) ==
    true;

/// The gate minus the deep-link parse: shell when signed in, setup or login
/// otherwise. Dead public links (expired invite, revoked share link) bounce
/// the user back through this instead of leaving them on an error page.
Future<Widget> homeGate({bool openSettings = false}) async {
  try {
    if (isNativeApp) {
      final gate = await nativeGate(Api.i);
      if (gate != null) return gate;
    } else {
      final (ok, ver) = await serverMatches(Api.i);
      if (!ok) return UpdatePage(serverVersion: ver);
    }
    if (await Api.i.needsSetup()) return const SetupPage();
    final u = await Api.i.me();
    if (u == null) return const LoginPage();
    await Api.i.roles().catchError((_) => Api.i.caps);
    await Prefs.i.load();
    return Shell(openSettings: openSettings);
  } catch (e) {
    return GateError(e);
  }
}

Future<void> toGate(BuildContext context) async {
  final page = await homeGate();
  if (!context.mounted) return;
  Navigator.of(
    context,
  ).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => page), (_) => false);
}

class Gate extends StatefulWidget {
  final Uri? uri;
  const Gate({super.key, this.uri});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  Future<Widget>? _route;

  @override
  void initState() {
    super.initState();
    _route = _decide();
  }

  Future<Widget> _decide() async {
    const m = '/invite/';
    final p = widget.uri?.path ?? Uri.base.path;
    var i = p.indexOf(m);
    if (i >= 0 && i + m.length < p.length) {
      return InvitePage(code: p.substring(i + m.length));
    }
    const l = '/link/';
    i = p.indexOf(l);
    if (i >= 0 && i + l.length < p.length) {
      return LinkPage(token: p.substring(i + l.length));
    }
    if (p.endsWith('/app/settings')) return homeGate(openSettings: true);
    return homeGate();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Widget>(
        future: _route,
        builder: (context, s) => s.hasData
            ? s.data!
            : const Scaffold(body: Center(child: CircularProgressIndicator())),
      );
}

/// Shown when the gate can't reach the server (or gets a non-auth error):
/// a real error state with retry instead of a misleading login form.
class GateError extends StatelessWidget {
  final Object error;
  const GateError(this.error, {super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 40),
              const SizedBox(height: 12),
              Text(
                l10n.serverUnreachable('$error'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const Gate()),
                ),
                child: Text(l10n.retry),
              ),
              if (isNativeApp) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => changeServer(context),
                  child: Text(l10n.changeServer),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class SetupPage extends StatefulWidget {
  const SetupPage({super.key});
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final _user = TextEditingController(),
      _pass = TextEditingController(),
      _name = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    setState(() => _busy = true);
    try {
      await Api.i.setupOwner(_user.text.trim(), _pass.text, _name.text.trim());
      await Api.i.roles().catchError((_) => Api.i.caps);
      await Prefs.i.load();
      if (mounted) {
        Navigator.of(context)
            .pushReplacement(MaterialPageRoute(builder: (_) => const Shell()));
      }
    } catch (e) {
      if (mounted) snack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: const [
          Padding(padding: EdgeInsets.only(right: 8), child: AuthPickers()),
        ],
      ),
      body: authForm([
        Row(
          children: [
            Image.asset('assets/icon.png', width: 32, height: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.welcomeTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(l10n.setupSubtitle),
        const SizedBox(height: 20),
        TextField(controller: _name, decoration: dec(l10n.yourName)),
        const SizedBox(height: 12),
        TextField(controller: _user, decoration: dec(l10n.username)),
        const SizedBox(height: 12),
        TextField(
          controller: _pass,
          obscureText: true,
          decoration: dec(l10n.password),
          onSubmitted: (_) => _go(),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _go,
          child: Text(_busy ? l10n.creating : l10n.createOwner),
        ),
      ]),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _user = TextEditingController(), _pass = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    setState(() => _busy = true);
    try {
      await Api.i.login(_user.text.trim(), _pass.text);
      await Api.i.roles().catchError((_) => Api.i.caps);
      await Prefs.i.load();
      if (mounted) {
        Navigator.of(context)
            .pushReplacement(MaterialPageRoute(builder: (_) => const Shell()));
      }
    } catch (e) {
      if (mounted) snack(context, context.l10n.signInFailed('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: const [
          Padding(padding: EdgeInsets.only(right: 8), child: AuthPickers()),
        ],
      ),
      body: authForm([
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('assets/icon.png', width: 36, height: 36),
            const SizedBox(width: 10),
            Text(
              l10n.appTitle,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ],
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _user,
          decoration: dec(l10n.username),
          autofocus: true,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pass,
          obscureText: true,
          decoration: dec(l10n.password),
          onSubmitted: (_) => _go(),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _go,
          child: Text(_busy ? l10n.signingIn : l10n.signIn),
        ),
        if (isNativeApp) ...[
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () => changeServer(context),
            icon: const Icon(Icons.dns_outlined, size: 16),
            label: Text(Api.i.baseUrl, overflow: TextOverflow.ellipsis),
          ),
        ],
      ]),
    );
  }
}

enum ShellPage {
  home,
  projects,
  shared,
  notifications,
  announcements,
  manage,
  videos,
  content,
  review,
  logs,
  downloads,
  settings,
}

class _NavEntry {
  final ShellPage page;
  final IconData icon;
  final String label;
  final bool pinned;
  const _NavEntry(this.page, this.icon, this.label, {this.pinned = false});
}

class Shell extends StatefulWidget {
  final bool openSettings;
  const Shell({super.key, this.openSettings = false});
  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> {
  ShellPage _page = ShellPage.home;
  final _navListenable = Listenable.merge([
    Api.i.pages,
    Api.i.videosEnabled,
    streamerModeCtl,
  ]);
  Project? _open;
  int _openTab = 0;
  User? _openUser;
  int _pending = 0;
  int _unread = 0;
  String _projectsFolder = '';

  @override
  void initState() {
    super.initState();
    _navListenable.addListener(_syncPages);
    if (widget.openSettings) {
      _page = ShellPage.settings;
    } else if (!_shown(ShellPage.home)) {
      _page = ShellPage.projects;
    }
    refreshShared();
    refreshNotifs();
  }

  @override
  void dispose() {
    _navListenable.removeListener(_syncPages);
    super.dispose();
  }

  Future<void> refreshShared() async {
    final v = await Api.i.shares().catchError((_) => <Share>[]);
    final n = v.where((s) => s.status == 'pending').length;
    if (mounted && n != _pending) setState(() => _pending = n);
  }

  Future<void> refreshNotifs() async {
    final n = await Api.i.notificationsUnread().catchError((_) => _unread);
    if (mounted && n != _unread) setState(() => _unread = n);
  }

  bool get _showManage => Api.i.caps.manage || Api.i.caps.audit || isDesktop;

  void go(ShellPage page) {
    if (!_shown(page)) return;
    setState(() {
      if (page != ShellPage.projects) _projectsFolder = '';
      _page = page;
      _open = null;
      _openUser = null;
    });
  }

  void openProject(Project p, {int tab = 0}) => setState(() {
        _open = p;
        _openTab = tab;
      });

  void closeProject() => setState(() => _open = null);

  void openUser(User u) => setState(() => _openUser = u);

  void closeUser() => setState(() => _openUser = null);

  bool _shown(ShellPage page) {
    final flags = Api.i.pages.value;
    final videos = flags.videos && Api.i.videosEnabled.value;
    return switch (page) {
      ShellPage.home => flags.home,
      ShellPage.projects => true,
      ShellPage.shared => flags.shared,
      ShellPage.notifications => true,
      ShellPage.announcements => flags.announcements,
      ShellPage.manage => flags.manage && _showManage,
      ShellPage.videos => videos,
      ShellPage.content => true,
      ShellPage.review => flags.review && (Api.i.user?.isStaff ?? false),
      ShellPage.logs =>
        flags.logs && Api.i.user?.role == 'owner' && !Privacy.enabled,
      ShellPage.downloads => flags.downloads && !isNativeApp,
      ShellPage.settings => true,
    };
  }

  Widget _pageBody(ShellPage page) => switch (page) {
        ShellPage.home => HomePage(),
        ShellPage.projects => ProjectsPage(
            initialFolder: _projectsFolder,
            onFolder: (id) => _projectsFolder = id,
          ),
        ShellPage.shared => SharedPage(),
        ShellPage.notifications => NotificationsPage(),
        ShellPage.announcements => AnnouncementsPage(),
        ShellPage.manage => ManagePage(),
        ShellPage.videos => VideosPage(),
        ShellPage.content => ContentPage(),
        ShellPage.review => ReviewPage(),
        ShellPage.logs => ServerLogsPage(),
        ShellPage.downloads => DownloadsPage(),
        ShellPage.settings => SettingsPage(),
      };

  List<_NavEntry> _entries(AppLocalizations l10n) => [
        if (_shown(ShellPage.home))
          _NavEntry(ShellPage.home, Icons.home_outlined, l10n.navHome),
        _NavEntry(ShellPage.projects, Icons.movie_outlined, l10n.navProjects),
        if (_shown(ShellPage.shared))
          _NavEntry(
              ShellPage.shared, Icons.folder_shared_outlined, l10n.navShared),
        _NavEntry(
          ShellPage.notifications,
          Icons.notifications_outlined,
          l10n.navNotifications,
        ),
        if (_shown(ShellPage.announcements))
          _NavEntry(
            ShellPage.announcements,
            Icons.campaign_outlined,
            l10n.navAnnouncements,
          ),
        if (_shown(ShellPage.manage))
          _NavEntry(
            ShellPage.manage,
            Icons.manage_accounts_outlined,
            l10n.navManage,
          ),
        if (_shown(ShellPage.videos))
          _NavEntry(
              ShellPage.videos, Icons.smart_display_outlined, l10n.navVideos),
        if (_shown(ShellPage.content))
          _NavEntry(
              ShellPage.content, Icons.video_library_outlined, l10n.navContent),
        if (_shown(ShellPage.review))
          _NavEntry(
              ShellPage.review, Icons.fact_check_outlined, l10n.navForReview),
        if (_shown(ShellPage.logs))
          _NavEntry(ShellPage.logs, Icons.article_outlined, l10n.navLogs),
        if (_shown(ShellPage.downloads))
          _NavEntry(
            ShellPage.downloads,
            Icons.download_outlined,
            l10n.navDownloads,
            pinned: true,
          ),
        _NavEntry(
          ShellPage.settings,
          Icons.settings_outlined,
          l10n.navSettings,
          pinned: true,
        ),
      ];

  Widget _body() {
    Widget page() {
      if (_open != null) {
        return ProjectPage(
          project: _open!,
          onBack: closeProject,
          initialTab: _openTab,
        );
      }
      if (_openUser != null) {
        return UserProjectsPage(user: _openUser!, onBack: closeUser);
      }
      return _pageBody(_page);
    }

    return ValueListenableBuilder<bool>(
      valueListenable: streamerModeCtl,
      builder: (context, _, __) => Column(
        children: [
          Expanded(child: page()),
          opsBar(context, Api.i.ops),
        ],
      ),
    );
  }

  Widget _navItem(_NavEntry entry, {VoidCallback? onTap}) {
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.brightness == Brightness.light;
    final selected = entry.page == _page;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected
            ? (light ? scheme.primary : scheme.secondaryContainer)
            : Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          selected: selected,
          selectedColor: light ? scheme.onPrimary : scheme.onSecondaryContainer,
          leading: Icon(entry.icon, size: 20),
          title: Row(
            children: [
              Flexible(
                child: Text(entry.label, overflow: TextOverflow.ellipsis),
              ),
              if (entry.icon == Icons.folder_shared_outlined &&
                  _pending > 0) ...[
                const SizedBox(width: 6),
                Badge(label: Text('$_pending')),
              ],
              if (entry.icon == Icons.notifications_outlined &&
                  _unread > 0) ...[
                const SizedBox(width: 6),
                Badge(label: Text('$_unread')),
              ],
            ],
          ),
          shape: const StadiumBorder(),
          onTap: () {
            go(entry.page);
            onTap?.call();
          },
        ),
      ),
    );
  }

  Widget _navColumn(AppLocalizations l10n, {VoidCallback? onTap}) {
    final u = Api.i.user;
    if (u == null) return const SizedBox.shrink();
    final entries = _entries(l10n);
    final scroll = [
      for (final e in entries)
        if (!e.pinned) e,
    ];
    final pinned = [
      for (final e in entries)
        if (e.pinned) e,
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Row(
            children: [
              Image.asset('assets/icon.png', width: 36, height: 36),
              const SizedBox(width: 12),
              Text(
                l10n.appTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [for (final e in scroll) _navItem(e, onTap: onTap)],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Column(
            children: [
              RenderQueueButton(onNavigate: onTap),
              for (final e in pinned) _navItem(e, onTap: onTap),
            ],
          ),
        ),
        const Divider(height: 1),
        ValueListenableBuilder<bool>(
          valueListenable: streamerModeCtl,
          builder: (context, _, __) {
            final shownUser = Privacy.userLabel(l10n, u);
            final initials = shownUser
                .trim()
                .split(RegExp(r'\s+'))
                .map((w) => w[0])
                .take(2)
                .join()
                .toUpperCase();
            return ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              leading: ValueListenableBuilder(
                valueListenable:
                    context.findAncestorStateOfType<WfmAppState>()!.userCtl,
                builder: (c, v, w) {
                  final me = Api.i.user;
                  return CircleAvatar(
                    radius: 16,
                    backgroundImage:
                        me != null && me.hasAvatar && !Privacy.enabled
                            ? NetworkImage(
                                Api.i.avatarUrl(me.id, me.avatar),
                                headers: Api.i.imageHeaders,
                              )
                            : null,
                    onBackgroundImageError:
                        me != null && me.hasAvatar && !Privacy.enabled
                            ? (_, __) {}
                            : null,
                    child: me != null && me.hasAvatar && !Privacy.enabled
                        ? null
                        : Text(initials, style: const TextStyle(fontSize: 12)),
                  );
                },
              ),
              title: Text(
                shownUser,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(u.role, style: const TextStyle(fontSize: 11)),
              trailing: IconButton(
                icon: const Icon(Icons.logout, size: 18),
                tooltip: l10n.logout,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                onPressed: () async {
                  Prefs.i.dropPending();
                  await Api.i.logout();
                  if (mounted) {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const Gate()),
                    );
                  }
                },
              ),
            );
          },
        ),
      ],
    );
  }

  void _syncPages() {
    setState(() {
      if (!_shown(_page)) _page = ShellPage.projects;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (!_shown(_page)) _page = ShellPage.projects;
    final label = _entries(l10n).firstWhere((e) => e.page == _page).label;
    return LayoutBuilder(
      builder: (context, box) {
        final narrow = box.maxWidth < 720;
        return Scaffold(
          appBar: narrow && _open == null && _openUser == null
              ? AppBar(title: Text(label))
              : null,
          drawer: narrow
              ? Drawer(
                  child: SafeArea(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: streamerModeCtl,
                      builder: (context, _, __) => _navColumn(
                        l10n,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                )
              : null,
          body: Row(
            children: [
              if (!narrow) ...[
                SizedBox(
                  width: 252,
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    child: SafeArea(
                      child: ValueListenableBuilder<bool>(
                        valueListenable: streamerModeCtl,
                        builder: (context, _, __) => _navColumn(l10n),
                      ),
                    ),
                  ),
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(key: const Key('shell-body'), child: _body()),
            ],
          ),
        );
      },
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<MyAssignment>? _assignments;
  List<Project>? _projects;
  List<AppNotification>? _notifs;

  @override
  void initState() {
    super.initState();
    Api.i.myAssignments().then((v) {
      if (mounted) setState(() => _assignments = v);
    }).catchError((_) {
      if (mounted) setState(() => _assignments = const []);
    });
    Api.i.projects().then((v) {
      if (mounted) setState(() => _projects = v);
    }).catchError((_) {
      if (mounted) setState(() => _projects = const []);
    });
    Api.i.notifications(limit: 5).then((v) {
      if (mounted) setState(() => _notifs = v.$1);
    }).catchError((_) {
      if (mounted) setState(() => _notifs = const []);
    });
  }

  void _openCopy(MyAssignment a) {
    final p = Project.fromJson({
      'id': a.copy.projectId,
      'name': a.projectName,
      'displayName': a.projectName,
      'status': a.status,
    });
    final shell = context.findAncestorStateOfType<ShellState>();
    if (shell != null) {
      shell.openProject(p);
    } else {
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => ProjectPage(project: p)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final u = Api.i.user;
    if (u == null) return const SizedBox.shrink();
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final mine = List.of(_assignments ?? [])
      ..sort((a, b) {
        final dueA = a.assignment.dueAt, dueB = b.assignment.dueAt;
        final lateA = dueA > 0 && dueA < now, lateB = dueB > 0 && dueB < now;
        if (lateA != lateB) return lateA ? -1 : 1;
        if (dueA != dueB) {
          if (dueA == 0) return 1;
          if (dueB == 0) return -1;
          return dueA.compareTo(dueB);
        }
        return b.assignment.createdAt.compareTo(a.assignment.createdAt);
      });
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              l10n.greeting(Privacy.userLabel(l10n, u)),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            if (mine.isNotEmpty) ...[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.assignedToYou,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  for (final a in mine) _assignmentTile(context, a, now),
                  const SizedBox(height: 16),
                ],
              ),
            ],
            if ((_projects ?? []).isNotEmpty) ...[
              Text(
                l10n.recentProjects,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final p in _projects!.take(4))
                Card(
                  clipBehavior: Clip.antiAlias,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.movie_outlined),
                    title: Text(Privacy.projectLabel(l10n, p)),
                    subtitle: Text(
                      l10n.editedAgo(fmtAgo(l10n, p.lastActivity)),
                    ),
                    onTap: () {
                      final shell =
                          context.findAncestorStateOfType<ShellState>();
                      if (shell != null) {
                        shell.openProject(p);
                      } else {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ProjectPage(project: p),
                          ),
                        );
                      }
                    },
                  ),
                ),
              const SizedBox(height: 16),
            ],
            if ((_notifs ?? []).isNotEmpty) ...[
              Text(
                l10n.latestActivity,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final n in _notifs!.take(5))
                Card(
                  clipBehavior: Clip.antiAlias,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    dense: true,
                    leading: Icon(notifIcon(n.kind)),
                    title: Text(notifText(l10n, n)),
                    subtitle: Text(fmtAgo(l10n, n.createdAt)),
                    onTap: () =>
                        context.findAncestorStateOfType<ShellState>()?.go(
                              ShellPage.notifications,
                            ),
                  ),
                ),
              const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    );
  }

  Widget _assignmentTile(BuildContext context, MyAssignment a, int now) {
    final l10n = context.l10n;
    final due = a.assignment.dueAt;
    final overdue = due > 0 && due < now;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          a.assignment.locked ? Icons.lock_outline : Icons.assignment_outlined,
        ),
        title: Text(Privacy.project(l10n, a.copy.projectId, a.projectName)),
        subtitle: Text.rich(
          TextSpan(
            children: [
              if (a.teacherName.isNotEmpty)
                TextSpan(
                  text: Privacy.user(
                    l10n,
                    a.assignment.teacherId,
                    a.teacherName,
                  ),
                ),
              if (a.teacherName.isNotEmpty && due > 0)
                const TextSpan(text: ' · '),
              if (due > 0)
                TextSpan(
                  text: overdue
                      ? l10n.overdue
                      : '${l10n.dueDate}: ${fmtIn(l10n, due)}',
                  style: overdue
                      ? TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontWeight: FontWeight.w600,
                        )
                      : null,
                ),
            ],
          ),
        ),
        trailing: a.status == 'draft'
            ? tagChip(
                context,
                a.copy.submissions > 0 ? l10n.inProgress : l10n.notStarted,
                tone: a.copy.submissions > 0 ? ChipTone.wait : ChipTone.neutral,
              )
            : tagChip(
                context,
                a.status == 'reviewed'
                    ? l10n.statusReviewed
                    : l10n.statusSubmitted,
                tone: a.status == 'reviewed' ? ChipTone.good : ChipTone.wait,
              ),
        onTap: a.assignment.locked ? null : () => _openCopy(a),
      ),
    );
  }
}
