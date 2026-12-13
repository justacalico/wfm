import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:wfm/api.dart';
import 'package:wfm/content.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/videos.dart';

import 'helpers.dart';

Map<String, dynamic> accountJson({
  String id = 'a1',
  String provider = 'youtube',
  String title = 'Channel One',
}) =>
    {
      'id': id,
      'provider': provider,
      'externalId': 'ext-$id',
      'externalTitle': title,
      'avatarUrl': '',
      'connectedAt': 1,
    };

Map<String, dynamic> contentItemJson({
  String id = 'y1',
  String title = 'Original video',
  String accountId = 'a1',
  String parentId = '',
  String provider = 'youtube',
  String accountTitle = 'Channel One',
  String projectId = 'p1',
  String renderId = 'r1',
  String sourcePath = 'Exports/final.mp4',
  String videoId = 'video1',
  String status = 'published',
  String privacy = 'unlisted',
  bool showOnWfm = false,
  bool external = false,
  double progress = 1,
  String error = '',
  int createdAt = 100,
  int updatedAt = 100,
  int finishedAt = 100,
  String? platformUrl,
}) =>
    {
      'id': id,
      'userId': 'u1',
      'projectId': projectId,
      'renderId': renderId,
      'accountId': accountId,
      'parentId': parentId,
      'sourcePath': sourcePath,
      'title': title,
      'description': 'Description for $title',
      'privacy': privacy,
      'showOnWfm': showOnWfm,
      'status': status,
      'progress': progress,
      'error': error,
      'videoId': videoId,
      'thumbnailMime': '',
      'thumbnailSize': 0,
      'attempts': 0,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'finishedAt': finishedAt,
      'provider': provider,
      'accountTitle': accountTitle,
      'accountAvatarUrl': '',
      'external': external,
      'platformUrl':
          platformUrl ?? (videoId.isEmpty ? '' : 'https://youtu.be/$videoId'),
    };

Map<String, dynamic> contentPayload(
  List<Map<String, dynamic>> items,
  List<Map<String, dynamic>> accounts,
) =>
    {
      'items': items,
      'accounts': accounts,
      'providers': [
        {'id': 'youtube', 'configured': true},
        {'id': 'tiktok', 'configured': true},
      ],
      'synced': items.length,
    };

Map<String, dynamic Function(http.Request)> contentRoutes(
  List<Map<String, dynamic>> items,
  List<Map<String, dynamic>> accounts, {
  Map<String, dynamic Function(http.Request)> extra = const {},
}) =>
    {
      'POST /api/content/sync': (_) => contentPayload(items, accounts),
      'GET /api/content': (_) => contentPayload(items, accounts),
      ...extra,
    };

void main() {
  setUp(() {
    videoThumbnailForTesting = (_) => const SizedBox.expand();
    openExternalForTesting = null;
  });

  tearDown(() {
    videoThumbnailForTesting = null;
    openExternalForTesting = null;
  });

  test('content grouping, filtering, and models work', () {
    final original = ContentItem.fromJson(
      contentItemJson(createdAt: 1, updatedAt: 1, finishedAt: 1),
    );
    final copy = ContentItem.fromJson(contentItemJson(
      id: 'y2',
      accountId: 'a2',
      parentId: 'y1',
      videoId: 'video2',
      createdAt: 2,
      updatedAt: 2,
      finishedAt: 2,
    ));
    final direct = ContentItem.fromJson(contentItemJson(
      id: 'y3',
      renderId: '',
      sourcePath: 'Exports/direct.mp4',
      videoId: 'video3',
      createdAt: 3,
      updatedAt: 3,
      finishedAt: 3,
    ));
    final external = ContentItem.fromJson(contentItemJson(
      id: 'y4',
      projectId: '',
      renderId: '',
      sourcePath: '',
      videoId: 'outside',
      external: true,
      createdAt: 4,
      updatedAt: 4,
      finishedAt: 4,
    ));
    expect(contentClipKey(original), 'render:r1');
    expect(contentClipKey(direct), 'file:p1:Exports/direct.mp4');
    expect(contentClipKey(external), 'item:y4');
    expect(sameContentClip(original, copy), isTrue);
    expect(sameContentClip(copy, original), isTrue);
    expect(sameContentClip(original, direct), isFalse);
    expect(contentActivity(copy), 2);

    final rows = contentRows([copy, external, direct, original]);
    expect(rows.first.item.id, 'y4');
    expect(rows[1].item.id, 'y3');
    expect(rows[2].item.id, 'y1');
    expect(rows[2].depth, 0);
    expect(rows[3].item.id, 'y2');
    expect(rows[3].depth, 1);
    expect(filteredContent([original, copy], {'youtube'}, {'a2'}), [copy]);
    expect(filteredContent([original, copy], {'tiktok'}, <String>{}), isEmpty);
    final tiedA = ContentItem.fromJson(contentItemJson(
      id: 'tie-a',
      renderId: '',
      sourcePath: 'Exports/a.mp4',
      createdAt: 5,
      updatedAt: 5,
      finishedAt: 5,
    ));
    final tiedB = ContentItem.fromJson(contentItemJson(
      id: 'tie-b',
      projectId: '',
      renderId: '',
      sourcePath: '',
      external: true,
      createdAt: 5,
      updatedAt: 5,
      finishedAt: 5,
    ));
    expect(contentRows([tiedA, tiedB]), hasLength(2));

    final data = ContentData.fromJson(contentPayload([
      originalJson(original),
    ], [
      accountJson(),
    ]));
    expect(data.items.single.id, original.id);
    expect(data.accounts.single.id, 'a1');
    expect(data.providers, hasLength(2));
    expect(data.synced, 1);
  });

  testWidgets('content page views, edits, toggles, and reuploads', (t) async {
    final posts = <String, Map<String, dynamic>>{};
    final patches = <String, Map<String, dynamic>>{};
    String? opened;
    openExternalForTesting = (url) => opened = url;
    final items = [
      contentItemJson(),
      contentItemJson(
        id: 'y2',
        title: 'Second channel copy',
        accountId: 'a2',
        accountTitle: 'Channel Two',
        parentId: 'y1',
        videoId: 'video2',
        privacy: 'private',
        createdAt: 100,
        updatedAt: 101,
        finishedAt: 101,
      ),
      contentItemJson(
        id: 'y3',
        title: 'Uploading cut',
        renderId: '',
        sourcePath: 'Exports/other.mp4',
        videoId: '',
        status: 'uploading',
        progress: .4,
        error: 'network_error',
        createdAt: 102,
        updatedAt: 102,
        finishedAt: 0,
      ),
      contentItemJson(
        id: 'y4',
        title: 'Outside video',
        projectId: '',
        renderId: '',
        sourcePath: '',
        videoId: 'outside',
        privacy: 'public',
        external: true,
        createdAt: 99,
        updatedAt: 99,
        finishedAt: 99,
      ),
    ];
    final accounts = [
      accountJson(),
      accountJson(id: 'a2', title: 'Channel Two'),
      accountJson(id: 'a3', title: 'Channel Three'),
    ];
    installApi(
        extra: contentRoutes(items, accounts, extra: {
      'PATCH *': (req) {
        patches[req.url.path] = jsonDecode(req.body);
        final id = req.url.path.split('/').last;
        return contentItemJson(
          id: id,
          title: '${jsonDecode(req.body)['title']}',
          privacy: '${jsonDecode(req.body)['privacy']}',
          showOnWfm: jsonDecode(req.body)['showOnWfm'] == true,
        );
      },
      'POST /api/renders/r1/youtube': (req) {
        posts[req.url.path] = jsonDecode(req.body);
        return contentItemJson(id: 'new-render');
      },
      'POST /api/projects/p1/youtube': (req) {
        posts[req.url.path] = jsonDecode(req.body);
        return contentItemJson(id: 'new-file');
      },
    }));
    await t.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(testApp(const ContentPage()));
    await settle(t);

    expect(find.text('Original video'), findsOneWidget);
    expect(find.text('Second channel copy'), findsOneWidget);
    expect(find.text('Uploading cut'), findsOneWidget);
    expect(find.text('Outside video'), findsOneWidget);
    expect(find.textContaining('Uploaded outside WFM'), findsOneWidget);
    expect(find.textContaining('The upload was interrupted'), findsOneWidget);

    final originalCard = find.widgetWithText(Card, 'Original video');
    await t.tap(find.descendant(
        of: originalCard, matching: find.byTooltip('View on platform')));
    await settle(t);
    expect(opened, 'https://youtu.be/video1');

    await t
        .tap(find.descendant(of: originalCard, matching: find.byType(Switch)));
    await settle(t);
    expect(patches['/api/youtube/uploads/y1']?['showOnWfm'], isTrue);
    expect(find.text('Video visibility updated'), findsOneWidget);

    await t.tap(find.descendant(
        of: originalCard, matching: find.byTooltip('Edit video')));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'Edited original');
    await t.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(t);
    expect(patches['/api/youtube/uploads/y1']?['title'], 'Edited original');
    expect(find.text('Video updated'), findsOneWidget);

    await t.tap(find.descendant(
        of: originalCard, matching: find.byTooltip('Reupload')));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Reupload'));
    await settle(t);
    expect(posts['/api/renders/r1/youtube']?['accountId'], 'a3');
    expect(posts['/api/renders/r1/youtube']?['parentId'], 'y1');

    final uploadingCard = find.widgetWithText(Card, 'Uploading cut');
    await t.tap(find.descendant(
        of: uploadingCard, matching: find.byTooltip('Reupload')));
    await settle(t);
    await t.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Channel Two')));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Reupload'));
    await settle(t);
    expect(posts['/api/projects/p1/youtube']?['accountId'], 'a2');
    expect(posts['/api/projects/p1/youtube']?['parentId'], 'y3');
  });

  testWidgets('provider and account filters choose multiple values', (t) async {
    final items = [
      contentItemJson(title: 'YouTube video'),
      contentItemJson(
        id: 't1',
        title: 'TikTok video',
        provider: 'tiktok',
        accountId: 'at',
        accountTitle: 'TikTok channel',
        videoId: 'tiktok-video',
      ),
    ];
    final accounts = [
      accountJson(),
      accountJson(id: 'at', provider: 'tiktok', title: 'TikTok channel'),
    ];
    installApi(extra: contentRoutes(items, accounts));
    await t.pumpWidget(testApp(const ContentPage()));
    await settle(t);
    expect(find.text('YouTube video'), findsOneWidget);
    expect(find.text('TikTok video'), findsOneWidget);

    await t.tap(find.text('All accounts'));
    await settle(t);
    await t.tap(find.text('YouTube · Channel One').last);
    await settle(t);
    await t.tapAt(const Offset(1, 1));
    await settle(t);
    expect(find.text('YouTube · Channel One'), findsWidgets);
    expect(find.text('YouTube video'), findsOneWidget);
    expect(find.text('TikTok video'), findsNothing);

    await t.tap(find.text('All providers'));
    await settle(t);
    await t.tap(find.text('TikTok').last);
    await settle(t);
    await t.tapAt(const Offset(1, 1));
    await settle(t);
    expect(find.text('YouTube video'), findsNothing);
    expect(find.text('TikTok video'), findsOneWidget);
    expect(find.text('All accounts'), findsOneWidget);

    await t.tap(find.widgetWithText(InputDecorator, 'TikTok'));
    await settle(t);
    await t.tap(find.text('TikTok').last);
    await settle(t);
    await t.tapAt(const Offset(1, 1));
    await settle(t);
    expect(find.text('YouTube video'), findsOneWidget);
    expect(find.text('TikTok video'), findsOneWidget);
  });

  testWidgets('content empty, load error, sync error, and narrow layouts',
      (t) async {
    var mode = 'error';
    installApi(extra: {
      'POST /api/content/sync': (_) => mode == 'error' || mode == 'sync-error'
          ? http.Response('{"error":"sync failed"}', 500)
          : contentPayload([], []),
      'GET /api/content': (_) => mode == 'error'
          ? http.Response('{"error":"offline"}', 500)
          : contentPayload([], []),
    });
    await t.pumpWidget(testApp(const ContentPage()));
    await settle(t);
    expect(find.textContaining('offline'), findsOneWidget);

    mode = 'empty';
    await t.tap(find.text('Retry'));
    await settle(t);
    expect(find.text('No content yet'), findsOneWidget);
    expect(find.text('Connect a platform account in Settings, then refresh.'),
        findsOneWidget);

    mode = 'sync-error';
    await t.tap(find.byTooltip('Refresh'));
    await settle(t);
    expect(find.text('sync failed'), findsOneWidget);

    final items = [contentItemJson()];
    installApi(extra: contentRoutes(items, [accountJson()]));
    await t.binding.setSurfaceSize(const Size(520, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(testApp(const MediaQuery(
        data: MediaQueryData(size: Size(520, 800)), child: ContentPage())));
    await settle(t);
    expect(find.text('Original video'), findsOneWidget);
    expect(find.byTooltip('View on platform'), findsOneWidget);
  });

  testWidgets('unsupported reupload targets and toggle failures report errors',
      (t) async {
    final items = [contentItemJson()];
    final accounts = [
      accountJson(),
      accountJson(id: 'at', provider: 'tiktok', title: 'TikTok channel'),
    ];
    installApi(
        extra: contentRoutes(items, accounts, extra: {
      'PATCH *': (_) => http.Response('{"error":"offline"}', 500),
    }));
    await t.pumpWidget(testApp(const ContentPage()));
    await settle(t);
    final card = find.widgetWithText(Card, 'Original video');

    await t.tap(find.descendant(of: card, matching: find.byType(Switch)));
    await settle(t);
    expect(find.textContaining('offline'), findsOneWidget);

    await t
        .tap(find.descendant(of: card, matching: find.byTooltip('Reupload')));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Reupload'));
    await settle(t);
    expect(find.text('TikTok uploads are not available yet.'), findsOneWidget);
  });

  testWidgets('reupload is hidden with one configured provider', (t) async {
    final items = [contentItemJson()];
    final accounts = [
      accountJson(),
      accountJson(id: 'a2', title: 'Channel Two'),
    ];
    final payload = contentPayload(items, accounts);
    payload['providers'] = [
      {'id': 'youtube', 'configured': true},
      {'id': 'tiktok', 'configured': false},
    ];
    installApi(extra: {
      'POST /api/content/sync': (_) => payload,
      'GET /api/content': (_) => payload,
    });
    await t.pumpWidget(testApp(const ContentPage()));
    await settle(t);
    expect(find.byTooltip('Reupload'), findsNothing);
  });

  testWidgets('unsupported provider actions explain they are unavailable',
      (t) async {
    final items = <Map<String, dynamic>>[
      contentItemJson(
        provider: 'tiktok',
        accountId: 'at',
        accountTitle: 'TikTok channel',
        platformUrl: 'https://tiktok.example/video',
      ),
    ];
    installApi(
        extra: contentRoutes(
      items,
      [accountJson(id: 'at', provider: 'tiktok', title: 'TikTok channel')],
    ));
    await t.pumpWidget(testApp(const ContentPage()));
    await settle(t);
    final card = find.widgetWithText(Card, 'Original video');
    await t.tap(find.descendant(of: card, matching: find.byType(Switch)));
    await settle(t);
    expect(find.text('TikTok uploads are not available yet.'), findsOneWidget);
    await t
        .tap(find.descendant(of: card, matching: find.byTooltip('Edit video')));
    await settle(t);
    expect(find.text('TikTok uploads are not available yet.'), findsWidgets);
  });
}

Map<String, dynamic> originalJson(ContentItem item) => contentItemJson(
      id: item.id,
      title: item.title,
      accountId: item.accountId,
      parentId: item.parentId,
      provider: item.provider,
      accountTitle: item.accountTitle,
      projectId: item.projectId,
      renderId: item.renderId,
      sourcePath: item.sourcePath,
      videoId: item.videoId,
      status: item.status,
      privacy: item.privacy,
      showOnWfm: item.showOnWfm,
      external: item.external,
      progress: item.progress,
      error: item.error,
      createdAt: item.createdAt,
      updatedAt: item.updatedAt,
      finishedAt: item.finishedAt,
    );
