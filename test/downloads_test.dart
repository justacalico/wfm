import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:wfm/downloads.dart';
import 'package:wfm/platform.dart';
import 'helpers.dart';

void main() {
  Future<void> pump(WidgetTester t) async {
    t.view.physicalSize = const Size(900, 1200);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(testApp(const DownloadsPage()));
    await settle(t);
  }

  testWidgets('downloads page shows platform cards and opens builds',
      (t) async {
    final opened = <String>[];
    openExternalForTesting = opened.add;
    addTearDown(() => openExternalForTesting = null);
    installApi(extra: {
      'GET /api/downloads': (_) => {
            'tag': 'v9',
            'url': 'https://rel',
            'assets': [
              {'name': 'wfm-desktop-9.0-linux-aarch64.tar.gz', 'url': 'u1'},
              {'name': 'wfm-desktop-9.0-linux-x86_64.tar.gz', 'url': 'u2'},
              {'name': 'wfm-desktop-9.0-linux-amd64.deb', 'url': 'u3'},
              {'name': 'wfm-desktop-9.0-linux-arm32.rpm', 'url': 'u4'},
              {'name': 'wfm-desktop-9.0-linux-riscv64.zip', 'url': 'u5'},
              {'name': 'wfm-desktop-9.0-linux-x86_64', 'url': 'u6'},
              {'name': 'wfm-desktop-9.0-linuxbeta', 'url': 'u7'},
              {'name': 'wfm-desktop-9.0-macos-arm64.tar.gz', 'url': 'u8'},
              {'name': 'wfm-desktop-9.0-windows-x64.zip', 'url': 'u9'},
              {'name': 'wfm-desktop-9.0-windows-x64-setup.exe', 'url': 'u10'},
              {'name': 'wfm-9.0-android.zip', 'url': 'u11'},
              {'name': 'wfm-9.0-android.apk', 'url': 'u12'},
              {'name': 'wfm-9.0-android.aab', 'url': 'u13'},
              {'name': 'wfm-9.0-android-beta', 'url': 'u14'},
              {'name': 'wfm-9.0-ios.zip', 'url': 'u15'},
              {'name': 'wfm-9.0-ios-unsigned.ipa', 'url': 'u16'},
              {'name': 'wfm-9.0-linux-x86_64.zip', 'url': 'u17'},
              {'name': 'source.tar.gz', 'url': 'u18'},
              {'name': 'SHA256SUMS.txt', 'url': 'u19'},
            ]
          },
    });
    await pump(t);
    expect(find.text('Downloads'), findsWidgets);
    expect(find.textContaining('v9'), findsOneWidget);
    expect(find.text('Windows'), findsOneWidget);
    expect(find.text('macOS'), findsOneWidget);
    expect(find.text('Linux'), findsOneWidget);
    expect(find.text('Android'), findsOneWidget);
    expect(find.text('iOS'), findsOneWidget);
    expect(find.text('Server and other files'), findsNothing);
    expect(find.text('wfm-9.0-linux-x86_64.zip'), findsNothing);
    expect(find.text('wfm-desktop-9.0-linux-x86_64.tar.gz'), findsNothing);
    expect(find.text('SHA256SUMS.txt'), findsNothing);
    expect(find.text('source.tar.gz'), findsNothing);
    expect(find.text('x64 · .exe'), findsOneWidget);
    expect(find.text('Arm64 · .tar.gz'), findsOneWidget);
    expect(find.text('x64 · .tar.gz'), findsOneWidget);
    expect(find.text('APK'), findsOneWidget);
    expect(find.text('IPA'), findsOneWidget);

    // The recommended build is what the Download button grabs.
    final buttons = find.widgetWithText(FilledButton, 'Download');
    await t.tap(buttons.at(0));
    expect(opened, ['u10']);
    await t.tap(buttons.at(1));
    expect(opened, ['u10', 'u8']);
    await t.tap(buttons.at(2));
    expect(opened, ['u10', 'u8', 'u2']);
    await t.tap(buttons.at(3));
    expect(opened, ['u10', 'u8', 'u2', 'u12']);
    await t.tap(buttons.at(4));
    expect(opened, ['u10', 'u8', 'u2', 'u12', 'u16']);

    // The Linux dropdown lists every build with friendly labels.
    await t.tap(find.byType(PopupMenuButton<String>).at(1));
    await settle(t);
    for (final label in [
      'Arm64 · .tar.gz',
      'x64 · .tar.gz',
      'x64 · .deb',
      'Arm32 · .rpm',
      'riscv64 · .zip',
      'x64',
      'wfm-desktop-9.0-linuxbeta',
    ]) {
      expect(find.text(label), findsWidgets);
    }
    await t.tap(find.text('Arm64 · .tar.gz').last);
    await settle(t);
    expect(opened.last, 'u1');

    await t.tap(find.byType(PopupMenuButton<String>).at(2));
    await settle(t);
    for (final label in ['ZIP', 'APK', 'AAB', 'wfm-9.0-android-beta']) {
      expect(find.text(label), findsWidgets);
    }
    await t.tap(find.text('AAB').last);
    await settle(t);
    expect(opened.last, 'u13');
    expect(find.text('View all releases'), findsNothing);
  });

  testWidgets('downloads page omits platforms without assets', (t) async {
    installApi(extra: {
      'GET /api/downloads': (_) => {
            'tag': 'v9',
            'url': 'u',
            'assets': [
              {'name': 'wfm-desktop-9.0-windows-x64.zip', 'url': 'u1'},
              {'name': 'wfm-9.0-ios-unsigned.ipa', 'url': 'u2'},
            ]
          },
    });
    await pump(t);
    expect(find.text('Windows'), findsOneWidget);
    expect(find.text('iOS'), findsOneWidget);
    expect(find.text('macOS'), findsNothing);
    expect(find.text('Linux'), findsNothing);
    expect(find.text('Android'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Download'), findsNWidgets(2));
  });

  testWidgets('pending desktop builds are status instead of an error',
      (t) async {
    var ready = false;
    installApi(extra: {
      'GET /api/downloads': (_) => ready
          ? {
              'tag': 'v9',
              'url': 'u',
              'assets': [
                {'name': 'wfm-desktop-9.0-windows-x64.zip', 'url': 'u1'}
              ]
            }
          : {
              'tag': 'v9',
              'url': 'u',
              'assets': <Map<String, String>>[],
              'desktopBuildsPending': true,
            },
    });
    await pump(t);
    expect(
        find.text(
            'Desktop builds for v9 are not available yet. They usually appear shortly after a release. Check back soon.'),
        findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_outlined), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Download'), findsNothing);
    ready = true;
    await t.tap(find.text('Check again'));
    await settle(t);
    expect(find.text('Windows'), findsOneWidget);
    expect(find.textContaining('not available yet'), findsNothing);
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
    expect(find.text('Windows'), findsNothing);
    expect(find.text('macOS'), findsNothing);
    expect(find.text('Linux'), findsNothing);
    expect(find.text('Android'), findsNothing);
    expect(find.text('iOS'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Download'), findsNothing);
  });

  testWidgets('downloads open failure shows a notice', (t) async {
    openExternalForTesting = (_) => throw StateError('no browser');
    addTearDown(() => openExternalForTesting = null);
    installApi(extra: {
      'GET /api/downloads': (_) => {
            'tag': 'v1',
            'url': 'u',
            'assets': [
              {'name': 'wfm-desktop-1-linux-x86_64.bin', 'url': 'u1'}
            ]
          },
    });
    await pump(t);
    await t.tap(find.widgetWithText(FilledButton, 'Download').first);
    await settle(t);
    expect(find.textContaining('no browser'), findsWidgets);
  });
}
