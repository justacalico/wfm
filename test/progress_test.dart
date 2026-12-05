import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/api.dart';
import 'package:wfm/main.dart';
import 'package:wfm/progress.dart';
import 'package:wfm/projects.dart';
import 'helpers.dart';

final editableProject = Project.fromJson({
  'id': 'p1',
  'name': 'short-film',
  'displayName': 'Short Film',
  'createdAt': 1700000000,
  'submitAllowed': true,
});

Map<String, dynamic> progressTree({bool scriptDone = false}) => {
      'items': [
        {
          'id': 'root',
          'title': 'Plan',
          'done': false,
          'children': [
            {
              'id': 'script',
              'title': 'Script',
              'done': scriptDone,
              'children': []
            },
            {'id': 'boards', 'title': 'Boards', 'done': false, 'children': []},
          ]
        }
      ]
    };

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
  });

  Future<void> pump(WidgetTester t, Widget w) async {
    await t.pumpWidget(testApp(w));
    await settle(t);
  }

  test('outline parser round trips nested stages and keeps matching progress',
      () {
    final existing = [
      ProgressItem(id: 'root', title: 'Plan', children: [
        ProgressItem(id: 'script', title: 'Script', done: true),
      ])
    ];
    final items = progressFromOutline(
        'Plan\n\t- Script\n  - Boards\n\nNew stage\n  - Child\nSkipped deep\n        - Clamped\n- \n',
        existing);
    expect(items.map((e) => e.title), ['Plan', 'New stage', 'Skipped deep']);
    expect(items[0].id, 'root');
    expect(items[0].children.map((e) => e.title), ['Script', 'Boards']);
    expect(items[0].children[0].id, 'script');
    expect(items[0].children[0].done, isTrue);
    expect(items[1].children.single.title, 'Child');
    expect(items[2].children.single.title, 'Clamped');
    expect(progressOutline(items),
        contains('- Plan\n  - Script\n  - Boards\n- New stage'));
  });

  testWidgets('project progress toggles nested stages and reports errors',
      (t) async {
    var patchCalls = 0;
    installApi(extra: {
      'GET /api/projects/p1/progress': (_) => progressTree(scriptDone: true),
      'PATCH /api/projects/p1/progress/root': (req) {
        patchCalls++;
        if (patchCalls > 1) return http.Response('{"error":"no"}', 500);
        return {
          'items': [
            {
              'id': 'root',
              'title': 'Plan',
              'done': true,
              'children': [
                {
                  'id': 'script',
                  'title': 'Script',
                  'done': true,
                  'children': []
                },
                {
                  'id': 'boards',
                  'title': 'Boards',
                  'done': true,
                  'children': []
                },
              ]
            }
          ]
        };
      },
    });
    await pump(t, ProjectProgressTab(project: editableProject));
    expect(find.text('1 of 2 complete'), findsOneWidget);
    expect(find.text('Script'), findsOneWidget);
    await t.tap(find.byType(Checkbox).first);
    await settle(t);
    expect(patchCalls, 1);
    expect(jsonDecode(lastRequest!.body)['done'], isTrue);
    expect(find.text('2 of 2 complete'), findsOneWidget);
    await t.tap(find.byType(Checkbox).first);
    await settle(t);
    expect(patchCalls, 2);
    expect(find.byType(Notice), findsWidgets);
  });

  testWidgets(
      'edit stages dialog parses outlines and cancel keeps the old tree',
      (t) async {
    var puts = 0;
    installApi(extra: {
      'GET /api/projects/p1/progress': (_) => progressTree(scriptDone: true),
      'PUT /api/projects/p1/progress': (req) {
        puts++;
        return {'items': jsonDecode(req.body)['items']};
      },
    });
    await pump(t, ProjectProgressTab(project: editableProject));
    await t.tap(find.byTooltip('Edit stages'));
    await settle(t);
    expect(find.text('Progress stages'), findsOneWidget);
    await t.enterText(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)),
        'Plan\n  Script\n  Boards\n    Music\nFinish');
    await t.tap(find.text('Save'));
    await settle(t);
    expect(puts, 1);
    final sent = jsonDecode(lastRequest!.body)['items'] as List;
    expect(sent[0]['id'], 'root');
    expect(sent[0]['children'][0]['id'], 'script');
    expect(sent[0]['children'][0]['done'], isTrue);
    expect(sent[0]['children'][1]['children'][0]['title'], 'Music');
    expect(sent[1]['title'], 'Finish');

    await t.tap(find.byTooltip('Edit stages'));
    await settle(t);
    await t.tap(find.text('Cancel'));
    await settle(t);
    expect(puts, 1);
  });

  testWidgets('saving stages shows errors without losing the checklist',
      (t) async {
    installApi(extra: {
      'GET /api/projects/p1/progress': (_) => progressTree(),
      'PUT /api/projects/p1/progress': (_) =>
          http.Response('{"error":"no"}', 500),
    });
    await pump(t, ProjectProgressTab(project: editableProject));
    await t.tap(find.byTooltip('Edit stages'));
    await settle(t);
    await t.tap(find.text('Save'));
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
    expect(find.text('Plan'), findsWidgets);
  });

  testWidgets('empty projects can apply the account template', (t) async {
    var templateCalls = 0;
    var puts = 0;
    installApi(extra: {
      'GET /api/projects/p1/progress': (_) => {'items': []},
      'GET /api/me/progress-template': (_) {
        templateCalls++;
        if (templateCalls == 1) {
          return http.Response('{"error":"no"}', 500);
        }
        return progressTree();
      },
      'PUT /api/projects/p1/progress': (req) {
        puts++;
        return {'items': jsonDecode(req.body)['items']};
      },
    });
    await pump(t, ProjectProgressTab(project: editableProject));
    expect(find.text('No progress stages yet'), findsOneWidget);
    await t.tap(find.text('Use my template'));
    await settle(t);
    expect(find.byType(Notice), findsWidgets);
    expect(puts, 0);
    await t.tap(find.text('Use my template'));
    await settle(t);
    expect(puts, 1);
    expect(find.text('Plan'), findsWidgets);

    final readOnly = Project.fromJson({
      'id': 'p1',
      'name': 'shared',
      'displayName': 'Shared',
      'ownerId': 'someone',
      'access': 'view',
    });
    await pump(t, ProjectProgressTab(project: readOnly));
    expect(find.text('Use my template'), findsNothing);
  });

  testWidgets('edit stages dialog fits narrow screens', (t) async {
    addTearDown(t.view.reset);
    await t.binding.setSurfaceSize(const Size(420, 800));
    installApi(extra: {
      'GET /api/projects/p1/progress': (_) => progressTree(),
    });
    await pump(t, ProjectProgressTab(project: editableProject));
    await t.tap(find.byTooltip('Edit stages'));
    await settle(t);
    expect(find.text('Progress stages'), findsOneWidget);
  });

  testWidgets('progress load errors can be retried', (t) async {
    var loads = 0;
    installApi(extra: {
      'GET /api/projects/p1/progress': (_) {
        loads++;
        return loads == 1
            ? http.Response('{"error":"offline"}', 500)
            : progressTree();
      },
    });
    await pump(t, ProjectProgressTab(project: editableProject));
    expect(find.text('Retry'), findsOneWidget);
    await t.tap(find.text('Retry'));
    await settle(t);
    expect(find.text('Plan'), findsWidgets);
  });

  testWidgets('template page edits, retries and saves the personal outline',
      (t) async {
    var loads = 0;
    var saves = 0;
    installApi(extra: {
      'GET /api/me/progress-template': (_) {
        loads++;
        return loads == 1
            ? http.Response('{"error":"offline"}', 500)
            : progressTree(scriptDone: true);
      },
      'PUT /api/me/progress-template': (req) {
        saves++;
        if (saves == 1) return http.Response('{"error":"no"}', 500);
        return {'items': jsonDecode(req.body)['items']};
      },
    });
    await pump(t, const ProgressTemplatePage());
    expect(find.text('Retry'), findsOneWidget);
    await t.tap(find.text('Retry'));
    await settle(t);
    expect(find.byType(TextField), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Idea\n  Script\nFilm');
    await t.tap(find.text('Save'));
    await settle(t);
    expect(saves, 1);
    expect(find.byType(Notice), findsWidgets);
    await t.tap(find.text('Save'));
    await settle(t);
    expect(saves, 2);
    final sent = jsonDecode(lastRequest!.body)['items'] as List;
    expect(sent[0]['title'], 'Idea');
    expect(sent[0]['children'][0]['title'], 'Script');
    expect(sent[0]['children'][0]['done'], isFalse);
  });

  testWidgets('project page exposes progress as a tab', (t) async {
    installApi(extra: {
      'GET /api/projects/p1/progress': (_) => progressTree(),
    });
    await pump(t, ProjectPage(project: editableProject));
    await t.tap(find.text('Progress'));
    await settle(t);
    expect(find.byType(ProjectProgressTab), findsOneWidget);
    expect(find.text('Plan'), findsWidgets);
  });
}
