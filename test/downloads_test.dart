import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:wfm/downloads.dart';
import 'package:wfm/platform.dart';
import 'helpers.dart';

void main() {
  Future<void> pump(WidgetTester t) async {
    await t.pumpWidget(testApp(const Scaffold(body: DownloadsPage())));
    await settle(t);
  }

  testWidgets('downloads page groups assets and opens links', (t) async {
    final opened = <String>[];
    openExternalForTesting = opened.add;
    addTearDown(() => openExternalForTesting = null);
    installApi(extra: {
      'GET /api/downloads': (_) => {
            'tag': 'v9',
            'url': 'https://rel',
            'assets': [
              {'name': 'wfm-desktop-linux-x86_64.AppImage', 'url': 'u1'},
              {'name': 'wfm-desktop-macos.dmg', 'url': 'u2'},
              {'name': 'wfm-desktop-windows.msi', 'url': 'u3'},
              {'name': 'wfm-worker-linux', 'url': 'u4'},
              {'name': 'source.tar.gz', 'url': 'u5'},
              {'name': 'SHA256SUMS.txt', 'url': 'u6'},
            ]
          },
    });
    await pump(t);
    expect(find.text('Downloads'), findsWidgets);
    expect(find.textContaining('v9'), findsOneWidget);
    expect(find.text('Linux'), findsOneWidget);
    expect(find.text('macOS'), findsOneWidget);
    expect(find.text('Windows'), findsOneWidget);
    expect(find.text('Server and other files'), findsOneWidget);
    expect(find.text('wfm-desktop-linux-x86_64.AppImage'), findsOneWidget);
    expect(find.text('wfm-worker-linux'), findsOneWidget);
    expect(find.text('SHA256SUMS.txt'), findsNothing);
    expect(find.text('source.tar.gz'), findsNothing);
    await t.tap(find.text('wfm-desktop-windows.msi'));
    expect(opened, ['u3']);
    await t.tap(find.text('View all releases'));
    expect(opened, ['u3', 'https://rel']);
  });

  testWidgets('downloads page error and retry', (t) async {
    var ok = false;
    installApi(extra: {
      'GET /api/downloads': (_) => ok
          ? {'tag': 'v1', 'url': 'u', 'assets': []}
          : http.Response('{"error":"down"}', 500),
    });
    await pump(t);
    ok = true;
    await t.tap(find.text('Retry'));
    await settle(t);
    expect(find.textContaining('v1'), findsOneWidget);
  });
  testWidgets('downloads open failure shows a notice', (t) async {
    openExternalForTesting = (_) => throw StateError('no browser');
    addTearDown(() => openExternalForTesting = null);
    installApi(extra: {
      'GET /api/downloads': (_) => {
            'tag': 'v1',
            'url': 'u',
            'assets': [
              {'name': 'wfm-desktop-linux.bin', 'url': 'u1'}
            ]
          },
    });
    await pump(t);
    await t.tap(find.text('wfm-desktop-linux.bin'));
    await settle(t);
    expect(find.textContaining('no browser'), findsWidgets);
  });
}
