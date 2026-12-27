import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/api.dart';
import 'package:wfm/main.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/prefs.dart';
import 'package:wfm/projects.dart';
import 'package:wfm/settings.dart';
import 'helpers.dart';

final p1 = Project.fromJson({
  'id': 'p1',
  'name': 'short-film',
  'displayName': 'Short Film',
  'createdAt': 1700000000,
  'submitAllowed': true
});

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    openExternalForTesting = null;
    openEditorForTesting = null;
    pickFilesForTesting = null;
    Prefs.i.resetForTesting();
  });

  tearDown(() {
    isNativeAppForTesting = null;
    isDesktopForTesting = null;
    isMobileForTesting = null;
    isIosForTesting = null;
    isIpadForTesting = null;
    resetIosDeviceTypeForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('wfm/device'), null);
    Prefs.i.resetForTesting();
  });

  Future<void> phone(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
  }

  test('platform flags follow the override hooks', () {
    expect(isMobile, Platform.isAndroid || Platform.isIOS);
    expect(
        isDesktop,
        !isMobile &&
            (Platform.isLinux || Platform.isMacOS || Platform.isWindows));
    expect(isNativeApp, isDesktop || isMobile);

    isMobileForTesting = true;
    expect(isMobile, isTrue);
    expect(isDesktop, isFalse);
    expect(isNativeApp, isTrue);
    isMobileForTesting = null;

    isNativeAppForTesting = false;
    expect(isNativeApp, isFalse);
    expect(isDesktop, isFalse);
    isNativeAppForTesting = null;

    isDesktopForTesting = false;
    expect(isDesktop, isFalse);
    expect(isNativeApp, isMobile);
    isDesktopForTesting = null;
  });

  testWidgets('native iPad detection overrides the size fallback', (t) async {
    isIosForTesting = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('wfm/device'),
            (call) async => call.method == 'isPad');
    await detectIosDeviceType();
    BuildContext? ctx;
    await t.pumpWidget(testApp(MediaQuery(
      data: const MediaQueryData(size: Size(400, 800)),
      child: Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      }),
    )));
    expect(isIpad(ctx!), isTrue);

    resetIosDeviceTypeForTesting();
    isIpadForTesting = false;
    expect(isIpad(ctx!), isFalse);
  });

  testWidgets('native FilmCraft preference follows the form factor', (
    t,
  ) async {
    BuildContext? ctx;
    Future<void> pumpSize(Size size) async {
      await t.pumpWidget(testApp(MediaQuery(
        data: MediaQueryData(size: size),
        child: Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        }),
      )));
    }

    await pumpSize(const Size(800, 700));
    expect(nativeFilmcraftEnabled(ctx!), isFalse);
    isIosForTesting = true;
    expect(nativeFilmcraftEnabled(ctx!), isFalse);
    Prefs.i.set('nativeFilmcraftIpadOS', true);
    expect(nativeFilmcraftEnabled(ctx!), isTrue);
    Prefs.i.set('nativeFilmcraftIpadOS', false);
    Prefs.i.set('nativeFilmcraftIOS', true);
    expect(nativeFilmcraftEnabled(ctx!), isFalse);

    await pumpSize(const Size(400, 800));
    expect(nativeFilmcraftEnabled(ctx!), isTrue);
    Prefs.i.set('nativeFilmcraftIOS', false);
    Prefs.i.set('nativeFilmcraftIpadOS', true);
    expect(nativeFilmcraftEnabled(ctx!), isFalse);
  });

  testWidgets('openEditor is a no-op on mobile', (t) async {
    isMobileForTesting = true;
    installApi();
    await t.pumpWidget(testApp(const Scaffold(body: Text('x'))));
    await openEditor(t.element(find.byType(Scaffold)), Api.i,
        'http://x/filmcraft/wfm.html?project=p1');
  });

  testWidgets('mobile hides the craft buttons', (t) async {
    isMobileForTesting = true;
    installApi(extra: {
      'GET /api/projects': (_) => [
            {
              'id': 'p1',
              'name': 'short-film',
              'displayName': 'Short Film',
              'createdAt': 1700000000,
            },
            {
              'id': 'p2',
              'name': 'shared-film',
              'displayName': 'Shared Film',
              'ownerId': 'u2',
              'access': 'view',
              'createdAt': 1700000000,
            },
          ],
    });
    await phone(t);
    await t.pumpWidget(testApp(const ProjectsPage()));
    await settle(t);
    expect(find.text('Short Film'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Write'), findsNothing);
    expect(find.text('Plan'), findsNothing);
    await t.tap(find.text('Short Film'));
    await settle(t);
    expect(find.byType(ProjectPage), findsOneWidget);
    expect(find.byTooltip('Edit'), findsNothing);
    expect(find.byTooltip('Write'), findsNothing);
    expect(find.byTooltip('Plan'), findsNothing);
  });

  testWidgets('mobile shows only FilmCraft edit when native editor is enabled',
      (t) async {
    isMobileForTesting = true;
    isIosForTesting = true;
    isIpadForTesting = true;
    Prefs.i.set('nativeFilmcraftIpadOS', true);
    var opened = '';
    openEditorForTesting = (u) => opened = u;
    installApi(extra: {'GET /api/projects/p1/renders': (_) => []});
    await t.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(testApp(const ProjectsPage()));
    await settle(t);
    expect(find.text('Short Film'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Write'), findsNothing);
    expect(find.text('Plan'), findsNothing);

    await t.tap(find.text('Edit'));
    await settle(t);
    expect(opened, contains('/filmcraft/wfm.html?project=p1'));

    await t.tap(find.text('Short Film'));
    await settle(t);
    expect(find.byType(ProjectPage), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Edit'), findsOneWidget);
    expect(find.byTooltip('Write'), findsNothing);
    expect(find.byTooltip('Plan'), findsNothing);
  });

  testWidgets(
      'mobile does not open a device render editor without native FilmCraft',
      (t) async {
    isMobileForTesting = true;
    var retried = 0;
    var opened = '';
    openEditorForTesting = (u) => opened = u;
    installApi(extra: {
      'GET /api/projects/p1/renders': (_) => [
            {
              'id': 'r1',
              'status': 'failed',
              'outputName': 'bad',
              'error': 'ffmpeg exploded',
              'createdAt': 0,
            },
          ],
      'POST /api/renders/r1/retry': (_) {
        retried++;
        return {'id': 'r5', 'status': 'running', 'mode': 'device'};
      },
    });
    await phone(t);
    await t.pumpWidget(testApp(Scaffold(body: RendersTab(project: p1))));
    await settle(t);

    await t.tap(find.byIcon(Icons.refresh));
    await settle(t);
    expect(retried, 1);
    expect(opened, isEmpty);
  });

  testWidgets('mobile shell shows native nav without downloads', (t) async {
    isMobileForTesting = true;
    installApi(extra: {'GET *': (_) => []});
    await phone(t);
    await t.pumpWidget(const WfmApp());
    await settle(t);
    expect(find.byType(Shell), findsOneWidget);
    await t.tap(find.byTooltip('Open navigation menu'));
    await settle(t);
    expect(find.widgetWithText(ListTile, 'Settings'), findsWidgets);
    expect(find.text('Downloads'), findsNothing);
  });

  testWidgets('mobile queue opens as a bottom sheet from the drawer',
      (t) async {
    isMobileForTesting = true;
    installApi();
    await phone(t);
    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(size: Size(400, 800)),
      child: const WfmApp(),
    ));
    await settle(t);
    await t.tap(find.byTooltip('Open navigation menu'));
    await settle(t);

    await t.tap(find.widgetWithText(ListTile, 'Queue'));
    await settle(t);
    expect(find.byType(BottomSheet), findsOneWidget);
    final sheet = t.getRect(find.byType(BottomSheet));
    expect(sheet.left, 0);
    expect(sheet.bottom, 800);

    await t.tapAt(const Offset(4, 4));
    await settle(t);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('mobile hides the editors settings section', (t) async {
    isMobileForTesting = true;
    installApi(extra: {'GET *': (_) => []});
    await phone(t);
    await t.pumpWidget(const WfmApp());
    await settle(t);
    await t.tap(find.byTooltip('Open navigation menu'));
    await settle(t);
    await t.tap(find.widgetWithText(ListTile, 'Settings').first);
    await settle(t);
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('Editors'), findsNothing);
    expect(find.text('FilmCraft shortcuts'), findsNothing);
    expect(find.text('Open editors in the browser'), findsNothing);
  });

  testWidgets('mobile render dialog only offers server mode', (t) async {
    isMobileForTesting = true;
    installApi(extra: {
      'GET /api/projects/p1/render-info': (_) => {
            'sequences': [
              {'id': 21, 'name': 'Main Edit'}
            ],
            'activeSequence': 21,
            'serverRender': true,
            'project': true,
          },
    });
    await t.pumpWidget(testApp(Scaffold(
        body: Builder(
            builder: (c) => TextButton(
                onPressed: () => showDialog<bool>(
                    context: c, builder: (_) => RenderDialog(project: p1)),
                child: const Text('open'))))));
    await settle(t);
    await t.tap(find.text('open'));
    await settle(t);
    expect(find.byType(RenderDialog), findsOneWidget);
    final drop = find.ancestor(
        of: find.text('Render on'),
        matching: find.byWidgetPredicate((w) => w is DropdownButtonFormField));
    await t.tap(drop.first);
    await settle(t);
    expect(
        t
            .widget<DropdownMenuItem<String>>(find
                .widgetWithText(
                    DropdownMenuItem<String>, 'Web render (unstable)')
                .last)
            .enabled,
        isFalse);
    expect(
        t
            .widget<DropdownMenuItem<String>>(
                find.widgetWithText(DropdownMenuItem<String>, 'Client').last)
            .enabled,
        isFalse);
    await t.tap(find.text('Server').last);
    await settle(t);
    await t.tap(find.text('Render'));
    await settle(t);
    expect(jsonDecode(lastRequest!.body)['mode'], 'server');
  });
}
