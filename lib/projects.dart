import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'comments.dart';
import 'l10n/app_localizations.dart';
import 'main.dart';
import 'media_preview.dart';
import 'platform.dart';
import 'privacy.dart';
import 'progress.dart';
import 'render_formats.dart';
import 'theme.dart';
import 'prefs.dart';
import 'uploads.dart';
import 'youtube.dart';
import 'util.dart';

String? _theme(BuildContext c) {
  final t = c.findAncestorStateOfType<WfmAppState>()?.appTheme;
  if (t == AppTheme.system) {
    return MediaQuery.platformBrightnessOf(c) == Brightness.dark
        ? 'dark'
        : 'light';
  }
  return t?.name;
}

/// Web builds open FilmCraft in a browser tab; warn once that it can be
/// slower than the desktop app before sending the user there.
Future<void> _openCraft(
  BuildContext context,
  String url, {
  String? projectName,
}) async {
  if (isMobile &&
      (!url.contains('/filmcraft/') || !nativeFilmcraftEnabled(context))) {
    return;
  }
  if (url.contains('/filmcraft/') && !url.contains('render=')) {
    final pid = Uri.parse(url).queryParameters['project'] ?? '';
    if (pid.isNotEmpty) {
      try {
        final active = (await Api.i.renders(pid)).where((j) => j.active);
        if (active.isNotEmpty) {
          if (!context.mounted) return;
          final job = active.first;
          final cancel = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(ctx.l10n.exportConflictTitle),
              content: Text(ctx.l10n.exportConflictBody(job.outputName)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(ctx.l10n.close),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(ctx.l10n.cancelExportOpen),
                ),
              ],
            ),
          );
          if (cancel != true) return;
          await Api.i.cancelRender(job.id);
        }
      } catch (e) {
        if (context.mounted) snack(context, e);
        return;
      }
    }
  }
  if (!isNativeApp && url.contains('/filmcraft/')) {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool('filmcraftWebNotice') ?? false)) {
      await prefs.setBool('filmcraftWebNotice', true);
      if (!context.mounted) return;
      final open = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.l10n.webEditorNoticeTitle),
          content: Text(ctx.l10n.webEditorNoticeBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.l10n.webEditorNoticeOpen),
            ),
          ],
        ),
      );
      if (open != true) return;
    }
  }
  if (!context.mounted) return;
  await openEditor(context, Api.i, url, projectName: projectName);
}

class ProjectsPage extends StatefulWidget {
  const ProjectsPage({super.key, this.initialFolder = '', this.onFolder});
  final String initialFolder;
  final void Function(String folderId)? onFolder;
  @override
  State<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends State<ProjectsPage> {
  List<Project>? _items;
  List<Folder> _folders = [];
  String _err = '';
  String _folderId = '';
  int _view = 0;
  int _sort = 0;
  bool _needsReview = false;
  final _query = TextEditingController();

  void _setFolder(String id) {
    setState(() => _folderId = id);
    widget.onFolder?.call(id);
  }

  @override
  void initState() {
    super.initState();
    _folderId = widget.initialFolder;
    _load();
    final v = Prefs.i.getInt('projectsView');
    final s = Prefs.i.getInt('projectsSort');
    if (mounted) {
      setState(() {
        if (v != null) _view = v;
        if (s != null) _sort = s;
      });
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _setView(int v) {
    setState(() => _view = v);
    Prefs.i.set('projectsView', v);
  }

  void _setSort(int v) {
    setState(() => _sort = v);
    Prefs.i.set('projectsSort', v);
  }

  Future<void> _load() async {
    try {
      final res = await Future.wait([Api.i.projects(), Api.i.folders()]);
      setState(() {
        _items = res[0] as List<Project>;
        _folders = res[1] as List<Folder>;
        if (_folderId.isNotEmpty && !_folders.any((f) => f.id == _folderId)) {
          _folderId = '';
          widget.onFolder?.call('');
        }
      });
    } catch (e) {
      setState(() => _err = '$e');
    }
  }

  Future<void> _create() async {
    final name = await promptText(
      context,
      context.l10n.newProject,
      context.l10n.projectName,
    );
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await Api.i.createProject(name, folderId: _folderId);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _newFolder() async {
    final name = await promptText(
      context,
      context.l10n.newFolder,
      context.l10n.folderName,
    );
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await Api.i.createFolder(name, parentId: _folderId);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _renameFolder(Folder f) async {
    final name = await promptText(
      context,
      context.l10n.renameFolder,
      context.l10n.folderName,
      f.name,
    );
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await Api.i.renameFolder(f.id, name);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _deleteFolder(Folder f) async {
    if (!await confirm(
      context,
      context.l10n.delete,
      context.l10n.deleteFolderBody(f.name),
    )) {
      return;
    }
    try {
      await Api.i.deleteFolder(f.id);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  List<(Folder, int)> _folderTree() {
    final out = <(Folder, int)>[];
    void walk(String parent, int depth) {
      for (final f in _folders.where((f) => f.parentId == parent)) {
        out.add((f, depth));
        walk(f.id, depth + 1);
      }
    }

    walk('', 0);
    return out;
  }

  Future<String?> _pickFolder(String title, {Folder? moving}) {
    final blocked = <String>{};
    if (moving != null) {
      blocked.add(moving.id);
      void block(String parent) {
        for (final f in _folders.where((f) => f.parentId == parent)) {
          blocked.add(f.id);
          block(f.id);
        }
      }

      block(moving.id);
    }
    return showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, ''),
            child: Text(context.l10n.noFolder),
          ),
          for (final (f, depth) in _folderTree())
            if (!blocked.contains(f.id))
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, f.id),
                child: Padding(
                  padding: EdgeInsets.only(left: depth * 16.0),
                  child: Text(f.name),
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _addToFolder(Project p) async {
    final fid = await _pickFolder(context.l10n.addToFolder);
    if (fid == null || fid == p.folderId || !mounted) return;
    await _place(p, fid);
  }

  Future<void> _moveFolderTo(Folder f, String parentId) async {
    try {
      await Api.i.moveFolder(f.id, parentId);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _moveFolder(Folder f) async {
    final fid = await _pickFolder(context.l10n.moveToFolder, moving: f);
    if (fid == null || fid == f.parentId || !mounted) return;
    await _moveFolderTo(f, fid);
  }

  Future<void> _place(Project p, String fid) async {
    try {
      await Api.i.updateProject(p.id, folderId: fid);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _reorderFolder(Folder dragged, Folder target) async {
    final ids = [
      for (final f in _folders)
        if (f.parentId == dragged.parentId) f.id,
    ]..remove(dragged.id);
    ids.insert(ids.indexOf(target.id), dragged.id);
    try {
      await Api.i.reorderFolders(ids);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _togglePin(Project p) async {
    try {
      await Api.i.updateProject(p.id, pinned: !p.pinned);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _takeOver(Project p) async {
    if (!await confirm(
      context,
      context.l10n.takeOver,
      context.l10n.takeOverBody(Privacy.projectLabel(context.l10n, p)),
    )) {
      return;
    }
    try {
      await Api.i.takeOverProject(p.id);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _duplicate(Project p) async {
    final id = 'dup-${p.id}';
    if (Api.i.ops.busy(id)) return;
    try {
      await Api.i.ops.run(id, () => Api.i.duplicateProject(p.id));
      if (mounted) snack(context, context.l10n.projectDuplicated);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _preload(Project p) async {
    final id = 'preload-${p.id}';
    if (Api.i.ops.busy(id)) return;
    try {
      await Api.i.ops.run(id, () => preloadProject(Api.i, p.id));
      if (mounted) snack(context, context.l10n.projectPreloaded);
    } catch (e) {
      if (mounted) {
        snack(
          context,
          e is PreloadBusyException ? context.l10n.preloadBusy : e,
        );
      }
    }
  }

  void _openProject(BuildContext c, Project p, {int tab = 0}) {
    final shell = c.findAncestorStateOfType<ShellState>();
    if (shell != null) {
      shell.openProject(p, tab: tab);
    } else {
      Navigator.of(c).push(
        MaterialPageRoute(
          builder: (_) => ProjectPage(project: p, initialTab: tab),
        ),
      );
    }
  }

  String _relationshipLabel(AppLocalizations l10n, Project p) =>
      switch (p.relationship) {
        'shared' => l10n.sharedWithYou,
        'student' => l10n.studentProject,
        _ => '',
      };

  Widget _menu(BuildContext c, AppLocalizations l10n, Project p) => SizedBox(
        width: 28,
        height: 28,
        child: PopupMenuButton<String>(
          iconSize: 18,
          padding: EdgeInsets.zero,
          onSelected: (v) => switch (v) {
            'share' => showDialog(
                context: c,
                builder: (_) => _ShareDialog(project: p),
              ),
            'assign' => showDialog(
                context: c,
                builder: (_) => _AssignDialog(project: p),
              ),
            'render' => showDialog<bool>(
                context: c,
                builder: (_) => RenderDialog(project: p),
              ).then((queued) {
                if (queued == true && c.mounted) {
                  Navigator.of(c).push(
                    MaterialPageRoute(
                      builder: (_) => ProjectPage(project: p, initialTab: 1),
                    ),
                  );
                }
              }),
            'pin' => _togglePin(p),
            'take' => _takeOver(p),
            'preload' => _preload(p),
            'dup' => _duplicate(p),
            _ => _addToFolder(p),
          },
          itemBuilder: (_) => [
            if (p.mine) PopupMenuItem(value: 'share', child: Text(l10n.share)),
            if (p.editable && (Api.i.user?.isStaff ?? false))
              PopupMenuItem(value: 'assign', child: Text(l10n.assign)),
            if (p.editable)
              PopupMenuItem(value: 'render', child: Text(l10n.render)),
            if (!p.editable) ...[
              if (p.canTakeOver)
                PopupMenuItem(value: 'take', child: Text(l10n.takeOver)),
            ] else ...[
              if (p.mine) ...[
                PopupMenuItem(
                  value: 'pin',
                  child: Text(p.pinned ? l10n.unpinProject : l10n.pinProject),
                ),
                PopupMenuItem(value: 'folder', child: Text(l10n.addToFolder)),
              ],
            ],
            if (isDesktop)
              PopupMenuItem(value: 'preload', child: Text(l10n.preload)),
            PopupMenuItem(value: 'dup', child: Text(l10n.duplicate)),
          ],
        ),
      );

  Widget _openAction(
    BuildContext c,
    IconData icon,
    String label,
    String url,
    String name,
  ) =>
      TextButton.icon(
        onPressed: () async {
          try {
            await _openCraft(c, url, projectName: name);
          } catch (e) {
            if (c.mounted) snack(c, e);
          }
        },
        icon: Icon(icon, size: 16),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      );

  Widget _progressLabel(BuildContext c, Project p) {
    if (p.progressTotal == 0) return const SizedBox.shrink();
    final pct = (p.progressDone / p.progressTotal * 100).round();
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Text('$pct%', style: Theme.of(c).textTheme.labelSmall),
    );
  }

  Widget _progressButton(BuildContext c, AppLocalizations l10n, Project p) =>
      IconButton(
        iconSize: 18,
        visualDensity: VisualDensity.compact,
        tooltip: l10n.progress,
        icon: const Icon(Icons.checklist_outlined),
        onPressed: () => _openProject(c, p, tab: 3),
      );

  Widget _actions(
    BuildContext c,
    AppLocalizations l10n,
    Project p, {
    bool expand = false,
  }) {
    if (!p.editable) {
      if (isMobile) return const SizedBox.shrink();
      return Text(l10n.readOnly, style: Theme.of(c).textTheme.labelSmall);
    }
    if (isMobile && !nativeFilmcraftEnabled(c)) {
      return const SizedBox.shrink();
    }
    final theme = _theme(c);
    final buttons = [
      if (!isMobile) ...[
        _openAction(
          c,
          Icons.edit_note,
          l10n.openScript,
          Api.i.scriptUrl(p.id, theme: theme),
          Privacy.projectLabel(l10n, p),
        ),
        _openAction(
          c,
          Icons.view_carousel_outlined,
          l10n.openBoards,
          Api.i.deckUrl(p.id, theme: theme),
          Privacy.projectLabel(l10n, p),
        ),
      ],
      _openAction(
        c,
        Icons.edit_outlined,
        l10n.editInFilmcraft,
        Api.i.projectUrl(p.id, theme: theme),
        Privacy.projectLabel(l10n, p),
      ),
    ];
    if (!expand) return Row(mainAxisSize: MainAxisSize.min, children: buttons);
    return Row(children: [for (final b in buttons) Expanded(child: b)]);
  }

  Widget _card(BuildContext c, AppLocalizations l10n, Project p) {
    final relationship = _relationshipLabel(l10n, p);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openProject(c, p),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Privacy.projectLabel(l10n, p),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _progressLabel(c, p),
                  _progressButton(c, l10n, p),
                  _menu(c, l10n, p),
                ],
              ),
              Text(
                [
                  l10n.editedAgo(fmtAgo(l10n, p.lastActivity)),
                  if (p.ownerName.isNotEmpty)
                    l10n.ownedBy(Privacy.user(l10n, p.ownerId, p.ownerName)),
                  if (relationship.isNotEmpty) relationship,
                ].join('  ·  '),
                style: Theme.of(c).textTheme.bodySmall,
              ),
              if (p.status != 'draft')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: tagChip(
                    c,
                    p.status == 'reviewed'
                        ? l10n.statusReviewed
                        : l10n.statusSubmitted,
                    tone:
                        p.status == 'reviewed' ? ChipTone.good : ChipTone.wait,
                  ),
                ),
              if (p.finalState.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: tagChip(
                    c,
                    p.finalState == 'approved'
                        ? l10n.finalCutApproved
                        : l10n.finalCut,
                    tone: p.finalState == 'approved'
                        ? ChipTone.good
                        : ChipTone.wait,
                  ),
                ),
              const SizedBox(height: 4),
              _actions(c, l10n, p, expand: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext c, AppLocalizations l10n, Project p) {
    final relationship = _relationshipLabel(l10n, p);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openProject(c, p),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Privacy.projectLabel(l10n, p),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      [
                        l10n.editedAgo(fmtAgo(l10n, p.lastActivity)),
                        if (relationship.isNotEmpty) relationship,
                      ].join('  ·  '),
                      style: Theme.of(c).textTheme.bodySmall,
                    ),
                    if (p.status != 'draft')
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: tagChip(
                          c,
                          p.status == 'reviewed'
                              ? l10n.statusReviewed
                              : l10n.statusSubmitted,
                          tone: p.status == 'reviewed'
                              ? ChipTone.good
                              : ChipTone.wait,
                        ),
                      ),
                    if (p.finalState.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: tagChip(
                          c,
                          p.finalState == 'approved'
                              ? l10n.finalCutApproved
                              : l10n.finalCut,
                          tone: p.finalState == 'approved'
                              ? ChipTone.good
                              : ChipTone.wait,
                        ),
                      ),
                  ],
                ),
              ),
              _progressLabel(c, p),
              _progressButton(c, l10n, p),
              _menu(c, l10n, p),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _actions(c, l10n, p),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _folderCard(Folder f, bool hot) {
    return Card(
      color: hot ? Theme.of(context).colorScheme.secondaryContainer : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _setFolder(f.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.folder_outlined, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      f.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _folderMenu(f),
                ],
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _folderRow(Folder f, bool hot) {
    return Card(
      color: hot ? Theme.of(context).colorScheme.secondaryContainer : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _setFolder(f.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.folder_outlined, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  f.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dragOf<T extends Object>(T data, String label, Widget child) {
    final feedback = Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(label),
      ),
    );
    final ghost = Opacity(opacity: 0.4, child: child);
    if (isMobile) {
      return LongPressDraggable<T>(
        data: data,
        feedback: feedback,
        childWhenDragging: ghost,
        child: child,
      );
    }
    return Draggable<T>(
      data: data,
      feedback: feedback,
      childWhenDragging: ghost,
      child: child,
    );
  }

  Widget _folderTarget(Folder f, Widget Function(bool hot) build) {
    return DragTarget<Project>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (d) => unawaited(_place(d.data, f.id)),
      builder: (context, projects, _) {
        return DragTarget<Folder>(
          onWillAcceptWithDetails: (d) => d.data.id != f.id,
          onAcceptWithDetails: (d) => unawaited(_reorderFolder(d.data, f)),
          builder: (context, incoming, _) {
            return build(projects.isNotEmpty || incoming.isNotEmpty);
          },
        );
      },
    );
  }

  Widget _cards(
    List<Folder> folders,
    List<Project> ps,
    AppLocalizations l10n,
    bool tight,
  ) {
    if (_view == 1) {
      return Column(
        children: [
          for (final f in folders)
            _folderTarget(f, (hot) => _dragOf(f, f.name, _folderRow(f, hot))),
          for (final p in ps)
            _dragOf(p, Privacy.projectLabel(l10n, p), _row(context, l10n, p)),
        ],
      );
    }
    return LayoutBuilder(
      builder: (c, cons) {
        final cols = tight ? 1 : (cons.maxWidth / 300).floor();
        final cards = [
          for (final f in folders)
            _folderTarget(f, (hot) => _dragOf(f, f.name, _folderCard(f, hot))),
          for (final p in ps)
            _dragOf(p, Privacy.projectLabel(l10n, p), _card(c, l10n, p)),
        ];
        return Column(
          children: [
            for (var i = 0; i < cards.length; i += cols) ...[
              if (i > 0) const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + cols; j++) ...[
                      if (j > i) const SizedBox(width: 12),
                      Expanded(
                        child: j < cards.length ? cards[j] : const SizedBox(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Folder? get _openFolder {
    for (final f in _folders) {
      if (f.id == _folderId) return f;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_err.isNotEmpty) return errorView(context, _err, _load);
    final items = _items;
    final tight = MediaQuery.sizeOf(context).width < 720;
    final q = _query.text.trim().toLowerCase();
    final open = _openFolder;
    final known = {for (final f in _folders) f.id};
    final filtered = [
      for (final p in items ?? <Project>[])
        if ((_needsReview ||
                (open != null
                    ? p.folderId == open.id
                    : !known.contains(p.folderId))) &&
            (!_needsReview ||
                p.status == 'submitted' ||
                p.finalState == 'final') &&
            (q.isEmpty ||
                p.name.toLowerCase().contains(q) ||
                Privacy.projectLabel(l10n, p).toLowerCase().contains(q)))
          p,
    ]..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return switch (_sort) {
          1 => b.createdAt.compareTo(a.createdAt),
          2 => b.lastActivity.compareTo(a.lastActivity),
          _ => Privacy.projectLabel(l10n, a).toLowerCase().compareTo(
                Privacy.projectLabel(l10n, b).toLowerCase(),
              ),
        };
      });
    final current = open?.id ?? '';
    final folders = [
      for (final f in _folders)
        if (!_needsReview &&
            f.parentId == current &&
            (q.isEmpty || f.name.toLowerCase().contains(q)))
          f,
    ];
    return Scaffold(
      appBar: tight ? null : AppBar(title: Text(l10n.projects)),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-project',
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: Text(l10n.newProject),
      ),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _query,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: l10n.searchProjects,
                          prefixIcon: const Icon(Icons.search, size: 20),
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.create_new_folder_outlined),
                      tooltip: l10n.newFolder,
                      onPressed: _newFolder,
                    ),
                    PopupMenuButton<int>(
                      icon: const Icon(Icons.sort),
                      tooltip: l10n.sortProjects,
                      initialValue: _sort,
                      onSelected: _setSort,
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 0, child: Text(l10n.name)),
                        PopupMenuItem(value: 1, child: Text(l10n.sortCreated)),
                        PopupMenuItem(value: 2, child: Text(l10n.sortActivity)),
                      ],
                    ),
                    IconButton(
                      icon: Icon(
                        _view == 0 ? Icons.view_list : Icons.grid_view,
                      ),
                      tooltip: _view == 0 ? l10n.listView : l10n.gridView,
                      onPressed: () => _setView(_view == 0 ? 1 : 0),
                    ),
                  ],
                ),
                if (Api.i.user?.isStaff ?? false)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: FilterChip(
                        selected: _needsReview,
                        label: Text(l10n.needsReview),
                        onSelected: (v) => setState(() => _needsReview = v),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                if (open != null && !_needsReview) _folderHeader(l10n, open),
                const SizedBox(height: 8),
                if (items.isEmpty && _folders.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 60),
                    child: Center(child: Text(l10n.noProjects)),
                  )
                else if (filtered.isEmpty && folders.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 60),
                    child: Center(
                      child: Text(
                        _needsReview
                            ? l10n.noReviewItems
                            : open != null
                                ? l10n.emptyFolder
                                : l10n.noMatchingProjects,
                      ),
                    ),
                  )
                else
                  _cards(folders, filtered, l10n, tight),
              ],
            ),
    );
  }

  Widget _crumbTarget(String folderId, String label) {
    return DragTarget<Project>(
      key: Key('crumb-${folderId.isEmpty ? 'root' : folderId}'),
      onWillAcceptWithDetails: (d) => d.data.folderId != folderId,
      onAcceptWithDetails: (d) => unawaited(_place(d.data, folderId)),
      builder: (context, projects, _) {
        return DragTarget<Folder>(
          onWillAcceptWithDetails: (d) =>
              d.data.parentId != folderId && d.data.id != folderId,
          onAcceptWithDetails: (d) =>
              unawaited(_moveFolderTo(d.data, folderId)),
          builder: (context, folders, _) {
            final hot = projects.isNotEmpty || folders.isNotEmpty;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              decoration: BoxDecoration(
                color: hot
                    ? Theme.of(context).colorScheme.secondaryContainer
                    : null,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                label,
                style: Theme.of(context).textTheme.titleSmall,
                maxLines: 1,
              ),
            );
          },
        );
      },
    );
  }

  List<(String, String)> _folderCrumbs(AppLocalizations l10n, Folder f) {
    final byId = {for (final x in _folders) x.id: x};
    final parts = <(String, String)>[];
    Folder? cur = f;
    while (cur != null) {
      parts.insert(0, (cur.id, cur.name));
      cur = byId[cur.parentId];
    }
    return [('', l10n.projects), ...parts];
  }

  Widget _folderHeader(AppLocalizations l10n, Folder f) {
    final crumbs = _folderCrumbs(l10n, f);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, size: 20),
            tooltip: l10n.back,
            onPressed: () => _setFolder(f.parentId),
          ),
          const Icon(Icons.folder_outlined, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < crumbs.length; i++) ...[
                    if (i > 0)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 2),
                        child: Icon(Icons.chevron_right, size: 15),
                      ),
                    _crumbTarget(crumbs[i].$1, crumbs[i].$2),
                  ],
                ],
              ),
            ),
          ),
          _folderMenu(f),
        ],
      ),
    );
  }

  Widget _folderMenu(Folder f) {
    final l10n = context.l10n;
    return SizedBox(
      width: 28,
      height: 28,
      child: PopupMenuButton<String>(
        iconSize: 18,
        padding: EdgeInsets.zero,
        tooltip: l10n.renameFolder,
        onSelected: (v) => switch (v) {
          'rename' => _renameFolder(f),
          'move' => _moveFolder(f),
          _ => _deleteFolder(f),
        },
        itemBuilder: (_) => [
          PopupMenuItem(value: 'rename', child: Text(l10n.rename)),
          PopupMenuItem(value: 'move', child: Text(l10n.moveToFolder)),
          PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
        ],
      ),
    );
  }
}

enum ChipTone { neutral, wait, good, bad }

Widget tagChip(
  BuildContext context,
  String t, {
  ChipTone tone = ChipTone.neutral,
}) {
  final c = Theme.of(context).colorScheme;
  final dark = c.brightness == Brightness.dark;
  final (bg, fg) = switch (tone) {
    ChipTone.bad => dark
        ? (c.errorContainer, c.onErrorContainer)
        : (const Color(0xFFBA1A1A), Colors.white),
    ChipTone.good => dark
        ? (const Color(0xFF1E4D36), const Color(0xFFB6E8C8))
        : (const Color(0xFF146C43), Colors.white),
    ChipTone.wait => dark
        ? (c.secondaryContainer, c.onSecondaryContainer)
        : (const Color(0xFF5B3CC4), Colors.white),
    ChipTone.neutral => (c.surfaceContainerHigh, c.onSurface),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      t,
      style: TextStyle(fontSize: 11, color: fg, fontWeight: FontWeight.w600),
    ),
  );
}

Future<String?> pickReviewExport(
  BuildContext context,
  Project project,
  String title,
) {
  final files = Api.i.files(project.id, 'Exports');
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: FutureBuilder<List<FileEntry>>(
          future: files,
          builder: (ctx, snap) {
            if (snap.hasError) return Text('${snap.error}');
            if (!snap.hasData) {
              return const SizedBox(
                height: 80,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final exports = [
              for (final e in snap.data!)
                if (!e.isDir) e,
            ];
            if (exports.isEmpty) return Text(ctx.l10n.noExportsToSend);
            return SizedBox(
              height: 320,
              child: ListView(
                children: [
                  for (final e in exports)
                    ListTile(
                      leading: Icon(fileIcon(e)),
                      title: Text(e.name),
                      subtitle: Text(fmtBytes(e.size)),
                      onTap: () => Navigator.pop(ctx, e.path),
                    ),
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(ctx.l10n.cancel),
        ),
      ],
    ),
  );
}

class ProjectPage extends StatefulWidget {
  final Project project;
  final VoidCallback? onBack;
  final int initialTab;
  const ProjectPage({
    super.key,
    required this.project,
    this.onBack,
    this.initialTab = 0,
  });
  @override
  State<ProjectPage> createState() => _ProjectPageState();
}

class _ProjectPageState extends State<ProjectPage> {
  late int _tab = widget.initialTab;
  String _filesPath = '';
  late Project _p = widget.project;
  AssignmentInfo? _info;

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  Future<void> _loadInfo() async {
    final i = await Api.i.projectAssignment(_p.id);
    if (mounted) setState(() => _info = i);
  }

  bool get _submitBlocked {
    if (!_p.mine) return true;
    final a = _info?.assignment, c = _info?.copy;
    if (a == null || c == null) {
      return _p.status != 'submitted' && !_p.submitAllowed;
    }
    if (a.locked) return true;
    if (_p.status == 'submitted') return !a.allowWithdraw;
    return a.maxSubmissions > 0 && c.submissions >= a.maxSubmissions;
  }

  @override
  void didUpdateWidget(ProjectPage old) {
    super.didUpdateWidget(old);
    if (!identical(old.project, widget.project)) {
      _p = widget.project;
      _tab = widget.initialTab;
      _filesPath = '';
      _info = null;
      _loadInfo();
    }
  }

  Future<void> _share() async {
    await showDialog(
      context: context,
      builder: (_) => _ShareDialog(project: _p),
    );
  }

  Future<void> _rename() async {
    final name = await promptText(
      context,
      context.l10n.renameProject,
      context.l10n.displayName,
      _p.displayName,
    );
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await Api.i.updateProject(_p.id, displayName: name);
      setState(() => _p = _p.copyWith(displayName: name));
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _duplicate() async {
    final id = 'dup-${_p.id}';
    if (Api.i.ops.busy(id)) return;
    try {
      await Api.i.ops.run(id, () => Api.i.duplicateProject(_p.id));
      if (mounted) snack(context, context.l10n.projectDuplicated);
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _toggleTemplate() async {
    try {
      await Api.i.updateProject(_p.id, template: !_p.template);
      setState(() => _p = _p.copyWith(template: !_p.template));
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  bool get _hasTeacher =>
      _info?.copy != null ||
      (Api.i.user?.classId.isNotEmpty ?? false) ||
      (Api.i.user?.createdBy.isNotEmpty ?? false);

  Future<void> _submit() async {
    var export = '';
    if (_p.status != 'submitted') {
      if (_hasTeacher) {
        final picked = await pickReviewExport(
          context,
          _p,
          context.l10n.submitForReview,
        );
        if (picked == null) return;
        export = picked;
      } else if (!await confirm(
        context,
        context.l10n.submitForReview,
        context.l10n.submitConfirmBody(Privacy.projectLabel(context.l10n, _p)),
      )) {
        return;
      }
    }
    try {
      final st = await Api.i.submitProject(_p.id, exportPath: export);
      setState(() => _p = _p.copyWith(status: st));
      _loadInfo();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _finalCut() async {
    var export = '';
    if (_p.finalState == 'final') {
      if (!await confirm(
        context,
        context.l10n.removeFinalCut,
        context.l10n.removeFinalCutBody(Privacy.projectLabel(context.l10n, _p)),
      )) {
        return;
      }
    } else if (_hasTeacher) {
      final picked = await pickReviewExport(
        context,
        _p,
        context.l10n.markFinalCut,
      );
      if (picked == null) return;
      export = picked;
    } else if (!await confirm(
      context,
      context.l10n.markFinalCut,
      context.l10n.finalCutConfirmBody(Privacy.projectLabel(context.l10n, _p)),
    )) {
      return;
    }
    try {
      final st = await Api.i.finalCutProject(_p.id, exportPath: export);
      setState(
        () => _p = _p.copyWith(
          finalState: st,
          finalExportPath: st.isEmpty ? '' : export,
        ),
      );
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _toggleSubmitAllowed() async {
    try {
      await Api.i.setSubmitAllowed(_p.id, !_p.submitAllowed);
      setState(() => _p = _p.copyWith(submitAllowed: !_p.submitAllowed));
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _review(String status) async {
    try {
      final st = await Api.i.reviewProject(_p.id, status);
      setState(() => _p = _p.copyWith(status: st));
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _reviewFinalCut(String status) async {
    try {
      final st = await Api.i.reviewFinalCut(_p.id, status);
      setState(
        () => _p = _p.copyWith(
          finalState: st,
          finalExportPath: st.isEmpty ? '' : _p.finalExportPath,
        ),
      );
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  void _close() {
    if (widget.onBack != null) {
      widget.onBack!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _open(String url) async {
    try {
      await _openCraft(
        context,
        url,
        projectName: Privacy.projectLabel(context.l10n, widget.project),
      );
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _backup() async {
    final l10n = context.l10n;
    try {
      final docs = <(String, String)>[];
      for (final e in await Api.i.manifest(_p.id)) {
        final app = backupApp(e.path);
        if (app != null) docs.add((app, e.path));
      }
      if (docs.isEmpty) {
        if (mounted) snack(context, l10n.backupNothingToSave);
        return;
      }
      var replace = false;
      for (final (app, path) in docs) {
        try {
          await Api.i.createBackup(_p.id, app, path, replaceOldest: replace);
        } on ApiException catch (e) {
          if (e.status != 409) rethrow;
          if (!mounted) return;
          final limit = (await Api.i.backups(_p.id)).limit;
          if (!mounted) return;
          if (!await confirm(
            context,
            l10n.createBackup,
            l10n.backupLimitReached(limit),
          )) {
            return;
          }
          replace = true;
          await Api.i.createBackup(_p.id, app, path, replaceOldest: true);
        }
      }
      if (mounted) snack(context, l10n.backupCreated, good: true);
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _delete() async {
    if (!await confirm(
      context,
      context.l10n.deleteProject,
      context.l10n.deleteProjectBody(Privacy.projectLabel(context.l10n, _p)),
    )) {
      return;
    }
    try {
      await Api.i.deleteProject(_p.id);
      if (mounted) _close();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, box) {
        final tight = box.maxWidth < 720;
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: _close,
            ),
            title: Row(
              children: [
                Flexible(
                  child: Text(
                    Privacy.projectLabel(l10n, _p),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_p.template) ...[
                  const SizedBox(width: 8),
                  tagChip(context, l10n.template),
                ],
                if (!tight && _p.status != 'draft') ...[
                  const SizedBox(width: 8),
                  tagChip(
                    context,
                    _p.status == 'reviewed'
                        ? l10n.statusReviewed
                        : l10n.statusSubmitted,
                    tone:
                        _p.status == 'reviewed' ? ChipTone.good : ChipTone.wait,
                  ),
                ],
                if (!tight && _p.finalState.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  tagChip(
                    context,
                    _p.finalState == 'approved'
                        ? l10n.finalCutApproved
                        : l10n.finalCut,
                    tone: _p.finalState == 'approved'
                        ? ChipTone.good
                        : ChipTone.wait,
                  ),
                ],
                if (_info?.copy != null) ...[
                  const SizedBox(width: 8),
                  tagChip(context, l10n.assignment),
                ],
                if ((_info?.assignment.dueAt ?? 0) > 0 &&
                    _info!.assignment.dueAt <
                        DateTime.now().millisecondsSinceEpoch ~/ 1000) ...[
                  const SizedBox(width: 8),
                  tagChip(context, l10n.overdue, tone: ChipTone.bad),
                ],
              ],
            ),
            actions: [
              if (!_p.editable)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Center(
                    child: Text(
                      l10n.readOnly,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ),
              if (_p.editable &&
                  (!isMobile || nativeFilmcraftEnabled(context))) ...[
                if (tight)
                  IconButton(
                    icon: const Icon(Icons.movie_edit, size: 20),
                    tooltip: l10n.editInFilmcraft,
                    onPressed: () =>
                        _open(Api.i.projectUrl(_p.id, theme: _theme(context))),
                  )
                else ...[
                  FilledButton.tonalIcon(
                    onPressed: () =>
                        _open(Api.i.projectUrl(_p.id, theme: _theme(context))),
                    icon: const Icon(Icons.movie_edit, size: 18),
                    label: Text(l10n.editInFilmcraft),
                  ),
                  const SizedBox(width: 8),
                ],
                if (!isMobile && !tight) ...[
                  IconButton(
                    icon: const Icon(Icons.edit_note, size: 20),
                    tooltip: l10n.openScript,
                    onPressed: () =>
                        _open(Api.i.scriptUrl(_p.id, theme: _theme(context))),
                  ),
                  IconButton(
                    icon: const Icon(Icons.view_carousel_outlined, size: 20),
                    tooltip: l10n.openBoards,
                    onPressed: () =>
                        _open(Api.i.deckUrl(_p.id, theme: _theme(context))),
                  ),
                ],
              ],
              if (_p.mine && !tight) ...[
                if (_p.finalState != 'approved')
                  IconButton(
                    icon: Icon(
                      _p.finalState == 'final'
                          ? Icons.undo_outlined
                          : Icons.done_all_outlined,
                      size: 20,
                    ),
                    tooltip: _p.finalState == 'final'
                        ? l10n.removeFinalCut
                        : l10n.markFinalCut,
                    onPressed: _finalCut,
                  ),
                if (_p.status != 'reviewed')
                  IconButton(
                    icon: Icon(
                      _p.status == 'submitted'
                          ? Icons.undo_outlined
                          : Icons.send_outlined,
                      size: 20,
                    ),
                    tooltip: _p.status == 'submitted'
                        ? l10n.withdrawSubmission
                        : l10n.submitForReview,
                    onPressed: _submitBlocked ? null : _submit,
                  ),
              ],
              if (!_p.mine &&
                  (Api.i.user?.isStaff ?? false) &&
                  _info?.assignment == null)
                IconButton(
                  icon: Icon(
                    _p.submitAllowed
                        ? Icons.lock_open_outlined
                        : Icons.lock_outlined,
                    size: 20,
                  ),
                  tooltip: _p.submitAllowed
                      ? l10n.closeSubmissions
                      : l10n.openSubmissions,
                  onPressed: _toggleSubmitAllowed,
                ),
              if (!_p.mine &&
                  _p.status == 'submitted' &&
                  (Api.i.user?.isStaff ?? false)) ...[
                IconButton(
                  icon: const Icon(Icons.check_circle_outline, size: 20),
                  tooltip: l10n.markReviewed,
                  onPressed: () => _review('reviewed'),
                ),
                IconButton(
                  icon: const Icon(Icons.undo_outlined, size: 20),
                  tooltip: l10n.returnToDraft,
                  onPressed: () => _review('draft'),
                ),
              ],
              if (!_p.mine &&
                  _p.finalState == 'final' &&
                  (Api.i.user?.isStaff ?? false)) ...[
                IconButton(
                  icon: const Icon(Icons.done_all_outlined, size: 20),
                  tooltip: l10n.approveFinalCut,
                  onPressed: () => _reviewFinalCut('approved'),
                ),
                IconButton(
                  icon: const Icon(Icons.undo_outlined, size: 20),
                  tooltip: l10n.returnToDraft,
                  onPressed: () => _reviewFinalCut('draft'),
                ),
              ],
              if (_p.mine)
                IconButton(
                  icon: const Icon(Icons.share_outlined, size: 20),
                  tooltip: l10n.share,
                  onPressed: _share,
                )
              else ...[
                if (_p.template)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: FilledButton.tonalIcon(
                      onPressed: _duplicate,
                      icon: const Icon(Icons.copy_outlined, size: 16),
                      label: Text(l10n.useTemplate),
                    ),
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.copy_outlined, size: 20),
                    tooltip: l10n.saveCopy,
                    onPressed: _duplicate,
                  ),
              ],
              if (_p.mine || _p.editable)
                PopupMenuButton<String>(
                  onSelected: (v) => switch (v) {
                    'final' => _finalCut(),
                    'submit' => _submit(),
                    'rename' => _rename(),
                    'dup' => _duplicate(),
                    'tpl' => _toggleTemplate(),
                    'assign' => showDialog(
                        context: context,
                        builder: (_) => _AssignDialog(project: _p),
                      ),
                    'backup' => _backup(),
                    _ => _delete(),
                  },
                  itemBuilder: (_) => [
                    if (_p.mine) ...[
                      if (tight && _p.finalState != 'approved')
                        PopupMenuItem(
                          value: 'final',
                          child: Text(
                            _p.finalState == 'final'
                                ? l10n.removeFinalCut
                                : l10n.markFinalCut,
                          ),
                        ),
                      if (tight && _p.status != 'reviewed')
                        PopupMenuItem(
                          value: 'submit',
                          enabled: !_submitBlocked,
                          child: Text(
                            _p.status == 'submitted'
                                ? l10n.withdrawSubmission
                                : l10n.submitForReview,
                          ),
                        ),
                      if (!Privacy.enabled)
                        PopupMenuItem(
                          value: 'rename',
                          child: Text(l10n.rename),
                        ),
                      PopupMenuItem(value: 'dup', child: Text(l10n.duplicate)),
                      PopupMenuItem(
                        value: 'tpl',
                        child: Text(
                          _p.template ? l10n.unmarkTemplate : l10n.markTemplate,
                        ),
                      ),
                      if (Api.i.user?.isStaff ?? false)
                        PopupMenuItem(
                          value: 'assign',
                          child: Text(l10n.assign),
                        ),
                    ],
                    if (_p.editable)
                      PopupMenuItem(
                        value: 'backup',
                        child: Text(l10n.createBackup),
                      ),
                    if (_p.mine)
                      PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
                  ],
                ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(
                    left: 16,
                    right: 16,
                    bottom: 8,
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: 0,
                          icon: const Icon(Icons.folder_outlined),
                          label: Text(l10n.files),
                        ),
                        ButtonSegment(
                          value: 3,
                          icon: const Icon(Icons.checklist_outlined),
                          label: Text(l10n.progress),
                        ),
                        ButtonSegment(
                          value: 1,
                          icon: const Icon(Icons.rocket_launch_outlined),
                          label: Text(l10n.renders),
                        ),
                        ButtonSegment(
                          value: 2,
                          icon: const Icon(Icons.comment_outlined),
                          label: Text(l10n.comments),
                        ),
                      ],
                      selected: {_tab},
                      onSelectionChanged: (s) => setState(() => _tab = s.first),
                    ),
                  ),
                ),
              ),
            ),
          ),
          body: _tab == 0
              ? FilesTab(
                  project: _p,
                  path: _filesPath,
                  onPath: (p) => _filesPath = p,
                )
              : _tab == 3
                  ? ProjectProgressTab(project: _p)
                  : _tab == 1
                      ? RendersTab(project: _p)
                      : CommentsTab(project: _p),
        );
      },
    );
  }
}

String? backupApp(String path) {
  if (path == 'project.fcproj') return 'filmcraft';
  if (path.startsWith('Script/') &&
      const {'fountain', 'fdx'}.contains(extOf(path))) {
    return 'scriptcraft';
  }
  if (path.startsWith('Boards/') &&
      const {'deckcraft', 'pptx', 'potx', 'ppsx'}.contains(extOf(path))) {
    return 'deckcraft';
  }
  return null;
}

IconData fileIcon(FileEntry e) {
  if (e.isDir) return Icons.folder_outlined;
  switch (extOf(e.name)) {
    case 'mp4' ||
          'mov' ||
          'mkv' ||
          'webm' ||
          'avi' ||
          'm4v' ||
          'mts' ||
          'm2ts' ||
          'mxf':
      return Icons.movie_outlined;
    case 'mp3' || 'wav' || 'aac' || 'flac' || 'ogg' || 'oga' || 'm4a' || 'opus':
      return Icons.audio_file_outlined;
    case 'png' ||
          'jpg' ||
          'jpeg' ||
          'gif' ||
          'webp' ||
          'bmp' ||
          'tif' ||
          'tiff' ||
          'dng' ||
          'exr' ||
          'hdr':
      return Icons.image_outlined;
    case 'srt' || 'vtt':
      return Icons.subtitles_outlined;
    default:
      return Icons.insert_drive_file_outlined;
  }
}

class FilesTab extends StatefulWidget {
  final Project project;
  final String path;
  final ValueChanged<String>? onPath;
  const FilesTab({
    super.key,
    required this.project,
    this.path = '',
    this.onPath,
  });
  @override
  State<FilesTab> createState() => _FilesTabState();
}

class _FilesTabState extends State<FilesTab> {
  String _path = '';
  List<FileEntry>? _items;
  String _err = '';
  int _view = 0;
  bool _sel = false;
  int _usage = -1;
  final _selPaths = <String>{};
  Set<String> _generating = {};
  bool _uploadsOpen = false;
  bool _youTubeConfigured = false;
  List<ProviderAccount> _youTubeAccounts = const [];
  List<YouTubeUpload> _youTubeUploads = const [];
  Timer? _youTubeTimer;

  @override
  void initState() {
    super.initState();
    _path = widget.path;
    final v = Prefs.i.getInt('filesView');
    if (v != null && mounted) setState(() => _view = v);
    _load();
    _loadUsage();
    _loadProxies();
    _loadYouTube();
    installDropHandler(_enqueue);
  }

  Future<void> _loadYouTube() async {
    var configured = false;
    var uploads = const <YouTubeUpload>[];
    var accounts = const <ProviderAccount>[];
    try {
      final connection = await Api.i.youTubeConnection();
      configured = connection.configured;
      accounts = connection.accounts;
      if (configured) uploads = await Api.i.youTubeUploads();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _youTubeConfigured = configured;
        _youTubeAccounts = accounts;
        _youTubeUploads = uploads;
      });
      _syncYouTubePoll();
    }
  }

  void _syncYouTubePoll() {
    if (_youTubeUploads.any((u) => u.active)) {
      _youTubeTimer ??= Timer.periodic(
        const Duration(seconds: 5),
        (_) => _loadYouTube(),
      );
    } else {
      _youTubeTimer?.cancel();
      _youTubeTimer = null;
    }
  }

  @override
  void dispose() {
    _youTubeTimer?.cancel();
    super.dispose();
  }

  void _loadProxies() {
    Api.i.proxyStatus(widget.project.id).then((v) {
      if (mounted) setState(() => _generating = v.generating);
    }).catchError((_) {});
  }

  String _fileInfo(AppLocalizations l10n, FileEntry e) =>
      '${fmtBytes(e.size)}  ·  ${fmtAgo(l10n, e.modified)}'
      '${_generating.contains(e.path) ? '  ·  ${l10n.proxyProcessing}' : ''}';

  @override
  void didUpdateWidget(FilesTab old) {
    super.didUpdateWidget(old);
    if (widget.path != _path) {
      _path = widget.path;
      _items = null;
      _load();
    }
  }

  void _setView(int v) {
    setState(() => _view = v);
    Prefs.i.set('filesView', v);
  }

  Future<void> _load() async {
    setState(() => _err = '');
    try {
      final f = await Api.i.files(widget.project.id, _path);
      setState(() => _items = f);
    } catch (e) {
      setState(() => _err = '$e');
    }
  }

  void _loadUsage() {
    Api.i.projectUsage(widget.project.id).then((v) {
      if (mounted) setState(() => _usage = v);
    }).catchError((_) {});
  }

  void _toggleSel(FileEntry e) {
    setState(() {
      _selPaths.contains(e.path)
          ? _selPaths.remove(e.path)
          : _selPaths.add(e.path);
    });
  }

  void _exitSel() {
    setState(() {
      _sel = false;
      _selPaths.clear();
    });
  }

  Future<void> _bulkDelete() async {
    final l10n = context.l10n;
    if (!await confirm(
      context,
      l10n.deleteSelected,
      l10n.selectedCount(_selPaths.length),
    )) {
      return;
    }
    final paths = _selPaths.toList();
    try {
      for (final p in paths) {
        await Api.i.deleteFile(widget.project.id, p);
      }
    } catch (e) {
      if (mounted) snack(context, e);
    }
    if (mounted) {
      _exitSel();
      _load();
    }
  }

  Future<void> _bulkMove() async {
    final dest = await promptText(
      context,
      context.l10n.moveSelected,
      context.l10n.destFolder,
      _path.isEmpty ? 'Raw' : _path,
    );
    if (dest == null || dest.isEmpty || !mounted) return;
    final paths = _selPaths.toList();
    try {
      for (final p in paths) {
        final name = p.contains('/') ? p.split('/').last : p;
        await Api.i.move(widget.project.id, p, '$dest/$name');
      }
    } catch (e) {
      if (mounted) snack(context, e);
    }
    if (mounted) {
      _exitSel();
      _load();
    }
  }

  void _zipSel() async {
    try {
      await openExternal(Api.i.zipUrl(widget.project.id, _selPaths.toList()));
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  void _go(String path) {
    _path = path;
    widget.onPath?.call(path);
    _items = null;
    _load();
  }

  Future<void> _upload() async {
    List<PickedFile> picked;
    try {
      var photos = false;
      if (picksFromPhotoLibrary) {
        final choice = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(ctx.l10n.uploadFrom),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(ctx.l10n.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(ctx.l10n.browseFiles),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(ctx.l10n.photoLibrary),
              ),
            ],
          ),
        );
        if (choice == null || !mounted) return;
        photos = choice;
      }
      picked = await pickFiles(exts: uploadExts.toList(), photos: photos);
    } catch (e) {
      if (mounted) snack(context, e);
      return;
    }
    _enqueue(picked);
  }

  void _enqueue(List<PickedFile> picked) {
    if (picked.isEmpty || !mounted) return;
    final ok = [
      for (final f in picked)
        if (uploadable(f.name)) f,
    ];
    final bad = [
      for (final f in picked)
        if (!uploadable(f.name)) f.name,
    ];
    if (bad.isNotEmpty) {
      snack(context, context.l10n.unsupportedUploadType(bad.join(', ')));
    }
    if (ok.isEmpty) return;
    final folder = _path.isEmpty ? 'Raw/Other' : _path;
    final jobs = [
      for (final f in ok)
        UploadJob(
          widget.project.id,
          f.name,
          f.size,
          (onProgress) => uploadPicked(
            Api.i,
            widget.project.id,
            '$folder/${f.name}',
            f,
            onProgress,
          ),
        ),
    ];
    unawaited(
      Api.i.uploads.enqueue(jobs).then((_) {
        if (mounted) _load();
      }),
    );
    _showUploads();
  }

  void _showUploads() {
    if (_uploadsOpen || !mounted) return;
    _uploadsOpen = true;
    unawaited(
      showUploadsPanel(context, Api.i.uploads, widget.project.id).whenComplete(
        () {
          if (mounted) _uploadsOpen = false;
        },
      ),
    );
  }

  Widget _progress() => AnimatedBuilder(
        animation: Api.i.uploads,
        builder: (c, _) {
          final jobs = Api.i.uploads.jobs
              .where((j) => j.pid == widget.project.id)
              .toList();
          if (jobs.isEmpty) return const SizedBox.shrink();
          final stats = uploadStats(jobs);
          final running = jobs.any((j) => j.state == 0 || j.state == 1);
          if (!running && stats.failed == 0) return const SizedBox.shrink();
          final l10n = c.l10n;
          final label = running
              ? l10n.uploadProgress(stats.done, stats.total)
              : l10n.uploadsFailed(stats.failed);
          final cs = Theme.of(c).colorScheme;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Material(
              color: cs.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: surfaceBorderSide(c),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _showUploads,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  child: Row(
                    children: [
                      Icon(
                        running
                            ? Icons.cloud_upload_outlined
                            : Icons.error_outline,
                        size: 18,
                        color: running ? cs.primary : cs.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(label, overflow: TextOverflow.ellipsis)),
                      if (stats.progress != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          '${(stats.progress! * 100).floor()}%',
                          style: Theme.of(c).textTheme.labelSmall,
                        ),
                      ],
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 72,
                        child: LinearProgressIndicator(
                          value: stats.progress,
                          minHeight: 4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );

  Future<void> _mkdir() async {
    final name = await promptText(
      context,
      context.l10n.newFolder,
      context.l10n.folderName,
    );
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await Api.i.mkdir(
        widget.project.id,
        _path.isEmpty ? name : '$_path/$name',
      );
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _rename(FileEntry e) async {
    final name = await promptText(
      context,
      context.l10n.rename,
      context.l10n.newName,
      e.name,
    );
    if (name == null || name.isEmpty || name == e.name || !mounted) return;
    final parent = e.path.contains('/')
        ? e.path.substring(0, e.path.lastIndexOf('/'))
        : '';
    final dst = parent.isEmpty ? name : '$parent/$name';
    if (dst.toLowerCase() == e.path.toLowerCase()) return;
    if (e.type == 'file' && e.name.contains('.')) {
      final ext = e.name.split('.').last.toLowerCase();
      final newExt =
          name.contains('.') ? name.split('.').last.toLowerCase() : null;
      if (newExt != ext) {
        if (mounted) snack(context, context.l10n.extensionLocked);
        return;
      }
    }
    try {
      await Api.i.move(widget.project.id, e.path, dst);
      _load();
    } catch (err) {
      if (mounted) {
        snack(
          context,
          err is ApiException && (err.status == 409 || err.message == 'exists')
              ? context.l10n.fileExists
              : context.l10n.renameFailed,
        );
      }
    }
  }

  Future<void> _uploadToYouTube(FileEntry e) async {
    final upload = await showDialog<YouTubeUpload>(
      context: context,
      builder: (_) => YouTubeUploadDialog(
        initialTitle: e.name.replaceFirst(RegExp(r'\.[^.]+$'), ''),
        accounts: _youTubeAccounts,
        projectId: widget.project.id,
        onUpload:
            (title, description, privacy, showOnWfm, accountIds, thumbnail) =>
                dispatchAccountUploads(
          accounts: _youTubeAccounts,
          accountIds: accountIds,
          uploadYouTube: (accountId) => Api.i.createYouTubeFileUpload(
            widget.project.id,
            e.path,
            title: title,
            description: description,
            privacy: privacy,
            showOnWfm: showOnWfm,
            accountId: accountId,
            thumbnail: thumbnail,
          ),
        ),
      ),
    );
    if (upload != null) _loadYouTube();
  }

  YouTubeUpload? _publishedYouTubeUpload(FileEntry e) =>
      firstPublishedYouTubeUpload(
        _youTubeUploads.where(
          (u) => u.projectId == widget.project.id && u.sourcePath == e.path,
        ),
      );

  Future<void> _editYouTubeVideo(YouTubeUpload upload) async {
    final related = [
      for (final other in _youTubeUploads)
        if (sameUploadedClip(upload, other)) other,
    ];
    final updated = await showDialog<YouTubeUpload>(
      context: context,
      builder: (_) => YouTubeEditDialog(
        upload: upload,
        targets: related,
        accounts: _youTubeAccounts,
        onSave: (id, title, description, privacy, showOnWfm, thumbnail) =>
            Api.i.updateYouTubeUpload(
          id,
          title: title,
          description: description,
          privacy: privacy,
          showOnWfm: showOnWfm,
          thumbnail: thumbnail,
        ),
      ),
    );
    if (updated != null) _loadYouTube();
  }

  Future<void> _delete(FileEntry e) async {
    if (!await confirm(
      context,
      context.l10n.delete,
      context.l10n.deleteFileBody(e.path),
    )) return;
    try {
      await Api.i.deleteFile(widget.project.id, e.path);
      _load();
    } catch (err) {
      if (mounted) snack(context, err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tight = MediaQuery.sizeOf(context).width < 720;
    final crumbs = _path.isEmpty ? <String>[] : _path.split('/');
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: _sel
              ? Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.select_all),
                      tooltip: l10n.selectAll,
                      onPressed: () => setState(() {
                        for (final e in _items ?? []) {
                          _selPaths.add(e.path);
                        }
                      }),
                    ),
                    Flexible(
                      child: Text(
                        l10n.selectedCount(_selPaths.length),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.download),
                      tooltip: l10n.downloadZip,
                      onPressed: _selPaths.isEmpty ? null : _zipSel,
                    ),
                    if (widget.project.editable) ...[
                      IconButton(
                        icon: const Icon(Icons.drive_file_move_outline),
                        tooltip: l10n.moveSelected,
                        onPressed: _selPaths.isEmpty ? null : _bulkMove,
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: l10n.deleteSelected,
                        onPressed: _selPaths.isEmpty ? null : _bulkDelete,
                      ),
                    ],
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: _exitSel,
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            InkWell(
                              onTap: () => _go(''),
                              child: const Icon(Icons.home_outlined, size: 20),
                            ),
                            for (var i = 0; i < crumbs.length; i++) ...[
                              const Icon(Icons.chevron_right, size: 18),
                              InkWell(
                                onTap: () =>
                                    _go(crumbs.sublist(0, i + 1).join('/')),
                                child: Text(
                                  crumbs[i],
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (_usage >= 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          Api.i.user?.quotaBytes != null &&
                                  Api.i.user!.quotaBytes > 0
                              ? l10n.storageUsed(
                                  fmtBytes(_usage),
                                  fmtBytes(Api.i.user!.quotaBytes),
                                )
                              : fmtBytes(_usage),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    IconButton(
                      icon: const Icon(Icons.checklist),
                      tooltip: l10n.selectFiles,
                      onPressed: () => setState(() => _sel = true),
                    ),
                    IconButton(
                      icon: Icon(
                        _view == 0 ? Icons.grid_view : Icons.view_list,
                      ),
                      tooltip: _view == 0 ? l10n.gridView : l10n.listView,
                      onPressed: () => _setView(_view == 0 ? 1 : 0),
                    ),
                    if (widget.project.editable)
                      IconButton(
                        icon: const Icon(Icons.create_new_folder_outlined),
                        tooltip: l10n.newFolder,
                        onPressed: _mkdir,
                      ),
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      tooltip: l10n.refresh,
                      onPressed: _load,
                    ),
                    if (widget.project.editable)
                      tight
                          ? IconButton(
                              icon: const Icon(Icons.upload_file),
                              tooltip: l10n.upload,
                              onPressed: _upload,
                            )
                          : FilledButton.tonalIcon(
                              onPressed: _upload,
                              icon: const Icon(Icons.upload_file, size: 18),
                              label: Text(l10n.upload),
                            ),
                  ],
                ),
        ),
        _progress(),
        const Divider(height: 1),
        Expanded(
          child: _err.isNotEmpty
              ? errorView(context, _err, _load)
              : _items == null
                  ? const Center(child: CircularProgressIndicator())
                  : _items!.isEmpty
                      ? Center(
                          child: Text(
                            widget.project.editable
                                ? l10n.emptyFolderUpload
                                : l10n.emptyFolder,
                          ),
                        )
                      : _view == 1
                          ? GridView.extent(
                              key: PageStorageKey(
                                  'files-grid-${widget.project.id}-$_path'),
                              maxCrossAxisExtent: 220,
                              childAspectRatio: 1.5,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              padding: const EdgeInsets.all(12),
                              children: [
                                for (final e in _items!) _cell(context, l10n, e)
                              ],
                            )
                          : ListView.separated(
                              key: PageStorageKey(
                                  'files-list-${widget.project.id}-$_path'),
                              itemCount: _items!.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (c, i) => _tile(c, l10n, _items![i]),
                            ),
        ),
      ],
    );
  }

  Widget _thumb(FileEntry e, {double? h, double? w}) => Image.network(
        Api.i.thumbUrl(widget.project.id, e.path),
        headers: Api.i.imageHeaders,
        height: h,
        width: w,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            Icon(fileIcon(e), size: h == null ? 40 : 20),
      );

  void _preview(FileEntry e) =>
      MediaPreview.show(context, widget.project.id, e);

  Widget _menu(BuildContext c, AppLocalizations l10n, FileEntry e) =>
      PopupMenuButton<String>(
        onSelected: (v) async {
          switch (v) {
            case 'zip':
              try {
                await openExternal(Api.i.zipUrl(widget.project.id, [e.path]));
              } catch (err) {
                if (c.mounted) snack(c, err);
              }
            case 'download':
              try {
                await openExternal(
                  Api.i.downloadUrl(widget.project.id, e.path, dl: true),
                );
              } catch (err) {
                if (c.mounted) snack(c, err);
              }
            case 'upload':
              _uploadToYouTube(e);
            case 'youtube-copy':
              final copyUpload = _publishedYouTubeUpload(e);
              if (copyUpload != null) copyYouTubeVideoLink(c, copyUpload);
            case 'youtube-edit':
              final editUpload = _publishedYouTubeUpload(e);
              if (editUpload != null) _editYouTubeVideo(editUpload);
            case 'rename':
              _rename(e);
            case 'delete':
              _delete(e);
          }
        },
        itemBuilder: (_) {
          final youTubeUpload = _publishedYouTubeUpload(e);
          final uploadable = !e.isDir &&
              _youTubeConfigured &&
              e.path.startsWith('Exports/') &&
              youTubeUploadable(e.name);
          return [
            if (e.isDir)
              PopupMenuItem(value: 'zip', child: Text(l10n.downloadZip))
            else
              PopupMenuItem(value: 'download', child: Text(l10n.download)),
            if (uploadable)
              PopupMenuItem(value: 'upload', child: Text(l10n.upload)),
            if (uploadable && youTubeUpload != null) ...[
              PopupMenuItem(
                value: 'youtube-edit',
                child: Text(l10n.youTubeEditVideo),
              ),
              PopupMenuItem(
                value: 'youtube-copy',
                child: Text(l10n.youTubeCopyLink),
              ),
            ],
            if (widget.project.editable) ...[
              PopupMenuItem(value: 'rename', child: Text(l10n.rename)),
              PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
            ],
          ];
        },
      );

  Widget _tile(BuildContext c, AppLocalizations l10n, FileEntry e) => ListTile(
        leading: _sel
            ? Checkbox(
                value: _selPaths.contains(e.path),
                onChanged: (_) => _toggleSel(e),
              )
            : SizedBox(
                width: 40,
                height: 40,
                child: e.isDir || !thumbable(e.name)
                    ? Icon(fileIcon(e))
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: _thumb(e, h: 40, w: 40),
                      ),
              ),
        title: Text(e.name),
        subtitle: e.isDir ? null : Text(_fileInfo(l10n, e)),
        onTap: _sel
            ? () => _toggleSel(e)
            : e.isDir
                ? () => _go(e.path)
                : (thumbable(e.name) || playableMedia(e.name))
                    ? () => _preview(e)
                    : null,
        trailing: _sel || (e.isDir && !widget.project.editable)
            ? null
            : _menu(c, l10n, e),
      );

  Widget _cell(BuildContext c, AppLocalizations l10n, FileEntry e) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _sel
              ? () => _toggleSel(e)
              : e.isDir
                  ? () => _go(e.path)
                  : (thumbable(e.name) || playableMedia(e.name))
                      ? () => _preview(e)
                      : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(fileIcon(e)),
                    const Spacer(),
                    if (_sel)
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: Checkbox(
                          value: _selPaths.contains(e.path),
                          onChanged: (_) => _toggleSel(e),
                        ),
                      )
                    else if (!e.isDir || widget.project.editable)
                      _menu(c, l10n, e),
                  ],
                ),
                if (!e.isDir && thumbable(e.name))
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: _thumb(e, w: double.infinity),
                    ),
                  )
                else
                  const Spacer(),
                Text(e.name, overflow: TextOverflow.ellipsis),
                if (!e.isDir)
                  Text(
                    _fileInfo(l10n, e),
                    style: Theme.of(c).textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ),
      );
}

class RendersTab extends StatefulWidget {
  final Project project;
  const RendersTab({super.key, required this.project});
  @override
  State<RendersTab> createState() => _RendersTabState();
}

class _RendersTabState extends State<RendersTab> {
  static const _page = 50;
  List<RenderJob>? _jobs;
  List<FileEntry>? _exports;
  bool _more = false;
  Timer? _timer;
  final _prev = <String, (double, int)>{};
  final _eta = <String, int>{};

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_jobs?.any((j) => j.active) ?? false) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final shown = _jobs?.length ?? _page;
      final renders = Api.i.renders(
        widget.project.id,
        limit: shown < _page ? _page : shown,
      );
      final files = Api.i.files(widget.project.id, 'Exports');
      final j = await renders;
      final exportFiles = await files;
      if (mounted) {
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final job in j) {
          if (!job.active) continue;
          final prev = _prev[job.id];
          if (prev != null &&
              job.progress > prev.$1 &&
              now > prev.$2 &&
              job.progress > 0) {
            final rate = (job.progress - prev.$1) / ((now - prev.$2) / 1000);
            if (rate > 0) {
              _eta[job.id] = ((1 - job.progress) / rate).round();
            }
          }
          _prev[job.id] = (job.progress, now);
        }
        setState(() {
          _jobs = j;
          _exports = exportFiles;
          _more = j.length >= (shown < _page ? _page : shown);
        });
      }
    } catch (_) {}
  }

  Future<void> _loadMore() async {
    try {
      final j = await Api.i.renders(widget.project.id, offset: _jobs!.length);
      if (mounted) {
        setState(() {
          _jobs = [...?_jobs, ...j];
          _more = j.length >= _page;
        });
      }
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _cancel(RenderJob j) async {
    try {
      await Api.i.cancelRender(j.id);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _retry(RenderJob j) async {
    final theme = _theme(context);
    try {
      final next = await Api.i.retryRender(j.id);
      if (next.mode == 'device' && mounted) {
        await _openCraft(
          context,
          Api.i.renderUrl(widget.project.id, next.id, theme: theme),
        );
      }
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _delete(RenderJob j) async {
    if (!await confirm(
      context,
      context.l10n.delete,
      context.l10n.deleteRenderBody(j.outputName),
    )) {
      return;
    }
    try {
      await Api.i.deleteRender(j.id);
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<FileEntry?> _output(RenderJob j) async {
    final files = await Api.i.files(widget.project.id, 'Exports');
    final file = j.outputFile(files, _jobs ?? const []);
    if (file == null && mounted) {
      snack(context, context.l10n.renderOutputMissing);
    }
    return file;
  }

  Future<void> _download(RenderJob j) async {
    try {
      final file = await _output(j);
      if (file == null) return;
      await openExternal(
        Api.i.downloadUrl(widget.project.id, file.path, dl: true),
      );
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _play(RenderJob j) async {
    try {
      final file = await _output(j);
      if (file == null || !mounted) return;
      await MediaPreview.show(context, widget.project.id, file);
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final jobs = _jobs;
    final active = jobs?.any((j) => j.active) ?? false;
    return Scaffold(
      floatingActionButton: widget.project.editable
          ? FloatingActionButton.extended(
              tooltip: active ? l10n.renderAlreadyActive : null,
              onPressed: active
                  ? null
                  : () async {
                      final queued = await showDialog<bool>(
                        context: context,
                        builder: (_) => RenderDialog(project: widget.project),
                      );
                      if (queued == true) _load();
                    },
              icon: const Icon(Icons.add),
              label: Text(l10n.newRender),
            )
          : null,
      body: jobs == null
          ? const Center(child: CircularProgressIndicator())
          : jobs.isEmpty
              ? Center(child: Text(l10n.noRenders))
              : ListView.builder(
                  itemCount: jobs.length + (_more ? 1 : 0),
                  itemBuilder: (c, i) {
                    if (i >= jobs.length) {
                      return Center(
                        child: TextButton(
                          onPressed: _loadMore,
                          child: Text(l10n.loadMore),
                        ),
                      );
                    }
                    final j = jobs[i];
                    final failed = j.status == 'failed';
                    final output =
                        _exports == null ? null : j.outputFile(_exports!, jobs);
                    final missing = j.status == 'done' &&
                        _exports != null &&
                        output == null;
                    final bad = failed || missing;
                    return ListTile(
                      leading: Icon(
                        missing
                            ? Icons.error_outline
                            : switch (j.status) {
                                'done' => Icons.check_circle_outline,
                                'failed' => Icons.error_outline,
                                'canceled' => Icons.cancel_outlined,
                                'queued' => Icons.schedule,
                                _ => Icons.timelapse,
                              },
                        color: bad
                            ? Theme.of(c).colorScheme.error
                            : j.status == 'done'
                                ? Theme.of(c).colorScheme.primary
                                : null,
                      ),
                      title: Text(j.outputName),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              if (missing)
                                l10n.renderOutputMissing
                              else if (j.active && j.statusText.isNotEmpty)
                                j.statusText
                              else
                                j.status,
                              fmtAgo(l10n, j.createdAt),
                              if (j.status == 'running' &&
                                  (_eta[j.id] ?? 0) > 0)
                                l10n.etaLeft(fmtDur(_eta[j.id]!)),
                            ].join('  ·  '),
                            style: bad
                                ? TextStyle(
                                    color: Theme.of(c).colorScheme.error)
                                : null,
                          ),
                          if (j.status == 'running' || j.status == 'queued')
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: LinearProgressIndicator(
                                value: j.status == 'running' ? j.progress : 0,
                              ),
                            ),
                          if (j.error.isNotEmpty)
                            Text(
                              j.error,
                              style: TextStyle(
                                color: Theme.of(c).colorScheme.error,
                              ),
                            ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (j.status == 'done' && !missing) ...[
                            if (output != null && playableMedia(output.name))
                              IconButton(
                                icon: const Icon(Icons.play_arrow),
                                tooltip: l10n.play,
                                onPressed: () => _play(j),
                              ),
                            IconButton(
                              icon: const Icon(Icons.download),
                              tooltip: l10n.download,
                              onPressed: () => _download(j),
                            ),
                          ],
                          if (j.active && widget.project.editable)
                            IconButton(
                              icon: const Icon(Icons.stop),
                              tooltip: l10n.cancel,
                              onPressed: () => _cancel(j),
                            ),
                          if (!j.active && widget.project.editable) ...[
                            IconButton(
                              icon: const Icon(Icons.refresh),
                              tooltip: l10n.retry,
                              onPressed: () => _retry(j),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: l10n.delete,
                              onPressed: () => _delete(j),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}

Set<String> unavailableServerFormats(
  RenderInfo? info,
  Iterable<String> formatIds,
) {
  final formats = info?.serverFormats ?? const <RenderFormat>[];
  if (formats.isEmpty) return const {};
  return {
    for (final id in formatIds)
      if (!formats.any((f) => f.id == id && f.available)) id,
  };
}

class RenderDialog extends StatefulWidget {
  final Project project;
  const RenderDialog({super.key, required this.project});
  @override
  State<RenderDialog> createState() => _RenderDialogState();
}

class _RenderDialogState extends State<RenderDialog> {
  static const _formats = {
    'h264': 'H.264 (MP4)',
    'hevc': 'HEVC (MP4)',
    'prores': 'ProRes',
    'dnxhr': 'DNxHR',
    'apv': 'APV',
    'mjpeg': 'MJPEG',
    'mxf-op1a': 'MXF OP1a',
    'mxf-opatom': 'MXF OP-Atom',
    'png': 'PNG sequence',
    'tiff': 'TIFF sequence',
    'bmp': 'BMP sequence',
    'jpg': 'JPEG sequence',
    'tga': 'TGA sequence',
    'dpx': 'DPX sequence',
    'exr': 'EXR sequence',
    'gif': 'GIF',
    'wav': 'WAV',
    'aiff': 'AIFF',
    'aac': 'AAC',
    'mp3': 'MP3',
    'flac': 'FLAC',
  };

  RenderInfo? _info;
  String? _infoError;
  int? _seq;
  String _mode = isDesktop ? 'client' : (isMobile ? 'server' : 'device');
  final _out = TextEditingController(text: 'export');
  String _format = 'h264';
  (int, int)? _res;
  String _range = 'entire';
  final _rangeStart = TextEditingController();
  final _rangeEnd = TextEditingController();
  bool _audio = true;
  final _preset = TextEditingController();
  bool _busy = false;
  final _quality = TextEditingController();
  final _bitrate = TextEditingController();
  final _crf = TextEditingController();
  final _flacLevel = TextEditingController();
  final _scale = TextEditingController();
  final _loudness = TextEditingController();
  final _extra = TextEditingController();
  String? _bitrateMode, _audioCodec, _hardware;
  String? _h264Profile, _proresProfile, _dnxProfile, _apvProfile, _mxfCodec;
  String? _exrCompression, _captionSidecar;
  bool _h264Intra = false, _burnCaptions = false, _alpha = false;
  bool _clientLowImpact = Prefs.i.getBool('clientRenderLowImpact') ?? false;

  @override
  void initState() {
    super.initState();
    Api.i.renderInfo(widget.project.id).then((i) {
      if (mounted) {
        setState(() {
          _info = i;
          if (i.sequences.length == 1) _seq = i.sequences.first.id;
          if (i.serverRender && !isDesktop) _mode = 'server';
        });
      }
    }).catchError((e) {
      if (mounted) setState(() => _infoError = '$e');
    });
  }

  @override
  void dispose() {
    for (final c in [
      _out,
      _rangeStart,
      _rangeEnd,
      _preset,
      _quality,
      _bitrate,
      _crf,
      _flacLevel,
      _scale,
      _loudness,
      _extra,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic>? _params() {
    final l10n = context.l10n;
    final p = <String, dynamic>{'format': _format};
    if (_res != null) {
      p['width'] = _res!.$1;
      p['height'] = _res!.$2;
    }
    if (_range != 'entire') p['range'] = _range;
    if (_range == 'custom') {
      final s = double.tryParse(_rangeStart.text.trim());
      final e = double.tryParse(_rangeEnd.text.trim());
      if (s == null || e == null) {
        snack(context, l10n.rangeNeedTimes);
        return null;
      }
      p['startSeconds'] = s;
      p['endSeconds'] = e;
    }
    if (!_audio) p['audio'] = false;
    if (_mode == 'client' && _clientLowImpact) p['clientLowImpact'] = true;
    if (_preset.text.trim().isNotEmpty) p['preset'] = _preset.text.trim();
    void num(String key, TextEditingController c, {bool dbl = false}) {
      final v =
          dbl ? double.tryParse(c.text.trim()) : int.tryParse(c.text.trim());
      if (v != null) p[key] = v;
    }

    num('quality', _quality);
    num('bitrateKbps', _bitrate);
    num('crf', _crf);
    num('flacLevel', _flacLevel);
    num('scale', _scale, dbl: true);
    num('loudnessLufs', _loudness, dbl: true);
    if (_bitrateMode != null) p['bitrateMode'] = _bitrateMode;
    if (_audioCodec != null) p['audioCodec'] = _audioCodec;
    if (_hardware != null) p['hardwareEncoding'] = _hardware;
    if (_h264Profile != null) p['h264Profile'] = _h264Profile;
    if (_proresProfile != null) p['proresProfile'] = _proresProfile;
    if (_dnxProfile != null) p['dnxProfile'] = _dnxProfile;
    if (_apvProfile != null) p['apvProfile'] = _apvProfile;
    if (_mxfCodec != null) p['mxfVideoCodec'] = _mxfCodec;
    if (_exrCompression != null) p['exrCompression'] = _exrCompression;
    if (_captionSidecar != null) p['captionSidecar'] = _captionSidecar;
    if (_h264Intra) p['h264IntraOnly'] = true;
    if (_burnCaptions) p['burnCaptions'] = true;
    if (_alpha) p['alpha'] = true;
    if (_extra.text.trim().isNotEmpty) {
      final Object? v;
      try {
        v = jsonDecode(_extra.text.trim());
      } on FormatException {
        snack(context, l10n.invalidJson);
        return null;
      }
      if (v is! Map) {
        snack(context, l10n.invalidJson);
        return null;
      }
      p.addAll(Map<String, dynamic>.from(v));
    }
    return p;
  }

  Future<String?> _outputName() async {
    final name = _out.text.trim().isEmpty ? 'export' : _out.text.trim();
    Set<String> taken;
    try {
      taken = {
        for (final j in await Api.i.renders(widget.project.id)) j.outputName,
        for (final f in await Api.i.files(widget.project.id, 'Exports'))
          if (!f.isDir && f.name.contains('.'))
            f.name.substring(0, f.name.lastIndexOf('.')),
      };
    } catch (e) {
      if (mounted) snack(context, e);
      return null;
    }
    if (!taken.contains(name)) return name;
    var i = 1;
    var next = '$name($i)';
    while (taken.contains(next)) {
      next = '$name(${++i})';
    }
    if (!mounted) return null;
    final overwrite = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.renderNameTaken),
        content: Text(ctx.l10n.renderNameTakenBody(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.l10n.useOtherName(next)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.l10n.overwrite),
          ),
        ],
      ),
    );
    if (overwrite == null) return null;
    return overwrite ? name : next;
  }

  Future<void> _submit() async {
    final params = _params();
    final seq = _seq;
    if (params == null || seq == null) return;
    final output = await _outputName();
    if (output == null || !mounted) return;
    setState(() => _busy = true);
    final theme = _theme(context);
    try {
      await Api.i.mkdir(widget.project.id, 'Exports');
      final job = await Api.i.createRender(widget.project.id, {
        'mode': _mode,
        'sequence': seq,
        'output': output,
        'params': params,
      });
      if (_mode == 'device' && mounted) {
        await _openCraft(
          context,
          Api.i.renderUrl(widget.project.id, job.id, theme: theme),
        );
      }
      if (_mode == 'client') {
        unawaited(
          launchClientRender(Api.i, widget.project.id, job).catchError((_) {}),
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        if (context.mounted) {
          snack(
            context,
            e is ApiException && e.status == 409
                ? context.l10n.renderAlreadyActive
                : e,
          );
        }
        setState(() => _busy = false);
      }
    }
  }

  Widget _drop<T>(
    String label,
    T? value,
    List<(T?, String)> items,
    void Function(T?) set, [
    Set<T> disabled = const {},
    String? hint,
  ]) =>
      DropdownButtonFormField<T>(
        isExpanded: true,
        initialValue: value,
        decoration: dec(label, hint),
        items: [
          for (final (v, label) in items)
            DropdownMenuItem<T>(
              value: v,
              enabled: !disabled.contains(v),
              child: Text(label),
            ),
        ],
        onChanged: set,
      );

  Widget _field(String label, TextEditingController c) =>
      TextField(controller: c, decoration: dec(label));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final info = _info;
    final sequenceName = info?.sequences
        .where((s) => s.id == _seq)
        .map((s) => s.name)
        .firstOrNull;
    final unavailableFormats = _mode == 'server'
        ? unavailableServerFormats(info, _formats.keys)
        : const <String>{};
    final canSubmit = !_busy &&
        info != null &&
        info.project &&
        _seq != null &&
        info.sequences.any((s) => s.id == _seq) &&
        !unavailableFormats.contains(_format);
    return AlertDialog(
      title: Text(l10n.newRender),
      content: SizedBox(
        width: 620,
        height: 560,
        child: _infoError != null
            ? Center(child: Text(_infoError!))
            : info == null
                ? const Center(child: CircularProgressIndicator())
                : !info.project
                    ? Center(child: Text(l10n.openInFilmcraftFirst))
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (info.sequences.isEmpty) Text(l10n.noSequences),
                            _drop<String>(
                              l10n.renderMode,
                              _mode,
                              [
                                (
                                  'device',
                                  '${l10n.renderWeb} (${l10n.unstable})'
                                ),
                                ('server', l10n.renderOnServer),
                                ('client', l10n.renderClient),
                              ],
                              (v) => setState(() => _mode = v ?? 'device'),
                              {
                                if (!info.serverRender) 'server',
                                if (!isDesktop) 'client',
                                if (isMobile) 'device',
                              },
                            ),
                            if (!info.serverRender)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.dns_outlined,
                                      size: 16,
                                      color:
                                          Theme.of(context).colorScheme.outline,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        l10n.renderNoNode,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (!isNativeApp)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.desktop_windows_outlined,
                                      size: 16,
                                      color:
                                          Theme.of(context).colorScheme.outline,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        l10n.renderClientNote,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (_mode == 'device')
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.warning_amber_outlined,
                                      size: 16,
                                      color:
                                          Theme.of(context).colorScheme.error,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        l10n.renderWebUnstable,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (_mode == 'server')
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.memory_outlined,
                                      size: 16,
                                      color:
                                          Theme.of(context).colorScheme.outline,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        info.serverFormats.isEmpty
                                            ? l10n.renderFormatsUnknown
                                            : l10n.renderFormatsAvailableCount(
                                                availableRenderFormats(
                                                  info.serverFormats,
                                                ),
                                                info.serverFormats.length,
                                              ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => showDialog(
                                        context: context,
                                        builder: (_) => RenderFormatsDialog(
                                          title: l10n.serverExportFormats,
                                          formats: info.serverFormats,
                                        ),
                                      ),
                                      child: Text(l10n.exportFormats),
                                    ),
                                  ],
                                ),
                              ),
                            if (unavailableFormats.contains(_format))
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.error_outline,
                                      size: 16,
                                      color:
                                          Theme.of(context).colorScheme.error,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        l10n.renderServerFormatUnavailable(
                                          _formats[_format] ?? _format,
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (_mode == 'client')
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(l10n.renderLowImpact),
                                subtitle: Text(l10n.renderLowImpactHint),
                                value: _clientLowImpact,
                                onChanged: (v) => setState(() {
                                  _clientLowImpact = v;
                                  Prefs.i.set('clientRenderLowImpact', v);
                                }),
                              ),
                            const SizedBox(height: 8),
                            _field(l10n.outputName, _out),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _drop<String>(
                                    l10n.outputFormat,
                                    _format,
                                    [
                                      for (final e in _formats.entries)
                                        (e.key, e.value),
                                    ],
                                    (v) =>
                                        setState(() => _format = v ?? 'h264'),
                                    unavailableFormats,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _drop<(int, int)>(
                                      l10n.resolution,
                                      _res,
                                      [
                                        (null, l10n.matchSource),
                                        ((3840, 2160), '2160p'),
                                        ((1920, 1080), '1080p'),
                                        ((1280, 720), '720p'),
                                        ((854, 480), '480p'),
                                      ],
                                      (v) => setState(() => _res = v)),
                                ),
                              ],
                            ),
                            if (info.sequences.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _drop<int>(
                                l10n.sequence,
                                _seq,
                                [
                                  for (final s in info.sequences) (s.id, s.name)
                                ],
                                (v) => setState(() => _seq = v),
                                const <int>{},
                                l10n.chooseSequence,
                              ),
                            ],
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _drop<String>(
                                      l10n.exportRange,
                                      _range,
                                      [
                                        (
                                          'entire',
                                          sequenceName == null
                                              ? l10n.rangeEntire
                                              : l10n.rangeEntireSequence(
                                                  sequenceName),
                                        ),
                                        ('inOut', l10n.rangeInOut),
                                        ('workArea', l10n.rangeWorkArea),
                                        ('custom', l10n.rangeCustom),
                                      ],
                                      (v) => setState(
                                          () => _range = v ?? 'entire')),
                                ),
                                if (_range == 'custom') ...[
                                  const SizedBox(width: 8),
                                  Expanded(
                                      child:
                                          _field(l10n.rangeStart, _rangeStart)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                      child: _field(l10n.rangeEnd, _rangeEnd)),
                                ],
                              ],
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(l10n.renderAudio),
                              value: _audio,
                              onChanged: (v) => setState(() => _audio = v),
                            ),
                            _field(l10n.preset, _preset),
                            ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              title: Text(l10n.advancedOptions),
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                        child: _field(l10n.quality, _quality)),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child:
                                            _field(l10n.bitrateKbps, _bitrate)),
                                    const SizedBox(width: 8),
                                    Expanded(child: _field(l10n.crf, _crf)),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _drop<String>(
                                        l10n.bitrateMode,
                                        _bitrateMode,
                                        [
                                          (null, l10n.defaultOption),
                                          ('cbr', 'CBR'),
                                          ('vbr1Pass', 'VBR 1-pass'),
                                          ('vbr2Pass', 'VBR 2-pass'),
                                          ('crf', 'CRF'),
                                        ],
                                        (v) => setState(() => _bitrateMode = v),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _drop<String>(
                                        l10n.audioCodec,
                                        _audioCodec,
                                        [
                                          (null, l10n.defaultOption),
                                          ('auto', 'Auto'),
                                          ('aac', 'AAC'),
                                          ('pcm', 'PCM'),
                                          ('flac', 'FLAC'),
                                        ],
                                        (v) => setState(() => _audioCodec = v),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child:
                                            _field(l10n.flacLevel, _flacLevel)),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _drop<String>(
                                        l10n.hardwareEncoding,
                                        _hardware,
                                        [
                                          (null, l10n.defaultOption),
                                          ('auto', 'Auto'),
                                          ('off', 'Off'),
                                        ],
                                        (v) => setState(() => _hardware = v),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child:
                                            _field(l10n.renderScale, _scale)),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child:
                                          _field(l10n.loudnessLufs, _loudness),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _drop<String>(
                                        l10n.h264Profile,
                                        _h264Profile,
                                        [
                                          (null, l10n.defaultOption),
                                          ('baseline', 'Baseline'),
                                          ('main', 'Main'),
                                          ('high', 'High'),
                                          ('high10', 'High 10'),
                                        ],
                                        (v) => setState(() => _h264Profile = v),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _drop<String>(
                                        l10n.proresProfile,
                                        _proresProfile,
                                        [
                                          (null, l10n.defaultOption),
                                          ('proxy', 'Proxy'),
                                          ('lt', 'LT'),
                                          ('standard', 'Standard'),
                                          ('hq', 'HQ'),
                                          ('4444', '4444'),
                                          ('4444xq', '4444 XQ'),
                                        ],
                                        (v) =>
                                            setState(() => _proresProfile = v),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _drop<String>(
                                        l10n.dnxProfile,
                                        _dnxProfile,
                                        [
                                          (null, l10n.defaultOption),
                                          ('lb', 'LB'),
                                          ('sq', 'SQ'),
                                          ('hq', 'HQ'),
                                          ('hqx', 'HQX'),
                                        ],
                                        (v) => setState(() => _dnxProfile = v),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _drop<String>(
                                        l10n.apvProfile,
                                        _apvProfile,
                                        [
                                          (null, l10n.defaultOption),
                                          ('422-10', '422-10'),
                                          ('422-12', '422-12'),
                                          ('444-10', '444-10'),
                                          ('444-12', '444-12'),
                                          ('4444-10', '4444-10'),
                                          ('4444-12', '4444-12'),
                                          ('400-10', '400-10'),
                                        ],
                                        (v) => setState(() => _apvProfile = v),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _drop<String>(
                                        l10n.mxfVideoCodec,
                                        _mxfCodec,
                                        [
                                          (null, l10n.defaultOption),
                                          ('dnxhr', 'DNxHR'),
                                          ('proRes', 'ProRes'),
                                          ('h264', 'H.264'),
                                        ],
                                        (v) => setState(() => _mxfCodec = v),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _drop<String>(
                                        l10n.exrCompression,
                                        _exrCompression,
                                        [
                                          (null, l10n.defaultOption),
                                          ('none', 'None'),
                                          ('rle', 'RLE'),
                                          ('zips', 'ZIPS'),
                                          ('zip', 'ZIP'),
                                        ],
                                        (v) =>
                                            setState(() => _exrCompression = v),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _drop<String>(
                                        l10n.captionSidecar,
                                        _captionSidecar,
                                        [
                                          (null, l10n.defaultOption),
                                          ('srt', 'SRT'),
                                          ('vtt', 'VTT'),
                                        ],
                                        (v) =>
                                            setState(() => _captionSidecar = v),
                                      ),
                                    ),
                                  ],
                                ),
                                _field(l10n.extraParams, _extra),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    FilterChip(
                                      label: Text(l10n.h264IntraOnly),
                                      selected: _h264Intra,
                                      onSelected: (v) =>
                                          setState(() => _h264Intra = v),
                                    ),
                                    FilterChip(
                                      label: Text(l10n.burnCaptions),
                                      selected: _burnCaptions,
                                      onSelected: (v) =>
                                          setState(() => _burnCaptions = v),
                                    ),
                                    FilterChip(
                                      label: Text(l10n.alphaChannel),
                                      selected: _alpha,
                                      onSelected: (v) =>
                                          setState(() => _alpha = v),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: canSubmit ? _submit : null,
          child: Text(_busy ? l10n.queuing : l10n.render),
        ),
      ],
    );
  }
}

class _ShareDialog extends StatefulWidget {
  final Project project;
  const _ShareDialog({required this.project});
  @override
  State<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends State<_ShareDialog> {
  List<Share>? _shares;
  List<ShareLink>? _links;
  List<User>? _targets;
  Map<String, String> _classNames = const {};
  User? _invitee;
  final _tokens = <String, String>{};
  String _level = 'view';
  String _scope = 'renders';
  int _days = 7;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await Api.i.projectShares(widget.project.id);
      setState(() => _shares = v);
    } catch (e) {
      setState(() => _shares = []);
      if (mounted) snack(context, e);
    }
    try {
      final l = await Api.i.projectLinks(widget.project.id);
      setState(() => _links = l);
    } catch (e) {
      setState(() => _links = []);
      if (mounted) snack(context, e);
    }
    try {
      final t = await Api.i.shareTargets();
      setState(() => _targets = t);
    } catch (e) {
      setState(() => _targets = const []);
      if (mounted) snack(context, e);
    }
    try {
      final cs = await Api.i.classes();
      if (mounted) {
        setState(
          () => _classNames = {
            for (final c in cs)
              c.id: c.unmanaged
                  ? context.l10n.unmanagedClass
                  : Privacy.classLabel(context.l10n, c),
          },
        );
      }
    } catch (_) {}
  }

  Future<void> _createLink() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await Api.i.linkCreate(
        widget.project.id,
        _scope,
        expiresAt: _days > 0
            ? DateTime.now().millisecondsSinceEpoch ~/ 1000 + _days * 86400
            : 0,
      );
      _tokens['${r['id']}'] = '${r['token']}';
      await _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  String _linkUrl(ShareLink l) =>
      '${Uri.base.scheme.startsWith('http') ? '${Uri.base.origin}/' : ''}app/link/${_tokens[l.id]}';

  Future<void> _send() async {
    final invitee = _invitee;
    if (invitee == null || _busy) return;
    setState(() => _busy = true);
    try {
      await Api.i.shareProject(widget.project.id, invitee.username, _level);
      setState(() => _invitee = null);
      await _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tight = MediaQuery.sizeOf(context).width < 480;
    final shares = _shares;
    final invitee = DropdownMenu<User>(
      key: ValueKey('share-target-${_invitee?.id ?? ''}'),
      initialSelection: _invitee,
      label: Text(l10n.username),
      enableFilter: true,
      menuHeight: 320,
      expandedInsets: EdgeInsets.zero,
      dropdownMenuEntries: [
        for (final u in _targets ?? const <User>[])
          DropdownMenuEntry(
            value: u,
            label: [
              Privacy.personDetail(l10n, u.id, u.username, u.name),
              if (_classNames[u.classId] != null) _classNames[u.classId]!,
            ].join(' · '),
          ),
      ],
      onSelected: (u) => setState(() => _invitee = u),
    );
    final level = DropdownButton<String>(
      value: _level,
      items: [
        DropdownMenuItem(value: 'view', child: Text(l10n.canView)),
        DropdownMenuItem(value: 'edit', child: Text(l10n.canEdit)),
      ],
      onChanged: (v) => setState(() => _level = v!),
    );
    final send = IconButton(
      icon: const Icon(Icons.send),
      tooltip: l10n.send,
      onPressed: _busy ? null : _send,
    );
    final scope = DropdownButton<String>(
      value: _scope,
      isExpanded: true,
      items: [
        DropdownMenuItem(value: 'renders', child: Text(l10n.scopeRenders)),
        DropdownMenuItem(value: 'project', child: Text(l10n.scopeProject)),
      ],
      onChanged: (v) => setState(() => _scope = v!),
    );
    final days = DropdownButton<int>(
      value: _days,
      isExpanded: true,
      items: [
        DropdownMenuItem(value: 0, child: Text(l10n.expiryNever)),
        DropdownMenuItem(value: 1, child: Text(l10n.expiryDay)),
        DropdownMenuItem(value: 7, child: Text(l10n.expiryWeek)),
        DropdownMenuItem(value: 30, child: Text(l10n.expiryMonth)),
      ],
      onChanged: (v) => setState(() => _days = v!),
    );
    return AlertDialog(
      title: Text(l10n.shareProject),
      insetPadding: EdgeInsets.symmetric(
        horizontal: tight ? 16 : 40,
        vertical: 24,
      ),
      contentPadding: EdgeInsets.fromLTRB(
        tight ? 16 : 24,
        20,
        tight ? 16 : 24,
        24,
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (tight) ...[
                SizedBox(width: double.infinity, child: invitee),
                Row(children: [level, const Spacer(), send]),
              ] else
                Row(
                  children: [
                    Expanded(child: invitee),
                    const SizedBox(width: 8),
                    level,
                    send,
                  ],
                ),
              const SizedBox(height: 8),
              if (shares == null)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                )
              else
                for (final sh in shares)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.person_outline),
                    title: Text(
                      Privacy.person(
                        l10n,
                        sh.inviteeId,
                        sh.inviteeUsername,
                        sh.inviteeName,
                      ),
                    ),
                    subtitle: Text(
                      '${sh.level == 'edit' ? l10n.canEdit : l10n.canView}  ·  ${sh.status == 'pending' ? l10n.pending : sh.status == 'accepted' ? l10n.accepted : l10n.declined}',
                    ),
                    trailing: PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert, size: 20),
                      onSelected: (v) async {
                        try {
                          if (v == 'revoke') {
                            await Api.i.shareRevoke(widget.project.id, sh.id);
                          } else {
                            await Api.i.shareLevel(widget.project.id, sh.id, v);
                          }
                          _load();
                        } catch (e) {
                          if (context.mounted) snack(context, e);
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'view', child: Text(l10n.canView)),
                        PopupMenuItem(value: 'edit', child: Text(l10n.canEdit)),
                        PopupMenuItem(
                          value: 'revoke',
                          child: Text(l10n.revoke),
                        ),
                      ],
                    ),
                  ),
              const Divider(height: 24),
              Row(
                children: [
                  Text(
                    l10n.shareLinks,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.add_link),
                    tooltip: l10n.createLink,
                    onPressed: _busy ? null : _createLink,
                  ),
                ],
              ),
              if (tight) ...[
                scope,
                days,
              ] else
                Row(
                  children: [
                    Expanded(child: scope),
                    const SizedBox(width: 8),
                    Expanded(child: days),
                  ],
                ),
              if (_links != null)
                for (final l in _links!)
                  if (!l.revoked)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.link, size: 20),
                      title: Text(
                        l.scope == 'renders'
                            ? l10n.scopeRenders
                            : l10n.scopeProject,
                      ),
                      subtitle: Text(
                        l.expiresAt > 0
                            ? l10n.linkExpires(fmtTime(l10n, l.expiresAt))
                            : l10n.expiryNever,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_tokens.containsKey(l.id))
                            IconButton(
                              icon: const Icon(Icons.copy, size: 18),
                              tooltip: l10n.copy,
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: _linkUrl(l)),
                                );
                                snack(context, l10n.copied, good: true);
                              },
                            ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18),
                            tooltip: l10n.revoke,
                            onPressed: () async {
                              try {
                                await Api.i.linkRevoke(widget.project.id, l.id);
                                _load();
                              } catch (e) {
                                if (context.mounted) snack(context, e);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.ok),
        ),
      ],
    );
  }
}

class _AssignDialog extends StatefulWidget {
  final Project project;
  const _AssignDialog({required this.project});
  @override
  State<_AssignDialog> createState() => _AssignDialogState();
}

class _AssignDialogState extends State<_AssignDialog> {
  AssignmentInfo? _info;
  List<User>? _students;
  final _picked = <String>{};
  final _maxCtl = TextEditingController(text: '0');
  bool _ready = false, _busy = false;
  bool _withdraw = true, _hidden = false, _lock = false;
  int _dueAt = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _maxCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _info = await Api.i.projectAssignment(widget.project.id);
      if (_info != null) {
        _sync(_info!.assignment);
      } else {
        final t = await Api.i.shareTargets();
        _students = [
          for (final u in t)
            if (u.role == 'student') u,
        ];
      }
    } catch (e) {
      _students ??= const [];
      if (mounted) snack(context, e);
    }
    if (mounted) setState(() => _ready = true);
  }

  void _sync(Assignment a) {
    _withdraw = a.allowWithdraw;
    _hidden = a.hidden;
    _lock = a.locked;
    _dueAt = a.dueAt;
    _maxCtl.text = '${a.maxSubmissions}';
  }

  int get _max => int.tryParse(_maxCtl.text.trim()) ?? 0;

  void _opt(String k, bool v) {
    setState(() {
      if (k == 'allowWithdraw') _withdraw = v;
      if (k == 'hidden') _hidden = v;
      if (k == 'locked') _lock = v;
    });
    if (_info != null) _patch({k: v});
  }

  Future<void> _patch(Map<String, dynamic> body) async {
    try {
      await Api.i.updateAssignment(_info!.assignment.id, body);
      final i = await Api.i.projectAssignment(widget.project.id);
      if (mounted && i != null) {
        setState(() {
          _info = i;
          _sync(i.assignment);
        });
      }
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate:
          _dueAt > 0 ? DateTime.fromMillisecondsSinceEpoch(_dueAt * 1000) : now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365 * 5)),
    );
    if (d == null || !mounted) return;
    final at =
        DateTime(d.year, d.month, d.day, 23, 59).millisecondsSinceEpoch ~/ 1000;
    if (_info == null) {
      setState(() => _dueAt = at);
    } else {
      _patch({'dueAt': at});
    }
  }

  Future<void> _assign() async {
    if (_picked.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await Api.i.assignProject(widget.project.id, {
        'students': _picked.toList(),
        'allowWithdraw': _withdraw,
        'maxSubmissions': _max,
        'dueAt': _dueAt,
        'hidden': _hidden,
        'locked': _lock,
      });
      _picked.clear();
      await _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _unassign() async {
    final l10n = context.l10n;
    if (!await confirm(context, l10n.unassign, l10n.unassignBody)) return;
    try {
      await Api.i.deleteAssignment(_info!.assignment.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.assignProject),
      content: SizedBox(
        width: 420,
        height: 460,
        child: !_ready
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                child: _info != null ? _manage(l10n) : _form(l10n),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        if (_info == null && _ready)
          FilledButton(
            onPressed: _picked.isEmpty || _busy ? null : _assign,
            child: Text(l10n.assign),
          ),
      ],
    );
  }

  Widget _form(AppLocalizations l10n) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 180,
            child: (_students ?? []).isEmpty
                ? Center(child: Text(l10n.noStudents))
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final u in _students!)
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: _picked.contains(u.id),
                          title: Text(
                            Privacy.personDetail(
                                l10n, u.id, u.username, u.name),
                          ),
                          onChanged: (v) => setState(
                            () => v == true
                                ? _picked.add(u.id)
                                : _picked.remove(u.id),
                          ),
                        ),
                    ],
                  ),
          ),
          _options(l10n),
        ],
      );

  Widget _manage(AppLocalizations l10n) {
    final a = _info!.assignment;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _options(l10n),
        const Divider(),
        Text(l10n.submissions, style: Theme.of(context).textTheme.titleSmall),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 200),
          child: _info!.submissions.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(l10n.noStudents),
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in _info!.submissions)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          Privacy.personDetail(
                            l10n,
                            s.studentId,
                            s.studentUsername,
                            s.studentName,
                          ),
                        ),
                        subtitle: Text(
                          a.maxSubmissions > 0
                              ? l10n.attemptsUsed(
                                  a.maxSubmissions,
                                  s.submissions,
                                )
                              : '${s.submissions}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (s.late) ...[
                              tagChip(
                                context,
                                l10n.lateSubmission,
                                tone: ChipTone.bad,
                              ),
                              const SizedBox(width: 4),
                            ],
                            if (s.status != 'draft')
                              tagChip(
                                context,
                                s.status == 'reviewed'
                                    ? l10n.statusReviewed
                                    : l10n.statusSubmitted,
                                tone: s.status == 'reviewed'
                                    ? ChipTone.good
                                    : ChipTone.wait,
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            icon: const Icon(Icons.link_off, size: 18),
            label: Text(l10n.unassign),
            onPressed: _unassign,
          ),
        ),
      ],
    );
  }

  Widget _options(AppLocalizations l10n) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.allowWithdraw),
            value: _withdraw,
            onChanged: (v) => _opt('allowWithdraw', v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.hiddenFromStudents),
            value: _hidden,
            onChanged: (v) => _opt('hidden', v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.lockedForStudents),
            value: _lock,
            onChanged: (v) => _opt('locked', v),
          ),
          Row(
            children: [
              Expanded(child: Text(l10n.maxSubmissions)),
              SizedBox(
                width: 72,
                child: TextField(
                  controller: _maxCtl,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.end,
                  decoration: const InputDecoration(isDense: true),
                  onSubmitted: (_) {
                    if (_info != null) {
                      _patch({'maxSubmissions': _max});
                    }
                  },
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  _dueAt > 0
                      ? '${l10n.dueDate}: ${fmtTime(l10n, _dueAt)}'
                      : l10n.noDueDate,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.event_outlined, size: 20),
                tooltip: l10n.dueDate,
                onPressed: _pickDue,
              ),
              if (_dueAt > 0)
                IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  tooltip: l10n.remove,
                  onPressed: () => _info == null
                      ? setState(() => _dueAt = 0)
                      : _patch({'dueAt': 0}),
                ),
            ],
          ),
        ],
      );
}
