import 'package:flutter/material.dart';
import 'api.dart';
import 'l10n/app_localizations.dart';
import 'main.dart';

class _ProgressDraft {
  final String title;
  final ProgressItem? existing;
  final children = <_ProgressDraft>[];
  _ProgressDraft(this.title, this.existing);
}

List<ProgressItem> progressFromOutline(String text,
    [List<ProgressItem> existing = const []]) {
  final byTitle = <String, List<ProgressItem>>{};
  void collect(List<ProgressItem> items) {
    for (final item in items) {
      byTitle.putIfAbsent(item.title, () => []).add(item);
      collect(item.children);
    }
  }

  collect(existing);
  ProgressItem? match(String title) {
    final matches = byTitle[title];
    if (matches == null || matches.isEmpty) return null;
    return matches.removeAt(0);
  }

  final roots = <_ProgressDraft>[];
  final stack = <_ProgressDraft>[];
  for (final raw in text.split('\n')) {
    var indent = 0;
    var pos = 0;
    while (pos < raw.length && (raw[pos] == ' ' || raw[pos] == '\t')) {
      indent += raw[pos] == '\t' ? 2 : 1;
      pos++;
    }
    final body = raw.substring(pos);
    if (body.trim().isEmpty) continue;
    final title = body.replaceFirst(RegExp(r'^[-*•]\s+'), '').trim();
    if (title.isEmpty) continue;
    var depth = indent ~/ 2;
    if (depth > stack.length) depth = stack.length;
    while (stack.length > depth) {
      stack.removeLast();
    }
    final draft = _ProgressDraft(title, match(title));
    if (depth == 0) {
      roots.add(draft);
    } else {
      stack.last.children.add(draft);
    }
    stack.add(draft);
  }

  List<ProgressItem> build(List<_ProgressDraft> drafts) => [
        for (final draft in drafts)
          ProgressItem(
            id: draft.existing?.id ?? '',
            title: draft.title,
            done: draft.existing?.done ?? false,
            children: build(draft.children),
          )
      ];
  return build(roots);
}

String progressOutline(List<ProgressItem> items) {
  final lines = <String>[];
  void walk(List<ProgressItem> items, int depth) {
    for (final item in items) {
      lines.add('${'  ' * depth}- ${item.title}');
      walk(item.children, depth + 1);
    }
  }

  walk(items, 0);
  return lines.join('\n');
}

class ProgressOutlineDialog extends StatefulWidget {
  final String initial;
  const ProgressOutlineDialog({super.key, required this.initial});
  @override
  State<ProgressOutlineDialog> createState() => _ProgressOutlineDialogState();
}

class _ProgressOutlineDialogState extends State<ProgressOutlineDialog> {
  late final _ctl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final width = MediaQuery.sizeOf(context).width;
    return AlertDialog(
      title: Text(l10n.progressEditorTitle),
      content: SizedBox(
        width: width < 640 ? width - 96 : 560.0,
        height: 420,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l10n.progressEditorHint,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Expanded(
            child: TextField(
              controller: _ctl,
              expands: true,
              maxLines: null,
              minLines: null,
              textAlignVertical: TextAlignVertical.top,
              decoration: dec(l10n.progressStages),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(
            onPressed: () => Navigator.pop(context, _ctl.text),
            child: Text(l10n.save)),
      ],
    );
  }
}

class ProjectProgressTab extends StatefulWidget {
  final Project project;
  const ProjectProgressTab({super.key, required this.project});
  @override
  State<ProjectProgressTab> createState() => _ProjectProgressTabState();
}

class _ProjectProgressTabState extends State<ProjectProgressTab> {
  List<ProgressItem>? _items;
  String _err = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await Api.i.projectProgress(widget.project.id);
      if (mounted) {
        setState(() {
          _items = items;
          _err = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    }
  }

  Future<void> _toggle(ProgressItem item) async {
    if (_busy || !widget.project.editable) return;
    setState(() => _busy = true);
    try {
      final items = await Api.i
          .setProgressDone(widget.project.id, item.id, item.checkState != true);
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) snack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveItems(List<ProgressItem> items) async {
    setState(() => _busy = true);
    try {
      final saved = await Api.i.saveProjectProgress(widget.project.id, items);
      if (mounted) setState(() => _items = saved);
    } catch (e) {
      if (mounted) snack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editStages() async {
    final text = await showDialog<String>(
        context: context,
        builder: (_) =>
            ProgressOutlineDialog(initial: progressOutline(_items ?? [])));
    if (text == null || !mounted) return;
    await _saveItems(progressFromOutline(text, _items ?? []));
  }

  Future<void> _useTemplate() async {
    try {
      final template = await Api.i.progressTemplate();
      if (mounted) await _saveItems(template);
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Widget _progressItem(ProgressItem item, int depth, bool editable) {
    final state = item.checkState;
    final complete = state == true;
    return Column(children: [
      Padding(
        padding: EdgeInsets.only(left: depth * 22.0),
        child: Row(children: [
          Checkbox(
            value: state,
            tristate: item.children.isNotEmpty,
            onChanged: editable && !_busy ? (_) => _toggle(item) : null,
          ),
          Expanded(
            child: Text(item.title,
                style: TextStyle(
                  fontWeight: depth == 0 ? FontWeight.bold : FontWeight.normal,
                  decoration: complete
                      ? TextDecoration.lineThrough
                      : TextDecoration.none,
                  color: complete
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : null,
                )),
          ),
        ]),
      ),
      for (final child in item.children)
        _progressItem(child, depth + 1, editable),
    ]);
  }

  Widget _empty(AppLocalizations l10n, bool editable) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.checklist_outlined, size: 48),
          const SizedBox(height: 12),
          Text(l10n.progressEmpty,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(l10n.progressEmptyBody, textAlign: TextAlign.center),
          if (editable) ...[
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                onPressed: _busy ? null : _useTemplate,
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: Text(l10n.useMyTemplate),
              ),
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _editStages,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(l10n.editStages),
              ),
            ]),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final editable = widget.project.editable;
    if (_err.isNotEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_err, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: _load, child: Text(l10n.retry)),
        ]),
      );
    }
    final items = _items;
    if (items == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty) return _empty(l10n, editable);
    final total = items.fold(0, (n, e) => n + e.leafCount);
    final done = items.fold(0, (n, e) => n + e.doneLeafCount);
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(l10n.progress,
                      style: Theme.of(context).textTheme.titleMedium)),
              if (editable)
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  tooltip: l10n.editStages,
                  onPressed: _busy ? null : _editStages,
                ),
            ]),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: total == 0 ? 0 : done / total),
            const SizedBox(height: 8),
            Text(l10n.progressCount(done, total),
                style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(children: [
            for (final item in items) _progressItem(item, 0, editable),
          ]),
        ),
      ),
    ]);
  }
}

class ProgressTemplatePage extends StatefulWidget {
  const ProgressTemplatePage({super.key});
  @override
  State<ProgressTemplatePage> createState() => _ProgressTemplatePageState();
}

class _ProgressTemplatePageState extends State<ProgressTemplatePage> {
  final _ctl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String _err = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final items = await Api.i.progressTemplate();
      if (mounted) {
        setState(() {
          _ctl.text = progressOutline(items);
          _loading = false;
          _err = '';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await Api.i.saveProgressTemplate(progressFromOutline(_ctl.text));
      if (mounted) {
        snack(context, context.l10n.settingsSaved, good: true);
        Navigator.of(context).maybePop();
      }
    } catch (e) {
      if (mounted) snack(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.progressTemplate),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: _saving || _loading || _err.isNotEmpty ? null : _save,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(l10n.save),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _err.isNotEmpty
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_err, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                        onPressed: () {
                          setState(() {
                            _loading = true;
                            _err = '';
                          });
                          _load();
                        },
                        child: Text(l10n.retry)),
                  ]),
                )
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.progressTemplateEditorHint,
                            style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(height: 12),
                        Expanded(
                          child: TextField(
                            controller: _ctl,
                            expands: true,
                            maxLines: null,
                            minLines: null,
                            textAlignVertical: TextAlignVertical.top,
                            decoration: dec(l10n.progressStages),
                          ),
                        ),
                      ]),
                ),
    );
  }
}
