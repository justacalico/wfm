import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/api.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/prefs.dart';
import 'package:wfm/projects.dart';

import 'helpers.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    Prefs.i.resetForTesting();
    openExternalForTesting = null;
  });

  testWidgets('managed final cut asks for an export and sends it', (t) async {
    final api = installApi(
      extra: {
        'POST /api/projects/p1/final-cut': (_) => {'finalState': 'final'},
      },
    );
    api.user = User.fromJson({...userJson, 'classId': 'c1'});
    await t.binding.setSurfaceSize(const Size(1100, 800));
    await t.pumpWidget(
      testApp(
        ProjectPage(
          project: Project.fromJson({
            'id': 'p1',
            'displayName': 'Short Film',
            'ownerId': 'u1',
            'access': 'owner',
            'submitAllowed': true,
          }),
        ),
      ),
    );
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

  testWidgets(
    'final cut cancellation, empty exports and personal confirm work',
    (t) async {
      installApi(
        extra: {
          'POST /api/projects/p1/final-cut': (_) => {'finalState': 'final'},
          'GET /api/projects/p1/files': (_) => <dynamic>[],
        },
      );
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
      expect(
        find.textContaining('Mark Short Film as the final cut?'),
        findsOneWidget,
      );
      await t.tap(find.text('Cancel'));
      await settle(t);

      final api = Api.i;
      api.user = User.fromJson({...userJson, 'classId': 'c1'});
      await t.tap(find.byTooltip('Mark as final cut'));
      await settle(t);
      expect(
        find.text('No exports yet. Render the project first.'),
        findsOneWidget,
      );
      await t.tap(find.text('Cancel'));
      await settle(t);
      expect(lastRequest!.url.path, isNot('/api/projects/p1/final-cut'));
    },
  );

  testWidgets('withdraw final cut confirms and narrow menu exposes actions', (
    t,
  ) async {
    installApi(
      extra: {
        'POST /api/projects/p1/final-cut': (_) => {'finalState': ''},
      },
    );
    await t.binding.setSurfaceSize(const Size(400, 800));
    await t.pumpWidget(
      testApp(
        ProjectPage(
          project: Project.fromJson({
            'id': 'p1',
            'displayName': 'Short Film',
            'ownerId': 'u1',
            'access': 'owner',
            'finalState': 'final',
            'submitAllowed': true,
          }),
        ),
      ),
    );
    await settle(t);
    await t.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(PopupMenuButton<String>),
      ),
    );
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
    final api = installApi(
      extra: {
        'POST /api/projects/p1/submit': (req) {
          submitPosts.add(req.body);
          return {'status': 'submitted'};
        },
      },
    );
    api.user = User.fromJson({...userJson, 'classId': 'c1'});
    await t.binding.setSurfaceSize(const Size(1100, 800));
    await t.pumpWidget(
      testApp(
        ProjectPage(
          project: Project.fromJson({
            'id': 'p1',
            'displayName': 'Short Film',
            'ownerId': 'u1',
            'access': 'owner',
            'submitAllowed': true,
          }),
        ),
      ),
    );
    await settle(t);
    await t.tap(find.byTooltip('Submit for review'));
    await settle(t);
    await t.tap(find.text('final.mp4'));
    await settle(t);
    expect(submitPosts.single, contains('Exports/final.mp4'));
    expect(find.text('Submitted'), findsOneWidget);
  });

  testWidgets('project list final cut chips render in card and row layouts', (
    t,
  ) async {
    final projects = [
      {
        'id': 'p1',
        'displayName': 'Final Film',
        'ownerId': 'u1',
        'access': 'owner',
        'finalState': 'final',
      },
      {
        'id': 'p2',
        'displayName': 'Approved Film',
        'ownerId': 'u1',
        'access': 'owner',
        'finalState': 'approved',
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
      final api = installApi(
        extra: {
          'POST /api/projects/p1/final-cut': (_) =>
              http.Response('{"error":"no"}', 500),
        },
      );
      api.user = User.fromJson({...userJson, 'classId': 'c1'});
      await t.binding.setSurfaceSize(const Size(1100, 800));
      await t.pumpWidget(
        testApp(
          ProjectPage(
            key: const Key('approved-project'),
            project: Project.fromJson({
              'id': 'p1',
              'displayName': 'Short Film',
              'ownerId': 'u1',
              'access': 'owner',
              'finalState': 'approved',
              'submitAllowed': true,
            }),
          ),
        ),
      );
      await settle(t);
      expect(find.text('Final approved'), findsOneWidget);

      await t.binding.setSurfaceSize(const Size(400, 800));
      await t.pumpWidget(
        testApp(
          ProjectPage(
            key: const Key('submitted-project'),
            project: Project.fromJson({
              'id': 'p1',
              'displayName': 'Short Film',
              'ownerId': 'u1',
              'access': 'owner',
              'status': 'submitted',
              'submitAllowed': true,
            }),
          ),
        ),
      );
      await settle(t);
      await t.tap(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await settle(t);
      expect(find.text('Mark as final cut'), findsOneWidget);
      expect(find.text('Withdraw submission'), findsOneWidget);
      await t.tap(find.text('Mark as final cut'));
      await settle(t);
      await t.tap(find.text('final.mp4'));
      await settle(t);
      expect(find.textContaining('no'), findsWidgets);
      await t.binding.setSurfaceSize(const Size(800, 600));
    },
  );
  testWidgets('staff filter narrows projects to work waiting for review', (
    t,
  ) async {
    final api = installApi(
      extra: {
        'GET /api/projects': (_) => [
              {
                'id': 'p1',
                'displayName': 'Draft Film',
                'ownerId': 'u1',
                'access': 'owner',
                'createdAt': 1,
              },
              {
                'id': 'p2',
                'displayName': 'Submitted Film',
                'ownerId': 'u2',
                'access': 'view',
                'relationship': 'student',
                'status': 'submitted',
                'createdAt': 2,
              },
              {
                'id': 'p3',
                'displayName': 'Final Film',
                'ownerId': 'u3',
                'access': 'view',
                'relationship': 'student',
                'finalState': 'final',
                'createdAt': 3,
              },
            ],
      },
    );
    api.user = User.fromJson({
      'id': 'u9',
      'username': 'teach',
      'role': 'teacher',
    });
    await t.pumpWidget(testApp(const ProjectsPage()));
    await settle(t);
    expect(find.text('Needs review'), findsOneWidget);
    expect(find.text('Draft Film'), findsOneWidget);
    await t.tap(find.text('Needs review'));
    await settle(t);
    expect(find.text('Draft Film'), findsNothing);
    expect(find.text('Submitted Film'), findsOneWidget);
    expect(find.text('Final Film'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'missing');
    await settle(t);
    expect(find.text('Nothing waiting for review'), findsOneWidget);
  });

  testWidgets('students do not see the review filter', (t) async {
    final api = installApi();
    api.user = User.fromJson({
      'id': 'u8',
      'username': 'stud',
      'role': 'student',
    });
    await t.pumpWidget(testApp(const ProjectsPage()));
    await settle(t);
    expect(find.text('Needs review'), findsNothing);
  });

  testWidgets('staff approve and return final cuts from the project', (
    t,
  ) async {
    final posts = <String>[];
    final api = installApi(
      extra: {
        'POST /api/projects/p1/final-cut/review': (req) {
          posts.add(req.body);
          return {'finalState': posts.length == 1 ? 'approved' : ''};
        },
      },
    );
    api.user = User.fromJson({
      'id': 'u9',
      'username': 'teach',
      'role': 'teacher',
    });
    await t.binding.setSurfaceSize(const Size(1100, 800));
    await t.pumpWidget(
      testApp(
        ProjectPage(
          project: Project.fromJson({
            'id': 'p1',
            'displayName': 'Student Film',
            'ownerId': 'u2',
            'access': 'view',
            'finalState': 'final',
          }),
        ),
      ),
    );
    await settle(t);
    await t.tap(find.byTooltip('Approve final cut'));
    await settle(t);
    expect(posts.single, contains('approved'));
    expect(find.text('Final approved'), findsOneWidget);

    await t.pumpWidget(
      testApp(
        ProjectPage(
          key: const Key('return-final'),
          project: Project.fromJson({
            'id': 'p1',
            'displayName': 'Student Film',
            'ownerId': 'u2',
            'access': 'view',
            'finalState': 'final',
          }),
        ),
      ),
    );
    await settle(t);
    await t.tap(find.byTooltip('Return to draft'));
    await settle(t);
    expect(posts.last, contains('draft'));
    expect(find.text('Final cut'), findsNothing);
    await t.binding.setSurfaceSize(const Size(800, 600));
  });

  testWidgets('final cut review failures surface as a notice', (t) async {
    final api = installApi(
      extra: {
        'POST /api/projects/p1/final-cut/review': (_) =>
            http.Response('{"error":"review failed"}', 500),
      },
    );
    api.user = User.fromJson({
      'id': 'u9',
      'username': 'teach',
      'role': 'teacher',
    });
    await t.binding.setSurfaceSize(const Size(1100, 800));
    await t.pumpWidget(
      testApp(
        ProjectPage(
          project: Project.fromJson({
            'id': 'p1',
            'displayName': 'Student Film',
            'ownerId': 'u2',
            'access': 'view',
            'finalState': 'final',
          }),
        ),
      ),
    );
    await settle(t);
    await t.tap(find.byTooltip('Approve final cut'));
    await settle(t);
    expect(find.textContaining('review failed'), findsWidgets);
    await t.binding.setSurfaceSize(const Size(800, 600));
  });
}
