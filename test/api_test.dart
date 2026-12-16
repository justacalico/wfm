import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:wfm/api.dart';

import 'helpers.dart';

FakeClient client(Map<String, dynamic> canned) => FakeClient(apiRoutes(canned));

class _DevNull implements StreamConsumer<List<int>> {
  @override
  Future<void> addStream(Stream<List<int>> s) => s.drain();
  @override
  Future<void> close() async {}
}

class _ClosedUpload extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final streamed = request as http.StreamedRequest;
    final done = streamed.finalize().listen((_) {}).asFuture<void>();
    streamed.sink.close();
    await done;
    return http.StreamedResponse(Stream.value(utf8.encode('{"ok":true}')), 200);
  }
}

void main() {
  group('models', () {
    test('ApiException', () {
      final e = ApiException(403, 'nope');
      expect(e.status, 403);
      expect('$e', 'nope');
    });

    test('User parses fallbacks and rank', () {
      final u = User.fromJson({});
      expect(u.role, 'student');
      expect(u.rank, 0);
      expect(u.isAdmin, isFalse);
      expect(u.isOwner, isFalse);
      expect(u.name, '');
      final w = User.fromJson({'role': 'weird'});
      expect(w.rank, 0);
      final o = User.fromJson({'id': 'x', 'role': 'owner', 'lastLogin': 5});
      expect(o.isOwner, isTrue);
      expect(o.isAdmin, isTrue);
      final m = User.fromJson({'role': 'mod'});
      expect(m.rank, 1);
      final t = User.fromJson({'role': 'teacher'});
      expect(t.rank, 2);
      final a = User.fromJson({
        'role': 'admin',
        'disabled': true,
        'studentId': 'S1',
        'note': 'n',
      });
      expect(a.rank, 3);
      expect(a.disabled, isTrue);
      expect(a.studentId, 'S1');
    });

    test('Caps', () {
      expect(Caps.none.manage, isFalse);
      expect(Caps.none.creatable, isEmpty);
      final c = Caps.fromJson({
        'creatable': ['student'],
        'canManage': true,
        'canAudit': true,
      });
      expect(c.creatable, ['student']);
      expect(c.manage, isTrue);
      expect(c.audit, isTrue);
      final d = Caps.fromJson({});
      expect(d.manage, isFalse);
    });

    test('ProgressItem parses and summarises nested work', () {
      final empty = ProgressItem.fromJson({});
      expect(empty.id, '');
      expect(empty.title, '');
      expect(empty.done, isFalse);
      expect(empty.children, isEmpty);
      final leaf = ProgressItem(id: 'a', title: 'Leaf', done: true);
      expect(leaf.toJson()['done'], isTrue);
      expect(leaf.leafCount, 1);
      expect(leaf.doneLeafCount, 1);
      expect(leaf.checkState, isTrue);
      expect(leaf.completion, 1);
      final partial = ProgressItem(
        id: 'p',
        title: 'Parent',
        children: [
          leaf,
          ProgressItem(id: 'b', title: 'Other'),
        ],
      );
      expect(partial.leafCount, 2);
      expect(partial.doneLeafCount, 1);
      expect(partial.checkState, isNull);
      expect(partial.completion, .5);
      expect((partial.toJson()['children'] as List).length, 2);
      final none = ProgressItem(
        id: 'n',
        title: 'None',
        children: [ProgressItem(id: 'x', title: 'X')],
      );
      expect(none.checkState, isFalse);
      final all = ProgressItem(id: 'all', title: 'All', children: [leaf]);
      expect(all.checkState, isTrue);
      final parsed = ProgressItem.fromJson({
        'id': 'j',
        'title': 'Json',
        'done': true,
        'children': [
          {'id': 'c', 'title': 'Child'},
        ],
      });
      expect(parsed.children.single.title, 'Child');
    });

    test('Project/FileEntry/RenderJob/RenderNode/AuditEntry', () {
      expect(Project.fromJson({}).displayName, '');
      expect(Project.fromJson({'name': 'n'}).displayName, 'n');
      expect(
        Project.fromJson({'relationship': 'student'}).relationship,
        'student',
      );
      final f = FileEntry.fromJson({'name': 'x', 'type': 'dir'});
      expect(f.isDir, isTrue);
      expect(FileEntry.fromJson({}).isDir, isFalse);
      final r = RenderJob.fromJson({
        'status': 'running',
        'progress': 1,
        'projectId': 'p1',
        'projectName': 'Short Film',
        'userId': 'u1',
      });
      expect(r.active, isTrue);
      expect(r.projectId, 'p1');
      expect(r.projectName, 'Short Film');
      expect(r.userId, 'u1');
      expect(RenderJob.fromJson({'status': 'queued'}).active, isTrue);
      expect(RenderJob.fromJson({}).active, isFalse);
      expect(r.progress, 1.0);
      expect(RenderNode.fromJson({}).name, '');
      expect(RenderNode.fromJson({}).internal, isFalse);
      expect(RenderNode.fromJson({'internal': true}).internal, isTrue);
      final node = RenderNode.fromJson({
        'formats': [
          {
            'id': 'h264',
            'label': 'H.264',
            'extension': 'mp4',
            'video': true,
            'audio': true,
            'imageSequence': false,
            'available': true,
          },
        ],
        'formatsError': 'probe failed',
        'formatsAt': 123,
      });
      expect(node.formats.single.id, 'h264');
      expect(node.formats.single.label, 'H.264');
      expect(node.formats.single.extension, 'mp4');
      expect(node.formats.single.video, isTrue);
      expect(node.formats.single.audio, isTrue);
      expect(node.formats.single.imageSequence, isFalse);
      expect(node.formats.single.available, isTrue);
      expect(node.formatsError, 'probe failed');
      expect(node.formatsAt, 123);
      final a = AuditEntry.fromJson({
        'ts': 1,
        'actorName': 'x',
        'action': 'y',
        'target': 'z',
        'detail': 'd',
      });
      expect(a.actor, 'x');
      expect(a.detail, 'd');
    });

    test('RenderJob resolves only the output revision it produced', () {
      FileEntry file(String name, String rev, [int size = 1]) =>
          FileEntry.fromJson({
            'name': name,
            'path': 'Exports/$name',
            'type': 'file',
            'size': size,
            'rev': rev,
          });
      final tracked = RenderJob.fromJson({
        'id': 'r1',
        'projectId': 'p1',
        'outputName': 'final',
        'outputPath': 'Exports/final.mp4',
        'outputId': 'rev-1',
      });
      expect(tracked.outputPath, 'Exports/final.mp4');
      expect(tracked.outputId, 'rev-1');
      final produced = file('final.mp4', 'rev-1');
      expect(tracked.outputFile([produced])?.path, produced.path);
      expect(tracked.outputFile([file('final.mp4', 'rev-2')]), isNull);
      expect(tracked.outputFile(const []), isNull);

      final older = RenderJob.fromJson({
        'id': 'old',
        'projectId': 'p1',
        'status': 'done',
        'outputName': 'final',
        'createdAt': 10,
      });
      final newer = RenderJob.fromJson({
        'id': 'new',
        'projectId': 'p1',
        'status': 'done',
        'outputName': 'final',
        'createdAt': 20,
      });
      expect(older.outputFile([produced], [older, newer]), isNull);
      expect(
        newer.outputFile([
          file('final.srt', 'r', 99),
          produced,
          file('unrelated.mp4', 'r'),
        ], [
          older,
          newer
        ])?.path,
        produced.path,
      );
      final audio = file('final.mp3', 'r');
      expect(
          newer.outputFile([file('final.txt', 'r'), audio])?.path, audio.path);
      final small = file('final.alt.mp4', 'r');
      final large = file('final.other.mp4', 'r', 20);
      expect(newer.outputFile([small, large])?.path, large.path);
      expect(newer.outputFile(const [], [newer]), isNull);
    });

    test('YouTube models parse and expose state', () {
      final emptyConn = YouTubeConnection.fromJson({});
      expect(emptyConn.configured, isFalse);
      expect(emptyConn.connected, isFalse);
      final conn = YouTubeConnection.fromJson({
        'configured': true,
        'connected': true,
        'channelId': 'c1',
        'channelTitle': 'School',
        'connectedAt': 4,
      });
      expect(conn.channelId, 'c1');
      expect(conn.channelTitle, 'School');
      expect(conn.connectedAt, 4);
      final empty = YouTubeUpload.fromJson({});
      expect(empty.privacy, 'private');
      expect(empty.active, isFalse);
      expect(empty.needsReconnect, isFalse);
      expect(empty.hasThumbnail, isFalse);
      final upload = YouTubeUpload.fromJson({
        'id': 'y1',
        'userId': 'u1',
        'projectId': 'p1',
        'renderId': 'r1',
        'sourcePath': 'Exports/final.mp4',
        'title': 'Final',
        'description': 'desc',
        'privacy': 'unlisted',
        'status': 'uploading',
        'error': 'network_error',
        'videoId': 'v1',
        'thumbnailMime': 'image/png',
        'thumbnailSize': 20,
        'progress': 0.4,
        'attempts': 2,
        'createdAt': 1,
        'updatedAt': 2,
        'finishedAt': 3,
      });
      expect(upload.active, isTrue);
      expect(upload.progress, .4);
      expect(upload.attempts, 2);
      expect(upload.finishedAt, 3);
      expect(upload.showOnWfm, isFalse);
      expect(upload.thumbnailMime, 'image/png');
      expect(upload.thumbnailSize, 20);
      expect(upload.hasThumbnail, isTrue);
      final video = Video.fromJson({
        'id': 'v1',
        'showOnWfm': true,
        'ownerUsername': 'ada',
        'ownerName': 'Ada',
        'ownerAvatar': 'a.png',
        'projectName': 'Film',
      });
      expect(video.id, 'v1');
      expect(video.showOnWfm, isTrue);
      expect(video.ownerUsername, 'ada');
      expect(video.ownerName, 'Ada');
      expect(video.ownerAvatar, 'a.png');
      expect(video.projectName, 'Film');
      for (final status in ['queued', 'processing']) {
        expect(YouTubeUpload.fromJson({'status': status}).active, isTrue);
      }
      expect(
        YouTubeUpload.fromJson({'status': 'auth_required'}).needsReconnect,
        isTrue,
      );
    });
  });

  group('Api', () {
    test('needsSetup', () async {
      final api = Api(
        client({
          'GET /api/setup': {'needsSetup': true},
        }),
      );
      expect(await api.needsSetup(), isTrue);
      final api2 = Api(
        client({
          'GET /api/setup': {'needsSetup': false},
        }),
      );
      expect(await api2.needsSetup(), isFalse);
    });

    test('youtube endpoints', () async {
      final bodies = <String>[];
      final api = Api(
        FakeClient({
          'GET /api/providers/youtube': (_) => {
                'configured': true,
                'connected': true,
                'channelTitle': 'School',
                'accounts': [
                  {
                    'id': 'a1',
                    'provider': 'youtube',
                    'externalTitle': 'School',
                    'avatarUrl': 'https://example.test/a.jpg',
                  },
                ],
              },
          'POST /api/providers/youtube/refresh': (_) => {'ok': true},
          'GET /api/youtube/uploads': (_) => [
                {'id': 'y1', 'status': 'queued'},
              ],
          'GET /api/videos': (_) => [
                {'id': 'v1', 'ownerUsername': 'ada', 'ownerName': 'Ada'},
              ],
          'POST /api/renders/r1/youtube': (req) {
            bodies.add(req.body);
            return {'id': 'y1', 'status': 'queued'};
          },
          'POST /api/projects/p1/youtube': (req) {
            bodies.add(req.body);
            return {'id': 'y2', 'status': 'queued'};
          },
          'PATCH /api/youtube/uploads/y1': (req) {
            bodies.add(req.body);
            return {'id': 'y1', 'status': 'published'};
          },
          'POST /api/providers/youtube/accounts/a1/disconnect': (_) => {
                'ok': true,
              },
        }),
      );
      api.baseUrl = 'https://wfm.test';
      expect(
        api.youTubeConnectUrl(),
        'https://wfm.test/api/providers/youtube/connect',
      );
      final connection = await api.youTubeConnection();
      expect(connection.channelTitle, 'School');
      expect(
        connection.accounts.single.avatarUrl,
        'https://example.test/a.jpg',
      );
      await api.refreshProviderAccounts('youtube');
      expect((await api.youTubeUploads()).single.id, 'y1');
      expect(
        (await api.videos(search: 'robot', limit: 40)).single.ownerName,
        'Ada',
      );
      final localThumb = YouTubeThumbnailInput.local(
        'cover.jpg',
        Uint8List.fromList(const [0xff, 0xd8, 0xff, 1]),
      );
      final upload = await api.createYouTubeUpload(
        'r1',
        title: 'Title',
        description: 'Desc',
        privacy: 'public',
        showOnWfm: true,
        accountId: 'a1',
        thumbnail: localThumb,
      );
      expect(upload.id, 'y1');
      expect(jsonDecode(bodies.first), {
        'title': 'Title',
        'description': 'Desc',
        'privacy': 'public',
        'showOnWfm': true,
        'accountId': 'a1',
        'thumbnailData': base64Encode(localThumb.bytes),
      });
      final projectThumb = YouTubeThumbnailInput.project('Art/cover.png');
      final fileUpload = await api.createYouTubeFileUpload(
        'p1',
        'Exports/final.mp4',
        title: 'File title',
        description: 'File desc',
        privacy: 'unlisted',
        thumbnail: projectThumb,
      );
      expect(fileUpload.id, 'y2');
      expect(jsonDecode(bodies.last), {
        'path': 'Exports/final.mp4',
        'title': 'File title',
        'description': 'File desc',
        'privacy': 'unlisted',
        'showOnWfm': false,
        'thumbnailPath': 'Art/cover.png',
      });
      await api.updateYouTubeUpload(
        'y1',
        title: 'Title',
        description: 'Desc',
        privacy: 'public',
        thumbnail: localThumb,
      );
      expect(jsonDecode(bodies.last), {
        'title': 'Title',
        'description': 'Desc',
        'privacy': 'public',
        'thumbnailData': base64Encode(localThumb.bytes),
      });
      await api.disconnectProviderAccount('youtube', 'a1');
    });

    test('setupOwner with and without proxies', () async {
      final bodies = <String>[];
      final c = FakeClient({
        'POST /api/setup': (req) {
          bodies.add(req.body);
          return {'csrf': 't', 'user': userJson};
        },
      });
      final api = Api(c);
      final u = await api.setupOwner(
        'ada',
        'pw',
        'Ada',
        trustedProxies: ' 10.0.0.0/8 ',
      );
      expect(u.username, 'ada');
      expect(api.csrf, 't');
      expect(jsonDecode(bodies.single)['trustedProxies'], '10.0.0.0/8');
      await api.setupOwner('ada', 'pw', 'Ada', trustedProxies: '  ');
      expect(jsonDecode(bodies.last).containsKey('trustedProxies'), isFalse);
      await api.setupOwner('a', 'b', 'c');
      expect(jsonDecode(bodies.last).containsKey('trustedProxies'), isFalse);
    });

    test('login/me/logout', () async {
      final api = Api(
        client({
          'POST /api/login': {'csrf': 'x', 'user': userJson},
          'GET /api/me': {'csrf': 'x', 'user': userJson},
          'POST /api/logout': {'ok': true},
        }),
      );
      await api.login('ada', 'pw');
      expect(api.user?.username, 'ada');
      expect(api.csrf, 'x');
      expect(await api.me(), isNotNull);
      await api.logout();
      expect(api.user, isNull);
      expect(api.csrf, '');
      expect(api.caps.manage, isFalse);
    });

    test('me returns null on 401 and logout swallows errors', () async {
      final api = Api(client({'GET /api/me': 401, 'POST /api/logout': 500}));
      expect(await api.me(), isNull);
      await api.logout();
      expect(api.user, isNull);
    });

    test('_go error paths', () async {
      final api = Api(
        client({
          'GET /api/version': {'version': '2.0', 'videosEnabled': false},
          'POST /api/login': 403,
        }),
      );
      expect(await api.serverVersion(), '2.0');
      expect(api.videosEnabled.value, isFalse);
      expect(api.pages.value.videos, isFalse);
      expect(() => api.login('a', 'b'), throwsA(isA<ApiException>()));
      final c2 = FakeClient({
        'GET /api/version': (_) => http.Response('garbage{', 200),
      });
      final api2 = Api(c2);
      expect(() => api2.serverVersion(), throwsA(isA<ApiException>()));
      final c3 = FakeClient({
        'GET /api/version': (_) => http.Response('', 400),
      });
      final api3 = Api(c3);
      try {
        await api3.serverVersion();
        fail('expected');
      } on ApiException catch (e) {
        expect(e.message, 'error 400');
      }
    });

    test('server version applies platform defaults and legacy allowance', () {
      final defaults = ServerVersionInfo.fromJson({
        'version': '2.0',
        'allowOutdatedWebClients': false,
        'allowOutdatedDesktopClients': false,
        'allowOutdatedMobileClients': true,
      });
      expect(defaults.allowOutdatedWebClients, isFalse);
      expect(defaults.allowOutdatedDesktopClients, isFalse);
      expect(defaults.allowOutdatedMobileClients, isTrue);
      expect(defaults.videosEnabled, isTrue);
      expect(defaults.pages.home, isTrue);
      expect(defaults.pages.downloads, isTrue);
      final disabled = ServerVersionInfo.fromJson({
        'version': '2.0',
        'videosEnabled': false,
      });
      expect(disabled.videosEnabled, isFalse);
      expect(disabled.pages.videos, isTrue);
      final pagesOff = ServerVersionInfo.fromJson({
        'version': '2.0',
        'pages': {
          'home': false,
          'shared': false,
          'announcements': false,
          'manage': false,
          'videos': false,
          'review': false,
          'logs': false,
          'downloads': false,
        },
      });
      expect(pagesOff.pages.home, isFalse);
      expect(pagesOff.pages.shared, isFalse);
      expect(pagesOff.pages.announcements, isFalse);
      expect(pagesOff.pages.manage, isFalse);
      expect(pagesOff.pages.videos, isFalse);
      expect(pagesOff.pages.review, isFalse);
      expect(pagesOff.pages.logs, isFalse);
      expect(pagesOff.pages.downloads, isFalse);
      var flags = const PageFlags();
      for (final key in [
        'home',
        'shared',
        'announcements',
        'manage',
        'videos',
        'review',
        'logs',
        'downloads',
      ]) {
        flags = flags.set(key, false);
      }
      expect(flags.home, isFalse);
      expect(flags.set('other', true).home, isFalse);
      final info = ServerVersionInfo.fromJson({
        'version': '2.0',
        'allowOutdatedClients': true,
      });
      expect(info.version, '2.0');
      expect(info.allowOutdatedWebClients, isTrue);
      expect(info.allowOutdatedDesktopClients, isTrue);
      expect(info.allowOutdatedMobileClients, isTrue);
      final split = ServerVersionInfo.fromJson({
        'version': '2.0',
        'allowOutdatedClients': true,
        'allowOutdatedDesktopClients': false,
      });
      expect(split.allowOutdatedWebClients, isTrue);
      expect(split.allowOutdatedDesktopClients, isFalse);
      expect(split.allowOutdatedMobileClients, isTrue);
    });

    test('roles/serverSettings/saveSettings', () async {
      final api = Api(
        client({
          'GET /api/roles': {
            'creatable': ['student'],
            'canManage': true,
            'canAudit': false,
          },
          'GET /api/settings': {
            'trustedProxies': '10.0.0.0/8',
            'backupCount': 6,
            'allowOutdatedWebClients': false,
            'allowOutdatedDesktopClients': false,
            'allowOutdatedMobileClients': true,
          },
          'PUT /api/settings': {'ok': true},
          'GET /api/projects/p1/proxy-status': {
            'policy': 'user',
            'generating': <String>[],
          },
        }),
      );
      final caps = await api.roles();
      expect(caps.manage, isTrue);
      expect(api.caps.creatable, ['student']);
      final settings = await api.serverSettings();
      expect(settings.trustedProxies, '10.0.0.0/8');
      expect(settings.backupCount, 6);
      expect(settings.enforceHttps, isFalse);
      expect(settings.enforceHttpsLocked, isFalse);
      expect(settings.allowOutdatedWebClients, isFalse);
      expect(settings.allowOutdatedDesktopClients, isFalse);
      expect(settings.allowOutdatedMobileClients, isTrue);
      expect(settings.videosEnabled, isTrue);
      expect(settings.pages.home, isTrue);
      expect(
        ServerSettings.fromJson({'videosEnabled': false}).videosEnabled,
        isFalse,
      );
      expect(
        ServerSettings.fromJson({
          'pages': {'home': false, 'logs': false},
        }).pages.logs,
        isFalse,
      );
      await api.saveSettings('192.168.0.1');
      expect(jsonDecode(lastRequest!.body)['trustedProxies'], '192.168.0.1');
      expect(lastRequest!.headers['x-csrf-token'], isNull);
      api.csrf = 'k';
      await api.saveSettings('');
      expect(lastRequest!.headers['x-csrf-token'], 'k');
      await api.saveBackupCount(10);
      expect(jsonDecode(lastRequest!.body), {
        'trustedProxies': '10.0.0.0/8',
        'backupCount': 10,
      });
      expect(lastRequest!.headers['x-csrf-token'], 'k');
      await api.saveEnforceHttps(true);
      expect(jsonDecode(lastRequest!.body), {
        'trustedProxies': '10.0.0.0/8',
        'enforceHttps': true,
      });
      api.videosEnabled.value = true;
      await api.saveVideosEnabled(false);
      expect(jsonDecode(lastRequest!.body), {
        'trustedProxies': '10.0.0.0/8',
        'videosEnabled': false,
      });
      expect(api.videosEnabled.value, isFalse);
      expect(api.pages.value.videos, isFalse);
      await api.savePageEnabled('home', false);
      expect(jsonDecode(lastRequest!.body), {
        'trustedProxies': '10.0.0.0/8',
        'pages': {'home': false},
      });
      expect(api.pages.value.home, isFalse);
      expect(api.videosEnabled.value, isFalse);
      await api.savePageEnabled('videos', true);
      expect(jsonDecode(lastRequest!.body)['pages'], {'videos': true});
      expect(api.videosEnabled.value, isTrue);
      expect(api.pages.value.videos, isTrue);
      await api.saveAllowOutdatedClients(web: true);
      expect(jsonDecode(lastRequest!.body), {
        'trustedProxies': '10.0.0.0/8',
        'allowOutdatedWebClients': true,
      });
      expect(settings.proxyJobs, 2);
      expect(settings.proxyPolicy, 'user');
      await api.saveProxyJobs(6);
      expect(jsonDecode(lastRequest!.body), {
        'trustedProxies': '10.0.0.0/8',
        'proxyJobs': 6,
      });
      await api.saveProxyPolicy('raw');
      expect(jsonDecode(lastRequest!.body), {
        'trustedProxies': '10.0.0.0/8',
        'proxyPolicy': 'raw',
      });
      final status = await api.proxyStatus('p1');
      expect(status.policy, 'user');
      expect(status.generating, isEmpty);
      await api.saveAllowOutdatedClients(desktop: true);
      expect(jsonDecode(lastRequest!.body), {
        'trustedProxies': '10.0.0.0/8',
        'allowOutdatedDesktopClients': true,
      });
      await api.saveAllowOutdatedClients(mobile: false);
      expect(jsonDecode(lastRequest!.body), {
        'trustedProxies': '10.0.0.0/8',
        'allowOutdatedMobileClients': false,
      });
    });

    test('projects/files/upload/mkdir/move/delete', () async {
      final api = Api(
        client({
          'GET /api/projects': [
            {'id': 'p1', 'name': 'n', 'displayName': 'N', 'createdAt': 1},
          ],
          'POST /api/projects': {'id': 'p2', 'name': 'n2', 'displayName': 'n2'},
          'GET /api/projects/p1': {
            'id': 'p1',
            'name': 'n',
            'displayName': 'N',
            'createdAt': 1,
          },
          'GET /api/folders': [
            {'id': 'f1', 'name': 'Class A', 'parentId': ''},
          ],
          'POST /api/folders': {'id': 'f2', 'name': 'f2', 'parentId': 'f1'},
          'PATCH *': {'ok': true},
          'DELETE *': {'ok': true},
          'GET /api/projects/p1/files': [
            {'name': 'a.txt', 'path': 'a.txt', 'type': 'file'},
          ],
          'GET /api/accounts/u2/projects': [
            {'id': 'sp', 'name': 's', 'ownerId': 'u2', 'access': 'view'},
          ],
          'POST *': {'ok': true},
          'PUT *': {'ok': true},
        }),
      );
      final ps = await api.projects();
      expect(ps.single.id, 'p1');
      final p1 = await api.project('p1');
      expect(p1.displayName, 'N');
      final managed = await api.accountProjects('u2');
      expect(managed.single.id, 'sp');
      final p2 = await api.createProject('n2');
      expect(p2.id, 'p2');
      await api.updateProject('p1', displayName: 'New', folderId: 'f1');
      final patchBody = jsonDecode(lastRequest!.body);
      expect(patchBody['displayName'], 'New');
      expect(patchBody['folderId'], 'f1');
      final fs2 = await api.folders();
      expect(fs2.single.id, 'f1');
      expect(fs2.single.parentId, '');
      final f2 = await api.createFolder('f2', parentId: 'f1');
      expect(f2.id, 'f2');
      expect(f2.parentId, 'f1');
      expect(jsonDecode(lastRequest!.body)['parentId'], 'f1');
      await api.renameFolder('f1', 'Renamed');
      expect(jsonDecode(lastRequest!.body)['name'], 'Renamed');
      await api.moveFolder('f2', '');
      expect(jsonDecode(lastRequest!.body)['parentId'], '');
      await api.reorderFolders(['f2', 'f1']);
      expect(lastRequest!.url.path, '/api/folders/order');
      expect(jsonDecode(lastRequest!.body)['ids'], ['f2', 'f1']);
      await api.deleteFolder('f1');
      await api.deleteProject('p1');
      final fs = await api.files('p1', 'Raw');
      expect(fs.single.name, 'a.txt');
      expect(lastRequest!.url.queryParameters['path'], 'Raw');
      await api.upload('p1', 'Raw/x.mp4', Uint8List.fromList([1, 2]));
      expect(lastRequest!.url.path, '/api/projects/p1/files');
      expect(lastRequest!.bodyBytes, [1, 2]);
      expect(lastRequest!.headers['x-csrf-token'], isNull);
      api.csrf = 'tok';
      await api.upload('p1', 'Raw/y.mp4', Uint8List.fromList([3]));
      expect(lastRequest!.headers['x-csrf-token'], 'tok');
      await api.mkdir('p1', 'Raw/New');
      await api.move('p1', 'a', 'b');
      expect(jsonDecode(lastRequest!.body)['from'], 'a');
      await api.deleteFile('p1', 'a.txt');
      expect(lastRequest!.url.queryParameters['path'], 'a.txt');
    });

    test('manifest/backups/createBackup', () async {
      var calls = 0;
      final api = Api(
        FakeClient({
          'GET /api/projects/p1/manifest': (_) => [
                {
                  'name': 'project.fcproj',
                  'path': 'project.fcproj',
                  'type': 'file',
                },
              ],
          'GET /api/projects/p1/backups': (_) => calls++ == 0
              ? {
                  'backups': ['a.fcproj'],
                  'limit': 3,
                }
              : {'backups': []},
          'POST /api/projects/p1/backups': (_) => {'ok': true},
        }),
      );
      expect((await api.manifest('p1')).single.path, 'project.fcproj');
      final b = await api.backups('p1');
      expect(b.names, ['a.fcproj']);
      expect(b.limit, 3);
      expect((await api.backups('p1')).limit, 5);
      await api.createBackup('p1', 'filmcraft', 'project.fcproj');
      expect(jsonDecode(lastRequest!.body), {
        'app': 'filmcraft',
        'path': 'project.fcproj',
        'replaceOldest': false,
      });
      await api.createBackup(
        'p1',
        'deckcraft',
        'Boards/b.deckcraft',
        replaceOldest: true,
      );
      expect(jsonDecode(lastRequest!.body)['replaceOldest'], true);

      final limited = Api(
        FakeClient({
          'POST /api/projects/p1/backups': (_) =>
              http.Response('{"error":"backup limit reached","limit":3}', 409),
        }),
      );
      try {
        await limited.createBackup('p1', 'filmcraft', 'project.fcproj');
        fail('expected');
      } on ApiException catch (e) {
        expect(e.status, 409);
        expect(e.message, 'backup limit reached');
      }
    });

    test('chunked upload flow', () async {
      final chunks = <List<int>>[];
      String? startPath;
      final api = Api(
        FakeClient({
          'POST /api/projects/p1/files/upload': (req) {
            startPath = jsonDecode(req.body)['path'];
            return {'id': 'u1'};
          },
          'PUT /api/uploads/u1/chunk': (req) {
            chunks.add(req.bodyBytes);
            return {'received': 0};
          },
          'GET /api/uploads/u1': (req) => {'received': 4},
          'POST /api/uploads/u1/complete': (req) => {'ok': true},
        }),
      );
      api.chunkSize = 4;
      await api.upload('p1', 'a.bin', Uint8List.fromList([1, 2, 3, 4, 5, 6]));
      expect(startPath, 'a.bin');
      expect(chunks, [
        [1, 2, 3, 4],
        [5, 6],
      ]);
      expect(await api.uploadReceived('u1'), 4);
      final prog = <List<int>>[];
      await api.uploadChunked(
        'p1',
        'b.bin',
        6,
        (a, b) async => Uint8List(b - a),
        (s, t) => prog.add([s, t]),
      );
      expect(prog.last, [6, 6]);

      final streamed = <List<int>>[];
      final apiS = Api(
        FakeClient({
          'POST /api/projects/p1/files/upload': (_) => {'id': 'u1'},
          'PUT /api/uploads/u1/chunk': (req) {
            streamed.add(req.bodyBytes);
            return {'ok': true};
          },
          'POST /api/uploads/u1/complete': (_) => {'ok': true},
          'PUT /api/projects/p1/files': (req) {
            streamed.add(req.bodyBytes);
            return {'ok': true};
          },
        }),
      );
      apiS.chunkSize = 4;
      final live = <int>[];
      await apiS.uploadChunkedStream('p1', 'c.bin', 6, (a, b) async* {
        final mid = a + 1 < b ? a + 1 : b;
        yield Uint8List.fromList([for (var i = a; i < mid; i++) i + 1]);
        if (mid < b) {
          yield Uint8List.fromList([for (var i = mid; i < b; i++) i + 1]);
        }
      }, (s, _) => live.add(s));
      expect(streamed, [
        [1, 2, 3, 4],
        [5, 6],
      ]);
      expect(live.first, lessThan(6));
      expect(live.last, 6);
      await apiS.uploadStream(
        'p1',
        'd.bin',
        Stream.value(Uint8List.fromList([7, 8])),
        2,
      );
      expect(streamed.last, [7, 8]);
    });

    test('stream upload cleans up a closed request', () async {
      await expectLater(
        Api(
          _ClosedUpload(),
        ).uploadStream('p1', 'e.bin', Stream.value(Uint8List.fromList([1])), 1),
        throwsA(isA<StateError>()),
      );
    });

    test('chunked upload 413 stepdown and aborts', () async {
      final sizes = <int>[];
      var aborts = 0;
      final api = Api(
        FakeClient({
          'POST *': (req) => {'id': 'u1'},
          'PUT *': (req) {
            sizes.add(req.bodyBytes.length);
            return req.bodyBytes.length > 1048576
                ? http.Response('{"error":"too large"}', 413)
                : {'ok': true};
          },
          'DELETE *': (req) {
            aborts++;
            return {'ok': true};
          },
        }),
      );
      api.chunkSize = 2 * 1048576;
      await api.uploadChunked(
        'p1',
        'a',
        3 * 1048576,
        (a, b) async => Uint8List(b - a),
      );
      expect(sizes, [2 * 1048576, 1048576, 1048576, 1048576]);
      expect(aborts, 0);
      final api2 = Api(
        FakeClient({
          'POST *': (req) => {'id': 'u2'},
          'PUT *': (_) => http.Response('{"error":"too large"}', 413),
          'DELETE *': (req) {
            aborts++;
            return {'ok': true};
          },
        }),
      );
      api2.chunkSize = 4;
      await expectLater(
        api2.upload('p1', 'b', Uint8List.fromList([1, 2, 3, 4, 5])),
        throwsA(isA<ApiException>()),
      );
      expect(aborts, 1);
      final api3 = Api(
        FakeClient({
          'POST *': (req) => {'id': 'u3'},
          'PUT *': (_) => http.Response('{"error":"boom"}', 500),
          'DELETE *': (req) {
            aborts++;
            return {'ok': true};
          },
        }),
      );
      api3.chunkSize = 2;
      await expectLater(
        api3.upload('p1', 'c', Uint8List.fromList([1, 2, 3])),
        throwsA(isA<ApiException>()),
      );
      expect(aborts, 2);
    });

    test('instant upload posts the digest and reports hits', () async {
      final api = Api(
        client({
          'POST /api/projects/p1/files/instant': {'stored': true},
        }),
      );
      expect(await api.instantUpload('p1', 'Raw/a.mp4', 'abc', 12), isTrue);
      expect(jsonDecode(lastRequest!.body), {
        'path': 'Raw/a.mp4',
        'sha256': 'abc',
        'size': 12,
        'clientId': '',
        'base': '',
      });
      final miss = Api(
        client({
          'POST /api/projects/p1/files/instant': {'stored': false},
        }),
      );
      expect(await miss.instantUpload('p1', 'Raw/a.mp4', 'abc', 12), isFalse);
    });

    test('urls', () {
      final api = Api(client({}));
      expect(api.projectUrl('p1'), '/filmcraft/wfm.html?project=p1');
      expect(
        api.projectUrl('p1', theme: 'dark'),
        '/filmcraft/wfm.html?project=p1&theme=dark',
      );
      expect(api.scriptUrl('p1'), '/scriptcraft/wfm.html?project=p1');
      expect(
        api.scriptUrl('p1', theme: 'dark'),
        '/scriptcraft/wfm.html?project=p1&theme=dark',
      );
      expect(api.deckUrl('p1'), '/deckcraft/wfm.html?project=p1');
      expect(
        api.deckUrl('p1', theme: 'dark'),
        '/deckcraft/wfm.html?project=p1&theme=dark',
      );
      expect(
        api.downloadUrl('p1', 'a b.mp4'),
        '/api/projects/p1/download?path=a%20b.mp4',
      );
      expect(
        api.downloadUrl('p1', 'a.mp4', dl: true),
        '/api/projects/p1/download?path=a.mp4&dl=true',
      );
    });

    test('imageHeaders carries the bearer token when signed in', () {
      final api = Api(client({}));
      expect(api.imageHeaders, isEmpty);
      api.sessionToken = 'tk';
      expect(api.imageHeaders, {'authorization': 'Bearer tk'});
    });

    test('downloadInto signs out on 401 and reports other errors', () async {
      var signedOut = false;
      String? token;
      final api = Api(
        client({
          'GET /api/projects/p1/download': http.Response(
            '{"error":"gone"}',
            401,
          ),
        }),
      )
        ..user = User.fromJson(userJson)
        ..csrf = 'c'
        ..sessionToken = 's'
        ..sessionChanged = ((t) {
          token = t;
        })
        ..onSignedOut = (() {
          signedOut = true;
        });
      await expectLater(
        api.downloadInto('p1', 'a', _DevNull()),
        throwsA(predicate((e) => e is ApiException && e.status == 401)),
      );
      expect(api.user, isNull);
      expect(api.csrf, isEmpty);
      expect(api.sessionToken, isEmpty);
      expect(token, '');
      expect(signedOut, isTrue);

      final api2 = Api(
        client({
          'GET /api/projects/p1/download': http.Response(
            '{"error":"down"}',
            500,
          ),
        }),
      );
      await expectLater(
        api2.downloadInto('p1', 'a', _DevNull()),
        throwsA(predicate((e) => e is ApiException && e.status == 500)),
      );
    });

    test('desktop baseUrl, bearer token and handoff', () async {
      final api = Api(
        client({
          'POST /api/login': {'user': userJson, 'csrf': 'c', 'token': 'sess'},
          'GET /api/me': {'user': userJson, 'csrf': 'c'},
          'POST /api/logout': {'ok': true},
          'POST /api/handoff': {'t': 'h9'},
        }),
      );
      api.baseUrl = 'https://s.example';
      await api.login('ada', 'pw');
      expect(api.sessionToken, 'sess');
      await api.me();
      expect(lastRequest!.headers['authorization'], 'Bearer sess');
      expect(
        api.projectUrl('p1'),
        'https://s.example/filmcraft/wfm.html?project=p1',
      );
      expect(
        api.scriptUrl('p1'),
        'https://s.example/scriptcraft/wfm.html?project=p1',
      );
      expect(
        api.deckUrl('p1'),
        'https://s.example/deckcraft/wfm.html?project=p1',
      );
      expect(
        api.renderUrl('p1', 'r9'),
        'https://s.example/filmcraft/wfm.html?project=p1&render=r9',
      );
      final u = await api.handoffUrl('/filmcraft/wfm.html?project=p1');
      expect(
        u,
        'https://s.example/api/handoff?t=h9&to=%2Ffilmcraft%2Fwfm.html%3Fproject%3Dp1',
      );
      expect(
        jsonDecode(lastRequest!.body)['to'],
        '/filmcraft/wfm.html?project=p1',
      );
      await api.logout();
      expect(api.sessionToken, '');
    });

    test('renders', () async {
      final api = Api(
        client({
          'GET /api/projects/p1/renders': [
            {'id': 'r1', 'status': 'done'},
          ],
          'GET /api/renders': [
            {'id': 'r9', 'status': 'running', 'projectId': 'p1'},
          ],
          'POST /api/projects/p1/renders': {'id': 'r2', 'status': 'queued'},
          'POST /api/renders/r2/cancel': {'ok': true},
          'GET /api/projects/p1/render-info': {
            'sequences': [
              {'id': 21, 'name': 'Main Edit'},
            ],
            'activeSequence': 21,
            'serverRender': false,
            'serverFormats': [
              {
                'id': 'prores',
                'label': 'Apple ProRes',
                'extension': 'mov',
                'video': true,
                'audio': true,
                'imageSequence': false,
                'available': false,
              },
            ],
            'project': true,
          },
        }),
      );
      expect((await api.renders('p1')).single.id, 'r1');
      expect((await api.myRenders()).single.id, 'r9');
      expect(lastRequest!.url.query, 'offset=0&limit=100');
      final r = await api.createRender('p1', {'mode': 'server'});
      expect(r.status, 'queued');
      expect(r.mode, 'server');
      await api.cancelRender('r2');
      expect(lastRequest!.url.path, '/api/renders/r2/cancel');
      final info = await api.renderInfo('p1');
      expect(info.sequences.single.name, 'Main Edit');
      expect(info.activeSequence, 21);
      expect(info.serverRender, isFalse);
      expect(info.serverFormats.single.id, 'prores');
      expect(info.serverFormats.single.available, isFalse);
      expect(info.project, isTrue);
      expect(
        api.renderUrl('p1', 'r9'),
        '/filmcraft/wfm.html?project=p1&render=r9',
      );
      expect(
        api.renderUrl('p1', 'r9', theme: 'oled'),
        '/filmcraft/wfm.html?project=p1&render=r9&theme=oled',
      );
    });

    test('accounts/audit/nodes', () async {
      final api = Api(
        client({
          'GET /api/accounts': [userJson],
          'POST /api/accounts': userJson,
          'PATCH /api/accounts/u1': userJson,
          'POST /api/accounts/u1/password': {'ok': true},
          'POST /api/accounts/u1/status': {'ok': true},
          'POST /api/me/password': {'ok': true},
          'GET /api/audit': [
            {'ts': 1, 'action': 'login'},
          ],
          'GET /api/nodes': [
            {'id': 'n1', 'name': 'box'},
          ],
          'POST /api/nodes': {'id': 'n2', 'name': 'box2', 'token': 'sekrit'},
          'PATCH *': {'ok': true},
          'DELETE *': {'ok': true},
        }),
      );
      expect((await api.accounts()).single.username, 'ada');
      expect((await api.createAccount({'username': 'x'})).username, 'ada');
      expect((await api.updateAccount('u1', {'name': 'Ada'})).id, 'u1');
      expect(jsonDecode(lastRequest!.body)['name'], 'Ada');
      await api.resetPassword('u1', 'pw');
      expect(jsonDecode(lastRequest!.body)['password'], 'pw');
      await api.setDisabled('u1', true);
      expect(jsonDecode(lastRequest!.body)['disabled'], isTrue);
      await api.changePassword('a', 'b');
      expect(jsonDecode(lastRequest!.body)['next'], 'b');
      final audit = await api.audit(scope: 'project', limit: 50);
      expect(lastRequest!.url.queryParameters['scope'], 'project');
      expect(lastRequest!.url.queryParameters['limit'], '50');
      expect(audit.single.action, 'login');
      expect((await api.nodes()).single.name, 'box');
      final n = await api.createNode('box2');
      expect(n['token'], 'sekrit');
      await api.setNodeDisabled('n1', true);
      expect(jsonDecode(lastRequest!.body)['disabled'], isTrue);
      await api.deleteAccount('u1', 'secret');
      expect(lastRequest!.method, 'DELETE');
      expect(jsonDecode(lastRequest!.body)['password'], 'secret');
      await api.deleteNode('n1');
      expect(lastRequest!.method, 'DELETE');
    });

    test('classes endpoints and model', () async {
      final api = Api(
        client({
          'GET /api/classes': [
            {
              'id': 'c1',
              'name': 'Period 1',
              'ownerId': 'u1',
              'unmanaged': false,
              'members': 2,
              'teachers': 1,
              'createdAt': 9,
            },
          ],
          'POST /api/classes': {
            'id': 'c2',
            'name': 'unmanaged',
            'ownerId': 'u1',
            'unmanaged': true,
            'members': 0,
            'createdAt': 1,
          },
          'PATCH /api/classes/c1': {'ok': true},
          'DELETE /api/classes/c1': {'ok': true},
          'GET /api/classes/c1/teachers': [
            {'id': 't2', 'username': 'co', 'role': 'teacher'},
          ],
          'POST /api/classes/c1/teachers': {
            'id': 't3',
            'username': 'newco',
            'role': 'teacher',
          },
          'DELETE /api/classes/c1/teachers/t2': {'ok': true},
        }),
      );
      final cs = await api.classes();
      expect(cs.single.name, 'Period 1');
      expect(cs.single.members, 2);
      expect(cs.single.unmanaged, isFalse);
      expect(cs.single.ownerId, 'u1');
      expect(cs.single.teachers, 1);
      expect(cs.single.createdAt, 9);
      expect((await api.classCreate('Period 2')).unmanaged, isTrue);
      expect(jsonDecode(lastRequest!.body)['name'], 'Period 2');
      await api.classRename('c1', 'P1b');
      expect(jsonDecode(lastRequest!.body)['name'], 'P1b');
      await api.classDelete('c1');
      expect(lastRequest!.method, 'DELETE');
      expect(User.fromJson({'id': 's1', 'classId': 'c9'}).classId, 'c9');

      final ts = await api.classTeachers('c1');
      expect(ts.single.username, 'co');
      expect((await api.classTeacherAdd('c1', 'newco')).id, 't3');
      expect(jsonDecode(lastRequest!.body)['username'], 'newco');
      await api.classTeacherRemove('c1', 't2');
      expect(lastRequest!.method, 'DELETE');
    });
  });
  group('invites', () {
    test('Invite model and endpoints', () async {
      final api = Api(
        client({
          'GET /api/invites': [
            {
              'id': 'i1',
              'role': 'student',
              'presetUsername': 'ann',
              'presetName': 'Ann',
              'usedBy': '',
              'usedAt': 0,
              'expiresAt': 9999999999,
              'revoked': false,
              'createdAt': 1,
            },
            {
              'id': 'i2',
              'role': 'mod',
              'usedBy': 'u9',
              'usedAt': 5,
              'expiresAt': 9999999999,
              'createdAt': 1,
            },
            {'id': 'i3', 'role': 'student', 'expiresAt': 1, 'createdAt': 1},
            {
              'id': 'i4',
              'role': 'student',
              'expiresAt': 9999999999,
              'revoked': true,
              'createdAt': 1,
            },
          ],
          'POST /api/invites': {'code': 'c9', 'invite': {}},
          'DELETE /api/invites/i1': {'ok': true},
          'GET /api/invites/c9': {'username': 'ann', 'name': 'Ann'},
          'POST /api/invites/c9/redeem': {
            'user': userJson,
            'csrf': 'tok',
            'token': 't',
          },
        }),
      );
      final inv = await api.invites();
      expect(inv.length, 4);
      expect(inv[0].presetUsername, 'ann');
      expect(inv[0].pending(100), isTrue);
      expect(inv[0].expired(100), isFalse);
      expect(inv[2].expired(10), isTrue);
      expect(inv[2].pending(10), isFalse);
      expect(inv[3].pending(100), isFalse);
      expect(await api.inviteCreate('student', username: 'u', name: 'n'), 'c9');
      expect(jsonDecode(utf8.decode(lastRequest!.bodyBytes))['username'], 'u');
      await api.inviteRevoke('i1');
      expect(await api.inviteGet('c9'), {'username': 'ann', 'name': 'Ann'});
      await api.inviteRedeem('c9', 'ann', 'Ann', 'password1');
      expect(api.user!.username, 'ada');
    });
  });
  group('shares', () {
    test('Share model and endpoints', () async {
      final api = Api(
        client({
          'GET /api/projects/p1/shares': [
            {
              'id': 's1',
              'projectId': 'p1',
              'projectName': 'Short Film',
              'inviterUsername': 'ada',
              'inviteeId': 'u2',
              'inviteeUsername': 'bob',
              'inviteeName': 'Bob',
              'level': 'view',
              'status': 'pending',
              'createdAt': 5,
            },
          ],
          'GET /api/shares': [
            {
              'id': 's2',
              'projectId': 'p2',
              'level': 'edit',
              'status': 'accepted',
            },
          ],
          'POST /api/projects/p1/shares': {'ok': true},
          'PATCH /api/projects/p1/shares/s1': {'ok': true},
          'DELETE /api/projects/p1/shares/s1': {'ok': true},
          'POST /api/shares/s2/accept': {'ok': true},
          'POST /api/shares/s3/decline': {'ok': true},
        }),
      );
      final sh = (await api.projectShares('p1')).first;
      expect(sh.projectName, 'Short Film');
      expect(sh.inviteeUsername, 'bob');
      expect(sh.level, 'view');
      expect(sh.status, 'pending');
      expect((await api.shares()).first.projectId, 'p2');
      await api.shareProject('p1', 'bob', 'edit');
      expect(jsonDecode(utf8.decode(lastRequest!.bodyBytes))['level'], 'edit');
      await api.shareLevel('p1', 's1', 'edit');
      await api.shareRevoke('p1', 's1');
      await api.shareRespond('s2', true);
      await api.shareRespond('s3', false);
      expect(lastRequest!.url.path, '/api/shares/s3/decline');
    });

    test('progress template and checklist endpoints', () async {
      final item = {
        'id': 'a',
        'title': 'Plan',
        'done': false,
        'children': [
          {'id': 'b', 'title': 'Script', 'done': true, 'children': []},
        ],
      };
      final bodies = <String>[];
      final c = FakeClient({
        'GET /api/me/progress-template': (_) => {
              'items': [item],
            },
        'PUT /api/me/progress-template': (req) {
          bodies.add(req.body);
          return {'items': jsonDecode(req.body)['items']};
        },
        'GET /api/projects/p1/progress': (_) => {
              'items': [item],
            },
        'PUT /api/projects/p1/progress': (req) {
          bodies.add(req.body);
          return {'items': jsonDecode(req.body)['items']};
        },
        'PATCH /api/projects/p1/progress/a': (req) {
          bodies.add(req.body);
          return {
            'items': [item],
          };
        },
      });
      final api = Api(c);
      expect((await api.progressTemplate()).single.title, 'Plan');
      final items = [ProgressItem(id: 'a', title: 'Plan')];
      expect((await api.saveProgressTemplate(items)).single.id, 'a');
      expect(jsonDecode(bodies.last)['items'][0]['title'], 'Plan');
      expect(
        (await api.projectProgress('p1')).single.children.single.done,
        isTrue,
      );
      expect((await api.saveProjectProgress('p1', items)).single.id, 'a');
      expect((await api.setProgressDone('p1', 'a', true)).single.id, 'a');
      expect(jsonDecode(bodies.last)['done'], isTrue);

      final empty = Api(
        FakeClient({
          'PUT /api/me/progress-template': (_) => {},
          'PUT /api/projects/p1/progress': (_) => {},
          'PATCH /api/projects/p1/progress/a': (_) => {},
        }),
      );
      expect(await empty.saveProgressTemplate(items), isEmpty);
      expect(await empty.saveProjectProgress('p1', items), isEmpty);
      expect(await empty.setProgressDone('p1', 'a', true), isEmpty);
    });

    test('duplicate and template endpoints', () async {
      final api = Api(
        client({
          'POST /api/projects/p1/duplicate': {
            'id': 'p9',
            'name': 'x copy',
            'displayName': 'X (copy)',
            'template': true,
          },
          'PATCH /api/projects/p1': {'ok': true},
          'GET /api/shares': [
            {
              'id': 's1',
              'projectId': 'p1',
              'level': 'edit',
              'status': 'accepted',
              'template': true,
            },
          ],
        }),
      );
      final p = await api.duplicateProject('p1');
      expect(lastRequest!.url.path, '/api/projects/p1/duplicate');
      expect(p.id, 'p9');
      expect(p.template, isTrue);
      await api.updateProject('p1', template: true);
      expect(jsonDecode(utf8.decode(lastRequest!.bodyBytes))['template'], true);
      expect((await api.shares()).first.template, isTrue);
      expect(p.copyWith(displayName: 'N').displayName, 'N');
      expect(p.copyWith(displayName: 'N').template, isTrue);
      expect(p.copyWith(template: false).template, isFalse);
    });

    test('Assignment models and endpoints', () async {
      final api = Api(
        client({
          'POST /api/projects/p1/assign': {
            'assignment': {'id': 'a1', 'projectId': 'p1', 'teacherId': 'u1'},
            'copies': [
              {
                'projectId': 'c1',
                'assignmentId': 'a1',
                'studentId': 'u2',
                'submissions': 0,
              },
            ],
          },
          'GET /api/projects/p1/assignment': {
            'assignment': {
              'id': 'a1',
              'projectId': 'p1',
              'teacherId': 'u1',
              'allowWithdraw': true,
              'maxSubmissions': 2,
              'dueAt': 9,
              'hidden': true,
              'locked': true,
              'createdAt': 1,
            },
            'copy': {
              'projectId': 'c1',
              'assignmentId': 'a1',
              'studentId': 'u2',
              'submissions': 1,
            },
            'submissions': [
              {
                'projectId': 'c1',
                'projectName': 'P - K',
                'studentId': 'u2',
                'studentUsername': 'kid',
                'studentName': 'Kid',
                'status': 'submitted',
                'submittedAt': 2,
                'submissions': 1,
                'late': true,
              },
            ],
          },
          'PATCH /api/assignments/a1': {'id': 'a1', 'locked': false},
          'DELETE /api/assignments/a1': {'ok': true},
          'GET /api/assignments': [
            {
              'id': 'a1',
              'copy': {'projectId': 'c1', 'submissions': 3},
              'projectName': 'P - K',
              'teacherName': 'Ms T',
              'status': 'draft',
            },
          ],
        }),
      );
      final res = await api.assignProject('p1', {
        'students': ['u2'],
        'allowWithdraw': true,
        'maxSubmissions': 2,
        'dueAt': 9,
        'hidden': true,
        'locked': true,
      });
      expect(lastRequest!.url.path, '/api/projects/p1/assign');
      expect(res['copies'], hasLength(1));
      final info = await api.projectAssignment('p1');
      expect(info!.assignment.hidden, isTrue);
      expect(info.assignment.maxSubmissions, 2);
      expect(info.copy!.submissions, 1);
      expect(info.submissions.single.late, isTrue);
      expect(info.submissions.single.studentUsername, 'kid');
      expect((await api.updateAssignment('a1', {'locked': false})).id, 'a1');
      await api.deleteAssignment('a1');
      final mine = await api.myAssignments();
      expect(mine.single.projectName, 'P - K');
      expect(mine.single.copy.submissions, 3);
      expect(mine.single.status, 'draft');
      expect(mine.single.teacherName, 'Ms T');
    });

    test('AutoShare model and endpoints', () async {
      final api = Api(
        client({
          'GET /api/auto-shares': [
            {
              'id': 'a1',
              'inviteeId': 'u2',
              'inviteeUsername': 'bob',
              'inviteeName': 'Bob',
              'level': 'edit',
              'createdAt': 7,
            },
            {'id': 'a2', 'inviteeId': 'u3'},
          ],
          'POST /api/auto-shares': {'ok': true},
          'DELETE /api/auto-shares/a1': {'ok': true},
        }),
      );
      final list = await api.autoShares();
      expect(list.first.inviteeUsername, 'bob');
      expect(list.first.level, 'edit');
      expect(list.last.level, 'view');
      expect(list.last.inviteeName, '');
      await api.autoShareAdd('bob', 'view');
      expect(jsonDecode(utf8.decode(lastRequest!.bodyBytes))['level'], 'view');
      await api.autoShareDelete('a1');
      expect(lastRequest!.url.path, '/api/auto-shares/a1');
    });

    test('storage usage endpoints', () async {
      final api = Api(
        client({
          'GET /api/projects/p1/usage': {'bytes': 2048},
          'GET /api/accounts/u2/usage': {'bytes': 99},
        }),
      );
      expect(await api.projectUsage('p1'), 2048);
      expect(await api.accountUsage('u2'), 99);
    });

    test('AppNotification model and endpoints', () async {
      final n = AppNotification.fromJson({});
      expect(n.id, '');
      expect(n.kind, '');
      expect(n.payload, isEmpty);
      expect(n.readAt, 0);
      final api = Api(
        client({
          'GET /api/notifications': {
            'list': [
              {
                'id': 'n1',
                'kind': 'render_done',
                'payload': {'project': 'p1'},
                'readAt': 5,
                'createdAt': 9,
              },
            ],
            'unread': 2,
          },
          'POST /api/notifications/n1/read': {'ok': true},
          'POST /api/notifications/read-all': {'ok': true},
          'DELETE /api/notifications/n1': {'ok': true},
          'DELETE /api/notifications': {'ok': true},
        }),
      );
      final (list, unread) = await api.notifications(before: 5, limit: 10);
      expect(unread, 2);
      expect(list.single.id, 'n1');
      expect(list.single.payload['project'], 'p1');
      expect(list.single.readAt, 5);
      expect(lastRequest!.url.query, contains('before=5'));
      expect(await api.notificationsUnread(), 2);
      await api.notificationRead('n1');
      expect(lastRequest!.url.path, '/api/notifications/n1/read');
      await api.notificationsReadAll();
      expect(lastRequest!.url.path, '/api/notifications/read-all');
      await api.notificationDelete('n1');
      expect(lastRequest!.url.path, '/api/notifications/n1');
      await api.notificationsDeleteAll();
      expect(lastRequest!.url.path, '/api/notifications');
    });

    test('ShareLink model and endpoints', () async {
      final l = ShareLink.fromJson({});
      expect(l.scope, 'project');
      expect(l.revoked, isFalse);
      final api = Api(
        client({
          'POST /api/projects/p1/links': {'id': 'l1', 'token': 'tok'},
          'GET /api/projects/p1/links': [
            {
              'id': 'l1',
              'projectId': 'p1',
              'scope': 'renders',
              'createdAt': 5,
              'expiresAt': 9,
              'revoked': false,
            },
          ],
          'DELETE /api/projects/p1/links/l1': {'ok': true},
          'GET /api/link/tok': {
            'name': 'Cut',
            'scope': 'renders',
            'files': [
              {'path': 'Exports/final.mp4', 'size': 10},
            ],
          },
        }),
      );
      final r = await api.linkCreate('p1', 'renders', expiresAt: 99);
      expect(r['token'], 'tok');
      expect(jsonDecode(utf8.decode(lastRequest!.bodyBytes))['expiresAt'], 99);
      final links = await api.projectLinks('p1');
      expect(links.single.scope, 'renders');
      expect(links.single.expiresAt, 9);
      await api.linkRevoke('p1', 'l1');
      expect(lastRequest!.url.path, '/api/projects/p1/links/l1');
      final v = await api.linkResolve('tok');
      expect(v['name'], 'Cut');
      expect(
        api.linkFileUrl('tok', 'Exports/final.mp4'),
        contains('/api/link/tok/file?path='),
      );
    });

    test('comments and review endpoints', () async {
      final api = Api(
        client({
          'GET /api/projects/p1/comments': [
            {
              'id': 'c1',
              'projectId': 'p1',
              'userId': 'u2',
              'username': 'bob',
              'body': 'nice cut',
              'createdAt': 5,
              'editedAt': 6,
            },
            {'id': 'c2', 'userId': 'u3', 'displayName': 'Ms T'},
          ],
          'POST /api/projects/p1/comments': {'ok': true},
          'PATCH /api/projects/p1/comments/c1': {'ok': true},
          'DELETE /api/projects/p1/comments/c1': {'ok': true},
          'POST /api/projects/p1/submit': {'ok': true, 'status': 'submitted'},
          'POST /api/projects/p1/review': {'ok': true, 'status': 'reviewed'},
          'POST /api/projects/p1/final-cut': {
            'ok': true,
            'finalState': 'final',
          },
          'POST /api/projects/p1/final-cut/review': {
            'ok': true,
            'finalState': 'approved',
          },
          'GET /api/review/turned-in': [
            {
              'assignmentId': 'a1',
              'assignmentName': 'Assignment',
              'projectId': 'p1',
              'projectName': 'Project',
              'studentId': 'u2',
              'studentUsername': 'bob',
              'studentName': 'Bob',
              'classId': 'c1',
              'className': 'Class',
              'classUnmanaged': true,
              'teacherId': 't1',
              'teacherName': 'Teacher',
              'status': 'submitted',
              'submittedAt': 2,
              'submissions': 3,
              'late': true,
              'exportPath': 'Exports/final.mp4',
            },
          ],
          'GET /api/review/final-cuts': [
            {
              'projectId': 'p2',
              'projectName': 'Final',
              'studentId': 'u2',
              'studentUsername': 'bob',
              'finalState': 'final',
              'finalAt': 4,
              'exportPath': 'Exports/final.mp4',
            },
          ],
        }),
      );
      final cs = await api.comments('p1');
      expect(cs.length, 2);
      expect(cs[0].body, 'nice cut');
      expect(cs[0].author, 'bob');
      expect(cs[0].editedAt, 6);
      expect(cs[1].author, 'Ms T');
      await api.addComment('p1', 'hi');
      expect(jsonDecode(utf8.decode(lastRequest!.bodyBytes))['body'], 'hi');
      await api.editComment('p1', 'c1', 'revised');
      expect(lastRequest!.url.path, '/api/projects/p1/comments/c1');
      await api.deleteComment('p1', 'c1');
      expect(
        await api.submitProject('p1', exportPath: 'Exports/final.mp4'),
        'submitted',
      );
      expect(lastRequest!.url.path, '/api/projects/p1/submit');
      expect(
        jsonDecode(utf8.decode(lastRequest!.bodyBytes))['exportPath'],
        'Exports/final.mp4',
      );
      expect(
        await api.finalCutProject('p1', exportPath: 'Exports/final.mp4'),
        'final',
      );
      expect(await api.reviewFinalCut('p1', 'approved'), 'approved');
      final turned = await api.turnedInReview();
      expect(turned.single.assignmentName, 'Assignment');
      expect(turned.single.studentLabel, 'Bob');
      expect(turned.single.classUnmanaged, isTrue);
      expect(turned.single.late, isTrue);
      expect(turned.single.fileName, 'final.mp4');
      final finals = await api.finalCutReview();
      expect(finals.single.projectName, 'Final');
      expect(finals.single.finalState, 'final');
      expect(finals.single.studentLabel, 'bob');
      expect(await api.reviewProject('p1', 'reviewed'), 'reviewed');
      expect(
        jsonDecode(utf8.decode(lastRequest!.bodyBytes))['status'],
        'reviewed',
      );
      final p = Project.fromJson({
        'id': 'p1',
        'status': 'submitted',
        'submittedAt': 1,
        'reviewedBy': 't1',
        'submissionExportPath': 'Exports/draft.mp4',
        'finalState': 'final',
        'finalAt': 7,
        'finalExportPath': 'Exports/final.mp4',
        'finalReviewedBy': 't2',
      });
      expect(p.locked, isTrue);
      expect(p.editable, isFalse);
      expect(p.copyWith(status: 'draft').status, 'draft');
      expect(p.copyWith(status: 'draft').locked, isFalse);
      expect(p.submissionExportPath, 'Exports/draft.mp4');
      expect(p.finalAt, 7);
      expect(p.finalReviewedBy, 't2');
      expect(p.copyWith(finalState: '', finalExportPath: '').finalState, '');
    });
  });

  group('logs, downloads and render lifecycle', () {
    test('models', () {
      final e = LogEntry.fromJson({});
      expect(e.seq, 0);
      expect(e.level, 'info');
      expect(e.msg, '');
      final e2 = LogEntry.fromJson({
        'seq': 5,
        'ts': 9,
        'level': 'warn',
        'msg': 'm',
      });
      expect(e2.seq, 5);
      expect(e2.ts, 9);
      final r = ReleaseAssets.fromJson({});
      expect(r.tag, '');
      expect(r.desktopBuildsPending, isFalse);
      expect(r.assets, isEmpty);
      final r2 = ReleaseAssets.fromJson({
        'tag': 'v1',
        'url': 'u',
        'desktopBuildsPending': true,
        'assets': [
          {'name': 'a', 'url': 'b'},
        ],
      });
      expect(r2.desktopBuildsPending, isTrue);
      expect(r2.assets.single, ('a', 'b'));
      final g = StorageGate.fromJson({});
      expect(g.mode, 'off');
      expect(g.value, 0);
      expect(g.tripped, isFalse);
      final g2 = StorageGate.fromJson({
        'mode': 'gb',
        'value': 2.5,
        'quotaGb': 10,
        'tripped': true,
      });
      expect(g2.value, 2.5);
      expect(g2.quotaGb, 10);
      expect(g2.tripped, isTrue);
      final st = StorageStats.fromJson({});
      expect(st.gate.mode, 'off');
      final st2 = StorageStats.fromJson({
        'gate': {'mode': 'percent'},
        'pools': [
          {'id': 'media'},
        ],
      });
      expect(st2.gate.mode, 'percent');
      expect(st2.pools.single.id, 'media');
    });

    test('endpoints', () async {
      String? putBody;
      final api = Api(
        FakeClient({
          ...apiRoutes({
            'GET /api/downloads': {
              'tag': 'v2',
              'url': 'https://x',
              'assets': [
                {'name': 'wfm-desktop-linux', 'url': 'u1'},
              ],
            },
            'GET /api/settings': {'trustedProxies': 'p', 'backupCount': 2},
            'GET /api/logs': {
              'entries': [
                {'seq': 1, 'ts': 2, 'level': 'error', 'msg': 'boom'},
              ],
            },
            'POST /api/renders/r1/progress': {'canceled': true},
            'POST /api/renders/r1/finish': {'ok': true},
            'POST /api/renders/r1/retry': {'id': 'r2', 'status': 'queued'},
          }),
          'PUT /api/settings': (req) {
            putBody = req.body;
            return {'ok': true};
          },
        }),
      );
      final rel = await api.downloads();
      expect(rel.tag, 'v2');
      expect(rel.assets.single.$1, 'wfm-desktop-linux');
      await api.saveStorageGate(mode: 'gb', value: 4, quotaGb: 10);
      expect(jsonDecode(putBody!), {
        'trustedProxies': 'p',
        'storageGateMode': 'gb',
        'storageGateValue': 4,
        'storageQuotaGb': 10,
      });
      final logs = await api.logs(level: 'error', after: 3);
      expect(logs.single.msg, 'boom');
      expect(lastRequest!.url.query, contains('level=error'));
      expect(lastRequest!.url.query, contains('after=3'));
      expect(await api.renderProgress('r1', 0.5, 'encoding'), isTrue);
      expect(jsonDecode(lastRequest!.body), {
        'progress': 0.5,
        'status': 'encoding',
      });
      await api.renderFinish('r1', '');
      expect(jsonDecode(lastRequest!.body), {'error': ''});
      final r2 = await api.retryRender('r1');
      expect(r2.id, 'r2');
      expect(lastRequest!.url.path, '/api/renders/r1/retry');
    });
  });
}
