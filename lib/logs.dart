import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'main.dart';
import 'util.dart';

class ServerLogsPage extends StatefulWidget {
  const ServerLogsPage({super.key});
  @override
  State<ServerLogsPage> createState() => _ServerLogsPageState();
}

class _ServerLogsPageState extends State<ServerLogsPage> {
  final _entries = <LogEntry>[];
  final _scroll = ScrollController();
  final _search = TextEditingController();
  String? _level;
  Timer? _timer;
  Object? _err;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    _timer =
        Timer.periodic(const Duration(seconds: 4), (_) => _load(tail: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool tail = false}) async {
    try {
      final got = await Api.i.logs(
          level: _level, after: tail ? (_entries.lastOrNull?.seq ?? 0) : 0);
      if (!mounted) return;
      setState(() {
        _err = null;
        _loading = false;
        _entries.addAll(got);
        if (_entries.length > 4000) {
          _entries.removeRange(0, _entries.length - 4000);
        }
      });
      if (got.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.jumpTo(_scroll.position.maxScrollExtent);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = e;
          _loading = false;
        });
      }
    }
  }

  Color _levelColor(BuildContext c, String level) => switch (level) {
        'error' => Theme.of(c).colorScheme.error,
        'warn' => const Color(0xFFC98A00),
        'debug' || 'trace' => Theme.of(c).colorScheme.outline,
        _ => Theme.of(c).colorScheme.primary,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final q = _search.text.toLowerCase();
    final shown = q.isEmpty
        ? _entries
        : _entries.where((e) => e.msg.toLowerCase().contains(q)).toList();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.navLogs)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(children: [
            SizedBox(
                width: 140,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _level,
                  decoration: dec(l10n.logLevel),
                  items: [
                    for (final (v, label) in [
                      (null, l10n.logAll),
                      ('error', l10n.logError),
                      ('warn', l10n.logWarn),
                      ('info', l10n.logInfo),
                      ('debug', l10n.logDebug),
                    ])
                      DropdownMenuItem(value: v, child: Text(label)),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _level = v;
                      _entries.clear();
                      _loading = true;
                    });
                    _load();
                  },
                )),
            const SizedBox(width: 12),
            Expanded(
                child: TextField(
                    controller: _search,
                    decoration: dec(l10n.search)
                        .copyWith(prefixIcon: const Icon(Icons.search)),
                    onChanged: (_) => setState(() {}))),
          ]),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _err != null && _entries.isEmpty
                  ? errorView(context, '$_err', _load)
                  : shown.isEmpty
                      ? Center(child: Text(l10n.noLogs))
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          itemCount: shown.length,
                          itemBuilder: (c, i) {
                            final e = shown[i];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 1),
                              child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                        width: 120,
                                        child: Text(fmtTime(l10n, e.ts),
                                            style: Theme.of(c)
                                                .textTheme
                                                .labelSmall)),
                                    SizedBox(
                                        width: 52,
                                        child: Text(e.level,
                                            style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color:
                                                    _levelColor(c, e.level)))),
                                    Expanded(
                                        child: Text(e.msg,
                                            style: Theme.of(c)
                                                .textTheme
                                                .bodySmall)),
                                  ]),
                            );
                          },
                        ),
        ),
      ]),
    );
  }
}
