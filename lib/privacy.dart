import 'package:flutter/foundation.dart';

import 'api.dart';
import 'l10n/app_localizations.dart';

final streamerModeCtl = ValueNotifier(false);

class Privacy {
  static bool get enabled => streamerModeCtl.value;
  static set enabled(bool value) => streamerModeCtl.value = value;

  static String _number(String seed) {
    var hash = 0x811c9dc5;
    for (var i = 0; i < seed.length; i++) {
      hash ^= seed.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return '${1000 + hash % 9000}';
  }

  static String user(AppLocalizations l10n, String seed, String real) {
    if (!enabled || real.isEmpty) return real;
    return l10n.hiddenUser(_number(seed.isEmpty ? real : seed));
  }

  static String project(AppLocalizations l10n, String seed, String real) {
    if (!enabled || real.isEmpty) return real;
    return l10n.hiddenProject(_number(seed.isEmpty ? real : seed));
  }

  static String schoolClass(AppLocalizations l10n, String seed, String real) {
    if (!enabled || real.isEmpty) return real;
    return l10n.hiddenClass(_number(seed.isEmpty ? real : seed));
  }

  static String device(AppLocalizations l10n, String seed, String real) {
    if (!enabled || real.isEmpty) return real;
    return l10n.hiddenDevice(_number(seed.isEmpty ? real : seed));
  }

  static String text(AppLocalizations l10n, String real) {
    if (!enabled || real.isEmpty) return real;
    return l10n.hiddenText;
  }

  static String person(
      AppLocalizations l10n, String seed, String username, String name) {
    return user(l10n, seed, name.isEmpty ? username : name);
  }

  static String personDetail(
      AppLocalizations l10n, String seed, String username, String name) {
    if (enabled) return user(l10n, seed, username);
    return name.isEmpty ? username : '$name ($username)';
  }

  static String userLabel(AppLocalizations l10n, User u) {
    return person(l10n, u.id, u.username, u.name);
  }

  static String projectLabel(AppLocalizations l10n, Project p) {
    return project(l10n, p.id, p.displayName);
  }

  static String classLabel(AppLocalizations l10n, SchoolClass c) {
    return schoolClass(l10n, c.id, c.name);
  }
}
