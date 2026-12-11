import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/api.dart';
import 'package:wfm/main.dart' as app;
import 'package:wfm/manage.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/theme.dart';
import 'helpers.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    openExternalForTesting = null;
    openEditorForTesting = null;
    pickFilesForTesting = null;
  });

  test('oled theme uses black neutral surfaces', () {
    final theme = wfmThemeData(Brightness.dark, oled: true);
    final scheme = theme.colorScheme;
    const card = Color(0xFF161616);
    for (final color in [
      scheme.surface,
      scheme.surfaceDim,
      scheme.surfaceContainerLowest,
      scheme.surfaceContainerHighest,
    ]) {
      expect(color, Colors.black);
    }
    expect(scheme.surfaceBright, const Color(0xFF1A1A1A));
    expect(scheme.surfaceContainerLow, const Color(0xFF0C0C0C));
    expect(scheme.surfaceContainer, card);
    expect(scheme.surfaceContainerHigh, const Color(0xFF222222));
    expect(theme.scaffoldBackgroundColor, Colors.black);
    expect(theme.appBarTheme.backgroundColor, Colors.black);
    expect(theme.cardTheme.color, card);
    expect(theme.dialogTheme.backgroundColor, card);
    expect(theme.drawerTheme.backgroundColor, Colors.black);
    expect(theme.bottomSheetTheme.backgroundColor, card);
    expect(theme.popupMenuTheme.color, card);
    expect(theme.menuTheme.style?.backgroundColor?.resolve({}), card);
    expect(theme.snackBarTheme.backgroundColor, card);
    expect((theme.tooltipTheme.decoration! as BoxDecoration).color, card);
    expect(theme.datePickerTheme.backgroundColor, card);
    expect(theme.datePickerTheme.rangePickerBackgroundColor, card);
    expect(theme.timePickerTheme.backgroundColor, card);
    expect(
      wfmThemeData(Brightness.dark).colorScheme.surfaceContainerHighest,
      isNot(Colors.black),
    );
  });

  testWidgets('oled detection follows the black surface token', (t) async {
    await t.pumpWidget(MaterialApp(
      theme: wfmThemeData(Brightness.dark, oled: true),
      home: Builder(builder: (context) {
        expect(isOledTheme(context), isTrue);
        return const SizedBox();
      }),
    ));
  });

  testWidgets('setup submits via password field done action', (t) async {
    Api.i = Api(FakeClient({
      'GET /api/setup': (_) => {'needsSetup': true},
      'POST /api/setup': (_) => {'csrf': 'c', 'user': userJson},
      'GET /api/roles': (_) => {
            'creatable': ['student'],
            'canManage': true,
            'canAudit': true
          },
      'GET *': (_) => [],
    }));
    await t.pumpWidget(const app.WfmApp());
    await settle(t);
    expect(find.byType(app.SetupPage), findsOneWidget);
    await t.enterText(find.byType(TextField).at(0), 'Ada');
    await t.enterText(find.byType(TextField).at(1), 'ada');
    await t.enterText(find.byType(TextField).at(2), 'pw');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(find.byType(app.Shell), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('language selection persists locale', (t) async {
    installApi(extra: {'GET *': (_) => []});
    await t.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const app.WfmApp());
    await settle(t);
    await t.tap(find.widgetWithText(ListTile, 'Settings').first);
    await settle(t);
    await t.tap(find.byType(DropdownButtonFormField<Locale?>));
    await settle(t);
    await t.tap(find.text('简体中文').last);
    await t.pump();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('locale'), 'zh');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('system language clears locale preference', (t) async {
    installApi(extra: {'GET *': (_) => []});
    SharedPreferences.setMockInitialValues(
        {'server': 'http://test', 'locale': 'zh'});
    await t.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const app.WfmApp());
    await settle(t);
    await t.tap(find.widgetWithText(ListTile, '设置').first);
    await settle(t);
    await t.tap(find.byType(DropdownButtonFormField<Locale?>));
    await settle(t);
    await t.tap(find.text('跟随系统').last);
    await t.pump();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('locale'), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('auth pickers change locale and theme', (t) async {
    Api.i = Api(FakeClient({
      'GET /api/setup': (_) => {'needsSetup': true},
    }));
    await t.pumpWidget(const app.WfmApp());
    await settle(t);
    await t.tap(find.byType(DropdownButton<Locale?>));
    await settle(t);
    await t.tap(find.text('简体中文').last);
    await t.pump();
    await t.tap(find.byIcon(Icons.dark_mode));
    await t.pump();
    final appState = t.state<app.WfmAppState>(find.byType(app.WfmApp));
    expect(appState.appTheme, app.AppTheme.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('locale'), 'zh');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('narrow auth bar uses theme dropdown', (t) async {
    Api.i = Api(FakeClient({
      'GET /api/setup': (_) => {'needsSetup': true},
    }));
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(const app.WfmApp());
    await settle(t);
    expect(find.byType(PopupMenuButton<app.AppTheme>), findsOneWidget);
    await t.tap(find.byType(PopupMenuButton<app.AppTheme>));
    await settle(t);
    await t.tap(find.text('OLED').last);
    await settle(t);
    final appState = t.state<app.WfmAppState>(find.byType(app.WfmApp));
    expect(appState.appTheme, app.AppTheme.oled);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('notices stack, close and auto-dismiss', (t) async {
    Api.i = Api(FakeClient({
      'GET /api/setup': (_) => {'needsSetup': true},
      'POST /api/setup': (_) => http.Response('{"error":"nope"}', 400),
    }));
    await t.pumpWidget(const app.WfmApp());
    await settle(t);
    await t.tap(find.byType(FilledButton));
    await settle(t);
    expect(find.byType(app.Notice), findsOneWidget);
    await t.tap(find.byType(FilledButton));
    await settle(t);
    expect(find.byType(app.Notice), findsNWidgets(2));
    await t.tap(find.descendant(
        of: find.byType(app.Notice).first, matching: find.byIcon(Icons.close)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(app.Notice), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(app.Notice), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('create account uses first creatable role', (t) async {
    Api.i = Api(sessionClient())
      ..csrf = 'tok'
      ..user = User.fromJson(userJson)
      ..caps = Caps.fromJson({
        'creatable': ['teacher'],
        'canManage': true,
        'canAudit': true
      });
    await t.pumpWidget(testApp(const ManagePage()));
    await settle(t);
    await t.tap(find.byType(FloatingActionButton));
    await settle(t);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('teacher'), findsWidgets);
    await t.tap(find.text('Cancel'));
    await settle(t);
    await t.pumpWidget(const SizedBox());
  });
}
