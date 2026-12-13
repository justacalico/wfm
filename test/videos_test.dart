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

    youTubeInlinePlayerForTesting = null;
    String? embedded;
    openYouTubeEmbedWindowForTesting = (id, title) async {
      embedded = '$id/$title';
    };
    await t.tap(find.text('Robot film'));
    await settle(t);
    expect(find.text('Open the YouTube player to watch this video.'),
        findsOneWidget);
    await t.tap(find.text('Watch video'));
    await settle(t);
    expect(embedded, 'videoabc/Robot film');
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
    youTubeInlineSupportedForTesting = null;
    expect(youTubeInlinePlayer('abc'), isNull);

    String? launched;
    openYouTubeEmbedWindowForTesting = (id, title) async {
      launched = '$id/$title';
    };
    await openYouTubeEmbedWindow('abc', 'Film');
    expect(launched, 'abc/Film');
  });
}
