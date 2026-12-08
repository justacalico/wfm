import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:wfm/api.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/videos.dart';
import 'package:wfm/youtube_embed_native.dart';

import 'helpers.dart';

Map<String, dynamic> videoJson({
  String id = 'v1',
  String title = 'Robot film',
  String description = 'A robot movie',
  String ownerName = 'Ada Lovelace',
  String ownerUsername = 'ada',
  String projectName = 'Science Film',
  String videoId = 'videoabc',
  int finishedAt = 1700000000,
}) =>
    {
      'id': id,
      'userId': 'u1',
      'projectId': 'p1',
      'title': title,
      'description': description,
      'privacy': 'unlisted',
      'showOnWfm': true,
      'status': 'published',
      'progress': 1,
      'videoId': videoId,
      'createdAt': 1,
      'updatedAt': 2,
      'finishedAt': finishedAt,
      'ownerUsername': ownerUsername,
      'ownerName': ownerName,
      'ownerAvatar': 'a.png',
      'projectName': projectName,
    };

Map<String, dynamic> uploadJson({
  String id = 'y1',
  String status = 'published',
  double progress = 1,
  String error = '',
  String videoId = 'videoabc',
  String title = 'Final',
  String description = 'Description',
  String privacy = 'unlisted',
  bool showOnWfm = false,
}) =>
    {
      'id': id,
      'userId': 'u1',
      'projectId': 'p1',
      'renderId': 'r1',
      'sourcePath': 'Exports/final.mp4',
      'title': title,
      'description': description,
      'privacy': privacy,
      'showOnWfm': showOnWfm,
      'status': status,
      'progress': progress,
      'error': error,
      'videoId': videoId,
      'attempts': 0,
      'createdAt': 1,
      'updatedAt': 1,
      'finishedAt': videoId.isEmpty ? 0 : 2,
    };

void main() {
  setUp(() {
    videoThumbnailForTesting = (_) => const SizedBox.expand();
    openExternalForTesting = null;
    youTubeInlinePlayerForTesting = null;
    openYouTubeEmbedWindowForTesting = null;
    youTubeInlineSupportedForTesting = null;
  });

  tearDown(() {
    videoThumbnailForTesting = null;
    openExternalForTesting = null;
    youTubeInlinePlayerForTesting = null;
    openYouTubeEmbedWindowForTesting = null;
    youTubeInlineSupportedForTesting = null;
  });

  testWidgets('browse searches, opens inline playback, and opens YouTube',
      (t) async {
    final searches = <String>[];
    String? opened;
    openExternalForTesting = (url) => opened = url;
    youTubeInlinePlayerForTesting = (id) => ColoredBox(
        color: Colors.black, child: Center(child: Text('inline $id')));
    await t.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    installApi(extra: {
      'GET /api/videos': (req) {
        searches.add(req.url.queryParameters['search'] ?? '');
        return [videoJson()];
      },
    });
    await t.pumpWidget(testApp(const VideosPage()));
    await settle(t);
    expect(find.text('Robot film'), findsOneWidget);
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.textContaining('Science Film'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'robot');
    await settle(t);
    expect(searches, contains('robot'));
    await t.tap(find.text('Robot film'));
    await settle(t);
    expect(find.text('inline videoabc'), findsOneWidget);
    expect(find.text('A robot movie'), findsOneWidget);
    await t.tap(find.text('Open in YouTube'));
    await settle(t);
    expect(opened, 'https://youtu.be/videoabc');
    await t.tap(find.byTooltip('Close'));
    await settle(t);
    expect(find.text('inline videoabc'), findsNothing);
  });

  testWidgets('browse empty search and error retry states', (t) async {
    var mode = 'empty';
    await t.binding.setSurfaceSize(const Size(500, 700));
    addTearDown(() => t.binding.setSurfaceSize(null));
    installApi(extra: {
      'GET /api/videos': (_) => switch (mode) {
            'error' => http.Response('{"error":"offline"}', 500),
            'empty' => <dynamic>[],
            _ => <dynamic>[],
          },
    });
    await t.pumpWidget(testApp(const MediaQuery(
        data: MediaQueryData(size: Size(500, 700)), child: VideosPage())));
    await settle(t);
    expect(find.text('No videos yet'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'missing');
    await settle(t);
    expect(find.text('No videos match your search'), findsOneWidget);

    mode = 'error';
    await t.tap(find.byIcon(Icons.refresh));
    await settle(t);
    expect(find.textContaining('offline'), findsOneWidget);
    mode = 'empty';
    await t.tap(find.text('Retry'));
    await settle(t);
    expect(find.text('No videos match your search'), findsOneWidget);
  });

  testWidgets('browse loads another page at the end', (t) async {
    installApi(extra: {
      'GET /api/videos': (req) {
        if ((req.url.queryParameters['offset'] ?? '0') == '0') {
          return [
            for (var i = 0; i < 50; i++)
              videoJson(id: 'v$i', title: 'Video $i', videoId: 'video$i')
          ];
        }
        return [videoJson(id: 'v51', title: 'Second page video')];
      },
    });
    await t.pumpWidget(testApp(const VideosPage()));
    await settle(t);
    expect(find.text('Video 0'), findsOneWidget);
    final controller = t.widget<GridView>(find.byType(GridView)).controller!;
    controller.jumpTo(controller.position.maxScrollExtent);
    await settle(t);
    expect(find.text('Second page video'), findsOneWidget);
  });

  testWidgets('browse page failure reports without losing videos', (t) async {
    installApi(extra: {
      'GET /api/videos': (req) {
        if ((req.url.queryParameters['offset'] ?? '0') == '0') {
          return [
            for (var i = 0; i < 50; i++)
              videoJson(id: 'v$i', title: 'Video $i', videoId: 'video$i')
          ];
        }
        return http.Response('{"error":"offline"}', 500);
      },
    });
    await t.pumpWidget(testApp(const VideosPage()));
    await settle(t);
    final controller = t.widget<GridView>(find.byType(GridView)).controller!;
    controller.jumpTo(controller.position.maxScrollExtent);
    await settle(t);
    expect(find.textContaining('offline'), findsOneWidget);
    expect(find.byType(GridView), findsOneWidget);
  });

  testWidgets(
      'manage edits, toggles visibility, watches externally, and copies',
      (t) async {
    final patches = <Map<String, dynamic>>[];
    final helperLaunches = <String>[];
    var shown = false;
    String? opened;
    openExternalForTesting = (url) => opened = url;
    openYouTubeEmbedWindowForTesting = (id, title) async {
      helperLaunches.add('$id:$title');
    };
    installApi(extra: {
      'GET /api/youtube/uploads': (_) => [
            uploadJson(showOnWfm: shown),
            uploadJson(
                id: 'private',
                title: 'Private video',
                privacy: 'private',
                videoId: 'privateid'),
            uploadJson(
                id: 'active',
                title: 'Uploading video',
                status: 'uploading',
                progress: .4,
                error: 'network_error',
                videoId: ''),
            uploadJson(
                id: 'failed',
                title: 'Failed video',
                status: 'failed',
                error: 'quota_exceeded',
                videoId: ''),
          ],
      'PATCH /api/youtube/uploads/y1': (req) {
        final body = jsonDecode(req.body);
        patches.add(body);
        shown = body['showOnWfm'];
        return uploadJson(
            title: body['title'],
            description: body['description'],
            privacy: body['privacy'],
            showOnWfm: body['showOnWfm']);
      },
    });
    await t.binding.setSurfaceSize(const Size(1200, 1800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(testApp(const VideosPage()));
    await settle(t);
    await t.tap(find.text('Manage'));
    await settle(t);
    expect(find.text('Final'), findsWidgets);
    expect(find.textContaining('Published on YouTube'), findsNWidgets(2));
    expect(find.textContaining('Uploading to YouTube'), findsOneWidget);
    expect(find.textContaining('The YouTube upload quota is exhausted.'),
        findsOneWidget);
    expect(
        find.text(
            'Choose unlisted or public YouTube privacy to show this video.'),
        findsOneWidget);
    expect(find.text('Hidden from WFM'), findsNWidgets(3));

    await t.tap(find.byType(SwitchListTile).first);
    await settle(t);
    expect(patches.single['showOnWfm'], isTrue);
    expect(find.text('Video visibility updated'), findsOneWidget);
    expect(find.text('Shown on WFM'), findsOneWidget);

    await t.tap(find.byTooltip('Watch video').first);
    await settle(t);
    expect(find.text('Open the YouTube player to watch this video.'),
        findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Watch video'));
    await settle(t);
    expect(helperLaunches, ['videoabc:Final']);
    await t.tap(find.text('Open in YouTube'));
    await settle(t);
    expect(opened, 'https://youtu.be/videoabc');
    await t.tap(find.byTooltip('Close'));
    await settle(t);

    await t.tap(find.byTooltip('Edit video').first);
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'Edited title');
    await t.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(t);
    expect(patches.last['title'], 'Edited title');
    expect(patches.last['showOnWfm'], isTrue);
    expect(find.text('YouTube video updated'), findsOneWidget);

    await t.tap(find.byTooltip('Copy link').first);
    await settle(t);
    expect(find.text('Copied'), findsOneWidget);
  });

  testWidgets('manage visibility failure shows the error', (t) async {
    installApi(extra: {
      'GET /api/youtube/uploads': (_) => [uploadJson()],
      'PATCH /api/youtube/uploads/y1': (_) =>
          http.Response('{"error":"cannot"}', 500),
    });
    await t.pumpWidget(testApp(const Scaffold(body: VideoManageTab())));
    await settle(t);
    await t.tap(find.byType(SwitchListTile));
    await settle(t);
    expect(find.text('cannot'), findsOneWidget);
  });

  testWidgets('manage empty and error retry states', (t) async {
    var mode = 'error';
    installApi(extra: {
      'GET /api/youtube/uploads': (_) => mode == 'error'
          ? http.Response('{"error":"offline"}', 500)
          : <dynamic>[],
    });
    await t.pumpWidget(testApp(const Scaffold(body: VideoManageTab())));
    await settle(t);
    expect(find.textContaining('offline'), findsOneWidget);
    mode = 'empty';
    await t.tap(find.text('Retry'));
    await settle(t);
    expect(find.text('You have not uploaded any videos yet'), findsOneWidget);
  });

  testWidgets('manage loads another page at the end', (t) async {
    installApi(extra: {
      'GET /api/youtube/uploads': (req) {
        if ((req.url.queryParameters['offset'] ?? '0') == '0') {
          return [
            for (var i = 0; i < 100; i++)
              uploadJson(id: 'y$i', title: 'Upload $i')
          ];
        }
        return [uploadJson(id: 'y101', title: 'Second page upload')];
      },
    });
    await t.pumpWidget(testApp(const Scaffold(body: VideoManageTab())));
    await settle(t);
    expect(find.text('Upload 0'), findsOneWidget);
    final controller = t.widget<ListView>(find.byType(ListView)).controller!;
    controller.jumpTo(controller.position.maxScrollExtent);
    await settle(t);
    expect(find.text('Second page upload'), findsOneWidget);
  });

  testWidgets('manage page failure reports without losing uploads', (t) async {
    installApi(extra: {
      'GET /api/youtube/uploads': (req) {
        if ((req.url.queryParameters['offset'] ?? '0') == '0') {
          return [
            for (var i = 0; i < 100; i++)
              uploadJson(id: 'y$i', title: 'Upload $i')
          ];
        }
        return http.Response('{"error":"offline"}', 500);
      },
    });
    await t.pumpWidget(testApp(const Scaffold(body: VideoManageTab())));
    await settle(t);
    final controller = t.widget<ListView>(find.byType(ListView)).controller!;
    controller.jumpTo(controller.position.maxScrollExtent);
    await settle(t);
    expect(find.textContaining('offline'), findsOneWidget);
    expect(find.byType(ListView), findsOneWidget);
  });

  testWidgets('thumbnail fallback and platform embed hooks', (t) async {
    late BuildContext context;
    await t.pumpWidget(testApp(Builder(builder: (c) {
      context = c;
      return const VideoThumbnailFallback();
    })));
    expect(videoThumbnailError(context, StateError('x'), null),
        isA<VideoThumbnailFallback>());
    videoThumbnailForTesting = null;
    expect(videoThumbnail(Video.fromJson(videoJson())), isA<Image>());
    expect(find.byIcon(Icons.smart_display_outlined), findsOneWidget);

    youTubeInlinePlayerForTesting = (id) => Text('test player $id');
    expect(youTubeInlinePlayer('abc'), isA<Text>());
    youTubeInlinePlayerForTesting = null;
    youTubeInlineSupportedForTesting = false;
    expect(youTubeInlinePlayer('abc'), isNull);
    youTubeInlineSupportedForTesting = true;
    expect(youTubeInlinePlayer('abc'), isA<NativeYouTubeEmbed>());

    String? launched;
    openYouTubeEmbedWindowForTesting = (id, title) async {
      launched = '$id/$title';
    };
    await openYouTubeEmbedWindow('abc', 'Film');
    expect(launched, 'abc/Film');
  });
}
