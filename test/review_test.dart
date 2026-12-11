import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/api.dart';
import 'package:wfm/main.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/prefs.dart';
import 'package:wfm/projects.dart';
import 'package:wfm/review.dart';
import 'helpers.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    Prefs.i.resetForTesting();
    openExternalForTesting = null;
  });

  Future<void> pumpReview(WidgetTester t,
      {Map<String, dynamic> extra = const {}}) async {
    final api = installApi(extra: extra);
    api.user = User.fromJson({...userJson, 'role': 'teacher'});
    await t.binding.setSurfaceSize(const Size(1100, 800));
    await t.pumpWidget(testApp(const ReviewPage()));
    await settle(t);
  }

  testWidgets('review page groups, filters, downloads and reviews work',
      (t) async {
    final opened = <String>[];
    final reviewPosts = <String>[];
    openExternalForTesting = (url) async => opened.add(url);
    await pumpReview(t, extra: {
      'POST /api/projects/p1/review': (req) {
        reviewPosts.add(req.body);
        return {'status': 'reviewed'};
      },
      'POST /api/projects/p3/final-cut/review': (req) {
        reviewPosts.add(req.body);
        return {'finalState': 'approved'};
      },
    });
    expect(find.text('Film 1'), findsOneWidget);
    expect(find.text('Short Film'), findsNothing);
    await t.tap(find.text('Film 1'));
    await settle(t);
    expect(find.text('Short Film'), findsOneWidget);
    await t.tap(find.byTooltip('Open review export').first);
    await settle(t);
    expect(opened.single,
        contains('/api/projects/p1/download?path=Exports%2Ffinal.mp4&dl=true'));
    await t.tap(find.byTooltip('Mark reviewed').first);
    await settle(t);
    expect(reviewPosts.single, contains('reviewed'));
    await t.tap(find.byTooltip('Return to draft').first);
    await settle(t);
    expect(reviewPosts.last, contains('draft'));

    await t.tap(find.byType(DropdownButtonFormField<String>));
    await settle(t);
    await t.tap(find.text('Teacher Two').last);
    await settle(t);
    expect(find.text('Film 1'), findsNothing);
    expect(find.text('No class'), findsOneWidget);
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await settle(t);
    await t.tap(find.text('All teachers').last);
    await settle(t);

    await t.tap(find.text('Final cuts'));
    await settle(t);
    expect(find.text('Film 2'), findsOneWidget);
    expect(find.text('Finished Cut'), findsOneWidget);
    await t.tap(find.byTooltip('Mark reviewed').first);
    await settle(t);
    expect(reviewPosts.last, contains('approved'));
  });

  testWidgets('review rows open projects outside the shell', (t) async {
    await pumpReview(t);
    await t.tap(find.text('Final cuts'));
    await settle(t);
    await t.tap(find.text('Finished Cut'));
    await settle(t);
    expect(find.byType(ProjectPage), findsOneWidget);
  });

  testWidgets('turned in is limited to teacher accounts', (t) async {
    var turnedInCalls = 0;
    installApi(extra: {
      'GET /api/review/turned-in': (_) {
        turnedInCalls++;
        return <dynamic>[];
      },
      'GET /api/review/final-cuts': (_) => <dynamic>[],
    });
    await t.binding.setSurfaceSize(const Size(1100, 800));
    for (final role in ['owner', 'admin', 'mod', 'student']) {
      Api.i.user = User.fromJson({...userJson, 'role': role});
      await t.pumpWidget(testApp(ReviewPage(key: Key(role))));
      await settle(t);
      expect(find.text('Turned in'), findsNothing, reason: role);
      expect(find.text('Final cuts'), findsNothing, reason: role);
      expect(find.byType(TabBar), findsNothing, reason: role);
      expect(find.text('Nothing waiting for review'), findsOneWidget,
          reason: role);
    }
    expect(turnedInCalls, 0);

    Api.i.user = User.fromJson({...userJson, 'role': 'teacher'});
    await t.pumpWidget(testApp(const ReviewPage(key: Key('teacher'))));
    await settle(t);
    expect(find.text('Turned in'), findsOneWidget);
    expect(find.text('Final cuts'), findsOneWidget);
    expect(find.byType(TabBar), findsOneWidget);
    expect(turnedInCalls, 1);
    await t.binding.setSurfaceSize(const Size(800, 600));
  });

  testWidgets('review page errors and empty states render', (t) async {
    await pumpReview(t, extra: {
      'GET /api/review/turned-in': (_) =>
          http.Response('{"error":"forced"}', 500),
    });
    expect(find.textContaining('forced'), findsOneWidget);
    await t.tap(find.text('Retry'));
    await settle(t);

    final api = installApi(extra: {
      'GET /api/review/turned-in': (_) => <dynamic>[],
      'GET /api/review/final-cuts': (_) => <dynamic>[],
    });
    api.user = User.fromJson({...userJson, 'role': 'teacher'});
    await t.pumpWidget(testApp(const ReviewPage(key: Key('empty'))));
    await settle(t);
    expect(find.text('Nothing waiting for review'), findsOneWidget);
  });

  testWidgets('managed final cut asks for an export and sends it', (t) async {
    final api = installApi(extra: {
      'POST /api/projects/p1/final-cut': (_) => {'finalState': 'final'},
    });
    api.user = User.fromJson({...userJson, 'classId': 'c1'});
    await t.binding.setSurfaceSize(const Size(1100, 800));
    await t.pumpWidget(testApp(ProjectPage(
        project: Project.fromJson({
      'id': 'p1',
      'displayName': 'Short Film',
      'ownerId': 'u1',
      'access': 'owner',
      'submitAllowed': true,
    }))));
    await settle(t);
    await t.tap(find.byTooltip('Mark as final cut'));
    await settle(t);
    expect(find.text('final.mp4'), findsOneWidget);
    await t.tap(find.text('final.mp4'));
    await settle(t);
    expect(lastRequest!.url.path, '/api/projects/p1/final-cut');
    expect(lastRequest!.body, contains('Exports/final.mp4'));
    expect(find.text('Final cut'), findsOneWidget);
  });

  testWidgets('final cut cancellation, empty exports and personal confirm work',
      (t) async {
    installApi(extra: {
      'POST /api/projects/p1/final-cut': (_) => {'finalState': 'final'},
      'GET /api/projects/p1/files': (_) => <dynamic>[],
    });
    await t.binding.setSurfaceSize(const Size(1100, 800));
    final project = Project.fromJson({
      'id': 'p1',
      'displayName': 'Short Film',
      'ownerId': 'u1',
      'access': 'owner',
      'submitAllowed': true,
    });
    await t.pumpWidget(testApp(ProjectPage(project: project)));
    await settle(t);
    await t.tap(find.byTooltip('Mark as final cut'));
    await settle(t);
    expect(find.textContaining('Mark Short Film as the final cut?'),
        findsOneWidget);
    await t.tap(find.text('Cancel'));
    await settle(t);

    final api = Api.i;
    api.user = User.fromJson({...userJson, 'classId': 'c1'});
    await t.tap(find.byTooltip('Mark as final cut'));
    await settle(t);
    expect(
        find.text('No exports yet. Render the project first.'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await settle(t);
    expect(lastRequest!.url.path, isNot('/api/projects/p1/final-cut'));
  });

  testWidgets('withdraw final cut confirms and narrow menu exposes actions',
      (t) async {
    installApi(extra: {
      'POST /api/projects/p1/final-cut': (_) => {'finalState': ''},
    });
    await t.binding.setSurfaceSize(const Size(400, 800));
    await t.pumpWidget(testApp(ProjectPage(
        project: Project.fromJson({
      'id': 'p1',
      'displayName': 'Short Film',
      'ownerId': 'u1',
      'access': 'owner',
      'finalState': 'final',
      'submitAllowed': true,
    }))));
    await settle(t);
    await t.tap(find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(PopupMenuButton<String>)));
    await settle(t);
    expect(find.text('Remove final cut'), findsOneWidget);
    await t.tap(find.text('Remove final cut'));
    await settle(t);
    expect(find.textContaining('Remove the final cut mark'), findsOneWidget);
    await t.tap(find.text('Confirm'));
    await settle(t);
    expect(lastRequest!.url.path, '/api/projects/p1/final-cut');
    await t.binding.setSurfaceSize(const Size(800, 600));
  });

  testWidgets('managed submit chooses an export', (t) async {
    final submitPosts = <String>[];
    final api = installApi(extra: {
      'POST /api/projects/p1/submit': (req) {
        submitPosts.add(req.body);
        return {'status': 'submitted'};
      },
    });
    api.user = User.fromJson({...userJson, 'classId': 'c1'});
    await t.binding.setSurfaceSize(const Size(1100, 800));
    await t.pumpWidget(testApp(ProjectPage(
        project: Project.fromJson({
      'id': 'p1',
      'displayName': 'Short Film',
      'ownerId': 'u1',
      'access': 'owner',
      'submitAllowed': true,
    }))));
    await settle(t);
    await t.tap(find.byTooltip('Submit for review'));
    await settle(t);
    await t.tap(find.text('final.mp4'));
    await settle(t);
    expect(submitPosts.single, contains('Exports/final.mp4'));
    expect(find.text('Submitted'), findsOneWidget);
  });

  testWidgets('review shell navigation and failure snacks are covered',
      (t) async {
    installApi(extra: {
      'GET /api/me': (_) => {
            'csrf': 'tok',
            'user': {...userJson, 'role': 'teacher'},
          },
      'POST /api/projects/p1/review': (_) =>
          http.Response('{"error":"no"}', 500),
    });
    await t.binding.setSurfaceSize(const Size(1100, 800));
    await t.pumpWidget(const WfmApp());
    await settle(t);
    await t.tap(find.widgetWithText(ListTile, 'For review').first);
    await settle(t);
    await t.tap(find.text('Film 1'));
    await settle(t);
    await t.tap(find.byTooltip('Mark reviewed').first);
    await settle(t);
    expect(find.textContaining('no'), findsWidgets);
    openExternalForTesting = (_) {
      throw StateError('open failed');
    };
    await t.tap(find.byTooltip('Open review export').first);
    await settle(t);
    expect(find.textContaining('open failed'), findsOneWidget);
    await t.tap(find.text('Short Film'));
    await settle(t);
    expect(find.byType(ProjectPage), findsOneWidget);
    await t.binding.setSurfaceSize(const Size(800, 600));
  });

  testWidgets('project list final cut chips render in card and row layouts',
      (t) async {
    final projects = [
      {
        'id': 'p1',
        'displayName': 'Final Film',
        'ownerId': 'u1',
        'access': 'owner',
        'finalState': 'final'
      },
      {
        'id': 'p2',
        'displayName': 'Approved Film',
        'ownerId': 'u1',
        'access': 'owner',
        'finalState': 'approved'
      },
    ];
    installApi(extra: {'GET /api/projects': (_) => projects});
    await t.binding.setSurfaceSize(const Size(1100, 800));
    await t.pumpWidget(testApp(const ProjectsPage()));
    await settle(t);
    expect(find.text('Final cut'), findsWidgets);
    expect(find.text('Final approved'), findsWidgets);
    await t.tap(find.byTooltip('List view'));
    await settle(t);
    expect(find.text('Final cut'), findsWidgets);
    expect(find.text('Final approved'), findsWidgets);
    await t.binding.setSurfaceSize(const Size(800, 600));
  });

  testWidgets(
      'project detail approved chip, final error, and narrow withdraw items',
      (t) async {
    final api = installApi(extra: {
      'POST /api/projects/p1/final-cut': (_) =>
          http.Response('{"error":"no"}', 500),
    });
    api.user = User.fromJson({...userJson, 'classId': 'c1'});
    await t.binding.setSurfaceSize(const Size(1100, 800));
    await t.pumpWidget(testApp(ProjectPage(
        key: const Key('approved-project'),
        project: Project.fromJson({
          'id': 'p1',
          'displayName': 'Short Film',
          'ownerId': 'u1',
          'access': 'owner',
          'finalState': 'approved',
          'submitAllowed': true,
        }))));
    await settle(t);
    expect(find.text('Final approved'), findsOneWidget);

    await t.binding.setSurfaceSize(const Size(400, 800));
    await t.pumpWidget(testApp(ProjectPage(
        key: const Key('submitted-project'),
        project: Project.fromJson({
          'id': 'p1',
          'displayName': 'Short Film',
          'ownerId': 'u1',
          'access': 'owner',
          'status': 'submitted',
          'submitAllowed': true,
        }))));
    await settle(t);
    await t.tap(find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(PopupMenuButton<String>)));
    await settle(t);
    expect(find.text('Mark as final cut'), findsOneWidget);
    expect(find.text('Withdraw submission'), findsOneWidget);
    await t.tap(find.text('Mark as final cut'));
    await settle(t);
    await t.tap(find.text('final.mp4'));
    await settle(t);
    expect(find.textContaining('no'), findsWidgets);
    await t.binding.setSurfaceSize(const Size(800, 600));
  });
}
