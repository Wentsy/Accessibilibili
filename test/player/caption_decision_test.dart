import 'package:PiliPlus/plugin/pl_player/utils/caption_decision.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unchanged subtitle with a noisy speaker name is read once', () {
    final d = CaptionDecision();
    const line = 'Thariq：我刚才旁听了一会';
    d.observe(line, .9);
    expect(d.flush(), line);
    for (final text in [
      'Tharig：我刚才旁听了一会',
      'Thari 我刚才旁听了一会',
      'Thariq：我刚才旁聽了一会',
      '我刚才旁听了一会',
    ]) {
      expect(d.matchesVisibleDialogue(text), true);
      expect(d.observe(text, .95, sameStrokes: true), null);
      expect(d.flush(), null);
    }
    expect(d.observe('Thariq：提个建议啊', .95), null);
    expect(d.flush(), 'Thariq：提个建议啊');
  });

  test(
    'appearance alone never overrides a new speaker, version or negation',
    () {
      final d = CaptionDecision();
      d.observe('Thariq：我想用 GPT 5', .9);
      d.flush();
      for (final text in [
        'Lauren：我想用 GPT 5',
        'Thariq：我想用 GPT 6',
        'Thariq：我不想用 GPT 5',
        'Thariq：我想用 GPT 5 試試',
      ]) {
        expect(d.matchesVisibleDialogue(text), false);
      }
    },
  );
  test(
    'learn clipped readings and their variants without losing an extension',
    () {
      final d = CaptionDecision();
      const full = '今天跟大家介紹字幕功能';
      const part = '今天跟大家介紹';
      expect(d.observe(full, .92), null);
      expect(d.observe(part, .95), null);
      expect(d.flush(), full);
      for (final s in [part, full, '今天跟大冢介紹', full, part, full]) {
        expect(d.observe(s, .9), null);
        expect(d.flush(), null);
      }
      expect(d.observe('今天跟大家介紹字幕功能的新版本', .9), null);
      expect(d.flush(), '今天跟大家介紹字幕功能的新版本');
    },
  );

  test('remember a weak spelling only for the current dialogue', () {
    final d = CaptionDecision();
    const text = '這段字幕有很多文字';
    const variant = '這斷字慕有很哆文字';
    expect(d.observe(variant, .5), null);
    expect(d.observe(text, .95, sameStrokes: true), null);
    expect(d.flush(), text);
    expect(d.observe(variant, .7), null);
    expect(d.flush(), null);
    d.blank();
    d.blank();
    expect(d.observe(variant, .95), null);
    expect(d.flush(), variant);
  });

  test('speaker changes, negation and numbers override a fragment match', () {
    final d = CaptionDecision();
    for (final s in [
      'Lauren：今天跟大家介紹字幕功能',
      'Thariq：今天跟大家介紹',
      '這個功能不要開啟',
      '這個功能',
      '測試第3版的功能',
      '測試第4版的功能',
    ]) {
      expect(d.observe(s, .9), null);
      expect(d.flush(), s);
    }
  });

  test('prefer full text when the first frame was clipped', () {
    final d = CaptionDecision();
    expect(d.observe('今天跟大家介紹', .91), null);
    expect(d.observe('今天跟大家介紹字幕功能', .89), null);
    expect(d.flush(), '今天跟大家介紹字幕功能');
  });

  test('missing speaker label does not repeat the same line', () {
    final d = CaptionDecision();
    const line = '这样就不用全靠嘴说了';
    const labeled = 'Thariq：$line';
    expect(d.observe(labeled, .9), null);
    expect(d.observe(line, .95), labeled);
    for (final text in [line, labeled, 'Thariq $line', '不用全靠嘴说了', labeled]) {
      expect(d.observe(text, .95), null);
      expect(d.flush(), null);
    }
    expect(d.observe('Thariq：它能看整段录像', .9, sameStrokes: true), null);
    expect(d.flush(), 'Thariq：它能看整段录像');
  });

  test('keep explicit speaker changes, short answers and English terms', () {
    final d = CaptionDecision();
    expect(d.observe('Lauren：对', .9), 'Lauren：对');
    expect(d.observe('对', .95), null);
    expect(d.observe('Thariq: 对', .95, sameStrokes: true), 'Thariq: 对');
    expect(d.observe('你可以告诉 Agents', .95), null);
    expect(d.observe('Lauren：你可以告诉 Agents', .85), 'Lauren：你可以告诉 Agents');
    expect(d.observe('你可以告诉 Agents', .95), null);
    d.reset();
    expect(d.observe('Lauren：对', .9), 'Lauren：对');
  });

  test('choose later consensus before speaking, never repeat six variants', () {
    final d = CaptionDecision();
    expect(d.observe('我得找高人指占兩下', .59), null);
    expect(d.observe('我得找高人指點兩下', .92), null);
    expect(d.observe('我得找高人指點兩下', .85), '我得找高人指點兩下');
    for (final word in ['指占', '拍点', '指點', '批黑', '指占', '指點']) {
      expect(d.observe('我得找高人${word}兩下', .98), null);
    }
    expect(d.flush(), null);
  });

  test('same pixels can correct first guess before timeout, never after', () {
    final d = CaptionDecision();
    expect(d.observe('同竹的乍品', .5), null);
    expect(d.observe('同行的作品', .95, sameStrokes: true), null);
    expect(d.flush(), '同行的作品');
    expect(d.observe('同竹的乍品', .98, sameStrokes: true), null);
    expect(d.flush(), null);
  });

  test('keep dialogue, numbers, negations, short answers and seeks', () {
    final d = CaptionDecision();
    expect(d.observe('好啊', .8), '好啊');
    for (final line in ['現在是第3天', '現在是第4天', '我今天要去上班', '我今天不要去上班']) {
      expect(d.observe(line, .9), null);
      expect(d.observe(line, .9), line);
    }
    expect(d.observe('我今天不要去上班', .9), null);
    d.reset();
    expect(d.observe('我今天不要去上班', .9), null);
    expect(d.flush(), '我今天不要去上班');
    expect(d.observe('沒有時間了', .9), null);
    d.reset();
    expect(d.flush(), null);
  });

  test('preserve brief lines when the next line arrives early', () {
    final d = CaptionDecision();
    expect(d.observe('請看這一行', .9), null);
    expect(d.observe('這是另外一個人', .9), '請看這一行');
    expect(d.blank(), '這是另外一個人');
    expect(d.blank(), null);
    expect(d.observe('這是另外一個人', .9), null);
    expect(d.flush(), '這是另外一個人');
  });
}
