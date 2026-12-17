import 'package:PiliPlus/plugin/pl_player/utils/cc_speech_timeline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final spoken = <String>[];
  late CcSpeechTimeline timeline;

  setUp(() {
    spoken.clear();
    timeline = CcSpeechTimeline(
      speak: (text, language) => spoken.add('$language: $text'),
      stop: () => spoken.add('stop'),
    );
  });

  void tick(int ms, {bool playing = true}) =>
      timeline.update(Duration(milliseconds: ms), playing: playing);

  test('parse finite times and ignore invalid or empty caption entries', () {
    final cues = CcSpeechCue.fromBilibili([
      {'from': 2, 'to': 3, 'content': '  下一句\n換行  '},
      {'from': 0.125, 'to': 0.925, 'content': '第一句'},
      {'from': 1, 'to': 2, 'content': '  '},
      {'from': 1, 'to': 0, 'content': 'bad range'},
      {'from': double.nan, 'to': 1, 'content': 'bad time'},
      {'from': '1', 'to': 2, 'content': 'bad type'},
      'malformed cue',
    ]);
    expect(
      cues.map((c) => (c.startMs, c.endMs, c.text)),
      [(125, 925, '第一句'), (2000, 3000, '下一句 換行')],
    );
  });

  test('reads once per cue, at millisecond boundaries, and stops in gaps', () {
    timeline.setTrack(const [
      CcSpeechCue(125, 925, '第一句'),
      CcSpeechCue(2000, 3000, '下一句'),
    ], 'zh-TW');

    tick(124);
    tick(125);
    tick(900);
    tick(925);
    tick(1000);
    tick(2000);
    expect(spoken, ['zh-TW: 第一句', 'stop', 'zh-TW: 下一句']);
  });

  test('pause/buffer, forward seek, rewind and track change discard old speech',
      () {
    timeline.setTrack(const [
      CcSpeechCue(0, 1000, '早'),
      CcSpeechCue(1000, 2000, '略過'),
      CcSpeechCue(2000, 3000, '晚'),
    ], 'zh-TW');
    tick(200);
    tick(500, playing: false);
    tick(2200);
    timeline.silence();
    tick(300);
    timeline.setTrack(const [CcSpeechCue(0, 1000, 'first')], 'en');
    tick(400);

    expect(spoken, [
      'zh-TW: 早', 'stop', 'zh-TW: 晚', 'stop', 'zh-TW: 早', 'stop',
      'en: first',
    ]);
  });

  test('overlapping cues keep still-active text, with no duplicate line', () {
    timeline.setTrack(const [
      CcSpeechCue(0, 4000, 'background'),
      CcSpeechCue(500, 1000, 'dialogue'),
      CcSpeechCue(600, 800, 'dialogue'),
    ], 'en');
    tick(10);
    tick(600);
    tick(850);
    tick(1000);
    tick(4000);
    expect(spoken, [
      'en: background', 'en: background。dialogue', 'en: background', 'stop',
    ]);
  });

  test('empty track (or turning off) stops without any fallback recognition',
      () {
    timeline.setTrack(const [CcSpeechCue(0, 1000, 'caption')], 'en');
    tick(500);
    timeline.setTrack(const [], '');
    tick(600);
    expect(spoken, ['en: caption', 'stop']);
  });
}
