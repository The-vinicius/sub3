import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:sub3/app/ui/subtitle_player_screen.dart';

class _FakePlayerStream extends Fake implements PlayerStream {
  @override
  final Stream<bool> playing;
  @override
  final Stream<Duration> position;
  @override
  final Stream<Duration> duration;

  _FakePlayerStream({
    required this.playing,
    required this.position,
    required this.duration,
  });
}

class _FakePlayer extends Fake implements Player {
  final StreamController<bool> _playingController =
      StreamController<bool>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();

  @override
  late final PlayerStream stream = _FakePlayerStream(
    playing: _playingController.stream,
    position: _positionController.stream,
    duration: _durationController.stream,
  );

  int pauseCalls = 0;
  int playCalls = 0;
  double rate = 1.0;
  final List<double> setRateCalls = [];
  bool isPlaying = false;

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    _durationController.add(const Duration(seconds: 30));
    isPlaying = play;
    _playingController.add(play);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    isPlaying = false;
    _playingController.add(false);
  }

  @override
  Future<void> play() async {
    playCalls++;
    isPlaying = true;
    _playingController.add(true);
  }

  @override
  Future<void> seek(Duration duration) async {}

  @override
  Future<void> setRate(double rate) async {
    this.rate = rate;
    setRateCalls.add(rate);
  }

  @override
  Future<void> dispose() async {
    await _playingController.close();
    await _positionController.close();
    await _durationController.close();
  }
}

void main() {
  late Directory tempDir;
  late File srtFile;
  late File audioFile;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sub3_player_test_');
    srtFile = File('${tempDir.path}/sample.srt')..writeAsStringSync(
      '1\n00:00:00,000 --> 00:00:02,000\nHello world\n',
    );
    audioFile = File('${tempDir.path}/sample.mp3')..writeAsBytesSync([]);
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('Space key toggles play and pause', (WidgetTester tester) async {
    final fakePlayer = _FakePlayer();
    addTearDown(fakePlayer.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: SubtitlePlayerScreen(
          subtitleFile: srtFile,
          audioFile: audioFile,
          player: fakePlayer,
        ),
      ),
    );
    await tester.pump();

    expect(fakePlayer.playCalls, 0);
    expect(fakePlayer.pauseCalls, 0);

    // Space starts playback when paused
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(fakePlayer.playCalls, 1);
    expect(fakePlayer.pauseCalls, 0);

    // Space pauses when playing
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(fakePlayer.playCalls, 1);
    expect(fakePlayer.pauseCalls, 1);

    // Space starts playback again
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(fakePlayer.playCalls, 2);
    expect(fakePlayer.pauseCalls, 1);
  });

  testWidgets('Space key repeat does not toggle repeatedly', (
    WidgetTester tester,
  ) async {
    final fakePlayer = _FakePlayer();
    addTearDown(fakePlayer.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: SubtitlePlayerScreen(
          subtitleFile: srtFile,
          audioFile: audioFile,
          player: fakePlayer,
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(fakePlayer.playCalls, 1);

    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(fakePlayer.playCalls, 1);
    expect(fakePlayer.pauseCalls, 0);

    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
  });

  testWidgets('Space key works even when a button has focus', (
    WidgetTester tester,
  ) async {
    final fakePlayer = _FakePlayer();
    addTearDown(fakePlayer.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: SubtitlePlayerScreen(
          subtitleFile: srtFile,
          audioFile: audioFile,
          player: fakePlayer,
        ),
      ),
    );
    await tester.pump();

    // Move focus to the -1s TextButton
    final minusOneFinder = find.text('-1s');
    final buttonFocus = Focus.of(tester.element(minusOneFinder));
    buttonFocus.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    expect(fakePlayer.playCalls, 1);
    expect(find.text('+0.0s'), findsOneWidget);
  });

  testWidgets('Space key does not toggle playback while dialog TextField is open', (
    WidgetTester tester,
  ) async {
    final fakePlayer = _FakePlayer();
    addTearDown(fakePlayer.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: SubtitlePlayerScreen(
          subtitleFile: srtFile,
          audioFile: audioFile,
          player: fakePlayer,
        ),
      ),
    );
    await tester.pump();

    final controller = TextEditingController();
    addTearDown(controller.dispose);
    showDialog<void>(
      context: tester.element(find.byType(Scaffold)),
      builder:
          (_) => AlertDialog(
            content: TextField(controller: controller, autofocus: true),
          ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    expect(fakePlayer.playCalls, 0);
    expect(fakePlayer.pauseCalls, 0);
  });

  testWidgets('Speed button increases and cycles playback rate', (
    WidgetTester tester,
  ) async {
    final fakePlayer = _FakePlayer();
    addTearDown(fakePlayer.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: SubtitlePlayerScreen(
          subtitleFile: srtFile,
          audioFile: audioFile,
          player: fakePlayer,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('1.0x'), findsOneWidget);

    await tester.tap(find.text('1.0x'));
    await tester.pump();
    expect(find.text('1.25x'), findsOneWidget);
    expect(fakePlayer.rate, 1.25);

    await tester.tap(find.text('1.25x'));
    await tester.pump();
    expect(find.text('1.5x'), findsOneWidget);
    expect(fakePlayer.rate, 1.5);

    await tester.tap(find.text('1.5x'));
    await tester.pump();
    expect(find.text('1.75x'), findsOneWidget);
    expect(fakePlayer.rate, 1.75);

    await tester.tap(find.text('1.75x'));
    await tester.pump();
    expect(find.text('2.0x'), findsOneWidget);
    expect(fakePlayer.rate, 2.0);

    await tester.tap(find.text('2.0x'));
    await tester.pump();
    expect(find.text('0.5x'), findsOneWidget);
    expect(fakePlayer.rate, 0.5);

    // Long press resets back to 1.0x
    await tester.longPress(find.text('0.5x'));
    await tester.pump();
    expect(find.text('1.0x'), findsOneWidget);
    expect(fakePlayer.rate, 1.0);
  });

  testWidgets('Playback rate is re-applied when resuming audio', (
    WidgetTester tester,
  ) async {
    final fakePlayer = _FakePlayer();
    addTearDown(fakePlayer.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: SubtitlePlayerScreen(
          subtitleFile: srtFile,
          audioFile: audioFile,
          player: fakePlayer,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('1.0x'));
    await tester.pump();
    expect(fakePlayer.setRateCalls, [1.25]);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    expect(fakePlayer.playCalls, 1);
    expect(fakePlayer.setRateCalls, [1.25, 1.25]);
  });
}
