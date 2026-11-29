import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:wfm/logs.dart';
import 'helpers.dart';

void main() {
  Future<void> pump(WidgetTester t) async {
    await t.pumpWidget(testApp(const Scaffold(body: ServerLogsPage())));
    await settle(t);
  }

  testWidgets('server logs render, filter by level and search', (t) async {
    final queries = <String>[];
    installApi(extra: {
      'GET /api/logs': (req) {
        queries.add(req.url.query);
        if (req.url.queryParameters['level'] != null) {
          return {'entries': []};
        }
        return {
          'entries': [
            {'seq': 1, 'ts': 0, 'level': 'info', 'msg': 'boot ok'},
            {'seq': 2, 'ts': 0, 'level': 'error', 'msg': 'disk blew up'},
            {'seq': 3, 'ts': 0, 'level': 'debug', 'msg': 'tick'},
            {'seq': 4, 'ts': 0, 'level': 'warn', 'msg': 'slow'},
          ]
        };
      },
    });
    await pump(t);
    expect(find.text('boot ok'), findsOneWidget);
    expect(find.text('disk blew up'), findsOneWidget);
    expect(find.text('tick'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'disk');
    await t.pump();
    expect(find.text('disk blew up'), findsOneWidget);
    expect(find.text('boot ok'), findsNothing);
    await t.enterText(find.byType(TextField), '');
    await t.pump();
    await t.tap(find.byType(DropdownButtonFormField<String?>));
    await settle(t);
    await t.tap(find.text('Errors').last);
    await settle(t);
    expect(queries.last, contains('level=error'));
    expect(find.text('No log entries yet'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('server logs error state', (t) async {
    installApi(extra: {
      'GET /api/logs': (_) => http.Response('{"error":"denied"}', 403),
    });
    await pump(t);
    expect(find.textContaining('denied'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('server logs trim past 4000 entries', (t) async {
    installApi(extra: {
      'GET /api/logs': (req) => {
            'entries': [
              for (var i = 0; i < 4100; i++)
                {'seq': i, 'ts': 0, 'level': 'info', 'msg': 'line $i'}
            ]
          },
    });
    await pump(t);
    expect(find.text('line 4099'), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });
}
