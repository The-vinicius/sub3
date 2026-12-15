import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sub3/app/ui/subtitle_player_screen.dart';

class _FakeAudioPlayer extends Fake implements AudioPlayer {
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<PlayerState> _stateController =
      StreamController<PlayerState>.broadcast();

  int pauseCalls = 0;
  int resumeCalls = 0;
  PlayerState currentState = PlayerState.paused;

  @override
  Stream<Duration> get onPositionChanged => _positionController.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => _stateController.stream;

  @override
  Future<void> setSource(Source source) async {}

  @override
  Future<Duration?> getDuration() async => const Duration(seconds: 30);

  @override
  Future<void> pause() async {
    pauseCalls++;
    currentState = PlayerState.paused;
    _stateController.add(currentState);
  }

  @override
  Future<void> resume() async {
    resumeCalls++;
    currentState = PlayerState.playing;
    _stateController.add(currentState);
  }

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> dispose() async {
    await _positionController.close();
    await _stateController.close();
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
    final fakePlayer = _FakeAudioPlayer();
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

    expect(fakePlayer.resumeCalls, 0);
    expect(fakePlayer.pauseCalls, 0);

    // Space resumes when not playing
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(fakePlayer.resumeCalls, 1);
    expect(fakePlayer.pauseCalls, 0);

    // Space pauses when playing
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(fakePlayer.resumeCalls, 1);
    expect(fakePlayer.pauseCalls, 1);

    // Space resumes again
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(fakePlayer.resumeCalls, 2);
    expect(fakePlayer.pauseCalls, 1);
  });

  testWidgets('Space key repeat does not toggle repeatedly', (
    WidgetTester tester,
  ) async {
    final fakePlayer = _FakeAudioPlayer();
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
    expect(fakePlayer.resumeCalls, 1);

    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(fakePlayer.resumeCalls, 1);
    expect(fakePlayer.pauseCalls, 0);

    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
  });

  testWidgets('Space key works even when a button has focus', (
    WidgetTester tester,
  ) async {
    final fakePlayer = _FakeAudioPlayer();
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

    expect(fakePlayer.resumeCalls, 1);
    expect(find.text('+0.0s'), findsOneWidget);
  });

  testWidgets('Space key does not toggle playback while dialog TextField is open', (
    WidgetTester tester,
  ) async {
    final fakePlayer = _FakeAudioPlayer();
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

    expect(fakePlayer.resumeCalls, 0);
    expect(fakePlayer.pauseCalls, 0);
  });
}
