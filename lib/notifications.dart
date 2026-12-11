import 'package:flutter/material.dart';

import 'api.dart';
import 'main.dart';
import 'projects.dart';
import 'privacy.dart';
import 'l10n/app_localizations.dart';
import 'announcements.dart';
import 'shared.dart';
import 'util.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  List<AppNotification>? _list;
  int _unread = 0;
  String _err = '';
  bool _more = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final (v, unread) = await Api.i.notifications();
      setState(() {
        _list = v;
        _unread = unread;
        _err = '';
        _more = v.length >= 50;
      });
      if (mounted) {
        context.findAncestorStateOfType<ShellState>()?.refreshNotifs();
      }
    } catch (e) {
      setState(() => _err = '$e');
    }
  }

  Future<void> _loadMore() async {
    final list = _list;
    if (list == null || list.isEmpty) return;
    try {
      final (v, unread) = await Api.i.notifications(
        before: list.last.createdAt,
      );
      setState(() {
        _list = [...list, ...v];
        _unread = unread;
        _more = v.length >= 50;
      });
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _readAll() async {
    try {
      await Api.i.notificationsReadAll();
      _load();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _deleteAll() async {
    if (!await confirm(
      context,
      context.l10n.deleteAllNotifications,
      context.l10n.deleteAllNotificationsConfirm,
    )) {
      return;
    }
    try {
      await Api.i.notificationsDeleteAll();
      if (!mounted) return;
      setState(() {
        _list = [];
        _unread = 0;
        _more = false;
      });
      context.findAncestorStateOfType<ShellState>()?.refreshNotifs();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<void> _toggleRead(AppNotification n) async {
    final unread = n.readAt != 0;
    try {
      if (unread) {
        await Api.i.notificationUnread(n.id);
      } else {
        await Api.i.notificationRead(n.id);
      }
      if (!mounted) return;
      setState(() {
        if (unread) {
          n.readAt = 0;
          _unread++;
        } else {
          n.readAt = 1;
          if (_unread > 0) _unread--;
        }
      });
      context.findAncestorStateOfType<ShellState>()?.refreshNotifs();
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  Future<bool> _dismiss(AppNotification n) async {
    try {
      await Api.i.notificationDelete(n.id);
      return true;
    } catch (e) {
      if (mounted) snack(context, e);
      return false;
    }
  }

  void _remove(AppNotification n) {
    setState(() {
      _list?.remove(n);
      if (n.readAt == 0 && _unread > 0) _unread--;
    });
    context.findAncestorStateOfType<ShellState>()?.refreshNotifs();
  }

  String _text(AppLocalizations l10n, AppNotification n) => notifText(l10n, n);

  IconData _icon(AppNotification n) => notifIcon(n.kind);

  Future<void> _tap(AppNotification n) async {
    if (n.readAt == 0) {
      try {
        await Api.i.notificationRead(n.id);
        setState(() {
          n.readAt = 1;
          _unread = _unread > 0 ? _unread - 1 : 0;
        });
        if (mounted) {
          context.findAncestorStateOfType<ShellState>()?.refreshNotifs();
        }
      } catch (e) {
        if (mounted) snack(context, e);
      }
    }
    if (!mounted) return;
    final shell = context.findAncestorStateOfType<ShellState>();
    final pid = '${n.payload['project'] ?? ''}';
    switch (n.kind) {
      case 'share_invite' || 'share_auto' || 'auto_share_invite':
        if (shell != null) {
          shell.go(ShellPage.shared);
        } else {
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const SharedPage()));
        }
      case 'announcement' || 'announcement_comment':
        if (shell != null) {
          shell.go(ShellPage.announcements);
        } else {
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const AnnouncementsPage()));
        }
      case 'render_done' ||
            'render_failed' ||
            'comment' ||
            'submit' ||
            'review' ||
            'final_cut' ||
            'final_review':
        if (pid.isEmpty) return;
        final tab =
            n.kind == 'render_done' || n.kind == 'render_failed' ? 1 : 0;
        final Project p;
        try {
          p = await Api.i.project(pid);
        } catch (e) {
          if (mounted) {
            snack(
              context,
              e is ApiException && e.status == 404
                  ? context.l10n.projectGone
                  : e,
            );
          }
          return;
        }
        if (!mounted) return;
        if (shell != null) {
          shell.openProject(p, tab: tab);
        } else {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ProjectPage(project: p, initialTab: tab),
            ),
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_err.isNotEmpty) return errorView(context, _err, _load);
    final list = _list;
    final tight = MediaQuery.sizeOf(context).width < 720;
    return Scaffold(
      appBar: AppBar(
        title: tight ? null : Text(l10n.navNotifications),
        actions: [
          if (_unread > 0)
            TextButton.icon(
              onPressed: _readAll,
              icon: const Icon(Icons.done_all, size: 18),
              label: Text(l10n.markAllRead),
            ),
          if (list?.isNotEmpty == true)
            TextButton.icon(
              onPressed: _deleteAll,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: Text(l10n.deleteAllNotifications),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : list.isEmpty
              ? Center(child: Text(l10n.noNotifications))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final n in list)
                      Dismissible(
                        key: ValueKey('notif-${n.id}'),
                        direction: DismissDirection.endToStart,
                        confirmDismiss: (_) => _dismiss(n),
                        onDismissed: (_) => _remove(n),
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 16),
                          color: Theme.of(context).colorScheme.errorContainer,
                          child: Icon(
                            Icons.delete_outline,
                            color:
                                Theme.of(context).colorScheme.onErrorContainer,
                          ),
                        ),
                        child: Card(
                          shape: n.readAt == 0
                              ? RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                                )
                              : null,
                          child: ListTile(
                            leading: Icon(
                              _icon(n),
                              color: n.readAt == 0
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                            title: Text(
                              _text(l10n, n),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: n.readAt == 0
                                  ? const TextStyle(fontWeight: FontWeight.w600)
                                  : null,
                            ),
                            subtitle: Text(fmtAgo(l10n, n.createdAt)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (n.readAt == 0)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Icon(
                                      Icons.circle,
                                      size: 10,
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                IconButton(
                                  tooltip: n.readAt == 0
                                      ? l10n.markRead
                                      : l10n.markUnread,
                                  icon: Icon(
                                    n.readAt == 0
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 18,
                                  ),
                                  onPressed: () => _toggleRead(n),
                                ),
                                IconButton(
                                  tooltip: l10n.dismissNotification,
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () async {
                                    if (await _dismiss(n) && mounted) {
                                      _remove(n);
                                    }
                                  },
                                ),
                              ],
                            ),
                            onTap: () => _tap(n),
                          ),
                        ),
                      ),
                    if (_more)
                      Center(
                        child: TextButton(
                          onPressed: _loadMore,
                          child: Text(l10n.loadMore),
                        ),
                      ),
                  ],
                ),
    );
  }
}

IconData notifIcon(String kind) => switch (kind) {
      'announcement' || 'announcement_comment' => Icons.campaign_outlined,
      'share_invite' || 'share_auto' => Icons.folder_shared_outlined,
      'share_accepted' || 'auto_share_accepted' => Icons.check_circle_outline,
      'share_declined' || 'auto_share_declined' => Icons.cancel_outlined,
      'auto_share_invite' => Icons.autorenew,
      'share_left' => Icons.logout,
      'render_done' => Icons.movie_creation_outlined,
      'render_failed' => Icons.error_outline,
      'node_offline' => Icons.dns_outlined,
      'co_teacher' => Icons.co_present_outlined,
      'comment' => Icons.comment_outlined,
      'reply' => Icons.reply_outlined,
      'submit' => Icons.send_outlined,
      'review' || 'final_review' => Icons.fact_check_outlined,
      'final_cut' => Icons.done_all_outlined,
      _ => Icons.notifications_outlined,
    };

String notifText(AppLocalizations l10n, AppNotification n) {
  final p = n.payload;
  final rawFrom = '${p['from'] ?? ''}';
  final rawProject = '${p['projectName'] ?? ''}';
  final from = Privacy.user(l10n, rawFrom, rawFrom);
  final project = Privacy.project(l10n, rawProject, rawProject);
  final name = Privacy.text(l10n, '${p['name'] ?? ''}');
  switch (n.kind) {
    case 'share_invite':
      return l10n.notifShareInvite(from, project);
    case 'share_auto':
      return l10n.notifShareAuto(from, project);
    case 'share_accepted':
      return l10n.notifShareAccepted(from, project);
    case 'share_declined':
      return l10n.notifShareDeclined(from, project);
    case 'auto_share_invite':
      return l10n.notifAutoShareInvite(from);
    case 'auto_share_accepted':
      return l10n.notifAutoShareAccepted(from);
    case 'auto_share_declined':
      return l10n.notifAutoShareDeclined(from);
    case 'share_left':
      return l10n.notifShareLeft(from, project);
    case 'announcement':
      return l10n.notifAnnouncement(from, name);
    case 'announcement_comment':
      return l10n.notifAnnComment(from, name);
    case 'render_done':
      return l10n.notifRenderDone(name, project);
    case 'render_failed':
      return l10n.notifRenderFailed(name, project);
    case 'node_offline':
      return l10n.notifNodeOffline(name);
    case 'co_teacher':
      return l10n.notifCoTeacher(
        from,
        Privacy.schoolClass(
          l10n,
          '${p['className'] ?? ''}',
          '${p['className'] ?? ''}',
        ),
      );
    case 'comment':
      return l10n.notifComment(from, project);
    case 'reply':
      return l10n.notifReply(from, project);
    case 'submit':
      return l10n.notifSubmitted(from, project);
    case 'review':
      return '${p['status']}' == 'draft'
          ? l10n.notifReturned(from, project)
          : l10n.notifReviewed(from, project);
    case 'final_cut':
      return l10n.notifFinalCut(from, project);
    case 'final_review':
      return '${p['status']}' == 'draft'
          ? l10n.notifFinalReturned(from, project)
          : l10n.notifFinalApproved(from, project);
    default:
      return n.kind;
  }
}
