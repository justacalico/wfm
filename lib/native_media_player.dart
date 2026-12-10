import 'dart:async';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:fvp/fvp.dart' as fvp;
import 'package:video_player/video_player.dart';

import 'l10n/app_localizations.dart';

abstract class NativePlayback {
  bool get playing;
  Duration get position;
  Duration get duration;
  double get volume;
  Stream<bool> get playingChanges;
  Stream<Duration> get positionChanges;
  Stream<Duration> get durationChanges;
  Stream<double> get volumeChanges;
  Stream<double> get videoAspectRatioChanges;
  Stream<String> get errors;
  Widget get videoWidget;
  Future<void> open();
  Future<void> playOrPause();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> dispose();
}

typedef NativePlaybackFactory = NativePlayback Function(
    String url, Map<String, String> headers, bool audio);

NativePlaybackFactory? nativePlaybackFactoryForTesting;

// coverage:ignore-start
class VideoPlayerPlayback implements NativePlayback {
  static bool _registered = false;

  final VideoPlayerController _controller;
  final ChewieController? _chewie;
  final _playingCtl = StreamController<bool>.broadcast();
  final _positionCtl = StreamController<Duration>.broadcast();
  final _durationCtl = StreamController<Duration>.broadcast();
  final _volumeCtl = StreamController<double>.broadcast();
  final _videoAspectRatioCtl = StreamController<double>.broadcast();
  final _errorCtl = StreamController<String>.broadcast();
  var _videoAspectRatio = 16 / 9;

  factory VideoPlayerPlayback.create(
      String url, Map<String, String> headers, bool audio) {
    if (!_registered) {
      fvp.registerWith();
      _registered = true;
    }
    final controller =
        VideoPlayerController.networkUrl(Uri.parse(url), httpHeaders: headers);
    return VideoPlayerPlayback._(
      controller,
      audio
          ? null
          : ChewieController(
              videoPlayerController: controller,
              showOptions: false,
              allowCasting: false,
              allowPlaybackSpeedChanging: false,
            ),
    );
  }

  VideoPlayerPlayback._(this._controller, this._chewie) {
    _controller.addListener(_forwardValue);
  }

  void _forwardValue() {
    final value = _controller.value;
    _playingCtl.add(value.isPlaying);
    _positionCtl.add(value.position);
    _durationCtl.add(value.duration);
    _volumeCtl.add(value.volume * 100);
    if (value.isInitialized) {
      var aspectRatio = value.aspectRatio;
      if (value.rotationCorrection % 180 != 0) aspectRatio = 1 / aspectRatio;
      if ((aspectRatio - _videoAspectRatio).abs() > 0.0001) {
        _videoAspectRatio = aspectRatio;
        _videoAspectRatioCtl.add(aspectRatio);
      }
    }
    if (value.hasError) {
      _errorCtl.add(value.errorDescription ?? 'playback error');
    }
  }

  @override
  bool get playing => _controller.value.isPlaying;

  @override
  Duration get position => _controller.value.position;

  @override
  Duration get duration => _controller.value.duration;

  @override
  double get volume => _controller.value.volume * 100;

  @override
  Stream<bool> get playingChanges => _playingCtl.stream;

  @override
  Stream<Duration> get positionChanges => _positionCtl.stream;

  @override
  Stream<Duration> get durationChanges => _durationCtl.stream;

  @override
  Stream<double> get volumeChanges => _volumeCtl.stream;

  @override
  Stream<double> get videoAspectRatioChanges => _videoAspectRatioCtl.stream;

  @override
  Stream<String> get errors => _errorCtl.stream;

  @override
  Widget get videoWidget => Chewie(controller: _chewie!);

  @override
  Future<void> open() => _controller.initialize();

  @override
  Future<void> playOrPause() =>
      _controller.value.isPlaying ? _controller.pause() : _controller.play();

  @override
  Future<void> seek(Duration position) => _controller.seekTo(position);

  @override
  Future<void> setVolume(double volume) =>
      _controller.setVolume((volume / 100).clamp(0.0, 1.0));

  @override
  Future<void> dispose() async {
    _controller.removeListener(_forwardValue);
    _chewie?.dispose();
    await _controller.dispose();
    await _playingCtl.close();
    await _positionCtl.close();
    await _durationCtl.close();
    await _volumeCtl.close();
    await _videoAspectRatioCtl.close();
    await _errorCtl.close();
  }
}
// coverage:ignore-end

class NativeMediaPlayer extends StatefulWidget {
  final String url, openLabel;
  final bool audio;
  final Map<String, String> headers;
  final Future<void> Function() openExternally;
  final void Function(double aspectRatio)? onAspectRatio;

  const NativeMediaPlayer({
    super.key,
    required this.url,
    required this.audio,
    required this.openLabel,
    required this.headers,
    required this.openExternally,
    this.onAspectRatio,
  });

  @override
  State<NativeMediaPlayer> createState() => _NativeMediaPlayerState();
}

class _NativeMediaPlayerState extends State<NativeMediaPlayer> {
  NativePlayback? _playback;
  StreamSubscription<String>? _errorSub;
  StreamSubscription<double>? _aspectRatioSub;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    try {
      final playback = (nativePlaybackFactoryForTesting ??
          VideoPlayerPlayback.create)(widget.url, widget.headers, widget.audio);
      _playback = playback;
      _errorSub = playback.errors.listen((_) => _fail());
      _aspectRatioSub = playback.videoAspectRatioChanges.listen((ratio) {
        widget.onAspectRatio?.call(ratio);
      });
      unawaited(playback.open().catchError((_) => _fail()));
    } catch (_) {
      _failed = true;
    }
  }

  void _fail() {
    if (mounted) setState(() => _failed = true);
  }

  @override
  void dispose() {
    final sub = _errorSub;
    if (sub != null) unawaited(sub.cancel());
    final aspectRatioSub = _aspectRatioSub;
    if (aspectRatioSub != null) unawaited(aspectRatioSub.cancel());
    final playback = _playback;
    if (playback != null) unawaited(playback.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playback = _playback;
    if (_failed || playback == null) {
      return _PlaybackFallback(
          openLabel: widget.openLabel, openExternally: widget.openExternally);
    }
    return widget.audio
        ? NativeAudioControls(playback: playback)
        : playback.videoWidget;
  }
}

class _PlaybackFallback extends StatelessWidget {
  final String openLabel;
  final Future<void> Function() openExternally;

  const _PlaybackFallback(
      {required this.openLabel, required this.openExternally});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.error_outline, size: 28),
        Text(l10n.playbackError,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall),
        TextButton.icon(
          onPressed: openExternally,
          icon: const Icon(Icons.play_circle_outline),
          label: Text(openLabel),
        ),
      ]),
    );
  }
}

class NativeAudioControls extends StatefulWidget {
  final NativePlayback playback;

  const NativeAudioControls({super.key, required this.playback});

  @override
  State<NativeAudioControls> createState() => _NativeAudioControlsState();
}

class _NativeAudioControlsState extends State<NativeAudioControls> {
  final _subs = <StreamSubscription<dynamic>>[];
  late bool _playing = widget.playback.playing;
  late Duration _position = widget.playback.position;
  late Duration _duration = widget.playback.duration;
  late double _volume = widget.playback.volume;

  @override
  void initState() {
    super.initState();
    _listen(widget.playback.playingChanges, (v) => _playing = v);
    _listen(widget.playback.positionChanges, (v) => _position = v);
    _listen(widget.playback.durationChanges, (v) => _duration = v);
    _listen(widget.playback.volumeChanges, (v) => _volume = v);
  }

  void _listen<T>(Stream<T> stream, void Function(T) update) {
    _subs.add(stream.listen((v) {
      if (mounted) setState(() => update(v));
    }));
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final totalMs = _duration.inMilliseconds;
    final maxMs = totalMs <= 0 ? 1 : totalMs;
    final posMs =
        totalMs <= 0 ? 0 : _position.inMilliseconds.clamp(0, totalMs).toInt();
    final volume = _volume.clamp(0.0, 100.0).toDouble();
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      SizedBox(
        height: 36,
        child: Row(children: [
          IconButton(
            tooltip: _playing ? l10n.pause : l10n.play,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            onPressed: () => unawaited(widget.playback.playOrPause()),
            icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
          ),
          Expanded(
            child: Slider(
              value: posMs.toDouble(),
              max: maxMs.toDouble(),
              onChanged: totalMs <= 0
                  ? null
                  : (v) => unawaited(
                      widget.playback.seek(Duration(milliseconds: v.round()))),
            ),
          ),
          Text(
              '${mediaTime(Duration(milliseconds: posMs))} / ${mediaTime(_duration)}'),
        ]),
      ),
      SizedBox(
        height: 36,
        child: Row(children: [
          IconButton(
            tooltip: volume == 0 ? l10n.unmute : l10n.mute,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            onPressed: () =>
                unawaited(widget.playback.setVolume(volume == 0 ? 100 : 0)),
            icon: Icon(volume == 0 ? Icons.volume_off : Icons.volume_up),
          ),
          Expanded(
            child: Slider(
              value: volume,
              max: 100,
              onChanged: (v) => unawaited(widget.playback.setVolume(v)),
            ),
          ),
        ]),
      ),
    ]);
  }
}

String mediaTime(Duration d) {
  final seconds = d.inSeconds;
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  final mm = h == 0 ? '$m' : m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  return h == 0 ? '$mm:$ss' : '$h:$mm:$ss';
}
