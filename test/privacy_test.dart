import 'package:flutter_test/flutter_test.dart';
import 'package:wfm/api.dart';
import 'package:wfm/l10n/app_localizations_en.dart';
import 'package:wfm/notifications.dart';
import 'package:wfm/privacy.dart';

void main() {
  tearDown(() => Privacy.enabled = false);

  test('privacy labels are stable and restore real values when off', () {
    final l10n = AppLocalizationsEn();
    final u = User.fromJson(
        {'id': 'u1', 'username': 'ada', 'displayName': 'Ada Lovelace'});
    final p = Project.fromJson(
        {'id': 'p1', 'name': 'cut', 'displayName': 'Secret Project'});
    final c = SchoolClass.fromJson({'id': 'c1', 'name': 'Period 1'});

    Privacy.enabled = false;
    expect(Privacy.user(l10n, 'u1', 'Ada Lovelace'), 'Ada Lovelace');
    expect(Privacy.project(l10n, 'p1', 'Secret Project'), 'Secret Project');
    expect(Privacy.schoolClass(l10n, 'c1', 'Period 1'), 'Period 1');
    expect(Privacy.device(l10n, 's1', 'Browser on Linux'), 'Browser on Linux');
    expect(Privacy.text(l10n, 'personal note'), 'personal note');
    expect(Privacy.personDetail(l10n, 'u1', 'ada', 'Ada Lovelace'),
        'Ada Lovelace (ada)');
    expect(Privacy.userLabel(l10n, u), 'Ada Lovelace');
    expect(Privacy.projectLabel(l10n, p), 'Secret Project');
    expect(Privacy.classLabel(l10n, c), 'Period 1');

    Privacy.enabled = true;
    final fake = Privacy.user(l10n, 'u1', 'Ada Lovelace');
    expect(fake, matches(r'^User [0-9]{4}$'));
    expect(Privacy.user(l10n, 'u1', 'Ada Lovelace'), fake);
    expect(Privacy.user(l10n, '', 'ada'), matches(r'^User [0-9]{4}$'));
    expect(Privacy.user(l10n, 'u1', ''), '');
    expect(Privacy.project(l10n, 'p1', 'Secret Project'),
        matches(r'^Project [0-9]{4}$'));
    expect(Privacy.project(l10n, 'p1', ''), '');
    expect(Privacy.schoolClass(l10n, 'c1', 'Period 1'),
        matches(r'^Class [0-9]{4}$'));
    expect(Privacy.device(l10n, 's1', 'Browser on Linux'),
        matches(r'^Device [0-9]{4}$'));
    expect(Privacy.text(l10n, 'personal note'), 'Hidden text');
    expect(Privacy.text(l10n, ''), '');
    expect(Privacy.person(l10n, 'u1', 'ada', ''), fake);
    expect(Privacy.personDetail(l10n, 'u1', 'ada', 'Ada Lovelace'), fake);
    expect(Privacy.userLabel(l10n, u), fake);
    expect(Privacy.projectLabel(l10n, p), Privacy.project(l10n, 'p1', 'x'));
    expect(Privacy.classLabel(l10n, c), Privacy.schoolClass(l10n, 'c1', 'x'));
  });

  test('notifications use fake people projects and redacted names', () {
    final l10n = AppLocalizationsEn();
    final n = AppNotification.fromJson({
      'id': 'n1',
      'kind': 'comment',
      'payload': {'from': 'ada', 'projectName': 'Secret Project'},
      'createdAt': 1,
    });
    Privacy.enabled = false;
    expect(notifText(l10n, n), contains('ada'));
    expect(notifText(l10n, n), contains('Secret Project'));
    Privacy.enabled = true;
    final text = notifText(l10n, n);
    expect(text, isNot(contains('ada')));
    expect(text, isNot(contains('Secret Project')));
    expect(text, contains('User '));
    expect(text, contains('Project '));
  });
}
