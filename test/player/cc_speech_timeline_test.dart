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

  test(
    'Chinese and AI Chinese CC keep standalone English through speech history',
    () {
      final cues = CcSpeechCue.fromBilibili([
        {'from': 0, 'to': 1, 'content': '這是 OpenAI'},
        {'from': 1, 'to': 2, 'content': 'OpenAI'},
        {'from': 2, 'to': 3, 'content': "Let's start with GPT-5."},
        {'from': 3, 'to': 4, 'content': 'Yes!'},
        {'from': 4, 'to': 5, 'content': 'Yes 是肯定的回答'},
      ], preferChinese: true);
      for (final language in ['zh-Hans', 'ai-zh']) {
        spoken.clear();
        timeline = CcSpeechTimeline(
          speak: (text, _) => spoken.add(text),
          append: (text) => spoken.add('+$text'),
          stop: () {},
        );
        timeline.setTrack(cues, language);
        for (final ms in [0, 1000, 1600, 2000, 3000, 4000]) {
          tick(ms);
        }
        timeline.silence();
        tick(2100);
        expect(spoken, [
          '這是 OpenAI',
          'OpenAI',
          "Let's start with GPT-5.",
          'Yes!',
          'Yes 是肯定的回答',
          "Let's start with GPT-5.",
        ]);
      }
    },
  );

  test(
    'translations on separate lines or overlapping timestamps stay silent',
    () {
      final cues = CcSpeechCue.fromBilibili([
        {'from': 0, 'to': 1, 'content': 'Hello\n你好'},
        {'from': 1, 'to': 2, 'content': '早安<br/>Good morning'},
        {'from': 2, 'to': 3, 'content': r'Goodbye\N再見'},
        {'from': 3.05, 'to': 5.2, 'content': 'Do you have any...'},
        {'from': 3.2, 'to': 5, 'content': '請問您有沒有……'},
      ], preferChinese: true);
      expect(cues.map((c) => c.text), ['你好', '早安', '再見', '請問您有沒有……']);
    },
  );

  test('allow small time rounding overlaps without losing English', () {
    final cues = CcSpeechCue.fromBilibili([
      {'from': 1.95, 'to': 3.04, 'content': 'What is AI?'},
      {'from': 0, 'to': 2, 'content': '提問'},
      {'from': 3, 'to': 4, 'content': '下一個問題'},
    ], preferChinese: true);
    expect(cues.map((c) => (c.startMs, c.endMs, c.text)), [
      (0, 2000, '提問'),
      (2000, 3000, 'What is AI?'),
      (3000, 4000, '下一個問題'),
    ]);
  });

  test(
    'English-only tracks and non-Latin rows do not displace Chinese OCR',
    () {
      expect(
        CcSpeechCue.fromBilibili([
          {'from': 0, 'to': 1, 'content': 'English only'},
        ], preferChinese: true).isEmpty,
        true,
      );
      final cues = CcSpeechCue.fromBilibili([
        {'from': 0, 'to': 1, 'content': '測試'},
        {'from': 1, 'to': 2, 'content': '123...'},
        {'from': 2, 'to': 3, 'content': '東京へ AI'},
      ], preferChinese: true);
      expect(cues.single.text, '測試');
    },
  );
}
