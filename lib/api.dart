import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;

import 'ops.dart';
import 'uploads.dart';
import 'util.dart';

class ApiException implements Exception {
  final int status;
  final String message;
  final String? rev;
  final Map<String, dynamic>? body;
  ApiException(this.status, this.message, [this.rev, this.body]);
  @override
  String toString() => message;
}

class User {
  final String id, username, name, role, studentId, note, avatar;
  final bool disabled;
  final int createdAt, lastLogin, quotaBytes;
  final String createdBy, classId;
  User.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        username = j['username'] ?? '',
        name = j['displayName'] ?? '',
        role = j['role'] ?? 'student',
        disabled = j['disabled'] ?? false,
        studentId = j['studentId'] ?? '',
        note = j['note'] ?? '',
        avatar = j['avatar'] ?? '',
        createdBy = j['createdBy'] ?? '',
        classId = j['classId'] ?? '',
        createdAt = j['createdAt'] ?? 0,
        lastLogin = j['lastLogin'] ?? 0,
        quotaBytes = j['quotaBytes'] ?? 0;
  bool get hasAvatar => avatar.isNotEmpty;

  static const ranks = {
    'student': 0,
    'mod': 1,
    'teacher': 2,
    'admin': 3,
    'owner': 4,
  };
  int get rank => ranks[role] ?? 0;
  bool get isAdmin => rank >= ranks['admin']!;
  bool get isStaff => rank >= ranks['teacher']!;
  bool get isOwner => role == 'owner';
  bool get canAnnounce => role == 'mod' || rank >= ranks['admin']!;
}

class Caps {
  final List<String> creatable;
  final bool manage, audit;
  Caps.fromJson(Map<String, dynamic> j)
      : creatable = [for (final r in (j['creatable'] as List? ?? [])) '$r'],
        manage = j['canManage'] == true,
        audit = j['canAudit'] == true;
  static const none = Caps._();
  const Caps._()
      : creatable = const [],
        manage = false,
        audit = false;
}

class Project {
  final String id, name, displayName, folderId, ownerId, ownerName, access;
  final String relationship;
  final int createdAt, lastActivity, progressDone, progressTotal;
  final bool pinned, template, canTakeOver, submitAllowed;
  final String status,
      reviewedBy,
      submissionExportPath,
      finalState,
      finalExportPath,
      finalReviewedBy;
  final int submittedAt, finalAt;
  Project.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        name = j['name'] ?? '',
        displayName = j['displayName'] ?? j['name'] ?? '',
        folderId = j['folderId'] ?? '',
        ownerId = j['ownerId'] ?? '',
        ownerName = j['ownerName'] ?? '',
        access = j['access'] ?? '',
        relationship = j['relationship'] ?? '',
        createdAt = j['createdAt'] ?? 0,
        lastActivity = j['lastActivity'] ?? j['createdAt'] ?? 0,
        progressDone = j['progressDone'] as int? ?? 0,
        progressTotal = j['progressTotal'] as int? ?? 0,
        pinned = j['pinned'] ?? false,
        template = j['template'] ?? false,
        canTakeOver = j['takeOver'] == true,
        status = j['status'] ?? 'draft',
        submittedAt = j['submittedAt'] ?? 0,
        reviewedBy = j['reviewedBy'] ?? '',
        submissionExportPath = j['submissionExportPath'] ?? '',
        finalState = j['finalState'] ?? '',
        finalAt = j['finalAt'] ?? 0,
        finalExportPath = j['finalExportPath'] ?? '',
        finalReviewedBy = j['finalReviewedBy'] ?? '',
        submitAllowed = j['submitAllowed'] == true;
  bool get mine => access.isEmpty
      ? (ownerId.isEmpty || ownerId == Api.i.user?.id)
      : access == 'owner';
  bool get locked => status == 'submitted';
  bool get editable => !locked && (mine || access == 'edit');
  Project copyWith({
    String? displayName,
    bool? template,
    String? status,
    bool? submitAllowed,
    String? finalState,
    String? finalExportPath,
  }) =>
      Project.fromJson({
        'id': id,
        'name': name,
        'displayName': displayName ?? this.displayName,
        'folderId': folderId,
        'ownerId': ownerId,
        'ownerName': ownerName,
        'access': access,
        'relationship': relationship,
        'createdAt': createdAt,
        'lastActivity': lastActivity,
        'progressDone': progressDone,
        'progressTotal': progressTotal,
        'pinned': pinned,
        'template': template ?? this.template,
        'takeOver': canTakeOver,
        'status': status ?? this.status,
        'submittedAt': submittedAt,
        'reviewedBy': reviewedBy,
        'submissionExportPath': submissionExportPath,
        'finalState': finalState ?? this.finalState,
        'finalAt': finalAt,
        'finalExportPath': finalExportPath ?? this.finalExportPath,
        'finalReviewedBy': finalReviewedBy,
        'submitAllowed': submitAllowed ?? this.submitAllowed,
      });
}

class ProgressItem {
  final String id, title;
  final bool done;
  final List<ProgressItem> children;
  ProgressItem({
    required this.id,
    required this.title,
    this.done = false,
    this.children = const [],
  });
  ProgressItem.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        title = j['title'] ?? '',
        done = j['done'] == true,
        children = [
          for (final e in (j['children'] as List? ?? []))
            ProgressItem.fromJson(e),
        ];
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'done': done,
        'children': [for (final e in children) e.toJson()],
      };
  int get leafCount =>
      children.isEmpty ? 1 : children.fold(0, (n, e) => n + e.leafCount);
  int get doneLeafCount => children.isEmpty
      ? (done ? 1 : 0)
      : children.fold(0, (n, e) => n + e.doneLeafCount);
  bool? get checkState {
    if (children.isEmpty) return done;
    final doneCount = doneLeafCount;
    if (doneCount == 0) return false;
    return doneCount == leafCount ? true : null;
  }

  double get completion => leafCount == 0 ? 0 : doneLeafCount / leafCount;
}

class Folder {
  final String id, name, parentId;
  Folder.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        name = j['name'] ?? '',
        parentId = j['parentId'] ?? '';
}

class SchoolClass {
  final String id, name, ownerId;
  final bool unmanaged;
  final int members, teachers, createdAt;
  SchoolClass.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        name = j['name'] ?? '',
        ownerId = j['ownerId'] ?? '',
        unmanaged = j['unmanaged'] ?? false,
        members = j['members'] ?? 0,
        teachers = j['teachers'] ?? 0,
        createdAt = j['createdAt'] ?? 0;
}

class FileEntry {
  final String name, path, type, rev, sha256;
  final int size, modified;
  FileEntry.fromJson(Map<String, dynamic> j)
      : name = j['name'] ?? '',
        path = j['path'] ?? '',
        type = j['type'] ?? 'file',
        size = j['size'] ?? 0,
        modified = j['modified'] ?? 0,
        rev = j['rev'] ?? '',
        sha256 = j['sha256'] ?? '';
  bool get isDir => type == 'dir';
}

class BackupList {
  final List<String> names;
  final int limit;
  BackupList.fromJson(Map<String, dynamic> j)
      : names = [for (final e in j['backups'] as List? ?? []) '$e'],
        limit = j['limit'] as int? ?? 5;
}

class SessionInfo {
  final String id, ip, ua;
  final int createdAt, expiresAt, lastSeen;
  final bool current;
  SessionInfo.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        ip = j['ip'] ?? '',
        ua = j['ua'] ?? '',
        createdAt = j['createdAt'] ?? 0,
        expiresAt = j['expiresAt'] ?? 0,
        lastSeen = j['lastSeen'] ?? 0,
        current = j['current'] == true;
}

class RenderJob {
  final String id,
      projectId,
      projectName,
      userId,
      status,
      statusText,
      outputName,
      outputPath,
      outputId,
      error,
      worker,
      mode,
      spec;
  final double progress;
  final int createdAt, finishedAt;
  RenderJob.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        projectId = j['projectId'] ?? '',
        projectName = j['projectName'] ?? '',
        userId = j['userId'] ?? '',
        status = j['status'] ?? '',
        statusText = j['statusText'] ?? '',
        outputName = j['outputName'] ?? 'export',
        outputPath = j['outputPath'] ?? '',
        outputId = j['outputId'] ?? '',
        error = j['error'] ?? '',
        worker = j['worker'] ?? '',
        mode = j['mode'] ?? 'server',
        spec = j['spec'] ?? '{}',
        progress = (j['progress'] ?? 0).toDouble(),
        createdAt = j['createdAt'] ?? 0,
        finishedAt = j['finishedAt'] ?? 0;
  bool get active => status == 'queued' || status == 'running';

  FileEntry? outputFile(
    List<FileEntry> files, [
    List<RenderJob> jobs = const [],
  ]) {
    if (outputPath.isNotEmpty && outputId.isNotEmpty) {
      for (final f in files) {
        if (!f.isDir && f.path == outputPath) {
          return f.rev == outputId ? f : null;
        }
      }
      return null;
    }
    for (final other in jobs) {
      if (other.id != id &&
          other.projectId == projectId &&
          other.status == 'done' &&
          other.outputName == outputName &&
          other.createdAt >= createdAt) {
        return null;
      }
    }
    final matches = files
        .where(
          (f) =>
              !f.isDir &&
              (f.name == outputName || f.name.startsWith('$outputName.')),
        )
        .toList();
    if (matches.isEmpty) return null;
    matches.sort((a, b) {
      final rank = _renderOutputRank(a.name).compareTo(
        _renderOutputRank(b.name),
      );
      if (rank != 0) return rank;
      final size = b.size.compareTo(a.size);
      return size != 0 ? size : a.path.compareTo(b.path);
    });
    return matches.first;
  }
}

int _renderOutputRank(String name) => switch (extOf(name)) {
      'mp4' ||
      'mov' ||
      'webm' ||
      'm4v' ||
      'mkv' ||
      'avi' ||
      'mpg' ||
      'mpeg' ||
      'mxf' ||
      'ts' =>
        0,
      'mp3' ||
      'wav' ||
      'aac' ||
      'ogg' ||
      'oga' ||
      'm4a' ||
      'opus' ||
      'flac' ||
      'aif' ||
      'aiff' =>
        1,
      _ => 2,
    };

class ProviderAccount {
  final String id, provider, externalId, externalTitle, avatarUrl;
  final int connectedAt;
  ProviderAccount.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        provider = j['provider'] ?? '',
        externalId = j['externalId'] ?? '',
        externalTitle = j['externalTitle'] ?? '',
        avatarUrl = j['avatarUrl'] ?? '',
        connectedAt = j['connectedAt'] ?? 0;
  String get title => externalTitle.isEmpty ? externalId : externalTitle;
}

class YouTubeConnection {
  final bool configured, connected;
  final String channelId, channelTitle;
  final int connectedAt;
  final List<ProviderAccount> accounts;
  YouTubeConnection.fromJson(Map<String, dynamic> j)
      : configured = j['configured'] ?? false,
        connected = j['connected'] ?? false,
        channelId = j['channelId'] ?? '',
        channelTitle = j['channelTitle'] ?? '',
        connectedAt = j['connectedAt'] ?? 0,
        accounts = [
          for (final e in (j['accounts'] as List? ?? []))
            ProviderAccount.fromJson(e),
        ];
}

class YouTubeThumbnailInput {
  final String name, projectPath;
  final Uint8List bytes;
  const YouTubeThumbnailInput.local(this.name, this.bytes) : projectPath = '';
  YouTubeThumbnailInput.project(this.projectPath)
      : name = '',
        bytes = Uint8List(0);
  Map<String, String> toJson() => projectPath.isNotEmpty
      ? {'thumbnailPath': projectPath}
      : {'thumbnailData': base64Encode(bytes)};
}

class YouTubeUpload {
  final String id,
      userId,
      projectId,
      renderId,
      accountId,
      parentId,
      sourcePath,
      title,
      description,
      privacy,
      status,
      error,
      videoId,
      thumbnailMime;
  final bool showOnWfm;
  final double progress;
  final int attempts, createdAt, updatedAt, finishedAt, thumbnailSize;
  YouTubeUpload.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        userId = j['userId'] ?? '',
        projectId = j['projectId'] ?? '',
        renderId = j['renderId'] ?? '',
        accountId = j['accountId'] ?? '',
        parentId = j['parentId'] ?? '',
        sourcePath = j['sourcePath'] ?? '',
        title = j['title'] ?? '',
        description = j['description'] ?? '',
        privacy = j['privacy'] ?? 'private',
        status = j['status'] ?? '',
        error = j['error'] ?? '',
        videoId = j['videoId'] ?? '',
        thumbnailMime = j['thumbnailMime'] ?? '',
        thumbnailSize = j['thumbnailSize'] ?? 0,
        showOnWfm = j['showOnWfm'] == true,
        progress = (j['progress'] ?? 0).toDouble(),
        attempts = j['attempts'] ?? 0,
        createdAt = j['createdAt'] ?? 0,
        updatedAt = j['updatedAt'] ?? 0,
        finishedAt = j['finishedAt'] ?? 0;
  bool get active =>
      status == 'queued' || status == 'uploading' || status == 'processing';
  bool get needsReconnect => status == 'auth_required';
  bool get hasThumbnail => thumbnailMime.isNotEmpty;
}

class ContentItem extends YouTubeUpload {
  final String provider, accountTitle, accountAvatarUrl, platformUrl;
  final bool external;
  ContentItem.fromJson(Map<String, dynamic> j)
      : provider = j['provider'] ?? 'youtube',
        accountTitle = j['accountTitle'] ?? '',
        accountAvatarUrl = j['accountAvatarUrl'] ?? '',
        platformUrl = j['platformUrl'] ?? '',
        external = j['external'] == true,
        super.fromJson(j);
}

class ProviderInfo {
  final String id;
  final bool configured;
  ProviderInfo.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        configured = j['configured'] == true;
}

class ContentData {
  final List<ContentItem> items;
  final List<ProviderAccount> accounts;
  final List<ProviderInfo> providers;
  final int synced;
  ContentData.fromJson(Map<String, dynamic> j)
      : items = [
          for (final e in (j['items'] as List? ?? [])) ContentItem.fromJson(e),
        ],
        accounts = [
          for (final e in (j['accounts'] as List? ?? []))
            ProviderAccount.fromJson(e),
        ],
        providers = [
          for (final e in (j['providers'] as List? ?? []))
            ProviderInfo.fromJson(e),
        ],
        synced = j['synced'] ?? 0;
}

class Video extends YouTubeUpload {
  final String ownerUsername, ownerName, ownerAvatar, projectName;
  Video.fromJson(Map<String, dynamic> j)
      : ownerUsername = j['ownerUsername'] ?? '',
        ownerName = j['ownerName'] ?? '',
        ownerAvatar = j['ownerAvatar'] ?? '',
        projectName = j['projectName'] ?? '',
        super.fromJson(j);
}

class LogEntry {
  final int seq, ts;
  final String level, msg;
  LogEntry.fromJson(Map<String, dynamic> j)
      : seq = j['seq'] ?? 0,
        ts = j['ts'] ?? 0,
        level = j['level'] ?? 'info',
        msg = j['msg'] ?? '';
}

class RenderSeq {
  final int id;
  final String name;
  RenderSeq.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? 0,
        name = j['name'] ?? '';
}

class RenderFormat {
  final String id, label, extension;
  final bool video, audio, imageSequence, available;
  RenderFormat.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        label = j['label'] ?? '',
        extension = j['extension'] ?? '',
        video = j['video'] ?? false,
        audio = j['audio'] ?? false,
        imageSequence = j['imageSequence'] ?? false,
        available = j['available'] ?? false;
}

class RenderInfo {
  final List<RenderSeq> sequences;
  final List<RenderFormat> serverFormats;
  final int? activeSequence;
  final bool serverRender, project;
  RenderInfo.fromJson(Map<String, dynamic> j)
      : sequences = [
          for (final s in (j['sequences'] as List? ?? []))
            RenderSeq.fromJson(s),
        ],
        serverFormats = [
          for (final f in (j['serverFormats'] as List? ?? []))
            RenderFormat.fromJson(f),
        ],
        activeSequence = j['activeSequence'],
        serverRender = j['serverRender'] ?? false,
        project = j['project'] ?? false;
}

class RenderNode {
  final String id, name, formatsError;
  final bool disabled, internal;
  final int createdAt, lastSeen, disabledAt, formatsAt;
  final List<RenderFormat> formats;
  RenderNode.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        name = j['name'] ?? '',
        disabled = j['disabled'] ?? false,
        internal = j['internal'] ?? false,
        createdAt = j['createdAt'] ?? 0,
        lastSeen = j['lastSeen'] ?? 0,
        disabledAt = j['disabledAt'] ?? 0,
        formats = [
          for (final f in (j['formats'] as List? ?? []))
            RenderFormat.fromJson(f),
        ],
        formatsError = j['formatsError'] ?? '',
        formatsAt = j['formatsAt'] ?? 0;
}

class ProjectComment {
  final String id,
      projectId,
      userId,
      username,
      displayName,
      avatar,
      body,
      parentId;
  final int createdAt, editedAt;
  ProjectComment.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        projectId = j['projectId'] ?? '',
        userId = j['userId'] ?? '',
        username = j['username'] ?? '',
        displayName = j['displayName'] ?? j['username'] ?? '',
        avatar = j['avatar'] ?? '',
        body = j['body'] ?? '',
        parentId = j['parentId'] ?? '',
        createdAt = j['createdAt'] ?? 0,
        editedAt = j['editedAt'] ?? 0;
  String get author => displayName.isEmpty ? username : displayName;
}

class Share {
  final String id,
      projectId,
      projectName,
      inviterUsername,
      inviteeId,
      inviteeUsername,
      inviteeName,
      level,
      status;
  final bool template;
  final int createdAt;
  Share.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        projectId = j['projectId'] ?? '',
        projectName = j['projectName'] ?? '',
        inviterUsername = j['inviterUsername'] ?? '',
        inviteeId = j['inviteeId'] ?? '',
        inviteeUsername = j['inviteeUsername'] ?? '',
        inviteeName = j['inviteeName'] ?? '',
        level = j['level'] ?? 'view',
        status = j['status'] ?? '',
        template = j['template'] ?? false,
        createdAt = j['createdAt'] ?? 0;
}

class AutoShare {
  final String id,
      inviteeId,
      inviteeUsername,
      inviteeName,
      ownerUsername,
      ownerName,
      level,
      status;
  final int createdAt;
  AutoShare.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        inviteeId = j['inviteeId'] ?? '',
        inviteeUsername = j['inviteeUsername'] ?? '',
        inviteeName = j['inviteeName'] ?? '',
        ownerUsername = j['ownerUsername'] ?? '',
        ownerName = j['ownerName'] ?? '',
        level = j['level'] ?? 'view',
        status = j['status'] ?? '',
        createdAt = j['createdAt'] ?? 0;
}

class ReactionCount {
  final String emoji;
  final int count;
  final bool mine;
  ReactionCount.fromJson(Map<String, dynamic> j)
      : emoji = j['emoji'] ?? '',
        count = j['count'] ?? 0,
        mine = j['mine'] == true;
}

class Announcement {
  final String id, authorId, authorUsername, authorName, title, body;
  final bool commentsEnabled, reactionsEnabled;
  final List<ReactionCount> reactions;
  final int commentCount, createdAt, editedAt;
  Announcement.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        authorId = j['authorId'] ?? '',
        authorUsername = j['authorUsername'] ?? '',
        authorName = j['authorName'] ?? '',
        title = j['title'] ?? '',
        body = j['body'] ?? '',
        commentsEnabled = j['commentsEnabled'] != false,
        reactionsEnabled = j['reactionsEnabled'] != false,
        reactions = [
          for (final e in (j['reactions'] as List? ?? []))
            ReactionCount.fromJson(e),
        ],
        commentCount = j['commentCount'] ?? 0,
        createdAt = j['createdAt'] ?? 0,
        editedAt = j['editedAt'] ?? 0;
}

class AnnComment {
  final String id, announcementId, authorId, authorUsername, authorName, body;
  final int createdAt, editedAt;
  AnnComment.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        announcementId = j['announcementId'] ?? '',
        authorId = j['authorId'] ?? '',
        authorUsername = j['authorUsername'] ?? '',
        authorName = j['authorName'] ?? '',
        body = j['body'] ?? '',
        createdAt = j['createdAt'] ?? 0,
        editedAt = j['editedAt'] ?? 0;
}

class Assignment {
  final String id, projectId, teacherId;
  final bool allowWithdraw, hidden, locked;
  final int maxSubmissions, dueAt, createdAt;
  Assignment.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        projectId = j['projectId'] ?? '',
        teacherId = j['teacherId'] ?? '',
        allowWithdraw = j['allowWithdraw'] ?? true,
        maxSubmissions = j['maxSubmissions'] ?? 0,
        dueAt = j['dueAt'] ?? 0,
        hidden = j['hidden'] ?? false,
        locked = j['locked'] ?? false,
        createdAt = j['createdAt'] ?? 0;
}

class AssignmentCopy {
  final String projectId, assignmentId, studentId;
  final int submissions;
  AssignmentCopy.fromJson(Map<String, dynamic> j)
      : projectId = j['projectId'] ?? '',
        assignmentId = j['assignmentId'] ?? '',
        studentId = j['studentId'] ?? '',
        submissions = j['submissions'] ?? 0;
}

class Submission {
  final String projectId, projectName, studentId, studentUsername, studentName;
  final String status;
  final int submittedAt, submissions;
  final bool late;
  Submission.fromJson(Map<String, dynamic> j)
      : projectId = j['projectId'] ?? '',
        projectName = j['projectName'] ?? '',
        studentId = j['studentId'] ?? '',
        studentUsername = j['studentUsername'] ?? '',
        studentName = j['studentName'] ?? '',
        status = j['status'] ?? 'draft',
        submittedAt = j['submittedAt'] ?? 0,
        submissions = j['submissions'] ?? 0,
        late = j['late'] ?? false;
}

class ReviewItem {
  final String assignmentId,
      assignmentName,
      projectId,
      projectName,
      studentId,
      studentUsername,
      studentName,
      classId,
      className,
      teacherId,
      teacherName,
      status,
      finalState,
      exportPath;
  final bool classUnmanaged, late;
  final int submittedAt, submissions, finalAt;
  ReviewItem.fromJson(Map<String, dynamic> j)
      : assignmentId = j['assignmentId'] ?? '',
        assignmentName = j['assignmentName'] ?? '',
        projectId = j['projectId'] ?? '',
        projectName = j['projectName'] ?? '',
        studentId = j['studentId'] ?? '',
        studentUsername = j['studentUsername'] ?? '',
        studentName = j['studentName'] ?? '',
        classId = j['classId'] ?? '',
        className = j['className'] ?? '',
        classUnmanaged = j['classUnmanaged'] == true,
        teacherId = j['teacherId'] ?? '',
        teacherName = j['teacherName'] ?? '',
        status = j['status'] ?? '',
        finalState = j['finalState'] ?? '',
        exportPath = j['exportPath'] ?? '',
        late = j['late'] == true,
        submittedAt = j['submittedAt'] ?? 0,
        submissions = j['submissions'] ?? 0,
        finalAt = j['finalAt'] ?? 0;
  String get studentLabel =>
      studentName.isEmpty ? studentUsername : studentName;
  String get fileName => exportPath.split('/').last;
}

class AssignmentInfo {
  final Assignment assignment;
  final AssignmentCopy? copy;
  final List<Submission> submissions;
  AssignmentInfo.fromJson(Map<String, dynamic> j)
      : assignment = Assignment.fromJson(j['assignment'] ?? {}),
        copy = j['copy'] == null ? null : AssignmentCopy.fromJson(j['copy']),
        submissions = [
          for (final e in (j['submissions'] ?? []) as List)
            Submission.fromJson(e),
        ];
}

class MyAssignment {
  final Assignment assignment;
  final AssignmentCopy copy;
  final String projectName, teacherName, status;
  MyAssignment.fromJson(Map<String, dynamic> j)
      : assignment = Assignment.fromJson(j),
        copy = AssignmentCopy.fromJson(j['copy'] ?? {}),
        projectName = j['projectName'] ?? '',
        teacherName = j['teacherName'] ?? '',
        status = j['status'] ?? 'draft';
}

class ShareLink {
  final String id, projectId, scope;
  final int createdAt, expiresAt;
  final bool revoked;
  ShareLink.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        projectId = j['projectId'] ?? '',
        scope = j['scope'] ?? 'project',
        createdAt = j['createdAt'] ?? 0,
        expiresAt = j['expiresAt'] ?? 0,
        revoked = j['revoked'] ?? false;
}

class AppNotification {
  final String id, kind;
  final Map<String, dynamic> payload;
  int readAt;
  final int createdAt;
  AppNotification.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        kind = j['kind'] ?? '',
        payload = (j['payload'] as Map?)?.cast<String, dynamic>() ?? {},
        readAt = j['readAt'] ?? 0,
        createdAt = j['createdAt'] ?? 0;
}

class Invite {
  final String id, role, presetUsername, presetName, usedBy;
  final String usedByUsername, usedByName;
  final int usedAt, expiresAt, createdAt;
  final bool revoked;
  Invite.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        role = j['role'] ?? '',
        presetUsername = j['presetUsername'] ?? '',
        presetName = j['presetName'] ?? '',
        usedBy = j['usedBy'] ?? '',
        usedByUsername = j['usedByUsername'] ?? '',
        usedByName = j['usedByName'] ?? j['usedByUsername'] ?? '',
        usedAt = j['usedAt'] ?? 0,
        expiresAt = j['expiresAt'] ?? 0,
        createdAt = j['createdAt'] ?? 0,
        revoked = j['revoked'] == true;
  bool expired(int now) => usedBy.isEmpty && !revoked && expiresAt <= now;
  bool pending(int now) => usedBy.isEmpty && !revoked && expiresAt > now;
}

bool _outdatedJsonBool(Map<String, dynamic> j, String key) =>
    j[key] == true ||
    (!j.containsKey(key) && j['allowOutdatedClients'] == true);

class PageFlags {
  final bool home;
  final bool shared;
  final bool announcements;
  final bool manage;
  final bool videos;
  final bool review;
  final bool logs;
  final bool downloads;
  const PageFlags({
    this.home = true,
    this.shared = true,
    this.announcements = true,
    this.manage = true,
    this.videos = true,
    this.review = true,
    this.logs = true,
    this.downloads = true,
  });

  factory PageFlags.fromJson(Object? raw) {
    final j =
        raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{};
    bool on(String key) => j[key] != false;
    return PageFlags(
      home: on('home'),
      shared: on('shared'),
      announcements: on('announcements'),
      manage: on('manage'),
      videos: on('videos'),
      review: on('review'),
      logs: on('logs'),
      downloads: on('downloads'),
    );
  }

  PageFlags set(String key, bool value) => PageFlags(
        home: key == 'home' ? value : home,
        shared: key == 'shared' ? value : shared,
        announcements: key == 'announcements' ? value : announcements,
        manage: key == 'manage' ? value : manage,
        videos: key == 'videos' ? value : videos,
        review: key == 'review' ? value : review,
        logs: key == 'logs' ? value : logs,
        downloads: key == 'downloads' ? value : downloads,
      );
}

class ServerSettings {
  final String trustedProxies;
  final int backupCount;
  bool enforceHttps;
  final bool enforceHttpsLocked;
  final String storageGateMode;
  final double storageGateValue;
  final double storageQuotaGb;
  bool allowOutdatedWebClients;
  bool allowOutdatedDesktopClients;
  bool allowOutdatedMobileClients;
  final int proxyJobs;
  final String proxyPolicy;
  bool serverLogs;
  bool videosEnabled;
  PageFlags pages;
  ServerSettings.fromJson(Map<String, dynamic> j)
      : trustedProxies = j['trustedProxies'] ?? '',
        backupCount = j['backupCount'] as int? ?? 5,
        enforceHttps = j['enforceHttps'] == true,
        enforceHttpsLocked = j['enforceHttpsLocked'] == true,
        storageGateMode = j['storageGateMode'] ?? 'off',
        storageGateValue = (j['storageGateValue'] as num?)?.toDouble() ?? 0,
        storageQuotaGb = (j['storageQuotaGb'] as num?)?.toDouble() ?? 0,
        allowOutdatedWebClients =
            _outdatedJsonBool(j, 'allowOutdatedWebClients'),
        allowOutdatedDesktopClients = _outdatedJsonBool(
          j,
          'allowOutdatedDesktopClients',
        ),
        allowOutdatedMobileClients = _outdatedJsonBool(
          j,
          'allowOutdatedMobileClients',
        ),
        proxyJobs = j['proxyJobs'] as int? ?? 2,
        proxyPolicy = j['proxyPolicy'] ?? 'user',
        serverLogs = j['serverLogs'] ?? true,
        videosEnabled = j['videosEnabled'] != false,
        pages = PageFlags.fromJson(j['pages']);
}

class ProxyQueueItem {
  ProxyQueueItem(String path) {
    final parts = path.split('/');
    project = parts.length > 4 ? parts[2] : '';
    final rel = parts.length > 4 ? parts.sublist(4).join('/') : path;
    file = proxyQueueOriginal(rel);
  }
  late final String project;
  late final String file;
}

String proxyQueueOriginal(String path) {
  if (!path.toLowerCase().endsWith('.proxy.mp4')) return path;
  final parts = path.split('/');
  final at = parts.lastIndexWhere((p) => p.toLowerCase() == 'proxies');
  if (at < 0) return path;
  final joined = [...parts.sublist(0, at), ...parts.sublist(at + 1)].join('/');
  return joined.substring(0, joined.length - '.proxy.mp4'.length);
}

class ProxyStatus {
  final String policy;
  final Set<String> generating;
  ProxyStatus.fromJson(Map<String, dynamic> j)
      : policy = j['policy'] ?? 'user',
        generating = {for (final e in j['generating'] as List? ?? []) '$e'};
}

class ServerVersionInfo {
  final String version;
  final bool allowOutdatedWebClients;
  final bool allowOutdatedDesktopClients;
  final bool allowOutdatedMobileClients;
  final bool videosEnabled;
  final PageFlags pages;
  ServerVersionInfo.fromJson(Map<String, dynamic> j)
      : version = '${j['version'] ?? ''}',
        videosEnabled = j['videosEnabled'] != false,
        pages = PageFlags.fromJson(j['pages']),
        allowOutdatedWebClients =
            _outdatedJsonBool(j, 'allowOutdatedWebClients'),
        allowOutdatedDesktopClients = _outdatedJsonBool(
          j,
          'allowOutdatedDesktopClients',
        ),
        allowOutdatedMobileClients = _outdatedJsonBool(
          j,
          'allowOutdatedMobileClients',
        );
}

class StoragePool {
  final String id;
  final int used, total;
  StoragePool.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        used = j['used'] ?? 0,
        total = j['total'] ?? 0;
}

class ReleaseAssets {
  final String tag, url;
  final bool desktopBuildsPending;
  final List<(String, String)> assets;
  ReleaseAssets.fromJson(Map<String, dynamic> j)
      : tag = j['tag'] ?? '',
        url = j['url'] ?? '',
        desktopBuildsPending = j['desktopBuildsPending'] == true,
        assets = [
          for (final a in (j['assets'] as List? ?? []))
            ('${a['name'] ?? ''}', '${a['url'] ?? ''}'),
        ];
}

class StorageUser {
  final String id, username, name;
  final int bytes;
  StorageUser.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        username = j['username'] ?? '',
        name = j['name'] ?? '',
        bytes = j['bytes'] ?? 0;
}

class StorageGate {
  final String mode;
  final double value, quotaGb;
  final bool tripped;
  const StorageGate()
      : mode = 'off',
        value = 0,
        quotaGb = 0,
        tripped = false;
  StorageGate.fromJson(Map<String, dynamic> j)
      : mode = j['mode'] ?? 'off',
        value = (j['value'] as num?)?.toDouble() ?? 0,
        quotaGb = (j['quotaGb'] as num?)?.toDouble() ?? 0,
        tripped = j['tripped'] == true;
}

class StorageStats {
  final List<StoragePool> pools;
  final List<StorageUser> users;
  final StorageGate gate;
  StorageStats.fromJson(Map<String, dynamic> j)
      : pools = [for (final e in j['pools'] ?? []) StoragePool.fromJson(e)],
        users = [for (final e in j['users'] ?? []) StorageUser.fromJson(e)],
        gate = j['gate'] == null
            ? const StorageGate()
            : StorageGate.fromJson(j['gate']);
}

class AuditEntry {
  final int ts;
  final String actor, action, target, detail;
  AuditEntry.fromJson(Map<String, dynamic> j)
      : ts = j['ts'] ?? 0,
        actor = j['actorName'] ?? '',
        action = j['action'] ?? '',
        target = j['target'] ?? '',
        detail = j['detail'] ?? '';
}

class ShortcutAction {
  final String id, label, category;
  final List<String> menu;
  final List<ShortcutBinding> bindings;
  ShortcutAction.fromJson(Map<String, dynamic> j)
      : id = j['id'] ?? '',
        label = j['label'] ?? '',
        category = j['category'] ?? '',
        menu = [for (final m in (j['menu'] as List? ?? [])) '$m'],
        bindings = [
          for (final b in (j['shortcuts'] as List? ?? []))
            ShortcutBinding.fromJson(b),
        ];

  List<String?> get contexts =>
      {null, for (final b in bindings) b.panel}.toList();

  String defaultKeys(String? panel) =>
      bindings.where((b) => b.panel == panel).map((b) => b.keys).firstOrNull ??
      '';
}

class ShortcutBinding {
  final String keys;
  final String? panel;
  ShortcutBinding.fromJson(Map<String, dynamic> j)
      : keys = j['keys'] ?? '',
        panel = j['panel'] is String ? j['panel'] as String : null;
}

class Api {
  final uploads = UploadQueue();
  final ops = OpsQueue();
  int chunkSize = 80 * 1048576;
  static Api i = Api();
  final http.Client _c;
  String csrf = '';
  User? user;
  Caps caps = Caps.none;
  final videosEnabled = ValueNotifier<bool>(true);
  final pages = ValueNotifier<PageFlags>(const PageFlags());

  /// Called once per request that gets a 401, after [user] is cleared.
  /// The app wires this to drop back to the gate/login screen.
  void Function()? onSignedOut;

  /// Called when the session token changes so native builds can persist it;
  /// '' means signed out.
  void Function(String token)? sessionChanged;

  Api([http.Client? client]) : _c = client ?? http.Client();

  String baseUrl = const String.fromEnvironment('WFM_API');
  String sessionToken = '';

  Uri _u(String p, [Map<String, String>? q]) => Uri.parse('$baseUrl/api$p')
      .replace(queryParameters: (q == null || q.isEmpty) ? null : q);

  Map<String, String> get _h => {
        'content-type': 'application/json',
        if (csrf.isNotEmpty) 'x-csrf-token': csrf,
        if (sessionToken.isNotEmpty) 'authorization': 'Bearer $sessionToken',
      };

  /// Headers for Image.network/NetworkImage so native builds send the bearer
  /// token on file and avatar URLs (web ignores them and uses cookies).
  Map<String, String> get imageHeaders => sessionToken.isEmpty
      ? const {}
      : {'authorization': 'Bearer $sessionToken'};

  Future<dynamic> _go(Future<http.Response> Function() send) async =>
      _read(await send());

  dynamic _read(http.Response r) {
    dynamic body;
    try {
      body = r.body.isEmpty ? null : jsonDecode(r.body);
    } on FormatException {
      throw ApiException(r.statusCode, 'error ${r.statusCode}');
    }
    if (r.statusCode == 401) {
      if (user != null) {
        user = null;
        csrf = '';
        sessionToken = '';
        sessionChanged?.call('');
        onSignedOut?.call();
      }
      throw ApiException(401, 'auth');
    }
    if (r.statusCode >= 400) {
      throw ApiException(
        r.statusCode,
        body is Map ? '${body['error']}' : 'error ${r.statusCode}',
        body is Map && body['rev'] is String ? body['rev'] : null,
        body is Map ? Map<String, dynamic>.from(body) : null,
      );
    }
    return body;
  }

  Future<dynamic> get(String p, [Map<String, String>? q]) =>
      _go(() => _c.get(_u(p, q), headers: _h));
  Future<dynamic> post(String p, Object? body, [Map<String, String>? q]) =>
      _go(() => _c.post(_u(p, q), headers: _h, body: jsonEncode(body ?? {})));
  Future<dynamic> patch(String p, Object? body) =>
      _go(() => _c.patch(_u(p), headers: _h, body: jsonEncode(body)));
  Future<dynamic> put(String p, Object? body) =>
      _go(() => _c.put(_u(p), headers: _h, body: jsonEncode(body)));
  Future<dynamic> del(String p, [Map<String, String>? q, Object? body]) {
    if (body == null) return _go(() => _c.delete(_u(p, q), headers: _h));
    return _go(() async {
      final req = http.Request('DELETE', _u(p, q))
        ..headers.addAll(_h)
        ..body = jsonEncode(body);
      return http.Response.fromStream(await _c.send(req));
    });
  }

  Future<dynamic> putFile(String p, Uint8List bytes, Map<String, String> q) =>
      _go(() => _c.put(_u(p, q), headers: _h, body: bytes));

  // Body is pulled as the socket takes it. putFile hands the whole buffer to
  // the UI isolate in one add, which stalls frames on a large chunk.
  Future<dynamic> putStream(
    String p,
    Stream<List<int>> body,
    int length,
    Map<String, String> q, {
    void Function(int sent)? onBytes,
  }) async {
    final req = http.StreamedRequest('PUT', _u(p, q))
      ..contentLength = length
      ..headers.addAll(_h);
    final pending = _c.send(req);
    var sent = 0;
    try {
      await req.sink.addStream(
        body.map((chunk) {
          sent += chunk.length;
          onBytes?.call(sent);
          return chunk;
        }),
      );
      await req.sink.close();
    } catch (_) {
      try {
        await req.sink.close();
      } catch (_) {}
      try {
        final r = await pending;
        await r.stream.drain<void>();
      } catch (_) {}
      rethrow;
    }
    return _read(await http.Response.fromStream(await pending));
  }

  void _session(Map<String, dynamic> j) {
    csrf = j['csrf'] ?? csrf;
    sessionToken = j['token'] ?? sessionToken;
    if (j['token'] is String) sessionChanged?.call(sessionToken);
    user = User.fromJson(j['user'] ?? j);
  }

  Future<bool> needsSetup() async =>
      (await get('/setup'))['needsSetup'] == true;

  Future<User> setupOwner(
    String username,
    String password,
    String name, {
    String trustedProxies = '',
  }) async {
    _session(
      await post('/setup', {
        'username': username,
        'password': password,
        'name': name,
        if (trustedProxies.trim().isNotEmpty)
          'trustedProxies': trustedProxies.trim(),
      }),
    );
    return user!;
  }

  Future<User> login(String username, String password) async {
    _session(
      await post('/login', {'username': username, 'password': password}),
    );
    return user!;
  }

  Future<User?> me() async {
    try {
      _session(await get('/me'));
      return user;
    } on ApiException catch (e) {
      if (e.status == 401) return user = null;
      rethrow;
    }
  }

  Future<void> logout() async {
    try {
      await post('/logout', {});
    } catch (_) {
    } finally {
      user = null;
      csrf = '';
      sessionToken = '';
      caps = Caps.none;
      sessionChanged?.call('');
    }
  }

  Future<Caps> roles() async => caps = Caps.fromJson(await get('/roles'));

  Future<List<SessionInfo>> sessions() async => [
        for (final s in (await get('/sessions')) as List)
          SessionInfo.fromJson(s),
      ];

  Future<void> revokeSession(String id) => del('/sessions/$id');

  Future<ServerVersionInfo> serverInfo() async {
    final info = ServerVersionInfo.fromJson(await get('/version'));
    videosEnabled.value = info.videosEnabled;
    pages.value =
        info.videosEnabled ? info.pages : info.pages.set('videos', false);
    return info;
  }

  Future<String> serverVersion() async => (await serverInfo()).version;

  Future<ReleaseAssets> downloads() async =>
      ReleaseAssets.fromJson(await get('/downloads'));

  Future<ServerSettings> serverSettings() async =>
      ServerSettings.fromJson(await get('/settings'));

  Future<void> saveSettings(String trustedProxies) =>
      put('/settings', {'trustedProxies': trustedProxies});

  Future<void> saveServerLogs(bool enabled) async {
    final s = await serverSettings();
    await put('/settings', {
      'trustedProxies': s.trustedProxies,
      'serverLogs': enabled,
    });
  }

  Future<void> saveVideosEnabled(bool enabled) async {
    final s = await serverSettings();
    await put('/settings', {
      'trustedProxies': s.trustedProxies,
      'videosEnabled': enabled,
    });
    videosEnabled.value = enabled;
    pages.value = pages.value.set('videos', enabled);
  }

  Future<void> savePageEnabled(String page, bool enabled) async {
    final s = await serverSettings();
    await put('/settings', {
      'trustedProxies': s.trustedProxies,
      'pages': {page: enabled},
    });
    pages.value = pages.value.set(page, enabled);
    if (page == 'videos') videosEnabled.value = enabled;
  }

  Future<void> saveEnforceHttps(bool enforce) async {
    final s = await serverSettings();
    await put('/settings', {
      'trustedProxies': s.trustedProxies,
      'enforceHttps': enforce,
    });
  }

  Future<void> saveAllowOutdatedClients({
    bool? web,
    bool? desktop,
    bool? mobile,
  }) async {
    final s = await serverSettings();
    await put('/settings', {
      'trustedProxies': s.trustedProxies,
      if (web != null) 'allowOutdatedWebClients': web,
      if (desktop != null) 'allowOutdatedDesktopClients': desktop,
      if (mobile != null) 'allowOutdatedMobileClients': mobile,
    });
  }

  Future<void> saveBackupCount(int count) async {
    final s = await serverSettings();
    await put('/settings', {
      'trustedProxies': s.trustedProxies,
      'backupCount': count,
    });
  }

  Future<void> saveStorageGate({
    required String mode,
    required double value,
    required double quotaGb,
  }) async {
    final s = await serverSettings();
    await put('/settings', {
      'trustedProxies': s.trustedProxies,
      'storageGateMode': mode,
      'storageGateValue': value,
      'storageQuotaGb': quotaGb,
    });
  }

  Future<void> saveProxyJobs(int jobs) async {
    final s = await serverSettings();
    await put('/settings', {
      'trustedProxies': s.trustedProxies,
      'proxyJobs': jobs,
    });
  }

  Future<void> saveProxyPolicy(String policy) async {
    final s = await serverSettings();
    await put('/settings', {
      'trustedProxies': s.trustedProxies,
      'proxyPolicy': policy,
    });
  }

  Future<List<ProxyQueueItem>> proxyQueue() async => [
        for (final e in (await get('/proxy-queue')) as List)
          ProxyQueueItem('$e'),
      ];

  Future<ProxyStatus> proxyStatus(String pid) async =>
      ProxyStatus.fromJson(await get('/projects/$pid/proxy-status'));

  Future<List<Project>> projects() async => [
        for (final e in (await get('/projects')) as List) Project.fromJson(e),
      ];

  Future<Project> project(String id) async =>
      Project.fromJson(await get('/projects/$id'));

  Future<Project> createProject(String name, {String folderId = ''}) async =>
      Project.fromJson(
        await post('/projects', {
          'name': name,
          'displayName': name,
          if (folderId.isNotEmpty) 'folderId': folderId,
        }),
      );

  Future<void> updateProject(
    String id, {
    String? displayName,
    String? folderId,
    bool? pinned,
    bool? template,
  }) =>
      patch('/projects/$id', {
        if (displayName != null) 'displayName': displayName,
        if (folderId != null) 'folderId': folderId,
        if (pinned != null) 'pinned': pinned,
        if (template != null) 'template': template,
      });

  Future<Project> duplicateProject(String id) async =>
      Project.fromJson(await post('/projects/$id/duplicate', {}));

  Future<List<ProgressItem>> progressTemplate() async => [
        for (final e
            in (await get('/me/progress-template'))['items'] as List? ?? [])
          ProgressItem.fromJson(e),
      ];

  Future<List<ProgressItem>> saveProgressTemplate(
    List<ProgressItem> items,
  ) async =>
      [
        for (final e in (await put('/me/progress-template', {
              'items': [for (final item in items) item.toJson()],
            }))['items'] as List? ??
            [])
          ProgressItem.fromJson(e),
      ];

  Future<List<ProgressItem>> projectProgress(String pid) async => [
        for (final e
            in (await get('/projects/$pid/progress'))['items'] as List? ?? [])
          ProgressItem.fromJson(e),
      ];

  Future<List<ProgressItem>> saveProjectProgress(
    String pid,
    List<ProgressItem> items,
  ) async =>
      [
        for (final e in (await put('/projects/$pid/progress', {
              'items': [for (final item in items) item.toJson()],
            }))['items'] as List? ??
            [])
          ProgressItem.fromJson(e),
      ];

  Future<List<ProgressItem>> setProgressDone(
    String pid,
    String itemId,
    bool done,
  ) async =>
      [
        for (final e in (await patch('/projects/$pid/progress/$itemId', {
              'done': done,
            }))['items'] as List? ??
            [])
          ProgressItem.fromJson(e),
      ];

  Future<List<ProjectComment>> comments(String pid) async => [
        for (final e in (await get('/projects/$pid/comments')) as List)
          ProjectComment.fromJson(e),
      ];

  Future<void> addComment(String pid, String body, {String parentId = ''}) =>
      post('/projects/$pid/comments', {
        'body': body,
        if (parentId.isNotEmpty) 'parentId': parentId,
      });

  Future<void> editComment(String pid, String cid, String body) =>
      patch('/projects/$pid/comments/$cid', {'body': body});

  Future<void> deleteComment(String pid, String cid) =>
      del('/projects/$pid/comments/$cid');

  Future<String> submitProject(String id, {String exportPath = ''}) async =>
      '${(await post('/projects/$id/submit', {
                'exportPath': exportPath
              }))['status'] ?? 'submitted'}';

  Future<String> finalCutProject(String id, {String exportPath = ''}) async =>
      '${(await post('/projects/$id/final-cut', {
                'exportPath': exportPath
              }))['finalState'] ?? ''}';

  Future<String> reviewFinalCut(String id, String status) async =>
      '${(await post('/projects/$id/final-cut/review', {
                'status': status
              }))['finalState'] ?? ''}';

  Future<List<ReviewItem>> turnedInReview() async => [
        for (final e in (await get('/review/turned-in')) as List)
          ReviewItem.fromJson(e),
      ];

  Future<List<ReviewItem>> finalCutReview() async => [
        for (final e in (await get('/review/final-cuts')) as List)
          ReviewItem.fromJson(e),
      ];

  Future<void> setSubmitAllowed(String id, bool allowed) =>
      post('/projects/$id/submit-allowed', {'allowed': allowed});

  Future<void> wipeAudit(String scope) => del('/audit?scope=$scope');

  Future<StorageStats> storageStats() async =>
      StorageStats.fromJson(await get('/storage'));

  Future<Map<String, dynamic>> storageResync() async =>
      (await post('/storage/resync', {})) as Map<String, dynamic>;

  Future<String> reviewProject(String id, String status) async =>
      '${(await post('/projects/$id/review', {
                'status': status
              }))['status'] ?? status}';

  Future<Map<String, dynamic>> assignProject(
    String id,
    Map<String, dynamic> body,
  ) async =>
      (await post('/projects/$id/assign', body)) as Map<String, dynamic>;

  Future<AssignmentInfo?> projectAssignment(String id) async {
    try {
      return AssignmentInfo.fromJson(
        (await get('/projects/$id/assignment')) as Map<String, dynamic>,
      );
    } on ApiException {
      return null;
    }
  }

  Future<Assignment> updateAssignment(
    String id,
    Map<String, dynamic> body,
  ) async =>
      Assignment.fromJson(
        (await patch('/assignments/$id', body)) as Map<String, dynamic>,
      );

  Future<void> deleteAssignment(String id) => del('/assignments/$id');

  Future<List<MyAssignment>> myAssignments() async => [
        for (final e in (await get('/assignments')) as List)
          MyAssignment.fromJson(e),
      ];

  Future<List<ShortcutAction>> shortcutCatalog([
    String app = 'filmcraft',
  ]) async =>
      [
        for (final e in (await get('/shortcuts/catalog?app=$app')) as List)
          ShortcutAction.fromJson(e),
      ];

  Future<Map<String, String>> shortcuts() async =>
      Map<String, String>.from((await get('/shortcuts'))['bindings'] ?? {});

  Future<void> saveShortcuts(Map<String, String> bindings) =>
      put('/shortcuts', {'bindings': bindings});

  Future<Map<String, Object?>> getPreferences() async {
    final v = await get('/me/preferences');
    if (v is! Map) throw ApiException(500, 'bad preferences');
    return v.cast<String, Object?>();
  }

  Future<void> putPreferences(Map<String, Object?> prefs) =>
      put('/me/preferences', prefs);

  Future<List<Folder>> folders() async => [
        for (final e in (await get('/folders')) as List) Folder.fromJson(e),
      ];

  Future<Folder> createFolder(String name, {String parentId = ''}) async =>
      Folder.fromJson(
        await post('/folders', {
          'name': name,
          if (parentId.isNotEmpty) 'parentId': parentId,
        }),
      );

  Future<void> renameFolder(String id, String name) =>
      patch('/folders/$id', {'name': name});

  Future<void> moveFolder(String id, String parentId) =>
      patch('/folders/$id', {'parentId': parentId});

  Future<void> deleteAccount(String id, String password) =>
      del('/accounts/$id', null, {'password': password});

  Future<void> deleteFolder(String id) => del('/folders/$id');

  Future<void> reorderFolders(List<String> ids) =>
      put('/folders/order', {'ids': ids});

  Future<void> deleteProject(String id) => del('/projects/$id');

  /// (acquired, holder): holder names whoever holds the lock when it is not
  /// acquired, for the take-over prompt.
  Future<(bool, String)> lockAcquire(
    String pid,
    String kind,
    String clientId, {
    bool force = false,
  }) async {
    try {
      await post('/projects/$pid/locks', {
        'kind': kind,
        'clientId': clientId,
        'force': force,
      });
      return (true, '');
    } on ApiException catch (e) {
      if (e.status == 409) {
        final lock = e.body?['lock'];
        final holder = lock is Map ? '${lock['holder'] ?? ''}' : e.message;
        return (false, holder);
      }
      rethrow;
    }
  }

  Future<bool> lockHeartbeat(String pid, String kind, String clientId) async {
    try {
      await post('/projects/$pid/locks/heartbeat', {
        'kind': kind,
        'clientId': clientId,
      });
      return true;
    } on ApiException catch (e) {
      if (e.status == 409 || e.status == 404) return false;
      rethrow;
    }
  }

  Future<void> lockRelease(String pid, String kind, String clientId) =>
      del('/projects/$pid/locks', {'kind': kind, 'clientId': clientId});

  Future<List<FileEntry>> files(String pid, String path) async => [
        for (final e
            in (await get('/projects/$pid/files', {'path': path})) as List)
          FileEntry.fromJson(e),
      ];

  Future<List<FileEntry>> manifest(String pid) async => [
        for (final e in (await get('/projects/$pid/manifest')) as List)
          FileEntry.fromJson(e),
      ];

  Future<BackupList> backups(String pid) async =>
      BackupList.fromJson(await get('/projects/$pid/backups'));

  Future<void> createBackup(
    String pid,
    String app,
    String path, {
    bool replaceOldest = false,
  }) =>
      post('/projects/$pid/backups', {
        'app': app,
        'path': path,
        'replaceOldest': replaceOldest,
      });

  Future<void> upload(
    String pid,
    String path,
    Uint8List bytes, {
    String clientId = '',
    String base = '',
  }) async {
    if (bytes.length <= chunkSize) {
      return putFile('/projects/$pid/files', bytes, {
        'path': path,
        'clientId': clientId,
        'base': base,
      });
    }
    await uploadChunked(
      pid,
      path,
      bytes.length,
      (a, b) async => bytes.sublist(a, b),
      null,
      clientId,
      base,
    );
  }

  Future<String> mediaToken(String pid) async =>
      '${(await post('/projects/$pid/media-token', {}))['token']}';

  Future<bool> instantUpload(
    String pid,
    String path,
    String sha256,
    int size, {
    String clientId = '',
    String base = '',
  }) async =>
      (await post('/projects/$pid/files/instant', {
        'path': path,
        'sha256': sha256,
        'size': size,
        'clientId': clientId,
        'base': base,
      }))['stored'] ==
      true;

  Future<String> uploadStart(
    String pid,
    String path,
    int size, {
    String clientId = '',
    String base = '',
  }) async =>
      '${(await post('/projects/$pid/files/upload', {
            'path': path,
            'size': size,
            'clientId': clientId,
            'base': base
          }))['id']}';

  Future<void> uploadChunk(String uid, int offset, Uint8List bytes) =>
      putFile('/uploads/$uid/chunk', bytes, {'offset': '$offset'});

  Future<int> uploadReceived(String uid) async =>
      (await get('/uploads/$uid'))['received'];

  Future<void> uploadFinish(String uid) => post('/uploads/$uid/complete', {});

  Future<void> uploadAbort(String uid) => del('/uploads/$uid');

  Future<void> uploadStream(
    String pid,
    String path,
    Stream<List<int>> body,
    int length, {
    String clientId = '',
    String base = '',
    void Function(int sent)? onBytes,
  }) =>
      putStream(
          '/projects/$pid/files',
          body,
          length,
          {
            'path': path,
            'clientId': clientId,
            'base': base,
          },
          onBytes: onBytes);

  Future<void> uploadChunked(
    String pid,
    String path,
    int total,
    Future<Uint8List> Function(int start, int end) slice, [
    void Function(int sent, int total)? onProgress,
    String clientId = '',
    String base = '',
  ]) =>
      _chunks(
        pid,
        path,
        total,
        (uid, off, end) async {
          await uploadChunk(uid, off, await slice(off, end));
        },
        onProgress,
        clientId,
        base,
      );

  // Chunk protocol as uploadChunked, but each range is a short-read stream
  // (File.openRead yields 64KiB) instead of one buffer the size of the chunk.
  Future<void> uploadChunkedStream(
    String pid,
    String path,
    int total,
    Stream<List<int>> Function(int start, int end) open, [
    void Function(int sent, int total)? onProgress,
    String clientId = '',
    String base = '',
  ]) {
    var last = DateTime.fromMillisecondsSinceEpoch(0);
    return _chunks(
      pid,
      path,
      total,
      (uid, off, end) {
        return putStream(
          '/uploads/$uid/chunk',
          open(off, end),
          end - off,
          {'offset': '$off'},
          onBytes: onProgress == null
              ? null
              : (n) {
                  final sent = off + n;
                  final now = DateTime.now();
                  if (sent < total &&
                      now.difference(last).inMilliseconds < 150) {
                    return;
                  }
                  last = now;
                  onProgress(sent, total);
                },
        );
      },
      onProgress,
      clientId,
      base,
    );
  }

  Future<void> _chunks(
    String pid,
    String path,
    int total,
    Future<void> Function(String uid, int off, int end) send,
    void Function(int sent, int total)? onProgress,
    String clientId,
    String base,
  ) async {
    final uid = await uploadStart(
      pid,
      path,
      total,
      clientId: clientId,
      base: base,
    );
    var off = 0;
    var size = chunkSize;
    try {
      while (off < total) {
        final end = math.min(off + size, total);
        try {
          await send(uid, off, end);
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
      await uploadFinish(uid);
    } catch (_) {
      try {
        await uploadAbort(uid);
      } catch (_) {}
      rethrow;
    }
  }

  String avatarUrl(String uid, String key) =>
      '$baseUrl/api/users/$uid/avatar?v=${Uri.encodeComponent(key)}';

  Future<void> uploadAvatar(Uint8List bytes) =>
      putFile('/me/avatar', bytes, {});

  Future<void> clearAvatar() => del('/me/avatar');

  Future<void> mkdir(String pid, String path, {String clientId = ''}) =>
      post('/projects/$pid/files/mkdir', {'path': path, 'clientId': clientId});

  Future<void> move(
    String pid,
    String from,
    String to, {
    String clientId = '',
    String base = '',
  }) =>
      post('/projects/$pid/files/move', {
        'from': from,
        'to': to,
        'clientId': clientId,
        'base': base,
      });

  String zipUrl(String pid, List<String> paths) =>
      '$baseUrl/api/projects/$pid/zip?paths=${paths.map(Uri.encodeComponent).join(',')}';

  Future<void> deleteFile(
    String pid,
    String path, {
    String clientId = '',
    String base = '',
  }) =>
      del('/projects/$pid/files', {
        'path': path,
        'clientId': clientId,
        'base': base,
      });

  String projectUrl(String pid, {String? theme}) =>
      '$baseUrl/filmcraft/wfm.html?project=$pid${theme == null ? '' : '&theme=$theme'}';

  String scriptUrl(String pid, {String? theme}) =>
      '$baseUrl/scriptcraft/wfm.html?project=$pid${theme == null ? '' : '&theme=$theme'}';

  String deckUrl(String pid, {String? theme}) =>
      '$baseUrl/deckcraft/wfm.html?project=$pid${theme == null ? '' : '&theme=$theme'}';

  String renderUrl(String pid, String rid, {String? theme}) =>
      '$baseUrl/filmcraft/wfm.html?project=$pid&render=$rid${theme == null ? '' : '&theme=$theme'}';

  Future<String> handoffUrl(String to) async =>
      '$baseUrl/api/handoff?t=${(await post('/handoff', {
            'to': to
          }))['t']}&to=${Uri.encodeComponent(to)}';

  Future<RenderInfo> renderInfo(String pid) async =>
      RenderInfo.fromJson(await get('/projects/$pid/render-info'));
  String thumbUrl(String pid, String path) =>
      '$baseUrl/api/projects/$pid/thumb?path=${Uri.encodeComponent(path)}';

  String downloadUrl(String pid, String path, {bool dl = false}) =>
      '$baseUrl/api/projects/$pid/download?path=${Uri.encodeComponent(path)}${dl ? '&dl=true' : ''}';

  /// Streamed download into [sink] so large media never sits in memory.
  Future<void> downloadInto(
    String pid,
    String path,
    StreamConsumer<List<int>> sink,
  ) async {
    final req = http.Request(
      'GET',
      _u('/projects/$pid/download', {'path': path}),
    )..headers.addAll(_h);
    final r = await _c.send(req);
    if (r.statusCode == 401) {
      if (user != null) {
        user = null;
        csrf = '';
        sessionToken = '';
        sessionChanged?.call('');
        onSignedOut?.call();
      }
      throw ApiException(401, 'auth');
    }
    if (r.statusCode >= 400) {
      throw ApiException(r.statusCode, 'error ${r.statusCode}');
    }
    await r.stream.pipe(sink);
  }

  Future<List<RenderJob>> renders(
    String pid, {
    int offset = 0,
    int limit = 50,
  }) async =>
      [
        for (final e in (await get(
          '/projects/$pid/renders?offset=$offset&limit=$limit',
        )) as List)
          RenderJob.fromJson(e),
      ];

  Future<List<RenderJob>> myRenders({
    int offset = 0,
    int limit = 100,
  }) async =>
      [
        for (final e
            in (await get('/renders?offset=$offset&limit=$limit')) as List)
          RenderJob.fromJson(e),
      ];

  Future<RenderJob> createRender(String pid, Map<String, dynamic> spec) async =>
      RenderJob.fromJson(await post('/projects/$pid/renders', spec));

  Future<List<LogEntry>> logs({String? level, int after = 0}) async => [
        for (final e in (await get(
          '/logs?after=$after${level == null ? '' : '&level=$level'}',
        ))['entries'])
          LogEntry.fromJson(e),
      ];

  Future<void> cancelRender(String id) => post('/renders/$id/cancel', {});

  Future<bool> renderProgress(
    String id,
    double progress,
    String status,
  ) async =>
      (await post('/renders/$id/progress', {
        'progress': progress,
        'status': status,
      }))['canceled'] ==
      true;

  Future<void> renderFinish(String id, String error) =>
      post('/renders/$id/finish', {'error': error});

  Future<void> takeOverProject(String id) =>
      post('/projects/$id/take-over', {});

  Future<RenderJob> retryRender(String id) async =>
      RenderJob.fromJson(await post('/renders/$id/retry', {}));

  Future<void> deleteRender(String id) => del('/renders/$id');

  String youTubeConnectUrl() => providerConnectUrl('youtube');

  String providerConnectUrl(String provider) =>
      '$baseUrl/api/providers/$provider/connect';

  Future<YouTubeConnection> youTubeConnection() async =>
      YouTubeConnection.fromJson(await providerStatus('youtube'));

  Future<void> refreshProviderAccounts(String provider) =>
      post('/providers/$provider/refresh', {});

  Future<Map<String, dynamic>> providerStatus(String provider) async =>
      Map<String, dynamic>.from(await get('/providers/$provider'));

  Future<List<YouTubeUpload>> youTubeUploads({
    int offset = 0,
    int limit = 100,
  }) async =>
      [
        for (final e in (await get('/youtube/uploads', {
          'offset': '$offset',
          'limit': '$limit',
        })) as List)
          YouTubeUpload.fromJson(e),
      ];

  Future<ContentData> content() async =>
      ContentData.fromJson(await get('/content'));

  Future<ContentData> syncContent() async =>
      ContentData.fromJson(await post('/content/sync', {}));

  Future<List<Video>> videos({
    String search = '',
    int offset = 0,
    int limit = 50,
  }) async =>
      [
        for (final e in (await get('/videos', {
          'search': search,
          'offset': '$offset',
          'limit': '$limit',
        })) as List)
          Video.fromJson(e),
      ];

  Future<YouTubeUpload> createYouTubeUpload(
    String renderId, {
    required String title,
    required String description,
    required String privacy,
    bool showOnWfm = false,
    String accountId = '',
    String parentId = '',
    YouTubeThumbnailInput? thumbnail,
  }) async =>
      YouTubeUpload.fromJson(
        await post('/renders/$renderId/youtube', {
          'title': title,
          'description': description,
          'privacy': privacy,
          'showOnWfm': showOnWfm,
          if (accountId.isNotEmpty) 'accountId': accountId,
          if (parentId.isNotEmpty) 'parentId': parentId,
          if (thumbnail != null) ...thumbnail.toJson(),
        }),
      );

  Future<YouTubeUpload> createYouTubeFileUpload(
    String projectId,
    String path, {
    required String title,
    required String description,
    required String privacy,
    bool showOnWfm = false,
    String accountId = '',
    String parentId = '',
    YouTubeThumbnailInput? thumbnail,
  }) async =>
      YouTubeUpload.fromJson(
        await post('/projects/$projectId/youtube', {
          'path': path,
          'title': title,
          'description': description,
          'privacy': privacy,
          'showOnWfm': showOnWfm,
          if (accountId.isNotEmpty) 'accountId': accountId,
          if (parentId.isNotEmpty) 'parentId': parentId,
          if (thumbnail != null) ...thumbnail.toJson(),
        }),
      );

  Future<YouTubeUpload> updateYouTubeUpload(
    String id, {
    required String title,
    required String description,
    required String privacy,
    bool? showOnWfm,
    YouTubeThumbnailInput? thumbnail,
  }) async =>
      YouTubeUpload.fromJson(
        await patch('/youtube/uploads/$id', {
          'title': title,
          'description': description,
          'privacy': privacy,
          if (showOnWfm != null) 'showOnWfm': showOnWfm,
          if (thumbnail != null) ...thumbnail.toJson(),
        }),
      );

  Future<void> disconnectProviderAccount(String provider, String accountId) =>
      post('/providers/$provider/accounts/$accountId/disconnect', {});

  Future<List<User>> accounts() async => [
        for (final e in (await get('/accounts')) as List) User.fromJson(e),
      ];

  Future<List<User>> shareTargets() async => [
        for (final e in (await get('/share-targets')) as List) User.fromJson(e),
      ];

  Future<List<SchoolClass>> classes() async => [
        for (final e in (await get('/classes')) as List)
          SchoolClass.fromJson(e),
      ];

  Future<SchoolClass> classCreate(String name) async =>
      SchoolClass.fromJson(await post('/classes', {'name': name}));

  Future<void> classRename(String id, String name) =>
      patch('/classes/$id', {'name': name});

  Future<void> classDelete(String id) => del('/classes/$id');

  Future<List<User>> classTeachers(String id) async => [
        for (final e in (await get('/classes/$id/teachers')) as List)
          User.fromJson(e),
      ];

  Future<User> classTeacherAdd(String id, String username) async =>
      User.fromJson(
        await post('/classes/$id/teachers', {'username': username}),
      );

  Future<void> classTeacherRemove(String id, String uid) =>
      del('/classes/$id/teachers/$uid');

  Future<User> createAccount(Map<String, dynamic> body) async =>
      User.fromJson(await post('/accounts', body));

  Future<int> projectUsage(String id) async =>
      (await get('/projects/$id/usage'))['bytes'] ?? 0;

  Future<int> accountUsage(String id) async =>
      (await get('/accounts/$id/usage'))['bytes'] ?? 0;

  Future<List<Project>> accountProjects(String id) async => [
        for (final e in (await get('/accounts/$id/projects')) as List)
          Project.fromJson(e),
      ];

  Future<User> updateAccount(String id, Map<String, dynamic> body) async =>
      User.fromJson(await patch('/accounts/$id', body));

  Future<void> resetPassword(String id, String password) =>
      post('/accounts/$id/password', {'password': password});

  Future<int> cascadeCount(String id, bool disabled) async =>
      (await get('/accounts/$id/cascade-count', {
        'disabled': '$disabled',
      }))['count'] ??
      0;

  Future<void> setDisabled(String id, bool disabled, {bool cascade = false}) =>
      post('/accounts/$id/status', {'disabled': disabled, 'cascade': cascade});

  Future<void> changePassword(String current, String next) =>
      post('/me/password', {'current': current, 'next': next});

  Future<List<Share>> projectShares(String pid) async => [
        for (final e in (await get('/projects/$pid/shares')) as List)
          Share.fromJson(e),
      ];

  Future<void> shareProject(String pid, String username, String level) =>
      post('/projects/$pid/shares', {'username': username, 'level': level});

  Future<void> shareLevel(String pid, String sid, String level) =>
      patch('/projects/$pid/shares/$sid', {'level': level});

  Future<void> shareRevoke(String pid, String sid) =>
      del('/projects/$pid/shares/$sid');

  Future<List<Share>> shares() async => [
        for (final e in (await get('/shares')) as List) Share.fromJson(e),
      ];

  Future<List<AutoShare>> autoShares() async => [
        for (final e in (await get('/auto-shares')) as List)
          AutoShare.fromJson(e),
      ];

  Future<void> autoShareAdd(String username, String level) =>
      post('/auto-shares', {'username': username, 'level': level});

  Future<void> autoShareDelete(String id) => del('/auto-shares/$id');

  Future<List<AutoShare>> autoSharesIncoming() async => [
        for (final e in (await get('/auto-shares/incoming')) as List)
          AutoShare.fromJson(e),
      ];

  Future<void> autoShareRespond(String id, bool accept) =>
      post('/auto-shares/$id/${accept ? 'accept' : 'decline'}', {});

  Future<void> shareLeave(String sid) => del('/shares/$sid');

  Future<List<Announcement>> announcements({
    int before = 0,
    int limit = 50,
  }) async =>
      [
        for (final e
            in (await get('/announcements?before=$before&limit=$limit'))
                as List)
          Announcement.fromJson(e),
      ];

  Future<void> announcementCreate(
    String title,
    String body, {
    bool comments = true,
    bool reactions = true,
  }) =>
      post('/announcements', {
        'title': title,
        'body': body,
        'commentsEnabled': comments,
        'reactionsEnabled': reactions,
      });

  Future<void> announcementUpdate(
    String id, {
    String? title,
    String? body,
    bool? comments,
    bool? reactions,
  }) =>
      patch('/announcements/$id', {
        if (title != null) 'title': title,
        if (body != null) 'body': body,
        if (comments != null) 'commentsEnabled': comments,
        if (reactions != null) 'reactionsEnabled': reactions,
      });

  Future<void> announcementDelete(String id) => del('/announcements/$id');

  Future<void> announcementReact(String id, String emoji) =>
      post('/announcements/$id/react', {'emoji': emoji});

  Future<List<AnnComment>> annComments(
    String id, {
    int before = 0,
    int limit = 50,
  }) async =>
      [
        for (final e in (await get(
          '/announcements/$id/comments?before=$before&limit=$limit',
        )) as List)
          AnnComment.fromJson(e),
      ];

  Future<void> annCommentAdd(String id, String body) =>
      post('/announcements/$id/comments', {'body': body});

  Future<void> annCommentEdit(String id, String cid, String body) =>
      patch('/announcements/$id/comments/$cid', {'body': body});

  Future<void> annCommentDelete(String id, String cid) =>
      del('/announcements/$id/comments/$cid');

  Future<void> shareRespond(String sid, bool accept) =>
      post('/shares/$sid/${accept ? 'accept' : 'decline'}', {});

  Future<(List<AppNotification>, int)> notifications({
    int before = 0,
    int limit = 50,
  }) async {
    final j = await get(
      '/notifications?before=$before&limit=$limit',
    ) as Map<String, dynamic>;
    return (
      [for (final e in (j['list'] as List? ?? [])) AppNotification.fromJson(e)],
      (j['unread'] as num?)?.toInt() ?? 0,
    );
  }

  Future<Map<String, dynamic>> linkCreate(
    String pid,
    String scope, {
    int expiresAt = 0,
  }) async =>
      (await post('/projects/$pid/links', {
        'scope': scope,
        'expiresAt': expiresAt,
      })) as Map<String, dynamic>;

  Future<List<ShareLink>> projectLinks(String pid) async => [
        for (final e in (await get('/projects/$pid/links')) as List)
          ShareLink.fromJson(e),
      ];

  Future<void> linkRevoke(String pid, String lid) =>
      del('/projects/$pid/links/$lid');

  Future<Map<String, dynamic>> linkResolve(String token) async =>
      (await get('/link/$token')) as Map<String, dynamic>;

  String linkFileUrl(String token, String path) =>
      '$baseUrl/api/link/$token/file?path=${Uri.encodeComponent(path)}';

  Future<int> notificationsUnread() async {
    final j = await get('/notifications?limit=1') as Map<String, dynamic>;
    return (j['unread'] as num?)?.toInt() ?? 0;
  }

  Future<void> notificationRead(String id) =>
      post('/notifications/$id/read', {});

  Future<void> notificationUnread(String id) =>
      post('/notifications/$id/unread', {});

  Future<void> notificationDelete(String id) => del('/notifications/$id');

  Future<void> notificationsDeleteAll() => del('/notifications');

  Future<void> notificationsReadAll() => post('/notifications/read-all', {});

  Future<List<Invite>> invites() async => [
        for (final e in (await get('/invites')) as List) Invite.fromJson(e),
      ];

  Future<String> inviteCreate(
    String role, {
    String username = '',
    String name = '',
  }) async =>
      '${(await post('/invites', {
            'role': role,
            'username': username,
            'name': name
          }))['code']}';

  Future<void> inviteRevoke(String id) => del('/invites/$id');

  Future<Map<String, dynamic>> inviteGet(String code) async =>
      Map<String, dynamic>.from(await get('/invites/$code'));

  Future<void> inviteRedeem(
    String code,
    String username,
    String name,
    String password,
  ) async =>
      _session(
        Map<String, dynamic>.from(
          await post('/invites/$code/redeem', {
            'username': username,
            'name': name,
            'password': password,
          }),
        ),
      );

  Future<List<AuditEntry>> audit({
    String scope = 'account',
    int limit = 200,
    int offset = 0,
    String action = '',
    String actor = '',
    int from = 0,
    int to = 0,
  }) async =>
      [
        for (final e in (await get('/audit', {
          'scope': scope,
          'limit': '$limit',
          'offset': '$offset',
          'action': action,
          'actor': actor,
          'from': '$from',
          'to': '$to',
        })) as List)
          AuditEntry.fromJson(e),
      ];

  Future<List<RenderNode>> nodes() async => [
        for (final e in (await get('/nodes')) as List) RenderNode.fromJson(e),
      ];

  Future<Map<String, dynamic>> createNode(String name) async =>
      Map<String, dynamic>.from(await post('/nodes', {'name': name}));

  Future<void> setNodeDisabled(String id, bool disabled) =>
      patch('/nodes/$id', {'disabled': disabled});

  Future<void> deleteNode(String id) => del('/nodes/$id');
}
