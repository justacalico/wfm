import 'l10n/app_localizations.dart';

String fmtBytes(int n) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = n.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(i == 0 ? 0 : 1)} ${units[i]}';
}

String fmtTime(AppLocalizations l10n, int ts) {
  if (ts <= 0) return l10n.never;
  final d = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

String fmtAgo(AppLocalizations l10n, int ts) {
  if (ts <= 0) return l10n.never;
  final d =
      DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ts * 1000));
  if (d.inMinutes < 1) return l10n.justNow;
  if (d.inHours < 1) return l10n.minutesAgo(d.inMinutes);
  if (d.inDays < 1) return l10n.hoursAgo(d.inHours);
  if (d.inDays < 30) return l10n.daysAgo(d.inDays);
  if (d.inDays < 63) return l10n.weeksAgo(d.inDays ~/ 7);
  if (d.inDays < 365) return l10n.monthsAgo(d.inDays ~/ 30);
  return l10n.yearsAgo(d.inDays ~/ 365);
}

String fmtDur(int secs) {
  if (secs < 60) return '${secs}s';
  if (secs < 3600) return '${secs ~/ 60}m';
  return '${secs ~/ 3600}h${(secs % 3600) ~/ 60}m';
}

String fmtIn(AppLocalizations l10n, int ts) {
  final d =
      DateTime.fromMillisecondsSinceEpoch(ts * 1000).difference(DateTime.now());
  if (d.inMinutes < 1) return l10n.dueNow;
  if (d.inHours < 1) return l10n.inMinutes(d.inMinutes);
  if (d.inDays < 1) return l10n.inHours(d.inHours);
  return l10n.inDays(d.inDays);
}

String roleLabel(AppLocalizations l10n, String role) => switch (role) {
      'student' => l10n.roleStudent,
      'mod' => l10n.roleModerator,
      'teacher' => l10n.roleTeacher,
      'admin' => l10n.roleAdministrator,
      'owner' => l10n.roleOwner,
      _ => role,
    };

bool validUsername(String s) =>
    s.length >= 2 &&
    s.length <= 32 &&
    !s.contains('..') &&
    RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(s);

bool validPassword(String s) => s.length >= 8 && s.length <= 256;

Uri? externalLinkUri(String href) {
  final u = Uri.tryParse(href);
  if (u == null || !u.hasScheme) return null;
  return switch (u.scheme.toLowerCase()) {
    'https' || 'http' || 'mailto' => u,
    _ => null,
  };
}

bool validDisplayName(String s) => s.trim().isNotEmpty && s.trim().length <= 64;

const _thumbExts = {
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'bmp',
  'tif',
  'tiff',
  'mp4',
  'mov',
  'mkv',
  'webm',
  'avi',
  'm4v',
  'mts',
  'm2ts',
  'mxf',
};

bool thumbable(String name) => _thumbExts.contains(extOf(name));

/// Extensions the project upload endpoints accept: video, audio, images,
/// subtitles/interchange, the managed doc formats and fonts.
const uploadExts = {
  'mp4',
  'mov',
  'mkv',
  'webm',
  'avi',
  'm4v',
  'mts',
  'm2ts',
  'mxf',
  'mpg',
  'mpeg',
  'ts',
  'vob',
  'wmv',
  '3gp',
  'wav',
  'mp3',
  'm4a',
  'aac',
  'flac',
  'ogg',
  'oga',
  'opus',
  'aif',
  'aiff',
  'wma',
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'bmp',
  'tif',
  'tiff',
  'dng',
  'exr',
  'hdr',
  'srt',
  'vtt',
  'ass',
  'edl',
  'ale',
  'otio',
  'xml',
  'fcpxml',
  'fcproj',
  'fountain',
  'fdx',
  'deckcraft',
  'json',
  'txt',
  'md',
  'pdf',
  'pptx',
  'potx',
  'ppsx',
  'mogrt',
  'ttf',
  'otf',
  'woff',
  'woff2',
};

bool uploadable(String name) => uploadExts.contains(extOf(name));

const _videoExts = {
  'mp4',
  'mov',
  'mkv',
  'webm',
  'avi',
  'm4v',
  'mts',
  'm2ts',
  'mxf',
  'mpg',
  'mpeg',
  'ts',
  'vob',
  'wmv',
  '3gp',
};

const _extMime = {
  'mov': 'video/quicktime',
  'mp4': 'video/mp4',
  'm4v': 'video/mp4',
  'webm': 'video/webm',
  'mkv': 'video/x-matroska',
  'avi': 'video/x-msvideo',
  '3gp': 'video/3gpp',
  'wmv': 'video/x-ms-wmv',
  'mpg': 'video/mpeg',
  'mpeg': 'video/mpeg',
  'm4a': 'audio/mp4',
  'mp3': 'audio/mpeg',
  'wav': 'audio/wav',
  'aac': 'audio/aac',
  'flac': 'audio/flac',
  'ogg': 'audio/ogg',
  'oga': 'audio/ogg',
  'opus': 'audio/ogg',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'bmp': 'image/bmp',
  'pdf': 'application/pdf',
};

/// `accept` value for a file input. MIME types go first so mobile photo
/// libraries (which ignore extension-only filters) still offer `.mov`.
String uploadAccept(Iterable<String> exts) {
  final list = [for (final e in exts) e.toLowerCase()];
  final parts = <String>[];
  void add(String s) {
    if (!parts.contains(s)) parts.add(s);
  }

  if (list.contains('mov')) {
    add('video/quicktime');
    add('video/x-quicktime');
  }
  if (list.any(_videoExts.contains)) add('video/*');
  for (final e in list) {
    final mime = _extMime[e];
    if (mime != null) add(mime);
    add('.$e');
  }
  return parts.join(',');
}

String? _extForMime(String mime) {
  final m = mime.toLowerCase().split(';').first.trim();
  return switch (m) {
    'video/quicktime' || 'video/x-quicktime' => 'mov',
    _ => null,
  };
}

/// Keep [name] when it already has an extension. Photo libraries sometimes
/// hand back a QuickTime file with no extension; those become `.mov`.
String uploadName(String name, [String mime = '']) {
  final clean = name.trim();
  final ext = _extForMime(mime);
  if (ext == null) return clean.isEmpty ? name : clean;
  if (clean.isEmpty) return 'clip.$ext';
  if (extOf(clean).isNotEmpty) return clean;
  return '$clean.$ext';
}

bool youTubeUploadable(String name) => switch (extOf(name)) {
      'mp4' || 'mov' || 'webm' || 'mkv' || 'avi' || 'mpeg' || 'mpg' => true,
      _ => false,
    };

bool playableMedia(String name) => switch (extOf(name)) {
      'mp4' ||
      'mov' ||
      'webm' ||
      'm4v' ||
      'mp3' ||
      'wav' ||
      'aac' ||
      'ogg' ||
      'oga' ||
      'm4a' ||
      'opus' ||
      'flac' =>
        true,
      _ => false,
    };

bool audioMedia(String name) => switch (extOf(name)) {
      'mp3' ||
      'wav' ||
      'aac' ||
      'ogg' ||
      'oga' ||
      'm4a' ||
      'opus' ||
      'flac' =>
        true,
      _ => false,
    };

String extOf(String name) {
  final i = name.lastIndexOf('.');
  return i < 0 ? '' : name.substring(i + 1).toLowerCase();
}
