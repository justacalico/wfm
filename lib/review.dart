import 'package:flutter/material.dart';

import 'api.dart';
import 'l10n/app_localizations.dart';
import 'main.dart';
import 'platform.dart';
import 'privacy.dart';
import 'projects.dart';
import 'util.dart';

class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key});
  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  List<ReviewItem>? _turnedIn;
  List<ReviewItem>? _finalCuts;
  String _err = '';
  String _teacher = '';

  bool get _showTurnedIn => Api.i.user?.role == 'teacher';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Future.wait([
        if (_showTurnedIn)
          Api.i.turnedInReview()
        else
          Future.value(<ReviewItem>[]),
        Api.i.finalCutReview(),
      ]);
      if (mounted) {
        setState(() {
          _turnedIn = res[0];
          _finalCuts = res[1];
          _err = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    }
  }

  String _classLabel(AppLocalizations l10n, ReviewItem item) {
    if (item.classId.isEmpty) return l10n.noClass;
    if (item.classUnmanaged) return l10n.unmanagedClass;
    return Privacy.schoolClass(l10n, item.classId, item.className);
  }

  List<ReviewItem> _filtered(List<ReviewItem> items) => [
        for (final item in items)
          if (_teacher.isEmpty || item.teacherId == _teacher) item,
      ];

  Project _project(ReviewItem item) => Project.fromJson({
        'id': item.projectId,
        'name': item.projectName,
        'displayName': item.projectName,
        'ownerId': item.studentId,
        'ownerName': item.studentLabel,
        'access': 'view',
        'status': item.status.isEmpty ? 'draft' : item.status,
        'submittedAt': item.submittedAt,
        'finalState': item.finalState,
        'finalAt': item.finalAt,
        'submissionExportPath': item.exportPath,
      });

  void _openProject(ReviewItem item) {
    final project = _project(item);
    final shell = context.findAncestorStateOfType<ShellState>();
    if (shell != null) {
      shell.openProject(project);
    } else {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => ProjectPage(project: project)));
    }
  }

  Future<void> _openExport(ReviewItem item) async {
    try {
      await openExternal(
        Api.i.downloadUrl(item.projectId, item.exportPath, dl: true),
      );
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _review(ReviewItem item, String status, bool finalCut) async {
    try {
      if (finalCut) {
        await Api.i.reviewFinalCut(item.projectId, status);
      } else {
        await Api.i.reviewProject(item.projectId, status);
      }
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Widget _actions(ReviewItem item, bool finalCut) {
    final waiting =
        finalCut ? item.finalState == 'final' : item.status == 'submitted';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (item.exportPath.isNotEmpty)
          IconButton(
            icon: const Icon(Icons.download_outlined, size: 20),
            tooltip: context.l10n.reviewExport,
            onPressed: () => _openExport(item),
          ),
        if (waiting) ...[
          IconButton(
            icon: const Icon(Icons.check_circle_outline, size: 20),
            tooltip: context.l10n.markReviewed,
            onPressed: () =>
                _review(item, finalCut ? 'approved' : 'reviewed', finalCut),
          ),
          IconButton(
            icon: const Icon(Icons.undo_outlined, size: 20),
            tooltip: context.l10n.returnToDraft,
            onPressed: () => _review(item, 'draft', finalCut),
          ),
        ],
      ],
    );
  }

  Widget _itemTile(AppLocalizations l10n, ReviewItem item, bool finalCut) {
    final status = finalCut
        ? (item.finalState == 'approved'
            ? l10n.finalCutApproved
            : l10n.finalCut)
        : item.status == 'reviewed'
            ? l10n.statusReviewed
            : l10n.statusSubmitted;
    final when = finalCut ? item.finalAt : item.submittedAt;
    return ListTile(
      dense: true,
      title: Text(Privacy.project(l10n, item.projectId, item.projectName)),
      subtitle: Text(
        [
          Privacy.person(
            l10n,
            item.studentId,
            item.studentUsername,
            item.studentName,
          ),
          if (!finalCut && item.assignmentName.isNotEmpty) item.assignmentName,
          if (when > 0) fmtAgo(l10n, when),
          if (item.exportPath.isNotEmpty) item.fileName,
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (item.late) ...[
            tagChip(context, l10n.lateSubmission, tone: ChipTone.bad),
            const SizedBox(width: 6),
          ],
          tagChip(
            context,
            status,
            tone: (finalCut
                    ? item.finalState == 'approved'
                    : item.status == 'reviewed')
                ? ChipTone.good
                : ChipTone.wait,
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 156,
            child: Align(
              alignment: Alignment.centerRight,
              child: _actions(item, finalCut),
            ),
          ),
        ],
      ),
      onTap: () => _openProject(item),
    );
  }

  Widget _list(List<ReviewItem>? items, bool finalCut) {
    final l10n = context.l10n;
    if (_err.isNotEmpty) return errorView(context, _err, _load);
    if (items == null) return const Center(child: CircularProgressIndicator());
    final filtered = _filtered(items);
    if (filtered.isEmpty) return Center(child: Text(l10n.noReviewItems));
    final groups = <String, List<ReviewItem>>{};
    for (final item in filtered) {
      groups.putIfAbsent(item.classId, () => []).add(item);
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final group in groups.entries)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              initiallyExpanded: groups.length == 1,
              leading: const Icon(Icons.class_outlined),
              title: Text(_classLabel(l10n, group.value.first)),
              subtitle: Text(l10n.reviewItemCount(group.value.length)),
              children: [
                for (final item in group.value) _itemTile(l10n, item, finalCut),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = [...?_turnedIn, ...?_finalCuts];
    final teachers = <String, String>{
      for (final item in items)
        if (item.teacherId.isNotEmpty) item.teacherId: item.teacherName,
    };
    if (_teacher.isNotEmpty && !teachers.containsKey(_teacher)) _teacher = '';
    final tight = MediaQuery.sizeOf(context).width < 720;
    final showTurnedIn = _showTurnedIn;
    return Scaffold(
      appBar: tight ? null : AppBar(title: Text(l10n.navForReview)),
      body: Column(
        children: [
          if (teachers.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: DropdownButtonFormField<String>(
                initialValue: _teacher,
                decoration: dec(l10n.teacherFilter),
                items: [
                  DropdownMenuItem(value: '', child: Text(l10n.allTeachers)),
                  for (final teacher in teachers.entries)
                    DropdownMenuItem(
                      value: teacher.key,
                      child: Text(
                        Privacy.user(l10n, teacher.key, teacher.value),
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _teacher = v ?? ''),
              ),
            ),
          if (!showTurnedIn)
            Expanded(child: _list(_finalCuts, true))
          else
            Expanded(
              child: DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: [
                        Tab(text: l10n.turnedIn),
                        Tab(text: l10n.finalCuts),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _list(_turnedIn, false),
                          _list(_finalCuts, true),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
