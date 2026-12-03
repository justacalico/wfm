import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm_landing/main.dart';
import 'package:wfm_landing/releases.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LandingPage.releaseFactoryForTesting =
        () => ReleaseFetcher(MockClient((_) async => http.Response('[]', 200)));
  });

  testWidgets('landing page renders', (tester) async {
    await tester.pumpWidget(const LandingApp());
    await tester.pumpAndSettle();
    expect(find.text('WFM'), findsOneWidget);
    await tester.dragUntilVisible(find.text('All releases on GitLab'),
        find.byType(ListView), const Offset(0, -300));
    expect(find.text('Downloads'), findsOneWidget);
    expect(find.text('All releases on GitLab'), findsOneWidget);
  });

  testWidgets('downloads only list assets published for the release',
      (tester) async {
    LandingPage.releaseFactoryForTesting = () => ReleaseFetcher(MockClient(
        (_) async => http.Response(
            '[{"tag_name":"v1.0.0","name":"WFM 1.0","assets":{"links":[{"name":"wfm-desktop-1.0.0-windows-x64.zip","direct_asset_url":"https://gitlab.com/x/windows"},{"name":"wfm-1.0.0-ios-unsigned.ipa","direct_asset_url":"https://gitlab.com/x/ios"}]}}]',
            200)));
    await tester.pumpWidget(const LandingApp());
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
        find.text('wfm-desktop-1.0.0-windows-x64.zip'),
        find.byType(ListView),
        const Offset(0, -300));
    expect(find.text('wfm-desktop-1.0.0-windows-x64.zip'), findsOneWidget);
    expect(find.text('wfm-1.0.0-ios-unsigned.ipa'), findsOneWidget);
    expect(find.text('wfm-desktop-1.0.0-macos-arm64.tar.gz'), findsNothing);
    expect(find.text('wfm-1.0.0-android.apk'), findsNothing);
  });
}
