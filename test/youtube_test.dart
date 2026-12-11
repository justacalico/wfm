import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wfm/api.dart';
import 'package:wfm/l10n/app_localizations_en.dart';
import 'package:wfm/main.dart';
import 'package:wfm/platform.dart';
import 'package:wfm/privacy.dart';
import 'package:wfm/youtube.dart';
import 'package:wfm/youtube_embed.dart';

import 'helpers.dart';

Map<String, dynamic> uploadJson({
  String id = 'y1',
  String status = 'queued',
  double progress = 0,
  String error = '',
  String videoId = '',
  String title = 'Final',
  String description = 'Description',
  String privacy = 'private',
  bool showOnWfm = false,
  String thumbnailMime = '',
  int thumbnailSize = 0,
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
      'thumbnailMime': thumbnailMime,
      'thumbnailSize': thumbnailSize,
      'attempts': 0,
      'createdAt': 1,
      'updatedAt': 1,
      'finishedAt': 0,
    };

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'http://test'});
    openExternalForTesting = null;
  });

  tearDown(() {
    openExternalForTesting = null;
    Privacy.enabled = false;
  });

  Future<void> pumpTile(WidgetTester t) async {
    await t.pumpWidget(testApp(const Scaffold(body: YouTubeSettingsTile())));
    await settle(t);
  }

  testWidgets('OAuth return deep link opens settings', (t) async {
    installApi();
    await t.pumpWidget(WfmApp(uri: Uri.parse('/app/settings')));
    await settle(t, 20);
    expect(find.byType(YouTubeSettingsTile), findsOneWidget);
  });

  testWidgets('settings tile connects, refreshes, and disconnects', (t) async {
    var connected = false;
    var disconnects = 0;
    String? opened;
    openExternalForTesting = (url) => opened = url;
    installApi(extra: {
      'GET /api/providers/youtube': (_) => {
            'configured': true,
            'connected': connected,
            'channelTitle': connected ? 'School Channel' : '',
            'connectedAt': 1,
            'accounts': [
              if (connected)
                {
                  'id': 'a1',
                  'provider': 'youtube',
                  'externalId': 'c1',
                  'externalTitle': 'School Channel',
                  'connectedAt': 1,
                },
            ],
          },
      'POST /api/providers/youtube/accounts/a1/disconnect': (_) {
        disconnects++;
        connected = false;
        return {'ok': true};
      },
    });
    await pumpTile(t);
    expect(find.text('Connect your YouTube account to enable uploads.'),
        findsOneWidget);
    await t.tap(find.text('Connect'));
    await settle(t);
    expect(opened, '/api/providers/youtube/connect');

    connected = true;
    await t.tap(find.byTooltip('Refresh'));
    await settle(t);
    expect(find.text('Connected as School Channel'), findsOneWidget);
    await t.tap(find.text('Disconnect'));
    await settle(t);
    expect(disconnects, 1);
    expect(find.text('Connect your YouTube account to enable uploads.'),
        findsOneWidget);
  });

  testWidgets('settings tile covers unconfigured, errors, and retry',
      (t) async {
    var mode = 'unconfigured';
    installApi(extra: {
      'GET /api/providers/youtube': (_) => switch (mode) {
            'unconfigured' => {'configured': false, 'connected': false},
            'error' => http.Response('{"error":"offline"}', 500),
            _ => {
                'configured': true,
                'connected': true,
                'channelTitle': '',
                'connectedAt': 1,
                'accounts': [
                  {
                    'id': 'a1',
                    'provider': 'youtube',
                    'externalId': '',
                    'externalTitle': '',
                    'connectedAt': 1,
                  },
                ],
              },
          },
      'POST /api/providers/youtube/accounts/a1/disconnect': (_) =>
          http.Response('{"error":"cannot"}', 500),
    });
    await pumpTile(t);
    expect(find.text('YouTube uploads are not configured on this server.'),
        findsOneWidget);
    expect(find.text('Connect'), findsNothing);

    mode = 'error';
    await t.tap(find.byTooltip('Refresh'));
    await settle(t);
    expect(find.text('Could not load the YouTube connection.'), findsOneWidget);

    mode = 'connected';
    await t.tap(find.byTooltip('Retry'));
    await settle(t);
    expect(find.text('Connected'), findsOneWidget);
    await t.tap(find.text('Disconnect'));
    await settle(t);
    expect(find.text('cannot'), findsOneWidget);
  });

  testWidgets('connect launch failure surfaces a notice', (t) async {
    openExternalForTesting = (_) => throw StateError('no browser');
    installApi();
    await pumpTile(t);
    await t.tap(find.text('Connect'));
    await settle(t);
    expect(find.text('Bad state: no browser'), findsOneWidget);
  });

  testWidgets('upload dialog validates, submits metadata, and cancels',
      (t) async {
    final bodies = <Map<String, dynamic>>[];
    installApi(extra: {
      'POST /api/renders/r1/youtube': (req) {
        bodies.add(jsonDecode(req.body));
        return uploadJson();
      },
    });
    final job = RenderJob.fromJson({'id': 'r1', 'outputName': 'final.mp4'});
    await t.pumpWidget(testApp(Scaffold(
        body: YouTubeUploadDialog(
            initialTitle: 'final',
            onUpload: (title, description, privacy, showOnWfm, accountId,
                    thumbnail) =>
                Api.i.createYouTubeUpload(job.id,
                    title: title,
                    description: description,
                    privacy: privacy,
                    showOnWfm: showOnWfm)))));
    await settle(t);
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text,
        'final');

    await t.enterText(find.byType(TextField).first, '');
    await t.tap(find.widgetWithText(FilledButton, 'Upload'));
    await settle(t);
    expect(find.text('Enter a title.'), findsOneWidget);
    expect(bodies, isEmpty);

    await t.enterText(find.byType(TextField).first, '  Premiere  ');
    await t.enterText(find.byType(TextField).at(1), '  School edit  ');
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await settle(t);
    await t.tap(find.text('Unlisted').last);
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Upload'));
    await settle(t);
    expect(bodies.single, {
      'title': 'Premiere',
      'description': 'School edit',
      'privacy': 'unlisted',
      'showOnWfm': false
    });
    expect(find.text('Upload queued'), findsOneWidget);
  });

  testWidgets('settings tile lists and disconnects multiple accounts',
      (t) async {
    final disconnected = <String>[];
    installApi(extra: {
      'GET /api/providers/youtube': (_) => {
            'configured': true,
            'connected': true,
            'channelTitle': 'Personal',
            'connectedAt': 1,
            'accounts': [
              {
                'id': 'a1',
                'provider': 'youtube',
                'externalId': 'c1',
                'externalTitle': 'Personal',
                'connectedAt': 1,
              },
              {
                'id': 'a2',
                'provider': 'youtube',
                'externalId': 'c2',
                'externalTitle': 'Work',
                'connectedAt': 2,
              },
            ],
          },
      'POST /api/providers/youtube/accounts/a2/disconnect': (_) {
        disconnected.add('a2');
        return {'ok': true};
      },
    });
    await pumpTile(t);
    expect(find.text('2 accounts connected'), findsOneWidget);
    expect(find.text('Add account'), findsOneWidget);
    expect(find.text('Personal'), findsOneWidget);
    expect(find.text('Work'), findsOneWidget);
    await t.tap(find.text('Disconnect').last);
    await settle(t);
    expect(disconnected, ['a2']);
  });

  testWidgets('upload visibility checkbox coordinates with privacy', (t) async {
    final sent = <bool>[];
    await t.pumpWidget(testApp(Scaffold(
        body: YouTubeUploadDialog(
            initialTitle: 'final',
            onUpload: (title, description, privacy, showOnWfm, accountId,
                thumbnail) async {
              sent.add(showOnWfm);
              return YouTubeUpload.fromJson(uploadJson());
            }))));
    await settle(t);
    await t.ensureVisible(find.byType(CheckboxListTile));
    await t.tap(find.byType(CheckboxListTile));
    await settle(t);
    expect(find.text('Unlisted'), findsOneWidget);
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await settle(t);
    await t.tap(find.text('Private').last);
    await settle(t);
    final tile = t.widget<CheckboxListTile>(find.byType(CheckboxListTile));
    expect(tile.value, isFalse);
    await t.ensureVisible(find.byType(CheckboxListTile));
    await t.tap(find.byType(CheckboxListTile));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Upload'));
    await settle(t);
    expect(sent, [true]);
  });

  testWidgets('metadata dialog hides WFM visibility when videos are disabled',
      (t) async {
    installApi();
    Api.i.videosEnabled.value = false;
    addTearDown(() => Api.i.videosEnabled.value = true);
    final sent = <bool>[];
    final upload = YouTubeUpload.fromJson(uploadJson(
        status: 'published',
        videoId: 'videoabc',
        privacy: 'unlisted',
        showOnWfm: true));
    await t.pumpWidget(testApp(Scaffold(
        body: YouTubeEditDialog(
            upload: upload,
            onSave:
                (id, title, description, privacy, showOnWfm, thumbnail) async {
              sent.add(showOnWfm);
              return upload;
            }))));
    await settle(t);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('Show on WFM'), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(t);
    expect(sent, [true]);
  });

  testWidgets('upload dialog chooses among linked accounts', (t) async {
    final sent = <String>[];
    final accounts = [
      ProviderAccount.fromJson({
        'id': 'a1',
        'provider': 'youtube',
        'externalId': '',
        'externalTitle': '',
      }),
      ProviderAccount.fromJson({
        'id': 'a2',
        'provider': 'youtube',
        'externalId': 'c2',
        'externalTitle': 'Work',
        'avatarUrl': 'https://invalid.invalid/work.jpg',
      }),
    ];
    await t.pumpWidget(testApp(Scaffold(
        body: YouTubeUploadDialog(
            initialTitle: 'final',
            accounts: accounts,
            onUpload: (title, description, privacy, showOnWfm, accountIds,
                thumbnail) async {
              sent.addAll(accountIds);
              return YouTubeUpload.fromJson(uploadJson());
            }))));
    await settle(t);
    expect(find.text('YouTube'), findsWidgets);
    await t.tap(find.widgetWithText(FilledButton, 'Upload'));
    await settle(t);
    expect(find.text('Choose accounts.'), findsOneWidget);
    expect(sent, isEmpty);
    await t.tap(find.text('YouTube').first);
    await settle(t);
    expect(
      t.widget<CheckboxListTile>(find.byType(CheckboxListTile).at(1)).value,
      isTrue,
    );
    await t.tap(find.text('Work'));
    await settle(t);
    expect(
      t.widget<CheckboxListTile>(find.byType(CheckboxListTile).at(0)).value,
      isNull,
    );
    await t.tap(find.text('YouTube').first);
    await settle(t);
    expect(
      t.widget<CheckboxListTile>(find.byType(CheckboxListTile).at(1)).value,
      isTrue,
    );
    await t.tap(find.text('YouTube').first);
    await settle(t);
    expect(
      t.widget<CheckboxListTile>(find.byType(CheckboxListTile).at(1)).value,
      isFalse,
    );

    await t.tap(find.text('Work'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Upload'));
    await settle(t);
    expect(sent, ['a2']);
  });

  testWidgets('upload dialog server failure resets and cancel closes',
      (t) async {
    var fail = true;
    installApi(extra: {
      'POST /api/renders/r1/youtube': (_) => fail
          ? http.Response('{"error":"youtube_auth_required"}', 500)
          : uploadJson(),
    });
    final job = RenderJob.fromJson({'id': 'r1', 'outputName': 'final'});
    await t.pumpWidget(testApp(Scaffold(
        body: YouTubeUploadDialog(
            initialTitle: 'final',
            onUpload: (title, description, privacy, showOnWfm, accountId,
                    thumbnail) =>
                Api.i.createYouTubeUpload(job.id,
                    title: title,
                    description: description,
                    privacy: privacy,
                    showOnWfm: showOnWfm)))));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Upload'));
    await settle(t);
    expect(find.text('youtube_auth_required'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    fail = false;
    await t.tap(find.text('Cancel'));
    await settle(t);
  });

  testWidgets('upload lines show every state and reconnect action', (t) async {
    var reconnects = 0;
    final statuses = [
      ('queued', 0.0, ''),
      ('uploading', .4, ''),
      ('processing', .95, ''),
      ('published', 1.0, ''),
      ('failed', 1.0, 'quota_exceeded'),
      ('auth_required', 0.0, 'auth_required'),
      ('other', 0.0, 'custom error'),
    ];
    await t.pumpWidget(testApp(Scaffold(
        body: SingleChildScrollView(
            child: Column(children: [
      for (final (status, progress, error) in statuses)
        YouTubeUploadLine(
          upload: YouTubeUpload.fromJson(uploadJson(
              id: status,
              status: status,
              progress: progress,
              error: error,
              videoId: status == 'published' ? 'videoabc' : '')),
          onReconnect: () => reconnects++,
        ),
      YouTubeUploadLine(
          upload: YouTubeUpload.fromJson(uploadJson(
              id: 'm', status: 'failed', error: 'invalid_metadata'))),
      YouTubeUploadLine(
          upload: YouTubeUpload.fromJson(
              uploadJson(id: 'n', status: 'failed', error: 'network_error'))),
    ])))));
    await settle(t);
    expect(find.textContaining('Queued for YouTube'), findsOneWidget);
    expect(find.textContaining('Uploading to YouTube'), findsOneWidget);
    expect(find.textContaining('Processing on YouTube'), findsOneWidget);
    expect(find.textContaining('Published on YouTube'), findsOneWidget);
    expect(find.textContaining('YouTube upload failed'), findsNWidgets(4));
    expect(find.text('The YouTube upload quota is exhausted. Try again later.'),
        findsOneWidget);
    expect(find.text('YouTube rejected the video details.'), findsOneWidget);
    expect(
        find.text('The upload was interrupted. It will resume automatically.'),
        findsOneWidget);
    expect(find.text('custom error'), findsOneWidget);
    expect(find.byIcon(Icons.link), findsOneWidget);
    await t.tap(find.byIcon(Icons.link));
    await settle(t);
    expect(find.text('Copied'), findsOneWidget);
    await t.tap(find.text('Reconnect YouTube'));
    await settle(t);
    expect(reconnects, 1);
  });

  testWidgets('edit dialog saves title description and privacy', (t) async {
    final bodies = <Map<String, dynamic>>[];
    installApi(extra: {
      'PATCH /api/youtube/uploads/y1': (req) {
        bodies.add(jsonDecode(req.body));
        final body = jsonDecode(req.body);
        return uploadJson(
            status: 'published',
            videoId: 'videoabc',
            title: body['title'],
            description: body['description'],
            privacy: body['privacy']);
      },
    });
    final upload = YouTubeUpload.fromJson(uploadJson(
        status: 'published',
        videoId: 'videoabc',
        title: 'Old title',
        description: 'Old description',
        privacy: 'unlisted'));
    await t.pumpWidget(testApp(Scaffold(
        body: YouTubeEditDialog(
            upload: upload,
            onSave: (id, title, description, privacy, showOnWfm, thumbnail) =>
                Api.i.updateYouTubeUpload(id,
                    title: title,
                    description: description,
                    privacy: privacy)))));
    await settle(t);
    expect(find.text('Edit video'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Old title');
    expect(t.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
        'Old description');

    await t.enterText(find.byType(TextField).first, '  New title  ');
    await t.enterText(find.byType(TextField).at(1), '  New description  ');
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await settle(t);
    await t.tap(find.text('Public').last);
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(t);
    expect(bodies.single, {
      'title': 'New title',
      'description': 'New description',
      'privacy': 'public'
    });
    expect(find.text('Video updated'), findsOneWidget);
  });

  test('thumbnail helpers validate file names and image bytes', () {
    expect(youTubeThumbnailFile('poster.png'), isTrue);
    expect(youTubeThumbnailFile('Poster.JPEG'), isTrue);
    expect(youTubeThumbnailFile('poster.gif'), isFalse);
    expect(youTubeThumbnailFile('poster'), isFalse);
    final png = Uint8List.fromList(
        const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    final jpeg = Uint8List.fromList(const [0xff, 0xd8, 0xff, 0xe0]);
    expect(validYouTubeThumbnailBytes(png), isTrue);
    expect(validYouTubeThumbnailBytes(jpeg), isTrue);
    expect(validYouTubeThumbnailBytes(Uint8List.fromList(const [1, 2, 3])),
        isFalse);
    expect(validYouTubeThumbnailBytes(Uint8List.fromList(const [1, 2, 3, 4])),
        isFalse);
    expect(validYouTubeThumbnailBytes(Uint8List(youTubeThumbnailMaxBytes + 1)),
        isFalse);
  });

  testWidgets('upload dialog picks a valid local thumbnail', (t) async {
    YouTubeThumbnailInput? sent;
    final jpeg = Uint8List.fromList(const [0xff, 0xd8, 0xff, 0xe0, 1, 2]);
    pickFilesForTesting = () async => [PickedFile('cover.jpg', jpeg)];
    addTearDown(() => pickFilesForTesting = null);
    await t.pumpWidget(testApp(Scaffold(
        body: YouTubeUploadDialog(
            initialTitle: 'final',
            onUpload: (title, description, privacy, showOnWfm, accountId,
                thumbnail) async {
              sent = thumbnail;
              return YouTubeUpload.fromJson(uploadJson());
            }))));
    await settle(t);
    expect(find.text('No custom thumbnail'), findsOneWidget);
    await t.tap(find.text('Local file'));
    await settle(t);
    expect(find.text('cover.jpg'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Upload'));
    await settle(t);
    expect(sent!.name, 'cover.jpg');
    expect(sent!.bytes, jpeg);
    expect(sent!.toJson(), {'thumbnailData': base64Encode(jpeg)});
  });

  testWidgets('upload dialog rejects invalid or missing local thumbnails',
      (t) async {
    var picks = 0;
    pickFilesForTesting = () async {
      picks++;
      return [
        PickedFile('cover.jpg', Uint8List.fromList(const [1, 2, 3, 4]))
      ];
    };
    addTearDown(() => pickFilesForTesting = null);
    await t.pumpWidget(testApp(Scaffold(
        body: YouTubeUploadDialog(
            initialTitle: 'final',
            onUpload: (title, description, privacy, showOnWfm, accountId,
                    thumbnail) async =>
                YouTubeUpload.fromJson(uploadJson())))));
    await settle(t);
    await t.tap(find.text('Local file'));
    await settle(t);
    expect(find.text('Choose a PNG or JPEG image up to 2 MB.'), findsOneWidget);
    expect(find.text('cover.jpg'), findsNothing);
    expect(picks, 1);

    pickFilesForTesting = () async => [];
    await t.tap(find.text('Local file'));
    await settle(t);
    expect(find.text('No custom thumbnail'), findsOneWidget);

    pickFilesForTesting = () => throw Exception('picker failed');
    await t.tap(find.text('Local file'));
    await settle(t);
    expect(find.textContaining('picker failed'), findsOneWidget);
  });

  testWidgets('upload dialog searches and picks a project thumbnail',
      (t) async {
    YouTubeThumbnailInput? sent;
    installApi(extra: {
      'GET /api/projects/p1/manifest': (_) => [
            {
              'name': 'poster.png',
              'path': 'poster.png',
              'type': 'file',
              'size': 99
            },
            {
              'name': 'frame.JPG',
              'path': 'Art/frame.JPG',
              'type': 'file',
              'size': 99
            },
            {'name': 'tiny.png', 'path': 'tiny.png', 'type': 'file', 'size': 3},
            {
              'name': 'big.png',
              'path': 'big.png',
              'type': 'file',
              'size': youTubeThumbnailMaxBytes + 1
            },
            {
              'name': 'notes.txt',
              'path': 'notes.txt',
              'type': 'file',
              'size': 99
            },
            {'name': 'Art', 'path': 'Art', 'type': 'dir', 'size': 0},
          ],
    });
    await t.pumpWidget(testApp(Scaffold(
        body: YouTubeUploadDialog(
            initialTitle: 'final',
            projectId: 'p1',
            onUpload: (title, description, privacy, showOnWfm, accountId,
                thumbnail) async {
              sent = thumbnail;
              return YouTubeUpload.fromJson(uploadJson());
            }))));
    await settle(t);
    await t.tap(find.text('Project file'));
    await settle(t);
    expect(find.text('Choose a project image'), findsOneWidget);
    await t.tap(find.descendant(
        of: find.byType(YouTubeProjectThumbnailPicker),
        matching: find.text('Cancel')));
    await settle(t);
    expect(find.text('Choose a project image'), findsNothing);
    await t.tap(find.text('Project file'));
    await settle(t);
    expect(find.text('poster.png'), findsOneWidget);
    expect(find.text('frame.JPG'), findsOneWidget);
    expect(find.text('Art'), findsOneWidget);
    expect(find.text('tiny.png'), findsNothing);
    expect(find.text('big.png'), findsNothing);
    expect(find.text('notes.txt'), findsNothing);

    await t.enterText(
        find.widgetWithText(TextField, 'Search images'), 'missing');
    await settle(t);
    expect(find.text('No PNG or JPEG images in this project'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Search images'), 'frame');
    await settle(t);
    expect(find.text('poster.png'), findsNothing);
    expect(find.text('frame.JPG'), findsOneWidget);
    await t.tap(find.text('frame.JPG'));
    await settle(t);
    expect(find.text('Art/frame.JPG'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Upload'));
    await settle(t);
    expect(sent!.projectPath, 'Art/frame.JPG');
    expect(sent!.toJson(), {'thumbnailPath': 'Art/frame.JPG'});
  });

  testWidgets('project thumbnail picker cancels, retries errors, and closes',
      (t) async {
    var fail = true;
    installApi(extra: {
      'GET /api/projects/p1/manifest': (_) => fail
          ? http.Response('{"error":"offline"}', 500)
          : [
              {
                'name': 'poster.png',
                'path': 'poster.png',
                'type': 'file',
                'size': 99
              },
            ],
    });
    await t.pumpWidget(testApp(
        const Scaffold(body: YouTubeProjectThumbnailPicker(projectId: 'p1'))));
    await settle(t);
    expect(find.textContaining('offline'), findsOneWidget);
    fail = false;
    await t.tap(find.text('Retry'));
    await settle(t);
    expect(find.text('poster.png'), findsOneWidget);
  });

  testWidgets('edit dialog shows an existing custom thumbnail', (t) async {
    final upload = YouTubeUpload.fromJson(uploadJson(
        status: 'published',
        videoId: 'videoabc',
        thumbnailMime: 'image/png',
        thumbnailSize: 20));
    await t.pumpWidget(testApp(Scaffold(
        body: YouTubeEditDialog(
            upload: upload,
            onSave:
                (id, title, description, privacy, showOnWfm, thumbnail) async =>
                    upload))));
    await settle(t);
    expect(find.text('Custom thumbnail set'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(t);
  });

  test('label helpers fall back to raw values', () {
    final l10n = AppLocalizationsEn();
    expect(youTubeUploadStatusLabel(l10n, 'odd'), 'odd');
    expect(youTubeUploadErrorLabel(l10n, 'odd'), 'odd');
    expect(youTubeUploadErrorLabel(l10n, 'export_missing'),
        'The exported file is no longer in the project.');
    expect(youTubeUploadErrorLabel(l10n, 'unsupported_file_type'),
        'This export type cannot be uploaded to YouTube.');
    expect(youTubeUploadErrorLabel(l10n, 'invalid_thumbnail'),
        'The thumbnail could not be uploaded. Choose a PNG or JPEG image up to 2 MB.');
    expect(youTubeUploadErrorLabel(l10n, 'youtube_api'),
        'The YouTube upload failed. Try again later.');
    final published = YouTubeUpload.fromJson(
        uploadJson(status: 'published', videoId: 'videoabc'));
    final queued = YouTubeUpload.fromJson(uploadJson());
    expect(youTubeVideoUrl(published), 'https://youtu.be/videoabc');
    expect(youTubeVideoLinkAvailable(published), isTrue);
    expect(youTubeVideoLinkAvailable(queued), isFalse);
    expect(firstPublishedYouTubeUpload([queued]), isNull);
    expect(firstPublishedYouTubeUpload([queued, published]), published);
    expect(youTubeEmbedUrl('videoabc'),
        'https://www.youtube-nocookie.com/embed/videoabc?rel=0');
    expect(
        youTubeEmbedHeaders, {'Referer': 'https://gitlab.httpanimations.wfm'});
  });

  test('destination helpers group providers and dispatch uploads', () async {
    final l10n = AppLocalizationsEn();
    expect(providerLabel(l10n, 'youtube'), 'YouTube');
    expect(providerLabel(l10n, 'youtube_shorts'), 'YouTube Shorts');
    expect(providerLabel(l10n, 'tiktok'), 'TikTok');
    expect(providerLabel(l10n, 'instagram'), 'Instagram');
    expect(providerLabel(l10n, 'vimeo'), 'vimeo');
    for (final provider in [
      'youtube',
      'youtube_shorts',
      'tiktok',
      'instagram',
      'vimeo',
    ]) {
      providerIcon(provider);
    }

    final named = ProviderAccount.fromJson({
      'id': 'a1',
      'provider': 'youtube',
      'externalTitle': 'Personal',
    });
    final blank = ProviderAccount.fromJson({
      'id': 'a4',
      'provider': '',
      'externalTitle': '',
    });
    final shorts = ProviderAccount.fromJson({
      'id': 'a2',
      'provider': 'youtube_shorts',
      'externalTitle': '',
    });
    final tok = ProviderAccount.fromJson({
      'id': 'a3',
      'provider': 'tiktok',
      'externalTitle': 'Tok',
      'avatarUrl': 'https://invalid.invalid/t.jpg',
    });
    final ig = ProviderAccount.fromJson({
      'id': 'a5',
      'provider': 'instagram',
      'externalTitle': '',
    });
    expect(accountName(l10n, named, ''), 'Personal');
    expect(accountName(l10n, null, 'channel-9'), 'channel-9');
    expect(accountName(l10n, null, ''), 'YouTube account');
    expect(accountName(l10n, shorts, ''), 'YouTube account');
    expect(accountName(l10n, ig, ''), 'Account');
    expect(accountFor([named], 'missing'), isNull);
    expect(accountFor([named], 'a1'), named);
    expect(providerFor(null), 'youtube');
    expect(providerFor(blank), 'youtube');
    expect(providerFor(tok), 'tiktok');

    final workAccount = ProviderAccount.fromJson({
      'id': 'a6',
      'provider': 'youtube',
      'externalTitle': 'Work',
    });
    final choices = accountChoices(l10n, [named, workAccount, shorts, tok, ig]);
    expect(choices.first.group, isTrue);
    expect(choices.first.id, 'provider:youtube');
    expect(
      choices.where((c) => c.provider == 'tiktok').single.label,
      'TikTok · Tok',
    );

    final current = YouTubeUpload.fromJson({
      ...uploadJson(id: 'y1'),
      'accountId': 'a1',
      'renderId': 'r9',
    });
    final other = YouTubeUpload.fromJson({
      ...uploadJson(id: 'y2'),
      'accountId': '',
      'renderId': '',
      'sourcePath': 'Exports/final.mp4',
    });
    final second = YouTubeUpload.fromJson({
      ...uploadJson(id: 'y3'),
      'accountId': 'a1',
      'renderId': 'r9',
    });
    final elsewhere = YouTubeUpload.fromJson({
      ...uploadJson(id: 'y4'),
      'accountId': 'a3',
      'renderId': 'other',
      'sourcePath': 'Exports/other.mp4',
      'projectId': 'p2',
    });
    expect(destinationsFor(current, const []).single.id, 'y1');
    expect(
      destinationsFor(current, [other, current]).map((u) => u.id).toList(),
      ['y2', 'y1'],
    );
    expect(
      destinationsFor(current, [second, current]).map((u) => u.id).toList(),
      ['y1'],
    );
    expect(
      destinationsFor(current, [current, second]).map((u) => u.id).toList(),
      ['y1'],
    );
    expect(
      destinationsFor(current, [current, elsewhere]).map((u) => u.id).toList(),
      ['y1', 'y4'],
    );
    expect(sameUploadedClip(current, second), isTrue);
    expect(sameUploadedClip(other, current), isTrue);
    expect(sameUploadedClip(current, elsewhere), isFalse);
    final nowhere = YouTubeUpload.fromJson({
      ...uploadJson(id: 'y5'),
      'renderId': '',
      'sourcePath': '',
    });
    expect(sameUploadedClip(nowhere, other), isFalse);

    final rows = uploadChoices(l10n, [current, elsewhere], [named, tok]);
    expect(
      rows.any((c) => c.id == 'y1' && c.label == 'YouTube · Personal'),
      isTrue,
    );
    expect(rows.any((c) => c.id == 'y4' && c.avatarUrl.isNotEmpty), isTrue);
    final orphan = YouTubeUpload.fromJson({
      ...uploadJson(id: 'y6'),
      'accountId': 'gone',
    });
    expect(
      uploadChoices(l10n, [orphan], const []).single.label,
      'YouTube · gone',
    );

    final selected = <String>{};
    final group = choices.first;
    expect(destinationGroupValue(group, choices, selected), isFalse);
    toggleDestination(selected, group, choices);
    expect(destinationGroupValue(group, choices, selected), isTrue);
    toggleDestination(selected, choices[1], choices);
    expect(destinationGroupValue(group, choices, selected), isNull);
    toggleDestination(selected, choices[1], choices);
    expect(destinationSummary(l10n, choices, selected), isNotEmpty);
    selected.clear();
    expect(destinationSummary(l10n, choices, selected), 'Choose accounts.');

    final seen = <String>[];
    final accounts = [named, shorts, tok, blank, ig];
    final uploaded = await dispatchAccountUploads(
      accounts: accounts,
      accountIds: const ['a1', 'missing', ''],
      uploadYouTube: (id) async {
        seen.add(id);
        return YouTubeUpload.fromJson(uploadJson(id: id.isEmpty ? 'auto' : id));
      },
    );
    expect(seen, ['a1', 'missing', '']);
    expect(uploaded.id, 'auto');
    final last = await dispatchAccountUploads(
      accounts: accounts,
      accountIds: const ['a2', 'a4'],
      uploadYouTube: (id) async => YouTubeUpload.fromJson(uploadJson(id: id)),
    );
    expect(last.id, 'a4');
    await dispatchAccountUploads(
      accounts: const [],
      accountIds: const [],
      uploadYouTube: (id) async {
        expect(id, '');
        return YouTubeUpload.fromJson(uploadJson());
      },
    );
    expect(
      () => dispatchAccountUploads(
        accounts: accounts,
        accountIds: const ['a3'],
        uploadYouTube: (_) async => YouTubeUpload.fromJson(uploadJson()),
      ),
      throwsA(isA<ProviderUploadException>()),
    );
    expect(
      () => dispatchAccountUploads(
        accounts: accounts,
        accountIds: const ['a5'],
        uploadYouTube: (_) async => YouTubeUpload.fromJson(uploadJson()),
      ),
      throwsA(isA<ProviderUploadException>()),
    );
  });

  testWidgets('destination marks show a photo or the provider icon', (t) async {
    await t.pumpWidget(
      testApp(
        Scaffold(
          body: Column(
            children: [
              destinationMark(
                const DestinationChoice(
                  id: '1',
                  provider: 'youtube',
                  label: 'A',
                ),
              ),
              destinationMark(
                const DestinationChoice(
                  id: '2',
                  provider: 'tiktok',
                  label: 'B',
                  avatarUrl: 'https://invalid.invalid/a.jpg',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await settle(t);
    Privacy.enabled = true;
    await t.pumpWidget(
      testApp(
        Scaffold(
          body: destinationMark(
            const DestinationChoice(
              id: '3',
              provider: 'instagram',
              label: 'C',
              avatarUrl: 'https://invalid.invalid/a.jpg',
            ),
          ),
        ),
      ),
    );
    await settle(t);
  });

  testWidgets('one linked account starts selected', (t) async {
    final sent = <List<String>>[];
    await t.pumpWidget(
      testApp(
        Scaffold(
          body: YouTubeUploadDialog(
            initialTitle: 'final',
            accounts: [
              ProviderAccount.fromJson({
                'id': 'a1',
                'provider': 'youtube',
                'externalTitle': 'Film',
              }),
            ],
            onUpload: (
              title,
              description,
              privacy,
              showOnWfm,
              accountIds,
              thumbnail,
            ) async {
              sent.add(accountIds);
              return YouTubeUpload.fromJson(uploadJson());
            },
          ),
        ),
      ),
    );
    await settle(t);
    expect(find.text('YouTube · Film'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Upload'));
    await settle(t);
    expect(sent, [
      ['a1'],
    ]);
  });

  testWidgets('upload dialog explains when a provider is not ready', (t) async {
    final accounts = [
      ProviderAccount.fromJson({
        'id': 'tt',
        'provider': 'tiktok',
        'externalTitle': 'Tok',
      }),
    ];
    await t.pumpWidget(
      testApp(
        Scaffold(
          body: YouTubeUploadDialog(
            initialTitle: 'final',
            accounts: accounts,
            onUpload: (
              title,
              description,
              privacy,
              showOnWfm,
              accountIds,
              thumbnail,
            ) =>
                dispatchAccountUploads(
              accounts: accounts,
              accountIds: accountIds,
              uploadYouTube: (_) async => YouTubeUpload.fromJson(uploadJson()),
            ),
          ),
        ),
      ),
    );
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Upload'));
    await settle(t);
    expect(find.text('TikTok uploads are not available yet.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('edit dialog saves every selected destination', (t) async {
    final saved = <String>[];
    final personal = YouTubeUpload.fromJson({
      ...uploadJson(id: 'y1', status: 'published', videoId: 'videoabc'),
      'accountId': 'a1',
    });
    final work = YouTubeUpload.fromJson({
      ...uploadJson(id: 'y2', status: 'published', videoId: 'videodef'),
      'accountId': 'a2',
    });
    await t.pumpWidget(
      testApp(
        Scaffold(
          body: YouTubeEditDialog(
            upload: personal,
            targets: [personal, work],
            accounts: [
              ProviderAccount.fromJson({
                'id': 'a1',
                'provider': 'youtube',
                'externalTitle': 'Personal',
              }),
              ProviderAccount.fromJson({
                'id': 'a2',
                'provider': 'youtube',
                'externalTitle': 'Work',
              }),
            ],
            onSave:
                (id, title, description, privacy, showOnWfm, thumbnail) async {
              saved.add(id);
              return id == personal.id ? personal : work;
            },
          ),
        ),
      ),
    );
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(t);
    expect(saved, ['y1', 'y2']);
  });

  testWidgets('edit dropdown can drop one destination', (t) async {
    final saved = <String>[];
    final personal = YouTubeUpload.fromJson({
      ...uploadJson(id: 'y1', status: 'published', videoId: 'videoabc'),
      'accountId': 'a1',
    });
    final work = YouTubeUpload.fromJson({
      ...uploadJson(id: 'y2', status: 'published', videoId: 'videodef'),
      'accountId': 'a2',
    });
    final shorts = YouTubeUpload.fromJson({
      ...uploadJson(id: 'y3', status: 'published', videoId: 'shortsid'),
      'accountId': 'a3',
    });
    await t.pumpWidget(
      testApp(
        Scaffold(
          body: YouTubeEditDialog(
            upload: personal,
            targets: [personal, work, shorts],
            accounts: [
              ProviderAccount.fromJson({
                'id': 'a1',
                'provider': 'youtube',
                'externalTitle': 'Personal',
                'avatarUrl': 'https://invalid.invalid/p.jpg',
              }),
              ProviderAccount.fromJson({
                'id': 'a2',
                'provider': 'youtube',
                'externalTitle': 'Work',
              }),
              ProviderAccount.fromJson({
                'id': 'a3',
                'provider': 'youtube_shorts',
                'externalTitle': 'Shorts',
              }),
            ],
            onSave:
                (id, title, description, privacy, showOnWfm, thumbnail) async {
              saved.add(id);
              return personal;
            },
          ),
        ),
      ),
    );
    await settle(t);
    expect(
      find.text('Personal, Work, YouTube Shorts · Shorts'),
      findsOneWidget,
    );
    await t.tap(find.byKey(const Key('destinations')));
    await settle(t);
    expect(find.byIcon(Icons.check_box), findsWidgets);
    await t.tap(find.text('YouTube').last);
    await settle(t);
    expect(find.byIcon(Icons.check_box_outline_blank), findsWidgets);
    await t.tap(find.text('YouTube Shorts · Shorts').last);
    await settle(t);
    expect(find.text('Choose accounts.'), findsOneWidget);
    await t.tap(find.text('YouTube').last);
    await settle(t);
    expect(find.byIcon(Icons.check_box), findsWidgets);
    await t.tap(find.text('Work').last);
    await settle(t);
    expect(find.byIcon(Icons.indeterminate_check_box), findsOneWidget);
    await t.tap(find.text('YouTube Shorts · Shorts').last);
    await settle(t);
    await t.tap(find.byKey(const Key('destinations')));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(t);
    expect(saved, ['y1', 'y3']);
  });

  testWidgets('settings shows account photos and hides them for streamers', (
    t,
  ) async {
    installApi(
      extra: {
        'GET /api/providers/youtube': (_) => {
              'configured': true,
              'connected': true,
              'channelTitle': 'Personal',
              'accounts': [
                {
                  'id': 'a1',
                  'provider': 'youtube',
                  'externalTitle': 'Personal',
                  'avatarUrl': 'https://invalid.invalid/a.jpg',
                },
                {
                  'id': 'a2',
                  'provider': 'youtube',
                  'externalTitle': 'Plain',
                  'avatarUrl': '',
                },
              ],
            },
      },
    );
    await pumpTile(t);
    expect(find.text('Personal'), findsWidgets);
    expect(find.text('Plain'), findsOneWidget);
    Privacy.enabled = true;
    await settle(t);
    expect(find.text('Personal'), findsWidgets);
    Privacy.enabled = false;
    await settle(t);
  });
}
