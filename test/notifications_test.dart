import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/announcements.dart';
import 'package:wfm/main.dart';
import 'package:wfm/notifications.dart';
import 'package:wfm/projects.dart';
import 'package:wfm/shared.dart';
import 'helpers.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
  });

  Future<void> pump(WidgetTester t, Widget w) async {
    await t.pumpWidget(testApp(w));
    await settle(t);
  }

  Future<void> pumpShell(WidgetTester t) async {
    await t.pumpWidget(const WfmApp());
    await settle(t);
    await t
        .tap(find.widgetWithText(ListTile, 'Notifications').first)
        .then((_) => settle(t));
  }

  Map<String, Object> notif(String id, String kind,
          {Map<String, Object> payload = const {},
          int readAt = 0,
          int createdAt = 1}) =>
      {
        'id': id,
        'kind': kind,
        'payload': payload,
        'readAt': readAt,
        'createdAt': createdAt
      };

  List<Map<String, Object>> allKinds() => [
        notif('n1', 'share_invite',
            payload: {'from': 'ada', 'projectName': 'Cut'}),
        notif('n2', 'share_auto',
            payload: {'from': 'ada', 'projectName': 'Cut'}),
        notif('n3', 'share_accepted',
            payload: {'from': 'bob', 'projectName': 'Cut'}),
        notif('n4', 'share_declined',
            payload: {'from': 'bob', 'projectName': 'Cut'}),
        notif('n5', 'render_done',
            payload: {'name': 'final.mp4', 'projectName': 'Cut'}),
        notif('n6', 'render_failed',
            payload: {'name': 'final.mp4', 'projectName': 'Cut'}),
        notif('n7', 'node_offline', payload: {'name': 'farm-1'}),
        notif('n8', 'comment', payload: {'from': 'ada', 'projectName': 'Cut'}),
        notif('n9', 'submit', payload: {'from': 'bob', 'projectName': 'Cut'}),
        notif('n10', 'review', payload: {'from': 'ada', 'projectName': 'Cut'}),
        notif('n11', 'review',
            payload: {'from': 'ada', 'projectName': 'Cut', 'status': 'draft'}),
        notif('n13', 'co_teacher',
            payload: {'from': 'ada', 'className': 'Period 1'}),
        notif('n14', 'auto_share_invite', payload: {'from': 'ada'}),
        notif('n15', 'auto_share_accepted', payload: {'from': 'bob'}),
        notif('n16', 'auto_share_declined', payload: {'from': 'bob'}),
        notif('n17', 'share_left',
            payload: {'from': 'ada', 'projectName': 'Cut'}),
        notif('n18', 'announcement',
            payload: {'from': 'ada', 'name': 'Term dates'}),
        notif('n19', 'announcement_comment',
            payload: {'from': 'bob', 'name': 'Term dates'}),
        notif('n20', 'reply', payload: {'from': 'ada', 'projectName': 'Cut'}),
        notif('n21', 'final_cut',
            payload: {'from': 'ada', 'projectName': 'Cut'}),
        notif('n22', 'final_review', payload: {
          'from': 'ada',
          'projectName': 'Cut',
          'status': 'approved'
        }),
        notif('n23', 'final_review',
            payload: {'from': 'ada', 'projectName': 'Cut', 'status': 'draft'}),
        notif('n12', 'mystery', readAt: 5),
      ];

  testWidgets('list renders every kind', (t) async {
    installApi(extra: {
      'GET /api/notifications': (_) => {'list': allKinds(), 'unread': 7},
    });
    await t.binding.setSurfaceSize(const Size(1280, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await pump(t, const NotificationsPage());
    for (final s in [
      'invited you to',
      'shared',
      'accepted your invite',
      'declined your invite',
      'Render finished',
      'Render failed',
      'went offline',
      'commented on',
      'submitted',
      'marked',
      'returned',
      'co-teacher',
      'wants to automatically share',
      'accepted your auto-share invite',
      'declined your auto-share invite',
      'left',
      'posted an announcement',
      'commented on Term dates',
      'replied to you',
      'as a final cut',
      'approved the final cut',
      'returned the final cut',
    ]) {
      expect(find.textContaining(s), findsWidgets);
    }
    await t.scrollUntilVisible(find.text('mystery'), 200);
    expect(find.text('mystery'), findsWidgets);
    expect(find.text('Mark all read'), findsOneWidget);
  });

  testWidgets('tap marks read and navigates in shell', (t) async {
    var read = '';
    installApi(extra: {
      'GET /api/notifications': (_) => {
            'list': [
              notif('n1', 'share_invite',
                  payload: {'from': 'ada', 'projectName': 'Cut'}),
              notif('n5', 'render_done', payload: {
                'name': 'final.mp4',
                'project': 'p1',
                'projectName': 'Cut'
              }),
              notif('n6', 'render_failed',
                  payload: {'name': 'x', 'projectName': ''}),
              notif('n7', 'comment',
                  payload: {'project': 'p1', 'projectName': 'Cut'}),
              notif('n8', 'submit',
                  payload: {'project': 'p1', 'projectName': 'Cut'}),
              notif('n9', 'review',
                  payload: {'project': 'p1', 'projectName': 'Cut'}),
              notif('n10', 'announcement',
                  payload: {'from': 'ada', 'name': 'Term dates'}),
            ],
            'unread': 3
          },
      'POST /api/notifications/n1/read': (_) {
        read = 'n1';
        return {'ok': true};
      },
      'POST /api/notifications/n5/read': (_) => {'ok': true},
      'POST /api/notifications/n7/read': (_) => {'ok': true},
      'POST /api/notifications/n8/read': (_) => {'ok': true},
      'POST /api/notifications/n9/read': (_) => {'ok': true},
      'POST /api/notifications/n10/read': (_) => {'ok': true},
      'GET /api/shares': (_) => <dynamic>[],
      'GET /api/announcements': (_) => <dynamic>[],
    });
    await pumpShell(t);
    expect(find.text('3'), findsWidgets);
    await t.tap(find.textContaining('invited you to'));
    await settle(t);
    expect(read, 'n1');
    expect(find.byType(SharedPage), findsOneWidget);
    await t
        .tap(find.widgetWithText(ListTile, 'Notifications').first)
        .then((_) => settle(t));
    await t.tap(find.textContaining('Render finished'));
    await settle(t);
    expect(find.byType(ProjectPage), findsOneWidget);
    expect(find.byType(RendersTab), findsOneWidget);
    await t
        .tap(find.widgetWithText(ListTile, 'Notifications').first)
        .then((_) => settle(t));
    await t.tap(find.textContaining('Render failed'));
    await settle(t);
    expect(find.byType(SharedPage), findsNothing);
    for (final s in ['commented on', 'submitted', 'marked']) {
      await t
          .tap(find.widgetWithText(ListTile, 'Notifications').first)
          .then((_) => settle(t));
      await t.tap(find.textContaining(s).first);
      await settle(t);
      expect(find.byType(ProjectPage), findsOneWidget);
    }
    await t
        .tap(find.widgetWithText(ListTile, 'Notifications').first)
        .then((_) => settle(t));
    await t.binding.setSurfaceSize(const Size(1280, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await settle(t);
    await t
        .tap(find.textContaining('posted an announcement: Term dates').first);
    await settle(t);
    expect(find.byType(AnnouncementsPage), findsOneWidget);
  });

  testWidgets('final cut notifications open their projects', (t) async {
    installApi(extra: {
      'GET /api/notifications': (_) => {
            'list': [
              notif('n1', 'final_cut',
                  payload: {'project': 'p1', 'projectName': 'Cut'}),
              notif('n2', 'final_review', payload: {
                'project': 'p1',
                'projectName': 'Cut',
                'status': 'approved'
              }),
            ],
            'unread': 2
          },
      'POST /api/notifications/n1/read': (_) => {'ok': true},
      'POST /api/notifications/n2/read': (_) => {'ok': true},
    });
    await pumpShell(t);
    for (final text in ['as a final cut', 'approved the final cut']) {
      await t.tap(find.textContaining(text));
      await settle(t);
      expect(find.byType(ProjectPage), findsOneWidget);
      await t
          .tap(find.widgetWithText(ListTile, 'Notifications').first)
          .then((_) => settle(t));
    }
  });

  testWidgets('mark all read and read error snack', (t) async {
    var calls = 0;
    installApi(extra: {
      'GET /api/notifications': (_) {
        calls++;
        return {
          'list': [
            notif('n1', 'render_done',
                payload: {'name': 'f.mp4', 'projectName': 'p'})
          ],
          'unread': calls == 1 ? 1 : 0
        };
      },
      'POST /api/notifications/read-all': (_) => {'ok': true},
      'POST /api/notifications/n1/read': (_) =>
          http.Response('{"error":"nope"}', 500),
    });
    await pump(t, const NotificationsPage());
    await t.tap(find.textContaining('Render finished'));
    await settle(t);
    expect(find.textContaining('nope'), findsWidgets);
    await t.tap(find.text('Mark all read'));
    await settle(t);
    expect(find.text('Mark all read'), findsNothing);
  });

  testWidgets('non-shell taps push pages', (t) async {
    installApi(extra: {
      'GET /api/notifications': (_) => {
            'list': [
              notif('n1', 'share_invite',
                  payload: {'from': 'a', 'projectName': 'p'}),
              notif('n5', 'render_done',
                  payload: {'name': 'f', 'project': 'p1', 'projectName': 'p'}),
              notif('n6', 'announcement',
                  payload: {'from': 'a', 'name': 'Term dates'}),
            ],
            'unread': 0
          },
      'POST /api/notifications/n1/read': (_) => {'ok': true},
      'POST /api/notifications/n5/read': (_) => {'ok': true},
      'POST /api/notifications/n6/read': (_) => {'ok': true},
      'GET /api/shares': (_) => <dynamic>[],
      'GET /api/projects/p1/renders': (_) => <dynamic>[],
      'GET /api/announcements': (_) => <dynamic>[],
    });
    await pump(t, const NotificationsPage());
    await t.tap(find.textContaining('invited you to'));
    await settle(t);
    expect(find.byType(SharedPage), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Render finished'));
    await settle(t);
    expect(find.byType(ProjectPage), findsOneWidget);
    expect(find.byType(RendersTab), findsOneWidget);
    Navigator.of(t.element(find.byType(ProjectPage))).pop();
    await t.pumpAndSettle();
    await t.tap(find.textContaining('posted an announcement'));
    await settle(t);
    expect(find.byType(AnnouncementsPage), findsOneWidget);
  });

  testWidgets('deleted project notification snacks instead of opening', (
    t,
  ) async {
    installApi(extra: {
      'GET /api/notifications': (_) => {
            'list': [
              notif('n5', 'render_done', payload: {
                'name': 'final.mp4',
                'project': 'p2',
                'projectName': 'Gone'
              }),
            ],
            'unread': 1
          },
      'GET /api/projects/p2': (_) =>
          http.Response('{"error":"not found"}', 404),
    });
    await pump(t, const NotificationsPage());
    await t.tap(find.textContaining('Render finished'));
    await settle(t);
    expect(find.byType(ProjectPage), findsNothing);
    expect(find.textContaining('no longer exists'), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('load more pages and error snack', (t) async {
    var calls = 0;
    installApi(extra: {
      'GET /api/notifications': (_) {
        calls++;
        if (calls == 1) {
          return {
            'list': [
              for (var i = 0; i < 50; i++)
                notif('n$i', 'node_offline',
                    payload: {'name': 'n$i'}, createdAt: 100 - i)
            ],
            'unread': 0
          };
        }
        if (calls == 2) {
          return {
            'list': [notif('tail', 'mystery', createdAt: 1)],
            'unread': 0
          };
        }
        return http.Response('{"error":"boom"}', 500);
      },
    });
    await pump(t, const NotificationsPage());
    await t.scrollUntilVisible(find.text('Load more'), 200);
    await t.tap(find.text('Load more'));
    await settle(t);
    expect(find.text('mystery'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('load more and read-all errors show snacks', (t) async {
    var calls = 0;
    installApi(extra: {
      'GET /api/notifications': (_) {
        calls++;
        if (calls > 1) return http.Response('{"error":"boom"}', 500);
        return {
          'list': [
            for (var i = 0; i < 50; i++)
              notif('n$i', 'node_offline',
                  payload: {'name': 'n$i'}, createdAt: 100 - i)
          ],
          'unread': 1
        };
      },
      'POST /api/notifications/read-all': (_) =>
          http.Response('{"error":"ra"}', 500),
    });
    await pump(t, const NotificationsPage());
    await t.tap(find.text('Mark all read'));
    await settle(t);
    expect(find.textContaining('ra'), findsWidgets);
    await t.scrollUntilVisible(find.text('Load more'), 200);
    await t.tap(find.text('Load more'));
    await settle(t);
    expect(find.textContaining('boom'), findsWidgets);
  });

  testWidgets('eye toggles read and unread and errors snack', (t) async {
    final calls = <String>[];
    installApi(extra: {
      'GET /api/notifications': (_) => {
            'list': [
              notif('n1', 'node_offline', payload: {'name': 'one'}),
              notif('n2', 'node_offline', payload: {'name': 'two'}, readAt: 9),
            ],
            'unread': 1
          },
      'POST /api/notifications/n1/read': (_) {
        calls.add('read');
        return {'ok': true};
      },
      'POST /api/notifications/n2/unread': (_) {
        calls.add('unread');
        return {'ok': true};
      },
    });
    await pumpShell(t);
    Finder eye(String id, IconData icon) => find.descendant(
        of: find.byKey(ValueKey('notif-$id')), matching: find.byIcon(icon));
    await t.tap(eye('n1', Icons.visibility_outlined));
    await settle(t);
    expect(calls, ['read']);
    expect(find.text('Mark all read'), findsNothing);
    await t.tap(eye('n2', Icons.visibility_off_outlined));
    await settle(t);
    expect(calls, ['read', 'unread']);
    expect(find.text('Mark all read'), findsOneWidget);

    installApi(extra: {
      'GET /api/notifications': (_) => {
            'list': [
              notif('n1', 'node_offline', payload: {'name': 'one'})
            ],
            'unread': 1
          },
      'POST /api/notifications/n1/read': (_) =>
          http.Response('{"error":"nope"}', 500),
    });
    await pump(t, const NotificationsPage());
    await t.tap(find.byIcon(Icons.visibility_outlined));
    await settle(t);
    expect(find.textContaining('nope'), findsWidgets);
  });

  testWidgets('dismiss deletes a notification', (t) async {
    final deleted = <String>[];
    installApi(extra: {
      'GET /api/notifications': (_) => {
            'list': [
              notif('n1', 'node_offline', payload: {'name': 'one'}),
              notif('n2', 'node_offline', payload: {'name': 'two'}, readAt: 1),
              notif('n3', 'node_offline', payload: {'name': 'three'}),
            ],
            'unread': 2
          },
      'DELETE /api/notifications/n1': (_) {
        deleted.add('n1');
        return {'ok': true};
      },
      'DELETE /api/notifications/n2': (_) {
        deleted.add('n2');
        return {'ok': true};
      },
      'DELETE /api/notifications/n3': (_) =>
          http.Response('{"error":"nope"}', 500),
    });
    Finder closeOf(String id) => find.descendant(
        of: find.byKey(ValueKey('notif-$id')),
        matching: find.byIcon(Icons.close));

    await pumpShell(t);
    expect(find.textContaining('one went offline'), findsOneWidget);
    expect(find.text('Mark all read'), findsOneWidget);
    await t.tap(closeOf('n1'));
    await settle(t);
    expect(deleted, ['n1']);
    expect(find.textContaining('one went offline'), findsNothing);
    expect(find.text('Mark all read'), findsOneWidget);

    await t.tap(closeOf('n3'));
    await settle(t);
    expect(find.textContaining('nope'), findsWidgets);
    expect(find.textContaining('three went offline'), findsOneWidget);

    await t.fling(
        find.textContaining('two went offline'), const Offset(-500, 0), 800);
    await settle(t);
    expect(deleted, contains('n2'));
    expect(find.textContaining('two went offline'), findsNothing);
  });

  testWidgets('delete all confirms and clears notifications', (t) async {
    var deleted = 0;
    installApi(extra: {
      'GET /api/notifications': (_) => {
            'list': [
              notif('n1', 'node_offline', payload: {'name': 'one'}),
            ],
            'unread': 1
          },
      'DELETE /api/notifications': (_) {
        deleted++;
        return {'ok': true};
      },
    });
    await pump(t, const NotificationsPage());
    expect(find.text('Delete all'), findsOneWidget);

    await t.tap(find.text('Delete all'));
    await settle(t);
    expect(find.byType(AlertDialog), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await settle(t);
    expect(deleted, 0);
    expect(find.textContaining('one went offline'), findsOneWidget);

    await t.tap(find.text('Delete all'));
    await settle(t);
    await t.tap(find.text('Confirm'));
    await settle(t);
    expect(deleted, 1);
    expect(find.text('No notifications yet'), findsOneWidget);
    expect(find.text('Delete all'), findsNothing);
    expect(find.text('Mark all read'), findsNothing);
  });

  testWidgets('delete all error keeps notifications', (t) async {
    installApi(extra: {
      'GET /api/notifications': (_) => {
            'list': [
              notif('n1', 'node_offline', payload: {'name': 'one'}),
            ],
            'unread': 0
          },
      'DELETE /api/notifications': (_) =>
          http.Response('{"error":"nope"}', 500),
    });
    await pump(t, const NotificationsPage());
    await t.tap(find.text('Delete all'));
    await settle(t);
    await t.tap(find.text('Confirm'));
    await settle(t);
    expect(find.textContaining('nope'), findsWidgets);
    expect(find.textContaining('one went offline'), findsOneWidget);
  });

  testWidgets('empty state and retry', (t) async {
    var fail = true;
    installApi(extra: {
      'GET /api/notifications': (_) => fail
          ? http.Response('{"error":"oops"}', 500)
          : {'list': <dynamic>[], 'unread': 0},
    });
    await pump(t, const NotificationsPage());
    expect(find.text('oops'), findsWidgets);
    fail = false;
    await t.tap(find.text('Retry'));
    await settle(t);
    expect(find.text('No notifications yet'), findsOneWidget);
  });
}
