import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'youtube_embed.dart';

// coverage:ignore-start
class NativeYouTubeEmbed extends StatefulWidget {
  final String videoId;
  const NativeYouTubeEmbed({super.key, required this.videoId});

  @override
  State<NativeYouTubeEmbed> createState() => _NativeYouTubeEmbedState();
}

class _NativeYouTubeEmbedState extends State<NativeYouTubeEmbed> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..loadRequest(Uri.parse(youTubeEmbedUrl(widget.videoId)),
          headers: youTubeEmbedHeaders);
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);
}
// coverage:ignore-end
