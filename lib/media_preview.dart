import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'main.dart';
import 'platform.dart';
import 'util.dart';

/// In-app preview modal for images and playable media. On web the player is a
/// native <video>/<audio> element streaming through Range requests; elsewhere
/// the native video player streams the same URL with the session bearer token.
class MediaPreview extends StatefulWidget {
  final String projectId, name, path;
  const MediaPreview(
      {super.key,
      required this.projectId,
      required this.name,
      required this.path});

  static Future<void> show(BuildContext context, String pid, FileEntry e) =>
      showDialog(
          context: context,
          builder: (_) =>
              MediaPreview(projectId: pid, name: e.name, path: e.path));

  @override
  State<MediaPreview> createState() => _MediaPreviewState();
}

class _MediaPreviewState extends State<MediaPreview> {
  var _aspectRatio = 16 / 9;

  void _setAspectRatio(double ratio) {
    if ((_aspectRatio - ratio).abs() < 0.001) return;
    setState(() => _aspectRatio = ratio);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final url = Api.i.downloadUrl(widget.projectId, widget.path);
    final playable = playableMedia(widget.name);
    final audio = playable && audioMedia(widget.name);
    final Widget body;
    if (playable) {
      final player = mediaPlayer(url,
          audio: audio,
          openLabel: l10n.openExternally,
          onAspectRatio: _setAspectRatio);
      body = audio
          ? SizedBox(height: 88, width: double.infinity, child: player)
          : AspectRatio(aspectRatio: _aspectRatio, child: player);
    } else {
      body = Image.network(url,
          headers: Api.i.imageHeaders,
          fit: BoxFit.contain,
          loadingBuilder: (_, child, progress) => progress == null
              ? child
              : const Padding(
                  padding: EdgeInsets.all(48),
                  child: CircularProgressIndicator()),
          errorBuilder: (_, __, ___) => const Padding(
              padding: EdgeInsets.all(24),
              child: Icon(Icons.broken_image_outlined)));
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: LayoutBuilder(builder: (_, constraints) {
                const headerHeight = 56.0;
                final mediaHeight = constraints.maxHeight.isFinite
                    ? math.max(0.0, constraints.maxHeight - headerHeight)
                    : double.infinity;
                final width = !playable || audio
                    ? constraints.maxWidth
                    : math.min(
                        constraints.maxWidth, mediaHeight * _aspectRatio);
                return SizedBox(
                  width: width,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(widget.name,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall),
                      ),
                      IconButton(
                        icon: const Icon(Icons.download_outlined),
                        tooltip: l10n.download,
                        onPressed: () async {
                          try {
                            await openExternal(Api.i.downloadUrl(
                                widget.projectId, widget.path,
                                dl: true));
                          } catch (e) {
                            if (context.mounted) snack(context, e);
                          }
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: l10n.close,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Flexible(child: body),
                  ]),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
