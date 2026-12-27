import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/api.dart';
import 'package:wfm/prefs.dart';
import 'helpers.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    Prefs.i.resetForTesting();
  });

  test('load merges server prefs over local cache and applies chunk size',
      () async {
    final put = <String, String?>{};
    installApi(extra: {
      'GET /api/me/preferences': (_) =>
          {'chunkMb': 100, 'theme': 2, 'streamerMode': true},
      'PUT /api/me/preferences': (req) {
        put[req.body] = '';
        return {'ok': true};
      },
    });
    final p = await SharedPreferences.getInstance();
    await p.setInt('chunkMb', 16);
    Api.i.chunkSize = 16 * 1048576;

    await Prefs.i.load();

    expect(Prefs.i.getInt('chunkMb'), 100);
    expect(Prefs.i.getInt('theme'), 2);
    expect(Prefs.i.getBool('streamerMode'), isTrue);
    expect(Api.i.chunkSize, 100 * 1048576);
    expect((await SharedPreferences.getInstance()).getInt('chunkMb'), 100);
  });

  test('load falls back to local cache when the server is unreachable',
      () async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('theme', 1);
    await p.setString('locale', 'en_GB');
    installApi(extra: {
      'GET /api/me/preferences': (_) => http.Response('{"error":"down"}', 500),
    });

    await Prefs.i.load();

    expect(Prefs.i.getInt('theme'), 1);
    expect(Prefs.i.getString('locale'), 'en_GB');
  });

  test('set writes locally and flushes to the server', () async {
    final bodies = <String>[];
    installApi(extra: {
      'PUT /api/me/preferences': (req) {
        bodies.add(req.body);
        return {'ok': true};
      },
    });

    Prefs.i.set('streamerMode', true);
    Prefs.i.set('chunkMb', 64);
    expect(Prefs.i.getBool('streamerMode'), isTrue);
    expect(Prefs.i.getInt('chunkMb'), 64);
    expect(Api.i.chunkSize, 64 * 1048576);
    await Prefs.i.settleForTesting();
    expect((await SharedPreferences.getInstance()).getInt('chunkMb'), 64);
    expect(bodies, isNotEmpty);
    expect(jsonDecode(bodies.last), {'streamerMode': true, 'chunkMb': 64});
  });

  test('set with null clears the key locally and remotely', () async {
    final bodies = <String>[];
    installApi(extra: {
      'PUT /api/me/preferences': (req) {
        bodies.add(req.body);
        return {'ok': true};
      },
    });
    final p = await SharedPreferences.getInstance();
    await p.setInt('theme', 2);
    Prefs.i.set('theme', 2);
    await Prefs.i.settleForTesting();

    Prefs.i.set('theme', null);

    expect(Prefs.i.getInt('theme'), isNull);
    await Prefs.i.settleForTesting();
    expect((await SharedPreferences.getInstance()).getInt('theme'), isNull);
    expect(jsonDecode(bodies.last), {'theme': null});
  });

  test('a failed flush re-queues the batch for the next write', () async {
    var fail = true;
    final bodies = <String>[];
    installApi(extra: {
      'PUT /api/me/preferences': (req) {
        bodies.add(req.body);
        if (fail) return http.Response('{"error":"nope"}', 500);
        return {'ok': true};
      },
    });

    Prefs.i.set('theme', 1);
    await Prefs.i.settleForTesting();
    expect(bodies.length, 1);

    fail = false;
    Prefs.i.set('chunkMb', 32);
    await Prefs.i.settleForTesting();
    final merged = jsonDecode(bodies.last) as Map<String, dynamic>;
    expect(merged['theme'], 1);
    expect(merged['chunkMb'], 32);
  });

  test('coalesces rapid writes into a single batch', () async {
    final bodies = <String>[];
    installApi(extra: {
      'PUT /api/me/preferences': (req) {
        bodies.add(req.body);
        return {'ok': true};
      },
    });

    Prefs.i.set('theme', 1);
    Prefs.i.set('chunkMb', 64);
    Prefs.i.set('locale', 'en_GB');
    await Prefs.i.settleForTesting();

    expect(bodies.length, 1);
    expect(jsonDecode(bodies.last),
        {'theme': 1, 'chunkMb': 64, 'locale': 'en_GB'});
  });

  test('a server null clears the local value and is not written back',
      () async {
    final bodies = <String>[];
    installApi(extra: {
      'GET /api/me/preferences': (_) => {'theme': null, 'chunkMb': 100},
      'PUT /api/me/preferences': (req) {
        bodies.add(req.body);
        return {'ok': true};
      },
    });
    final p = await SharedPreferences.getInstance();
    await p.setInt('theme', 2);
    await p.setInt('chunkMb', 16);

    await Prefs.i.load();
    await Prefs.i.settleForTesting();

    expect(Prefs.i.getInt('theme'), isNull);
    expect(Prefs.i.getInt('chunkMb'), 100);
    expect(p.getInt('theme'), isNull);
    expect(p.getInt('chunkMb'), 100);
    expect(bodies, isEmpty);
  });

  test('local keys the server has never stored are uploaded', () async {
    final bodies = <String>[];
    installApi(extra: {
      'GET /api/me/preferences': (_) => {'theme': 1},
      'PUT /api/me/preferences': (req) {
        bodies.add(req.body);
        return {'ok': true};
      },
    });
    final p = await SharedPreferences.getInstance();
    await p.setInt('chunkMb', 64);
    await p.setInt('theme', 2);

    await Prefs.i.load();
    await Prefs.i.settleForTesting();

    expect(Prefs.i.getInt('theme'), 1);
    expect(Prefs.i.getInt('chunkMb'), 64);
    expect(Api.i.chunkSize, 64 * 1048576);
    expect(jsonDecode(bodies.single), {'chunkMb': 64});
    expect(p.getInt('theme'), 1);
  });

  test('a different account does not inherit this device cache', () async {
    final bodies = <String>[];
    installApi(extra: {
      'GET /api/me/preferences': (_) => <String, Object?>{},
      'PUT /api/me/preferences': (req) {
        bodies.add(req.body);
        return {'ok': true};
      },
    });
    final p = await SharedPreferences.getInstance();
    await p.setString('prefsUser', 'someone-else');
    await p.setInt('chunkMb', 64);
    await p.setString('userPrefs:someone-else', '{"chunkMb":64}');

    await Prefs.i.load();
    await Prefs.i.settleForTesting();

    expect(Prefs.i.getInt('chunkMb'), isNull);
    expect(Api.i.chunkSize, 80 * 1048576);
    expect(bodies, isEmpty);
    expect(p.getInt('chunkMb'), isNull);
    expect(p.getString('prefsUser'), 'u1');
    expect(p.getString('userPrefs:someone-else'), '{"chunkMb":64}');
  });

  test('load keeps a pending edit, including a cleared key', () async {
    final gate = Completer<void>();
    installApi(extra: {
      'GET /api/me/preferences': (_) => {'theme': 1},
      'PUT /api/me/preferences': (_) => gate.future.then((_) => {'ok': true}),
    });
    Prefs.i.set('chunkMb', 8);
    await Future<void>.delayed(Duration.zero);
    Prefs.i.set('locale', 'en_GB');
    Prefs.i.set('projectsView', null);
    expect(Prefs.i.isLoaded, isFalse);

    await Prefs.i.load();

    expect(Prefs.i.isLoaded, isTrue);
    expect(Prefs.i.getString('locale'), 'en_GB');
    expect(Prefs.i.getString('projectsView'), isNull);
    expect(Prefs.i.getInt('theme'), 1);
    gate.complete();
    await Prefs.i.settleForTesting();
  });

  test('load ignores a corrupt per-user cache', () async {
    final p = await SharedPreferences.getInstance();
    await p.setString('userPrefs:u1', '{');
    await p.setInt('chunkMb', 16);
    installApi(extra: {
      'GET /api/me/preferences': (_) => http.Response('{"error":"down"}', 500),
    });

    await Prefs.i.load();

    expect(Prefs.i.getInt('chunkMb'), isNull);
  });

  test('load writes a stored bool back to the device cache', () async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('editorsExternal', true);
    installApi(extra: {
      'GET /api/me/preferences': (_) => http.Response('{"error":"down"}', 500),
    });

    await Prefs.i.load();

    expect(Prefs.i.getBool('editorsExternal'), isTrue);
    expect(p.getBool('editorsExternal'), isTrue);
  });

  test('settle waits for a newly scheduled flush', () async {
    final bodies = <String>[];
    installApi(extra: {
      'PUT /api/me/preferences': (req) {
        bodies.add(req.body);
        return {'ok': true};
      },
    });
    final done = Prefs.i.settleForTesting();
    Prefs.i.set('theme', 1);
    await done;
    expect(Prefs.i.getInt('theme'), 1);
    expect(bodies, hasLength(1));
  });

  test('settle waits while a flush is still in flight', () async {
    final gate = Completer<void>();
    installApi(extra: {
      'PUT /api/me/preferences': (_) => gate.future.then((_) => {'ok': true}),
    });
    Prefs.i.set('theme', 1);
    await Future<void>.delayed(Duration.zero);
    final done = Prefs.i.settleForTesting();
    await Future<void>.delayed(Duration.zero);
    gate.complete();
    await done;
    expect(Prefs.i.getInt('theme'), 1);
  });
}
