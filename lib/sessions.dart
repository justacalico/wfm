import 'package:flutter/material.dart';

import 'api.dart';
import 'main.dart';
import 'projects.dart';
import 'util.dart';
import 'privacy.dart';

class SessionsPage extends StatefulWidget {
  const SessionsPage({super.key});
  @override
  State<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<SessionsPage> {
  List<SessionInfo>? _sessions;
  String _err = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await Api.i.sessions();
      if (mounted) {
        setState(() {
          _sessions = v;
          _err = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    }
  }

  Future<void> _revoke(SessionInfo se) async {
    if (!await confirm(
      context,
      context.l10n.revoke,
      context.l10n.revokeSessionBody,
    )) {
      return;
    }
    try {
      await Api.i.revokeSession(se.id);
      if (mounted) {
        setState(() => _sessions!.removeWhere((x) => x.id == se.id));
      }
    } catch (e) {
      if (mounted) snack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sessions = _sessions;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.sessions)),
      body: _err.isNotEmpty
          ? errorView(context, _err, _load)
          : sessions == null
              ? const Center(child: CircularProgressIndicator())
              : sessions.isEmpty
                  ? Center(child: Text(l10n.noSessions))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        for (final se in sessions)
                          Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              leading: Icon(
                                Icons.devices_outlined,
                                size: 18,
                                color: se.current
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                              ),
                              title: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      se.ua.isEmpty
                                          ? '-'
                                          : Privacy.device(l10n, se.id, se.ua),
                                      overflow: TextOverflow.ellipsis,
                                      style: se.current
                                          ? const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            )
                                          : null,
                                    ),
                                  ),
                                  if (se.current) ...[
                                    const SizedBox(width: 8),
                                    tagChip(
                                      context,
                                      l10n.currentSession,
                                      tone: ChipTone.good,
                                    ),
                                  ],
                                ],
                              ),
                              subtitle: Text(
                                [
                                  if (se.ip.isNotEmpty)
                                    Privacy.text(l10n, se.ip),
                                  if (se.lastSeen > 0)
                                    l10n.sessionLastSeen(
                                        fmtAgo(l10n, se.lastSeen)),
                                ].where((s) => s.isNotEmpty).join('  ·  '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: se.current
                                  ? null
                                  : TextButton(
                                      style: TextButton.styleFrom(
                                        foregroundColor:
                                            Theme.of(context).colorScheme.error,
                                      ),
                                      onPressed: () => _revoke(se),
                                      child: Text(l10n.revoke),
                                    ),
                            ),
                          ),
                      ],
                    ),
    );
  }
}
