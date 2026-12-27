import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';

class Prefs {
  static Prefs i = Prefs();

  static const _keys = {
    'chunkMb',
    'editorsExternal',
    'theme',
    'locale',
    'projectsView',
    'projectsSort',
    'filesView',
    'streamerMode',
    'localAutoClear',
    'localAutoClearDays',
    'clientRenderLowImpact',
    'nativeFilmcraftIpadOS',
    'nativeFilmcraftIOS',
  };

  final _pending = <String, Object?>{};
  Future<void>? _inFlight;
  Future<void>? _persisting;
  bool _scheduled = false;
  bool _loaded = false;
  String? _pendingUser;
  Map<String, Object?> _cache = {};

  void Function()? onLoaded;

  bool get isLoaded => _loaded;

  Future<void> load() async {
    final uid = Api.i.user?.id ?? '';
    if (_pendingUser != null && _pendingUser != uid) _pending.clear();
    _loaded = false;
    final p = await SharedPreferences.getInstance();
    final local = await _localFor(p, uid);
    Map<String, Object?> remote = {};
    var online = false;
    try {
      remote = await Api.i.getPreferences();
      online = true;
    } catch (_) {}
    final next = <String, Object?>{};
    final upload = <String, Object?>{};
    for (final k in _keys) {
      if (_pending.containsKey(k)) {
        final v = _pending[k];
        if (v != null) next[k] = v;
        continue;
      }
      if (online && remote.containsKey(k)) {
        final v = remote[k];
        if (_known(v)) next[k] = v;
      } else if (local.containsKey(k)) {
        next[k] = local[k];
        if (online) upload[k] = local[k];
      }
    }
    _cache = next;
    await _persist(uid);
    _loaded = true;
    _applyChunkSize();
    if (upload.isNotEmpty) {
      for (final e in upload.entries) {
        _pending.putIfAbsent(e.key, () => e.value);
      }
      if (uid.isNotEmpty) _pendingUser = uid;
      _scheduleFlush();
    }
    onLoaded?.call();
  }

  Future<Map<String, Object?>> _localFor(
      SharedPreferences p, String uid) async {
    if (uid.isNotEmpty) {
      final raw = p.getString('userPrefs:$uid');
      if (raw != null) return _decode(raw);
      final owner = p.getString('prefsUser');
      if (owner != null && owner != uid) return {};
    }
    final legacy = <String, Object?>{};
    for (final k in _keys) {
      if (!p.containsKey(k)) continue;
      final v = p.get(k);
      if (_known(v)) legacy[k] = v;
    }
    return legacy;
  }

  Map<String, Object?> _decode(String raw) {
    try {
      final v = jsonDecode(raw);
      if (v is! Map) return {};
      final out = <String, Object?>{};
      for (final e in v.entries) {
        if (_known(e.value)) out['${e.key}'] = e.value;
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  bool _known(Object? v) => v is int || v is bool || v is String;

  Future<void> _persist(String uid) async {
    final p = await SharedPreferences.getInstance();
    for (final k in _keys) {
      final v = _cache[k];
      if (v == null) {
        await p.remove(k);
      } else if (v is int) {
        await p.setInt(k, v);
      } else if (v is bool) {
        await p.setBool(k, v);
      } else if (v is String) {
        await p.setString(k, v);
      }
    }
    if (uid.isEmpty) return;
    await p.setString('prefsUser', uid);
    await p.setString('userPrefs:$uid', jsonEncode(_cache));
  }

  void _applyChunkSize() {
    final mb = _cache['chunkMb'];
    Api.i.chunkSize = mb is int && mb > 0 ? mb * 1048576 : 80 * 1048576;
  }

  int? getInt(String key) {
    final v = _cache[key];
    return v is int ? v : null;
  }

  bool? getBool(String key) {
    final v = _cache[key];
    return v is bool ? v : null;
  }

  String? getString(String key) {
    final v = _cache[key];
    return v is String ? v : null;
  }

  void set(String key, Object? value) {
    if (!_keys.contains(key)) return;
    if (value == null) {
      _cache.remove(key);
    } else if (_known(value)) {
      _cache[key] = value;
    } else {
      return;
    }
    final uid = Api.i.user?.id ?? '';
    if (uid.isNotEmpty) _pendingUser = uid;
    _persisting = SharedPreferences.getInstance().then((p) async {
      if (value == null) {
        await p.remove(key);
      } else if (value is int) {
        await p.setInt(key, value);
      } else if (value is bool) {
        await p.setBool(key, value);
      } else if (value is String) {
        await p.setString(key, value);
      }
      if (uid.isEmpty) return;
      await p.setString('prefsUser', uid);
      await p.setString('userPrefs:$uid', jsonEncode(_cache));
    });
    if (key == 'chunkMb') _applyChunkSize();
    _pending[key] = value;
    _scheduleFlush();
  }

  void dropPending() {
    _pending.clear();
    _pendingUser = null;
  }

  void _scheduleFlush() {
    if (_scheduled || _inFlight != null) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      _flush();
    });
  }

  void _flush() {
    if (_inFlight != null || _pending.isEmpty) return;
    final batch = Map<String, Object?>.from(_pending);
    _pending.clear();
    _inFlight = Api.i.putPreferences(batch).then((_) {
      _inFlight = null;
      if (_pending.isNotEmpty) _flush();
    }).catchError((_) {
      _inFlight = null;
      if (_pendingUser == null || Api.i.user?.id != _pendingUser) return;
      for (final e in batch.entries) {
        _pending.putIfAbsent(e.key, () => e.value);
      }
    });
  }

  @visibleForTesting
  Future<void> settleForTesting() async {
    await Future.value();
    while (_scheduled || _inFlight != null) {
      final inFlight = _inFlight;
      if (inFlight == null) {
        await Future.value();
      } else {
        await inFlight;
        await Future.value();
      }
    }
    await _persisting;
  }

  @visibleForTesting
  void resetForTesting() {
    _inFlight = null;
    _persisting = null;
    _scheduled = false;
    _pending.clear();
    _pendingUser = null;
    _cache = {};
    _loaded = false;
    onLoaded = null;
  }
}
