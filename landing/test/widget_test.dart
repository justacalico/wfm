import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm_landing/main.dart';
import 'package:wfm_landing/pages/downloads_page.dart';
import 'package:wfm_landing/releases.dart';
import 'package:wfm_landing/shell.dart';

ReleaseFetcher mockReleases([String body = '[]']) {
  return ReleaseFetcher(MockClient((_) async => http.Response(body, 200)));
}

void main() {
  test('oled theme uses black neutral surfaces', () {
    final theme = landingThemeData(Brightness.dark, oled: true);
    final scheme = theme.colorScheme;
    for (final color in [
      scheme.surface,
      scheme.surfaceDim,
      scheme.surfaceBright,
      scheme.surfaceContainerLowest,
      scheme.surfaceContainerLow,
      scheme.surfaceContainer,
      scheme.surfaceContainerHigh,
      scheme.surfaceContainerHighest,
    ]) {
      expect(color, Colors.black);
    }
    expect(theme.scaffoldBackgroundColor, Colors.black);
    expect(theme.cardTheme.color, Colors.black);
    expect(theme.popupMenuTheme.color, Colors.black);
    expect(
      landingThemeData(Brightness.dark).colorScheme.surfaceContainerHighest,
      isNot(Colors.black),
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DownloadsPage.releaseFactoryForTesting = () => mockReleases();
  });

  testWidgets('home renders without loading releases', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1400));
    var fetches = 0;
    DownloadsPage.releaseFactoryForTesting = () {
      fetches++;
      return mockReleases();
    };
    await tester.pumpWidget(const LandingApp());
    await tester.pumpAndSettle();

    expect(find.text('Film projects for a whole class, in one place.'),
        findsOneWidget);
    expect(find.text('Write, board and cut'), findsOneWidget);
    expect(find.text('From first idea to final render'), findsOneWidget);
    await tester.dragUntilVisible(
        find.text('Screenshots'), find.byType(ListView), const Offset(0, -300));
    expect(find.text('Screenshots'), findsOneWidget);
    expect(find.text('All releases on GitLab'), findsNothing);
    expect(fetches, 0);
  });

  testWidgets('header stays put while the page changes', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(const LandingApp());
    await tester.pumpAndSettle();

    expect(find.text('Self-hosted film production for schools'), findsNothing);
    expect(find.bySemanticsLabel('Home'), findsOneWidget);
    expect(find.bySemanticsLabel('Info'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(LandingHeader),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );

    final before = tester.getRect(find.byType(LandingHeader));
    await tester.tap(
      find.descendant(
          of: find.byType(LandingHeader), matching: find.text('Info')),
    );
    await tester.pump();

    expect(find.byType(LandingHeader), findsOneWidget);
    expect(tester.getRect(find.byType(LandingHeader)), before);
    expect(find.text('A production system, not just storage'), findsOneWidget);

    final pages = tester.state<NavigatorState>(find.byType(Navigator));
    expect(pages.canPop(), isTrue);
    final popped = await WidgetsBinding.instance.handlePopRoute();
    await tester.pump();

    expect(popped, isTrue);
    expect(
      find.text('Film projects for a whole class, in one place.'),
      findsOneWidget,
    );
    expect(tester.getRect(find.byType(LandingHeader)), before);
    expect(pages.canPop(), isFalse);
  });

  testWidgets('header navigates between content pages', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(const LandingApp());
    await tester.pumpAndSettle();

    Future<void> open(String label) async {
      await tester.tap(
        find.descendant(
          of: find.byType(LandingHeader),
          matching: find.text(label),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open('Info');
    expect(find.text('A production system, not just storage'), findsOneWidget);

    await open('Server');
    expect(find.text('Create the server'), findsOneWidget);
    expect(find.textContaining('docker run -d --name wfm'), findsOneWidget);

    await open('Clients');
    expect(find.text('Connect clients'), findsOneWidget);
    expect(find.text('Web browser'), findsOneWidget);

    await open('Deployment');
    expect(find.text('Deploy for a school'), findsOneWidget);
    await tester.dragUntilVisible(find.text('Launch checklist'),
        find.byType(ListView), const Offset(0, -300));
    expect(find.text('Launch checklist'), findsOneWidget);

    await open('Downloads');
    expect(
        find.textContaining('Desktop, web and mobile builds'), findsOneWidget);
  });

  testWidgets('downloads only list assets published for the release',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    DownloadsPage.releaseFactoryForTesting = () => mockReleases(
        '[{"tag_name":"v1.0.0","name":"WFM 1.0","assets":{"links":[{"name":"wfm-desktop-1.0.0-windows-x64.zip","direct_asset_url":"https://gitlab.com/x/windows"},{"name":"wfm-1.0.0-ios-unsigned.ipa","direct_asset_url":"https://gitlab.com/x/ios"}]}}]');
    await tester.pumpWidget(const LandingApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Downloads').first);
    await tester.pumpAndSettle();

    expect(find.text('wfm-desktop-1.0.0-windows-x64.zip'), findsOneWidget);
    expect(find.text('wfm-1.0.0-ios-unsigned.ipa'), findsOneWidget);
    expect(find.text('wfm-desktop-1.0.0-macos-arm64.tar.gz'), findsNothing);
    expect(find.text('wfm-1.0.0-android.apk'), findsNothing);
  });

  testWidgets('screenshot opens and closes the image viewer', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(const LandingApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('View screenshot').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close image viewer'), findsOneWidget);
    final viewerImage = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(Image),
    );
    expect(tester.getSize(viewerImage), const Size(1200, 780));

    final header = tester.getRect(find.byType(LandingHeader));
    final barrier = find.byWidgetPredicate(
      (widget) => widget is ModalBarrier && (widget.color?.a ?? 0) > 0.5,
    );
    expect(tester.getRect(barrier).top, lessThanOrEqualTo(header.top));
    expect(tester.getRect(barrier).bottom, greaterThanOrEqualTo(header.bottom));

    final closed = await WidgetsBinding.instance.handlePopRoute();
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(find.byTooltip('Close image viewer'), findsNothing);
    expect(
      find.text('Film projects for a whole class, in one place.'),
      findsOneWidget,
    );
  });

  testWidgets('small width keeps cards inside the viewport', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 900));
    await tester.pumpWidget(const LandingApp());
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(find.text('Write, board and cut'),
        find.byType(ListView), const Offset(0, -500));
    final tile = tester.getRect(find.byType(InfoTile).first);
    expect(tile.left, greaterThanOrEqualTo(0));
    expect(tile.right, lessThanOrEqualTo(320));

    await tester.tap(
      find.descendant(
          of: find.byType(LandingHeader), matching: find.text('Info')),
    );
    await tester.pumpAndSettle();
    final card = tester.getRect(find.byType(GuideCard).first);
    expect(card.left, greaterThanOrEqualTo(0));
    expect(card.right, lessThanOrEqualTo(320));
  });

  testWidgets('wide header fits Russian navigation', (tester) async {
    SharedPreferences.setMockInitialValues({'locale': 'ru'});
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(const LandingApp());
    await tester.pumpAndSettle();

    expect(find.text('Главная'), findsOneWidget);
    expect(find.text('Развёртывание'), findsOneWidget);
  });

  testWidgets('compact header exposes theme and language menus',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(520, 760));
    await tester.pumpWidget(const LandingApp());
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.language), findsOneWidget);
    expect(find.byIcon(Icons.brightness_6_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.brightness_6_outlined));
    await tester.pumpAndSettle();
    expect(find.text('OLED'), findsOneWidget);

    final closed = await WidgetsBinding.instance.handlePopRoute();
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(find.text('OLED'), findsNothing);
    expect(
      find.text('Film projects for a whole class, in one place.'),
      findsOneWidget,
    );
  });
}
