import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wfm/native_media_player.dart';
import 'package:wfm/platform.dart';

import 'helpers.dart';

class FakeNativePlayback implements NativePlayback {
  final playingCtl = StreamController<bool>.broadcast();
  final positionCtl = StreamController<Duration>.broadcast();
  final durationCtl = StreamController<Duration>.broadcast();
  final volumeCtl = StreamController<double>.broadcast();
  final videoAspectRatioCtl = StreamController<double>.broadcast();
  final errorCtl = StreamController<String>.broadcast();
  final Widget video = const ColoredBox(
      key: Key('native-video'), color: Colors.black, child: SizedBox.expand());

  bool failOpen = false;
  bool disposed = false;
  bool playingNow = false;
  Duration positionNow = Duration.zero;
  Duration durationNow = const Duration(minutes: 1, seconds: 5);
  double volumeNow = 100;
  int openCalls = 0;
  int playPauseCalls = 0;
  Duration? sought;
  double? volumeSet;

  @override
  bool get playing => playingNow;

  @override
  Duration get position => positionNow;

  @override
  Duration get duration => durationNow;

  @override
  double get volume => volumeNow;

  @override
  Stream<bool> get playingChanges => playingCtl.stream;

  @override
  Stream<Duration> get positionChanges => positionCtl.stream;

  @override
  Stream<Duration> get durationChanges => durationCtl.stream;

  @override
  Stream<double> get volumeChanges => volumeCtl.stream;

  @override
  Stream<double> get videoAspectRatioChanges => videoAspectRatioCtl.stream;

  @override
  Stream<String> get errors => errorCtl.stream;

  @override
  Widget get videoWidget => video;

  @override
  Future<void> open() async {
    openCalls++;
    if (failOpen) throw StateError('open failed');
  }

  @override
  Future<void> playOrPause() async {
    playPauseCalls++;
    playingNow = !playingNow;
    playingCtl.add(playingNow);
  }

  @override
  Future<void> seek(Duration position) async {
    sought = position;
    positionNow = position;
    positionCtl.add(position);
  }

  @override
  Future<void> setVolume(double volume) async {
    volumeSet = volume;
    volumeNow = volume;
    volumeCtl.add(volume);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await playingCtl.close();
    await positionCtl.close();
    await durationCtl.close();
    await volumeCtl.close();
    await videoAspectRatioCtl.close();
    await errorCtl.close();
  }
}

void main() {
  setUp(() {
    nativePlaybackFactoryForTesting = null;
    mediaPlayerForTesting = null;
    openExternalForTesting = null;
  });

  tearDown(() {
    nativePlaybackFactoryForTesting = null;
    mediaPlayerForTesting = null;
    openExternalForTesting = null;
  });

  testWidgets('mediaPlayer creates native playback with auth headers',
      (t) async {
    final api = installApi();
    api.sessionToken = 'secret';
    late String url;
    late Map<String, String> headers;
    late bool audio;
    final playback = FakeNativePlayback();
    nativePlaybackFactoryForTesting = (u, h, a) {
      url = u;
      headers = h;
      audio = a;
      return playback;
    };
    await t.pumpWidget(testApp(Scaffold(
        body: mediaPlayer('http://media/clip.mp4',
            audio: false, openLabel: 'Open'))));
    await settle(t);
    expect(url, 'http://media/clip.mp4');
    expect(headers, {'authorization': 'Bearer secret'});
    expect(audio, isFalse);
    expect(playback.openCalls, 1);
    expect(find.byKey(const Key('native-video')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await settle(t);
    expect(playback.disposed, isTrue);
  });

  testWidgets('video aspect ratio changes are forwarded', (t) async {
    var ratio = 0.0;
    final playback = FakeNativePlayback();
    nativePlaybackFactoryForTesting = (_, __, ___) => playback;
    await t.pumpWidget(testApp(Scaffold(
        body: NativeMediaPlayer(
            url: 'http://media/clip.mp4',
            audio: false,
            openLabel: 'Open',
            headers: const {},
            openExternally: () async {},
            onAspectRatio: (v) => ratio = v))));
    await settle(t);
    playback.videoAspectRatioCtl.add(1);
    await settle(t);
    expect(ratio, 1);
  });

  testWidgets('audio controls play seek format time and change volume',
      (t) async {
    final playback = FakeNativePlayback()
      ..positionNow = const Duration(seconds: 5)
      ..volumeNow = 50;
    nativePlaybackFactoryForTesting = (_, __, ___) => playback;
    await t.pumpWidget(testApp(Scaffold(
        body: SizedBox(
            height: 88,
            child: mediaPlayer('http://media/song.mp3',
                audio: true, openLabel: 'Open')))));
    await settle(t);
    expect(find.text('0:05 / 1:05'), findsOneWidget);
    expect(find.byTooltip('Play'), findsOneWidget);
    await t.tap(find.byTooltip('Play'));
    await settle(t);
    expect(playback.playPauseCalls, 1);
    expect(find.byTooltip('Pause'), findsOneWidget);

    final seek = t.widget<Slider>(find.byType(Slider).first);
    seek.onChanged!(30000);
    await settle(t);
    expect(playback.sought, const Duration(seconds: 30));
    expect(find.text('0:30 / 1:05'), findsOneWidget);

    playback.positionCtl.add(const Duration(seconds: 61));
    await settle(t);
    expect(find.text('1:01 / 1:05'), findsOneWidget);
    playback.durationCtl.add(const Duration(hours: 1, minutes: 2, seconds: 3));
    await settle(t);
    expect(find.text('1:01 / 1:02:03'), findsOneWidget);

    final volume = t.widget<Slider>(find.byType(Slider).last);
    volume.onChanged!(25);
    await settle(t);
    expect(playback.volumeSet, 25);
    await t.tap(find.byTooltip('Mute'));
    await settle(t);
    expect(playback.volumeSet, 0);
    expect(find.byTooltip('Unmute'), findsOneWidget);
    await t.tap(find.byTooltip('Unmute'));
    await settle(t);
    expect(playback.volumeSet, 100);
  });

  testWidgets('zero duration disables seeking and positions clamp', (t) async {
    final playback = FakeNativePlayback()
      ..positionNow = const Duration(seconds: 20)
      ..durationNow = Duration.zero;
    nativePlaybackFactoryForTesting = (_, __, ___) => playback;
    await t.pumpWidget(testApp(Scaffold(
        body: NativeMediaPlayer(
            url: 'http://media/song.mp3',
            audio: true,
            openLabel: 'Open',
            headers: const {},
            openExternally: () async {}))));
    await settle(t);
    final slider = t.widget<Slider>(find.byType(Slider).first);
    expect(slider.onChanged, isNull);
    expect(find.text('0:00 / 0:00'), findsOneWidget);
  });

  testWidgets('open failure shows the external fallback', (t) async {
    var opened = '';
    openExternalForTesting = (u) => opened = u;
    final playback = FakeNativePlayback()..failOpen = true;
    nativePlaybackFactoryForTesting = (_, __, ___) => playback;
    await t.pumpWidget(testApp(Scaffold(
        body: mediaPlayer('http://media/clip.mp4',
            audio: false, openLabel: 'Open'))));
    await settle(t);
    expect(find.text("Couldn't play this file."), findsOneWidget);
    await t.tap(find.text('Open'));
    await settle(t);
    expect(opened, 'http://media/clip.mp4');
  });

  testWidgets('playback errors and factory errors show the fallback',
      (t) async {
    final playback = FakeNativePlayback();
    nativePlaybackFactoryForTesting = (_, __, ___) => playback;
    await t.pumpWidget(testApp(Scaffold(
        body: NativeMediaPlayer(
            url: 'http://media/clip.mp4',
            audio: false,
            openLabel: 'Open',
            headers: const {},
            openExternally: () async {}))));
    await settle(t);
    expect(find.byKey(const Key('native-video')), findsOneWidget);
    playback.errorCtl.add('decode failed');
    await settle(t);
    expect(find.text("Couldn't play this file."), findsOneWidget);

    nativePlaybackFactoryForTesting = (_, __, ___) => throw StateError('bad');
    await t.pumpWidget(testApp(Scaffold(
        body: NativeMediaPlayer(
            key: const Key('factory-error'),
            url: 'http://media/clip.mp4',
            audio: false,
            openLabel: 'Open',
            headers: const {},
            openExternally: () async {}))));
    await settle(t);
    expect(find.text("Couldn't play this file."), findsOneWidget);
  });

  test('mediaTime formats minutes and hours', () {
    expect(mediaTime(Duration.zero), '0:00');
    expect(mediaTime(const Duration(seconds: 5)), '0:05');
    expect(mediaTime(const Duration(minutes: 12, seconds: 3)), '12:03');
    expect(
        mediaTime(const Duration(hours: 2, minutes: 4, seconds: 5)), '2:04:05');
  });
}
