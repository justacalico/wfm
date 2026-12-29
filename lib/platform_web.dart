import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'api.dart';
import 'hash.dart';
import 'updater.dart';
import 'util.dart';
import 'youtube_embed.dart';

class PickedFile {
  final String name;
  final Uint8List bytes;
  final web.File? file;
  final String? path;
  final int? _size;
  const PickedFile(this.name, this.bytes, {this.file, this.path, int? size})
      : _size = size;
  int get size => file?.size ?? _size ?? bytes.length;
}

bool get isNativeApp => false;
bool get isDesktop => false;
bool get isMobile => false;
bool? isNativeAppForTesting;
bool? isDesktopForTesting;
bool? isMobileForTesting;
bool? isIosForTesting;
bool get isIos => false;
bool? isIpadForTesting;

bool isIpad(BuildContext context) => false;
Future<void> detectIosDeviceType() async {}
void resetIosDeviceTypeForTesting() {}

Future<void> initNativeWindow() async {}
Future<bool> windowIsMaximized() async => false;
Future<void> windowMinimize() async {}
Future<bool> windowToggleMaximize() async => false;
Future<void> windowClose() async {}
Widget nativeTitleBar() => const SizedBox.shrink();

void Function(String url)? openExternalForTesting;
Future<List<PickedFile>> Function()? pickFilesForTesting;
bool? picksFromPhotoLibraryForTesting;
bool? lastPickPhotosForTesting;
bool get picksFromPhotoLibrary => picksFromPhotoLibraryForTesting ?? false;

bool nativeFilmcraftEnabled(BuildContext context) => false;

Future<void> openExternal(String url) async {
  final f = openExternalForTesting;
  if (f != null) {
    f(url);
    return;
  }
  web.window.open(url, '_blank');
}

Future<DesktopUpdateSession?> startDesktopUpdater(String version) async => null;

Future<String?> desktopUpdateFailure(String version) async => null;

Future<void> quitForDesktopUpdate() async {}

Future<void> Function(Api api, String pid, RenderJob job)?
    launchClientRenderForTesting;

Future<void> launchClientRender(Api api, String pid, RenderJob job) async {
  final hook = launchClientRenderForTesting;
  if (hook != null) return hook(api, pid, job);
  throw UnsupportedError('client render needs the desktop app');
}

void Function(String url)? openEditorForTesting;

Future<void> openEditor(BuildContext context, Api api, String url,
    {String? projectName}) async {
  final t = openEditorForTesting;
  if (t != null) {
    t(url);
    return;
  }
  web.window.open(url, '_blank');
}

Future<List<PickedFile>> pickFiles(
    {List<String>? exts, bool photos = false}) async {
  lastPickPhotosForTesting = photos;
  final test = pickFilesForTesting;
  if (test != null) return test();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..multiple = true
    ..style.display = 'none';
  if (photos) {
    input.accept = 'video/quicktime,video/x-quicktime,video/*,image/*,.mov';
  } else if (exts != null) {
    input.accept = uploadAccept(exts);
  }
  web.document.body?.appendChild(input);
  final done = Completer<List<PickedFile>>();
  void finish(List<PickedFile> files) {
    input.remove();
    if (!done.isCompleted) done.complete(files);
  }

  input.onChange.listen((_) async {
    final files = input.files;
    final out = <PickedFile>[];
    if (files != null) {
      for (var i = 0; i < files.length; i++) {
        final f = files.item(i)!;
        // Keep the File handle: uploadPicked sends it as a fetch() Blob body,
        // which the browser streams without buffering into JS memory.
        out.add(PickedFile(uploadName(f.name, f.type), Uint8List(0), file: f));
      }
    }
    finish(out);
  });
  web.EventStreamProviders.cancelEvent
      .forElement(input)
      .listen((_) => finish([]));
  input.click();
  return done.future;
}

Future<Uint8List> pickedFileBytes(PickedFile f) async {
  final file = f.file;
  if (file == null) return f.bytes;
  final data = await file.arrayBuffer().toDart;
  return data.toDart.asUint8List();
}

/// Upload a picked file with byte-level progress. File-backed picks go over
/// XMLHttpRequest (fetch cannot report upload progress); byte-backed picks go
/// through the Api client and report coarse start/done marks.
Future<String> _hashWebFile(web.File file) async {
  final chunks = StreamController<List<int>>();
  unawaited(() async {
    try {
      var off = 0;
      while (off < file.size) {
        final end = math.min(off + 4 * 1024 * 1024, file.size);
        final data = await file.slice(off, end).arrayBuffer().toDart;
        chunks.add(data.toDart.asUint8List());
        off = end;
      }
      await chunks.close();
    } catch (e) {
      chunks.addError(e);
      await chunks.close();
    }
  }());
  return sha256Stream(chunks.stream);
}

Future<void> uploadPicked(Api api, String pid, String path, PickedFile f,
    [void Function(int sent, int total)? onProgress]) async {
  final file = f.file;
  final total = file?.size ?? f.bytes.length;
  try {
    final hash =
        file == null ? await sha256Bytes(f.bytes) : await _hashWebFile(file);
    if (await api.instantUpload(pid, path, hash, total)) {
      onProgress?.call(total, total);
      return;
    }
  } catch (_) {}
  if (file == null || total > api.chunkSize) {
    onProgress?.call(0, total);
    if (file == null) {
      await api.upload(pid, path, f.bytes);
    } else {
      await _uploadChunked(api, pid, path, file, onProgress);
    }
    onProgress?.call(total, total);
    return;
  }
  const base = String.fromEnvironment('WFM_API');
  final q = Uri(queryParameters: {'path': path}).query;
  final done = Completer<void>();
  final xhr = web.XMLHttpRequest();
  xhr.open('PUT', '$base/api/projects/$pid/files?$q');
  if (api.csrf.isNotEmpty) xhr.setRequestHeader('x-csrf-token', api.csrf);
  xhr.upload.onprogress = ((web.ProgressEvent e) {
    if (e.lengthComputable) onProgress?.call(e.loaded, e.total);
  }).toJS;
  xhr.onloadend = ((web.Event _) {
    if (!done.isCompleted) done.complete();
  }).toJS;
  xhr.send(file);
  await done.future;
  _checkStatus(api, xhr);
}

/// Chunked upload that sends each `Blob.slice` straight to XHR, so chunk
/// bytes stay in the browser and never copy into the Dart heap. Mirrors
/// Api.uploadChunked's protocol, including halving the size on 413.
Future<void> _uploadChunked(Api api, String pid, String path, web.File file,
    [void Function(int sent, int total)? onProgress]) async {
  final total = file.size;
  final uid = await api.uploadStart(pid, path, total);
  var off = 0;
  var size = api.chunkSize;
  try {
    while (off < total) {
      final end = math.min(off + size, total);
      try {
        final base = off;
        await _putBlob(
            api,
            '${api.baseUrl}/api/uploads/$uid/chunk?offset=$off',
            file.slice(off, end),
            onProgress == null
                ? null
                : (loaded, _) => onProgress(base + loaded, total));
        off = end;
        onProgress?.call(off, total);
      } on ApiException catch (e) {
        if (e.status == 413 && size > 1048576) {
          size ~/= 2;
        } else {
          rethrow;
        }
      }
    }
    await api.uploadFinish(uid);
  } catch (_) {
    try {
      await api.uploadAbort(uid);
    } catch (_) {}
    rethrow;
  }
}

Future<void> _putBlob(Api api, String url, web.Blob body,
    [void Function(int loaded, int total)? onProgress]) async {
  final done = Completer<void>();
  final xhr = web.XMLHttpRequest();
  xhr.open('PUT', url);
  if (api.csrf.isNotEmpty) xhr.setRequestHeader('x-csrf-token', api.csrf);
  if (onProgress != null) {
    xhr.upload.onprogress = ((web.ProgressEvent e) {
      if (e.lengthComputable) onProgress(e.loaded, e.total);
    }).toJS;
  }
  xhr.onloadend = ((web.Event _) {
    if (!done.isCompleted) done.complete();
  }).toJS;
  xhr.send(body);
  await done.future;
  _checkStatus(api, xhr);
}

void _checkStatus(Api api, web.XMLHttpRequest xhr) {
  if (xhr.status == 0) {
    throw ApiException(0, 'network error');
  }
  if (xhr.status == 401) {
    api.user = null;
    throw ApiException(401, 'auth');
  }
  if (xhr.status >= 400) {
    var msg = 'error ${xhr.status}';
    try {
      final b = jsonDecode(xhr.responseText);
      if (b is Map && b['error'] != null) msg = '${b['error']}';
    } catch (_) {}
    throw ApiException(xhr.status, msg);
  }
}

Widget Function(String url, bool audio,
    {void Function(double aspectRatio)? onAspectRatio})? mediaPlayerForTesting;

var _mediaSeq = 0;

Widget? Function(String videoId)? youTubeInlinePlayerForTesting;
Future<void> Function(String videoId, String title)?
    openYouTubeEmbedWindowForTesting;
bool? youTubeInlineSupportedForTesting;

var _youTubeEmbedSeq = 0;

Widget? youTubeInlinePlayer(String videoId) {
  final test = youTubeInlinePlayerForTesting;
  if (test != null) return test(videoId);
  final viewType = 'wfm-youtube-${_youTubeEmbedSeq++}';
  ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
    return web.HTMLIFrameElement()
      ..src = youTubeEmbedUrl(videoId)
      ..referrerPolicy = 'strict-origin-when-cross-origin'
      ..allow = 'accelerometer; autoplay; encrypted-media; picture-in-picture'
      ..allowFullscreen = true
      ..style.border = '0'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.background = '#000';
  });
  return HtmlElementView(viewType: viewType);
}

Future<void> openYouTubeEmbedWindow(String videoId, String title) {
  final test = openYouTubeEmbedWindowForTesting;
  if (test != null) return test(videoId, title);
  return openExternal('https://youtu.be/$videoId');
}

/// Inline media player for the preview modal: a native <video>/<audio>
/// element, so the browser streams with Range requests and cookies.
Widget mediaPlayer(String url,
    {required bool audio,
    required String openLabel,
    void Function(double aspectRatio)? onAspectRatio}) {
  final t = mediaPlayerForTesting;
  if (t != null) return t(url, audio, onAspectRatio: onAspectRatio);
  if (!audio) return _WebVideoPlayer(url: url, onAspectRatio: onAspectRatio);
  final viewType = 'wfm-media-${_mediaSeq++}';
  ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
    return web.HTMLAudioElement()
      ..src = url
      ..controls = true
      ..style.width = '100%';
  });
  return HtmlElementView(viewType: viewType);
}

class _WebVideoPlayer extends StatefulWidget {
  final String url;
  final void Function(double aspectRatio)? onAspectRatio;

  const _WebVideoPlayer({required this.url, this.onAspectRatio});

  @override
  State<_WebVideoPlayer> createState() => _WebVideoPlayerState();
}

class _WebVideoPlayerState extends State<_WebVideoPlayer> {
  late final String _viewType;
  var _disposed = false;

  @override
  void initState() {
    super.initState();
    _viewType = 'wfm-media-${_mediaSeq++}';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final video = web.HTMLVideoElement()
        ..controls = true
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = 'contain'
        ..style.background = '#000';
      void updateAspectRatio() {
        if (_disposed) return;
        final width = video.videoWidth;
        final height = video.videoHeight;
        if (width > 0 && height > 0) {
          widget.onAspectRatio?.call(width / height);
        }
      }

      video.onLoadedMetadata.listen((_) => updateAspectRatio());
      video.src = widget.url;
      updateAspectRatio();
      return video;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _viewType);
}

Future<void> uploadAvatarPicked(Api api, PickedFile f) async {
  final file = f.file;
  if (file == null) {
    await api.uploadAvatar(f.bytes);
    return;
  }
  const base = String.fromEnvironment('WFM_API');
  final done = Completer<void>();
  final xhr = web.XMLHttpRequest();
  xhr.open('PUT', '$base/api/me/avatar');
  if (api.csrf.isNotEmpty) xhr.setRequestHeader('x-csrf-token', api.csrf);
  xhr.onloadend = ((web.Event _) {
    if (!done.isCompleted) done.complete();
  }).toJS;
  xhr.send(file);
  await done.future;
  if (xhr.status == 0) {
    throw ApiException(0, 'network error');
  }
  if (xhr.status == 401) {
    api.user = null;
    throw ApiException(401, 'auth');
  }
  if (xhr.status >= 400) {
    var msg = 'error ${xhr.status}';
    try {
      final b = jsonDecode(xhr.responseText);
      if (b is Map && b['error'] != null) msg = '${b['error']}';
    } catch (_) {}
    throw ApiException(xhr.status, msg);
  }
}

bool _dropWired = false;
void Function(List<PickedFile>)? _onDrop;

/// One-shot install of document-level drag/drop handlers (web only). Dropped
/// folders are walked via webkitGetAsEntry; names carry their relative path.
void installDropHandler(void Function(List<PickedFile>) onDrop) {
  _onDrop = onDrop;
  if (_dropWired) return;
  _dropWired = true;
  web.document.addEventListener(
      'dragover',
      ((web.Event e) {
        e.preventDefault();
      }).toJS);
  web.document.addEventListener(
      'drop',
      ((web.Event e) {
        e.preventDefault();
        final de = e as web.DragEvent;
        final items = de.dataTransfer?.items;
        if (items == null) return;
        final out = <PickedFile>[];
        final pending = <Future<void>>[];
        for (var i = 0; i < items.length; i++) {
          final entry = items[i].webkitGetAsEntry();
          if (entry != null) pending.add(_walk(entry, '', out));
        }
        Future.wait(pending).then((_) {
          final cb = _onDrop;
          if (cb != null && out.isNotEmpty) cb(out);
        });
      }).toJS);
}

Future<void> _walk(
    web.FileSystemEntry entry, String prefix, List<PickedFile> out) async {
  if (entry.isFile) {
    final got = Completer<web.File>();
    (entry as web.FileSystemFileEntry)
        .file(((web.File f) => got.complete(f)).toJS);
    final f = await got.future;
    out.add(PickedFile(uploadName('$prefix${f.name}', f.type), Uint8List(0),
        file: f));
    return;
  }
  if (!entry.isDirectory) return;
  final dir = entry as web.FileSystemDirectoryEntry;
  final reader = dir.createReader();
  final next = '$prefix${dir.name}/';
  while (true) {
    final got = Completer<JSArray<web.FileSystemEntry>>();
    reader.readEntries(
        ((JSArray<web.FileSystemEntry> batch) => got.complete(batch)).toJS);
    final batch = (await got.future).toDart;
    if (batch.isEmpty) break;
    for (final e in batch) {
      await _walk(e, next, out);
    }
  }
}

String? appSupportForTesting;

class LocalUsage {
  LocalUsage(this.projectId, this.bytes);
  final String projectId;
  final int bytes;
}

Future<void> Function(Api api, String projectId)? deleteLocalProjectForTesting;
Future<void> Function(Api api)? clearLocalUsageForTesting;

Future<List<LocalUsage>> localUsage(Api api) async => [];

Future<void> deleteLocalProject(Api api, String projectId) async {
  final hook = deleteLocalProjectForTesting;
  if (hook != null) await hook(api, projectId);
}

Future<void> clearLocalUsage(Api api) async {
  final hook = clearLocalUsageForTesting;
  if (hook != null) await hook(api);
}

Future<int> autoClearLocalStorage(Api api) async => 0;

class PreloadBusyException implements Exception {}

void resetPreloadsForTesting() {}

void installPreloadForTesting(
    Api api, String projectId, Future<void> preload) {}

Future<void> preloadProject(Api api, String projectId,
        {void Function(int done, int total)? onProgress}) async =>
    throw UnsupportedError('preload needs the desktop app');
