import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'downloads.dart';
import 'logs.dart';
import 'main.dart';
import 'platform.dart';
import 'prefs.dart';
import 'privacy.dart';
import 'progress.dart';
import 'sessions.dart';
import 'shortcuts.dart';
import 'util.dart';
import 'version_check.dart';
import 'youtube.dart';

final langNames = <Locale?, String>{
  null: '',
  Locale('en'): 'English',
  Locale('en', 'GB'): 'Traditional English',
  Locale('zh'): '简体中文',
  Locale('ru'): 'Русский',
  Locale('ga'): 'Gaeilge',
};

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  ServerSettings? _server;
  final _proxiesCtl = TextEditingController();
  final _gateValueCtl = TextEditingController();
  final _gateQuotaCtl = TextEditingController();
  String _gateMode = 'off';
  bool _savingProxies = false;
  UpdateResult _update = UpdateResult.idle;
  AppUpdate? _latest;
  String _version = '';
  bool _editorsExternal = false;
  List<AutoShare>? _autoShares;
  int _chunkMenuKey = 0;

  @override
  void initState() {
    super.initState();
    if (Api.i.user?.isOwner ?? false) {
      Api.i.serverSettings().then((v) {
        if (mounted) {
          setState(() {
            _server = v;
            _proxiesCtl.text = v.trustedProxies;
            _gateMode = v.storageGateMode;
            _gateValueCtl.text =
                v.storageGateValue == 0 ? '' : '${v.storageGateValue}';
            _gateQuotaCtl.text =
                v.storageQuotaGb == 0 ? '' : '${v.storageQuotaGb}';
          });
        }
      }).catchError((_) {});
    }
    Api.i.serverVersion().then((v) {
      if (mounted) setState(() => _version = v);
    }).catchError((_) {});
    if (isDesktop) {
      setState(
        () => _editorsExternal = Prefs.i.getBool('editorsExternal') ?? false,
      );
    }
    if (isIos) {
      unawaited(detectIosDeviceType().then((_) {
        if (mounted) setState(() {});
      }));
    }
    if (Api.i.caps.creatable.isNotEmpty) _loadAutoShares();
  }

  void _loadAutoShares() {
    Api.i.autoShares().then((v) {
      if (mounted) setState(() => _autoShares = v);
    }).catchError((_) {});
  }

  Future<void> _addAutoShare() async {
    final r = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _AutoShareDialog(),
    );
    if (r == null || !mounted) return;
    try {
      await Api.i.autoShareAdd(r.$1, r.$2);
      _loadAutoShares();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _removeAutoShare(AutoShare a) async {
    try {
      await Api.i.autoShareDelete(a.id);
      if (mounted) {
        setState(() => _autoShares!.removeWhere((x) => x.id == a.id));
      }
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  @override
  void dispose() {
    _proxiesCtl.dispose();
    _gateValueCtl.dispose();
    _gateQuotaCtl.dispose();
    super.dispose();
  }

  Future<void> _saveProxies() async {
    setState(() => _savingProxies = true);
    try {
      await Api.i.saveSettings(_proxiesCtl.text);
      if (mounted) snack(context, context.l10n.settingsSaved, good: true);
    } catch (e) {
      if (mounted) snack(context, e);
    } finally {
      if (mounted) setState(() => _savingProxies = false);
    }
  }

  Future<void> _saveGate() async {
    final value = double.tryParse(_gateValueCtl.text.trim()) ?? 0;
    final quota = double.tryParse(_gateQuotaCtl.text.trim()) ?? 0;
    try {
      await Api.i.saveStorageGate(
        mode: _gateMode,
        value: value,
        quotaGb: quota,
      );
      if (mounted) snack(context, context.l10n.settingsSaved, good: true);
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _saveServerLogs(bool v) async {
    try {
      await Api.i.saveServerLogs(v);
      if (mounted) setState(() => _server!.serverLogs = v);
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _saveVideosEnabled(bool v) async {
    try {
      await Api.i.saveVideosEnabled(v);
      if (mounted) {
        setState(() {
          _server!.videosEnabled = v;
          _server!.pages = _server!.pages.set('videos', v);
        });
      }
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _savePage(String page, bool v) async {
    try {
      await Api.i.savePageEnabled(page, v);
      if (mounted) setState(() => _server!.pages = _server!.pages.set(page, v));
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Widget _pageSwitch(
    String title,
    String hint,
    IconData icon,
    String page,
    bool value,
  ) =>
      SwitchListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        secondary: Icon(icon, size: 18),
        title: Text(title),
        subtitle: Text(hint),
        value: value,
        onChanged: (v) => _savePage(page, v),
      );

  Future<void> _saveEnforceHttps(bool v) async {
    try {
      await Api.i.saveEnforceHttps(v);
      if (mounted) setState(() => _server!.enforceHttps = v);
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _saveAllowOutdated({
    bool? web,
    bool? desktop,
    bool? mobile,
  }) async {
    try {
      await Api.i.saveAllowOutdatedClients(
        web: web,
        desktop: desktop,
        mobile: mobile,
      );
      if (mounted) {
        setState(() {
          if (web != null) _server!.allowOutdatedWebClients = web;
          if (desktop != null) _server!.allowOutdatedDesktopClients = desktop;
          if (mobile != null) _server!.allowOutdatedMobileClients = mobile;
        });
      }
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _checkUpdates() async {
    if (_update == UpdateResult.checking) return;
    setState(() => _update = UpdateResult.checking);
    try {
      final checker =
          UpdateChecker.factoryForTesting?.call() ?? UpdateChecker(Api.i);
      final u = await checker.check();
      if (mounted) {
        setState(() {
          _latest = u;
          _update = u == null ? UpdateResult.upToDate : UpdateResult.available;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _update = UpdateResult.failed);
    }
  }

  void _setChunkSize(int mb) {
    Api.i.chunkSize = mb * 1048576;
    Prefs.i.set('chunkMb', mb);
    FocusManager.instance.primaryFocus?.unfocus();
  }

  Future<void> _customChunkSize() async {
    final m = await showDialog<int>(
      context: context,
      builder: (_) => const _ChunkSizeDialog(),
    );
    if (!mounted) return;
    if (m != null) _setChunkSize(m);
    setState(() => _chunkMenuKey++);
  }

  Future<void> _refreshUser() async {
    await Api.i.me();
    if (!mounted) return;
    context.findAncestorStateOfType<WfmAppState>()?.userCtl.value++;
    setState(() {});
  }

  Future<void> _changeAvatar() async {
    try {
      final files = await pickFiles(
        exts: const ['png', 'jpg', 'jpeg', 'gif', 'webp'],
      );
      if (files.isEmpty || !mounted) return;
      await uploadAvatarPicked(Api.i, files.first);
      await _refreshUser();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _clearAvatar() async {
    try {
      await Api.i.clearAvatar();
      await _refreshUser();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _changePassword() async {
    final r = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _PasswordDialog(),
    );
    if (r == null || !mounted) return;
    try {
      await Api.i.changePassword(r.$1, r.$2);
      if (mounted) snack(context, context.l10n.passwordChanged, good: true);
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final u = Api.i.user;
    if (u == null) return const SizedBox.shrink();
    final app = context.findAncestorStateOfType<WfmAppState>()!;
    final tight = MediaQuery.sizeOf(context).width < 720;
    final cur = Api.i.chunkSize ~/ 1048576;
    final sizes = {
      ...const [8, 16, 32, 64, 80, 100, 128, 256, 512],
      cur,
    }.toList()
      ..sort();
    Widget section(String title, [String? hint]) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child:
                      Text(hint, style: Theme.of(context).textTheme.bodySmall),
                ),
            ],
          ),
        );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!tight) ...[
              Text(
                l10n.settings,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
            ],
            section(l10n.account),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: PopupMenuButton<String>(
                tooltip: l10n.photoOptions,
                padding: EdgeInsets.zero,
                onSelected: (v) =>
                    v == 'remove' ? _clearAvatar() : _changeAvatar(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'change', child: Text(l10n.changePhoto)),
                  if (u.hasAvatar)
                    PopupMenuItem(
                      value: 'remove',
                      child: Text(l10n.removePhoto),
                    ),
                ],
                child: CircleAvatar(
                  radius: 20,
                  backgroundImage: u.hasAvatar && !Privacy.enabled
                      ? NetworkImage(
                          Api.i.avatarUrl(u.id, u.avatar),
                          headers: Api.i.imageHeaders,
                        )
                      : null,
                  onBackgroundImageError:
                      u.hasAvatar && !Privacy.enabled ? (_, __) {} : null,
                  child: u.hasAvatar && !Privacy.enabled
                      ? null
                      : const Icon(Icons.person_outline),
                ),
              ),
              title: Text(Privacy.userLabel(l10n, u)),
              subtitle: Text(
                '@${Privacy.user(l10n, u.id, u.username)}${u.studentId.isNotEmpty ? '  ·  ${Privacy.text(l10n, u.studentId)}' : ''}  ·  ${roleLabel(l10n, u.role)}',
              ),
              trailing: tight
                  ? null
                  : TextButton.icon(
                      onPressed: _changePassword,
                      icon: const Icon(Icons.key, size: 16),
                      label: Text(l10n.changePassword),
                    ),
            ),
            if (tight)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _changePassword,
                  icon: const Icon(Icons.key, size: 16),
                  label: Text(l10n.changePassword),
                ),
              ),
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.devices_outlined, size: 18),
              title: Text(l10n.sessions),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SessionsPage())),
            ),
            if (!isNativeApp && Api.i.pages.value.downloads)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.download_outlined, size: 18),
                title: Text(l10n.navDownloads),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const DownloadsPage()),
                ),
              ),
            section(l10n.accounts),
            const YouTubeSettingsTile(),
            section(l10n.preferencesSection),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.privacy_tip_outlined, size: 18),
              title: Text(l10n.streamerMode),
              subtitle: Text(l10n.streamerModeHint),
              value: Privacy.enabled,
              onChanged: app.setStreamerMode,
            ),
            AnimatedBuilder(
              animation: Listenable.merge([app.themeCtl, app.localeCtl]),
              builder: (context, _) {
                const field = InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 16,
                  ),
                );
                Widget labeled(String label, Widget child) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label,
                            style: Theme.of(context).textTheme.labelMedium),
                        const SizedBox(height: 6),
                        child,
                      ],
                    );
                final language = DropdownButtonFormField<Locale?>(
                  isExpanded: true,
                  initialValue: app.appLocale,
                  decoration: field,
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
                );
                final Widget theme = tight
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: themeMenu(app, l10n),
                      )
                    : DropdownButtonFormField<AppTheme>(
                        isExpanded: true,
                        initialValue: app.appTheme,
                        decoration: field,
                        items: [
                          for (final (t, label) in [
                            (AppTheme.system, l10n.themeSystem),
                            (AppTheme.light, l10n.themeLight),
                            (AppTheme.dark, l10n.themeDark),
                            (AppTheme.oled, l10n.themeOled),
                          ])
                            DropdownMenuItem(value: t, child: Text(label)),
                        ],
                        onChanged: (v) {
                          if (v != null) app.setTheme(v);
                          FocusManager.instance.primaryFocus?.unfocus();
                        },
                      );
                final chunk = DropdownButtonFormField<int>(
                  key: ValueKey(_chunkMenuKey),
                  isExpanded: true,
                  initialValue: cur,
                  decoration: field,
                  items: [
                    for (final m in sizes)
                      DropdownMenuItem(value: m, child: Text('$m MB')),
                    if (u.isOwner)
                      DropdownMenuItem(
                        value: -1,
                        child: Text(l10n.chunkSizeCustom),
                      ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    if (v < 0) {
                      _customChunkSize();
                      return;
                    }
                    _setChunkSize(v);
                  },
                );
                if (tight) {
                  return Column(
                    children: [
                      labeled(l10n.language, language),
                      const SizedBox(height: 16),
                      labeled(l10n.theme, theme),
                      const SizedBox(height: 16),
                      labeled(l10n.chunkSize, chunk),
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: labeled(l10n.language, language)),
                    const SizedBox(width: 16),
                    Expanded(child: labeled(l10n.theme, theme)),
                    const SizedBox(width: 16),
                    Expanded(child: labeled(l10n.chunkSize, chunk)),
                  ],
                );
              },
            ),
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.checklist_outlined, size: 18),
              title: Text(l10n.progressTemplate),
              subtitle: Text(l10n.progressTemplateHint),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ProgressTemplatePage()),
              ),
            ),
            if (isDesktop) ...[
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(
                  Icons.cleaning_services_outlined,
                  size: 18,
                ),
                title: Text(l10n.localAutoClear),
                subtitle: Text(l10n.localAutoClearHint),
                value: Prefs.i.getBool('localAutoClear') ?? false,
                onChanged: (v) => setState(() {
                  Prefs.i.set('localAutoClear', v);
                  if (v) unawaited(autoClearLocalStorage(Api.i));
                }),
              ),
              if (Prefs.i.getBool('localAutoClear') ?? false)
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: Prefs.i.getInt('localAutoClearDays') ?? 30,
                  decoration: dec(l10n.localAutoClearAge),
                  items: [
                    for (final d in [7, 30, 90])
                      DropdownMenuItem(
                        value: d,
                        child: Text(l10n.localAgeDays(d)),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) Prefs.i.set('localAutoClearDays', v);
                  },
                ),
            ],
            if (!isMobile) ...[
              section(l10n.editors),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.keyboard_outlined, size: 18),
                title: Text(l10n.filmcraftShortcuts),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ShortcutsPage()),
                ),
              ),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.keyboard_outlined, size: 18),
                title: Text(l10n.scriptcraftShortcuts),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ShortcutsPage(app: 'scriptcraft'),
                  ),
                ),
              ),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.keyboard_outlined, size: 18),
                title: Text(l10n.deckcraftShortcuts),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ShortcutsPage(app: 'deckcraft'),
                  ),
                ),
              ),
            ],
            if (isDesktop)
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.open_in_browser_outlined, size: 18),
                title: Text(l10n.editorsInBrowser),
                subtitle: Text(l10n.editorsInBrowserHint),
                value: _editorsExternal,
                onChanged: (v) {
                  setState(() => _editorsExternal = v);
                  Prefs.i.set('editorsExternal', v);
                },
              ),
            if (isIos) ...[
              section(l10n.experimentalSection),
              if (isIpad(context))
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.tablet_mac_outlined, size: 18),
                  title: Text(l10n.nativeFilmcraftIpadOS),
                  subtitle: Text(l10n.nativeFilmcraftIpadOSHint),
                  value: Prefs.i.getBool('nativeFilmcraftIpadOS') ?? false,
                  onChanged: (v) => setState(
                    () => Prefs.i.set('nativeFilmcraftIpadOS', v),
                  ),
                )
              else
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.phone_iphone_outlined, size: 18),
                  title: Text(l10n.nativeFilmcraftIOS),
                  subtitle: Text(l10n.nativeFilmcraftIOSHint),
                  value: Prefs.i.getBool('nativeFilmcraftIOS') ?? false,
                  onChanged: (v) => setState(
                    () => Prefs.i.set('nativeFilmcraftIOS', v),
                  ),
                ),
            ],
            if (Api.i.caps.creatable.isNotEmpty) ...[
              section(l10n.autoShares, l10n.autoSharesHint),
              for (final a in _autoShares ?? [])
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_add_outlined, size: 18),
                  title: Text(
                    Privacy.person(
                      l10n,
                      a.inviteeId,
                      a.inviteeUsername,
                      a.inviteeName,
                    ),
                  ),
                  subtitle: Text(
                    '${a.level == 'edit' ? l10n.canEdit : l10n.canView}  ·  ${switch (a.status) {
                      'accepted' => l10n.autoShareAccepted,
                      'declined' => l10n.autoShareDeclined,
                      _ => l10n.autoSharePending,
                    }}',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: l10n.remove,
                    onPressed: () => _removeAutoShare(a),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _addAutoShare,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(l10n.autoShareAdd),
                ),
              ),
            ],
            if (u.isOwner && _server != null) ...[
              section(l10n.serverSection),
              TextField(
                controller: _proxiesCtl,
                decoration: dec(l10n.trustedProxies, l10n.trustedProxiesHint),
                onSubmitted: (_) => _saveProxies(),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.trustedProxiesHelp,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.https_outlined, size: 18),
                title: Text(l10n.enforceHttps),
                subtitle: Text(
                  _server!.enforceHttpsLocked
                      ? l10n.enforceHttpsLocked
                      : l10n.enforceHttpsHint,
                ),
                value: _server!.enforceHttps,
                onChanged:
                    _server!.enforceHttpsLocked ? null : _saveEnforceHttps,
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.article_outlined, size: 18),
                title: Text(l10n.serverLogs),
                subtitle: Text(l10n.serverLogsHint),
                value: _server!.serverLogs,
                onChanged: _saveServerLogs,
              ),
              if (_server!.serverLogs && _server!.pages.logs)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.terminal_outlined, size: 18),
                  title: Text(l10n.navLogs),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ServerLogsPage()),
                  ),
                ),
              section(l10n.pagesSection, l10n.pagesSectionHint),
              _pageSwitch(
                l10n.homeEnabled,
                l10n.homeEnabledHint,
                Icons.home_outlined,
                'home',
                _server!.pages.home,
              ),
              _pageSwitch(
                l10n.sharedEnabled,
                l10n.sharedEnabledHint,
                Icons.folder_shared_outlined,
                'shared',
                _server!.pages.shared,
              ),
              _pageSwitch(
                l10n.announcementsEnabled,
                l10n.announcementsEnabledHint,
                Icons.campaign_outlined,
                'announcements',
                _server!.pages.announcements,
              ),
              _pageSwitch(
                l10n.manageEnabled,
                l10n.manageEnabledHint,
                Icons.manage_accounts_outlined,
                'manage',
                _server!.pages.manage,
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.smart_display_outlined, size: 18),
                title: Text(l10n.videosEnabled),
                subtitle: Text(l10n.videosEnabledHint),
                value: _server!.videosEnabled,
                onChanged: _saveVideosEnabled,
              ),
              _pageSwitch(
                l10n.logsPageEnabled,
                l10n.logsPageEnabledHint,
                Icons.article_outlined,
                'logs',
                _server!.pages.logs,
              ),
              _pageSwitch(
                l10n.downloadsEnabled,
                l10n.downloadsEnabledHint,
                Icons.download_outlined,
                'downloads',
                _server!.pages.downloads,
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.language, size: 18),
                title: Text(l10n.allowOutdatedWebClients),
                subtitle: Text(l10n.allowOutdatedClientsHint),
                value: _server!.allowOutdatedWebClients,
                onChanged: (v) => _saveAllowOutdated(web: v),
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.computer, size: 18),
                title: Text(l10n.allowOutdatedDesktopClients),
                subtitle: Text(l10n.allowOutdatedClientsHint),
                value: _server!.allowOutdatedDesktopClients,
                onChanged: (v) => _saveAllowOutdated(desktop: v),
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.phone_iphone, size: 18),
                title: Text(l10n.allowOutdatedMobileClients),
                subtitle: Text(l10n.allowOutdatedClientsHint),
                value: _server!.allowOutdatedMobileClients,
                onChanged: (v) => _saveAllowOutdated(mobile: v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: '${_server!.backupCount}',
                decoration: dec(l10n.backupLimit),
                items: [
                  for (final n in [1, 3, 5, 6, 10, 15, 20])
                    DropdownMenuItem(value: '$n', child: Text('$n')),
                ],
                onChanged: (value) async {
                  final n = int.tryParse(value ?? '');
                  if (n == null) return;
                  try {
                    await Api.i.saveBackupCount(n);
                  } catch (e) {
                    if (!context.mounted) return;
                    snack(context, e);
                  }
                },
              ),
              section(l10n.proxiesSection, l10n.proxiesHint),
              DropdownButtonFormField<int>(
                initialValue: _server!.proxyJobs,
                decoration: dec(l10n.proxyJobs),
                items: [
                  for (final n in [1, 2, 3, 4, 6, 8])
                    DropdownMenuItem(value: n, child: Text('$n')),
                ],
                onChanged: (value) async {
                  if (value == null) return;
                  try {
                    await Api.i.saveProxyJobs(value);
                  } catch (e) {
                    if (!context.mounted) return;
                    snack(context, e);
                  }
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _server!.proxyPolicy,
                decoration: dec(l10n.proxyPolicy),
                items: [
                  DropdownMenuItem(
                    value: 'user',
                    child: Text(l10n.proxyPolicyUser),
                  ),
                  DropdownMenuItem(
                    value: 'proxy',
                    child: Text(l10n.proxyPolicyForceProxy),
                  ),
                  DropdownMenuItem(
                    value: 'raw',
                    child: Text(l10n.proxyPolicyForceRaw),
                  ),
                ],
                onChanged: (value) async {
                  if (value == null) return;
                  try {
                    await Api.i.saveProxyPolicy(value);
                  } catch (e) {
                    if (!context.mounted) return;
                    snack(context, e);
                  }
                },
              ),
              section(l10n.storageGate, l10n.storageGateHint),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _gateMode,
                      decoration: dec(l10n.storageGateMode),
                      items: [
                        DropdownMenuItem(
                          value: 'off',
                          child: Text(l10n.storageGateOff),
                        ),
                        DropdownMenuItem(
                          value: 'percent',
                          child: Text(l10n.storageGatePercent),
                        ),
                        DropdownMenuItem(
                          value: 'gb',
                          child: Text(l10n.storageGateGb),
                        ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _gateMode = v);
                        _saveGate();
                      },
                    ),
                  ),
                  if (_gateMode != 'off') ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _gateValueCtl,
                        keyboardType: TextInputType.number,
                        decoration: dec(
                          _gateMode == 'percent'
                              ? l10n.storageGateBelowPercent
                              : l10n.storageGateBelowGb,
                        ),
                        onSubmitted: (_) => _saveGate(),
                      ),
                    ),
                  ],
                ],
              ),
              if (_gateMode != 'off') ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _gateQuotaCtl,
                  keyboardType: TextInputType.number,
                  decoration: dec(
                    l10n.storageGateQuota,
                    l10n.storageGateQuotaHint,
                  ),
                  onSubmitted: (_) => _saveGate(),
                ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonal(
                  onPressed: _savingProxies ? null : _saveProxies,
                  child: Text(l10n.save),
                ),
              ),
            ],
            section(l10n.aboutSection),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.system_update_outlined),
              title: Text(l10n.checkUpdates),
              subtitle: _update == UpdateResult.idle && _version.isEmpty
                  ? null
                  : Text(switch (_update) {
                      UpdateResult.idle => l10n.versionLabel(_version),
                      UpdateResult.checking => l10n.checking,
                      UpdateResult.upToDate => l10n.upToDate(_version),
                      UpdateResult.available => l10n.updateAvailable(
                          _latest?.version ?? '',
                        ),
                      UpdateResult.failed => l10n.checkFailed,
                    }),
              trailing: _update == UpdateResult.available && _latest != null
                  ? TextButton(
                      onPressed: () async {
                        try {
                          await openExternal(_latest!.url);
                        } catch (e) {
                          if (context.mounted) snack(context, e);
                        }
                      },
                      child: Text(l10n.viewRelease),
                    )
                  : (_update == UpdateResult.checking
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null),
              onTap: _update == UpdateResult.checking ? null : _checkUpdates,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.balance_outlined),
              title: Text(l10n.licenseAgpl),
              trailing: TextButton(
                onPressed: () async {
                  try {
                    await openExternal('https://gitlab.com/HttpAnimations/wfm');
                  } catch (e) {
                    if (context.mounted) snack(context, e);
                  }
                },
                child: Text(l10n.viewOnGitlab),
              ),
              onTap: () async {
                final text = await rootBundle.loadString('LICENSE');
                if (!context.mounted) return;
                showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(ctx.l10n.license),
                    content: SizedBox(
                      width: 600,
                      child: SingleChildScrollView(child: SelectableText(text)),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text(ctx.l10n.done),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

enum UpdateResult { idle, checking, upToDate, available, failed }

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _cur = TextEditingController(),
      _next = TextEditingController(),
      _confirm = TextEditingController();

  @override
  void dispose() {
    _cur.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.changePassword),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _cur,
              obscureText: true,
              decoration: dec(l10n.currentPassword),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _next,
              obscureText: true,
              decoration: dec(l10n.newPassword),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _confirm,
              obscureText: true,
              decoration: dec(l10n.confirmNewPassword).copyWith(
                errorText: _confirm.text == _next.text || _confirm.text.isEmpty
                    ? null
                    : l10n.passwordsMismatch,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _cur.text.isNotEmpty &&
                  validPassword(_next.text) &&
                  _confirm.text == _next.text
              ? () => Navigator.pop(context, (_cur.text, _next.text))
              : null,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

class _AutoShareDialog extends StatefulWidget {
  const _AutoShareDialog();
  @override
  State<_AutoShareDialog> createState() => _AutoShareDialogState();
}

class _AutoShareDialogState extends State<_AutoShareDialog> {
  final _name = TextEditingController();
  String _level = 'view';
  List<User> _targets = const [];
  Map<String, String> _classNames = {};

  @override
  void initState() {
    super.initState();
    Api.i.shareTargets().then((v) {
      if (mounted) setState(() => _targets = v);
    }).catchError((_) {});
    Api.i.classes().then((v) {
      if (mounted) {
        setState(
          () => _classNames = {
            for (final c in v)
              c.id: c.unmanaged
                  ? context.l10n.unmanagedClass
                  : Privacy.classLabel(context.l10n, c),
          },
        );
      }
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String targetLabel(User u) => [
          Privacy.personDetail(l10n, u.id, u.username, u.name),
          if (_classNames[u.classId] != null) _classNames[u.classId]!,
        ].join(' · ');

    String submittedUsername() {
      final typed = _name.text.trim();
      for (final u in _targets) {
        if (Privacy.user(l10n, u.id, u.username) == typed) return u.username;
      }
      return typed;
    }

    void submit() {
      final username = submittedUsername();
      if (username.isNotEmpty) {
        Navigator.pop(context, (username, _level));
      }
    }

    return AlertDialog(
      title: Text(l10n.autoShareAdd),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownMenu<User>(
              controller: _name,
              label: Text(l10n.username),
              enableFilter: true,
              requestFocusOnTap: true,
              menuHeight: 320,
              expandedInsets: EdgeInsets.zero,
              dropdownMenuEntries: [
                for (final u in _targets)
                  DropdownMenuEntry(
                    value: u,
                    label: Privacy.user(l10n, u.id, u.username),
                    labelWidget: Text(targetLabel(u)),
                  ),
              ],
              filterCallback: (entries, filter) {
                final q = filter.trim().toLowerCase();
                if (q.isEmpty) return entries;
                return [
                  for (final e in entries)
                    if (targetLabel(e.value).toLowerCase().contains(q)) e,
                ];
              },
              searchCallback: (entries, query) {
                final q = query.trim().toLowerCase();
                if (q.isEmpty) return null;
                final i = entries.indexWhere(
                  (e) => targetLabel(e.value).toLowerCase().contains(q),
                );
                return i < 0 ? null : i;
              },
              onSelected: (u) {
                if (u == null) submit();
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _level,
              decoration: dec(l10n.share),
              items: [
                DropdownMenuItem(value: 'view', child: Text(l10n.canView)),
                DropdownMenuItem(value: 'edit', child: Text(l10n.canEdit)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _level = v);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _name,
          builder: (context, value, _) => FilledButton(
            onPressed: value.text.trim().isNotEmpty ? submit : null,
            child: Text(l10n.send),
          ),
        ),
      ],
    );
  }
}

class _ChunkSizeDialog extends StatefulWidget {
  const _ChunkSizeDialog();
  @override
  State<_ChunkSizeDialog> createState() => _ChunkSizeDialogState();
}

class _ChunkSizeDialogState extends State<_ChunkSizeDialog> {
  final _mb = TextEditingController();

  @override
  void dispose() {
    _mb.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final v = int.tryParse(_mb.text.trim());
    void submit() {
      final m = int.tryParse(_mb.text.trim());
      if (m != null && m >= 1 && m <= 4096) Navigator.pop(context, m);
    }

    return AlertDialog(
      title: Text(l10n.chunkSize),
      content: SizedBox(
        width: 320,
        child: TextField(
          controller: _mb,
          keyboardType: TextInputType.number,
          decoration: dec(l10n.chunkSizeMb),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: v != null && v >= 1 && v <= 4096 ? submit : null,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
