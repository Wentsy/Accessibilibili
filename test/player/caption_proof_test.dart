import 'package:PiliPlus/plugin/pl_player/utils/caption_decision.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_context.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_proof.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('correct the spoken live OCR sample even with no second candidate', () {
    expect(CaptionProof.clean('你得在这告诉我它在于活啊'), '你得在这告诉我它在干活啊');
    expect(CaptionProof.clean('他們正在於活呢'), '他們正在干活呢');
    expect(CaptionProof.clean('我在 于 活啊'), '我在干活啊');
    for (final line in [
      '关键在于活下去',
      '重點在於活用',
      '他在于活水路',
      '在于活动安排',
      '乾燥',
      '魚活著',
      '干活 團隊',
    ]) {
      expect(CaptionProof.clean(line), line);
    }
  });
  test('a trailing overlay glyph must not trigger a second reading', () {
    const line = '我感觉不到它在干活';
    final d = CaptionDecision();
    final heard = <String>[];
    for (final input in [line, line, '我感觉不到它在干活 團', '我感觉不到它在干活 團']) {
      final ready = d.observe(CaptionProof.clean(input), .91);
      if (ready != null) heard.add(ready);
    }
    expect(d.flush(), null);
    expect(heard, [line]);
  });
  test('live game overlays collapse to the same words before voting', () {
    for (final (raw, clean) in [
      ('wk看啊，游戏一开始，', '看啊，游戏一开始，'),
      ('Choose agre先给你业张地图', '先给你一张地图'),
      ('Chooseagre 先給你業張地圖', '先給你一張地圖'),
      ('「nsi上来就打三头狼？Wi-cky', '上来就打三头狼？'),
      ('Choosea去问号碰碰运气？', '去问号碰碰运气？'),
      ('“狂怒回旋”“旋风冲锋龙凤卷风”', '“狂怒回旋”“旋风冲锋龙卷风”'),
      ('你到底想做不啥？', '你到底想做个啥？'),
      ('Tharia：我和 Lauren', 'Thariq：我和 Lauren'),
      ('Tharig: 我刚才旁听了一会', 'Thariq: 我刚才旁听了一会'),
    ]) {
      expect(CaptionProof.clean(raw), clean);
      expect(CaptionProof.clean(clean), clean);
    }
  });
  test('a map caption followed by contaminated frames speaks once', () {
    final d = CaptionDecision();
    final heard = <String>[];
    for (final raw in ['先给你一张地图', 'Choose agre先给你业张地图', '先给你一张地图']) {
      final ready = d.observe(CaptionProof.clean(raw), .94);
      if (ready != null) heard.add(ready);
    }
    expect(d.flush(), null);
    expect(heard, ['先给你一张地图']);
  });
  test('keep real dialogue, negation and mixed-language UI', () {
    for (final s in [
      '我是哪边？Moonveil？',
      '你到底想不想做？',
      'Tharia：我和 Alex',
      'Choose a game',
      'wk今天開始',
      'Tharig：另一個問題',
      '给我把 CPU 干化了',
      '米',
      '我和 Lauren 玩 GTA 6',
      '先给你十张地图',
      '你到底想做不一样的事吗？',
    ]) {
      expect(CaptionProof.clean(s), s);
    }
  });
  test("trained pair scores generalize beyond the manual phrases", () {
    for (final (a, b) in [("己經", "已經"), ("時問", "時間"), ("问提", "问题")]) {
      expect(CaptionProof.advantage(a, b) > 0, true);
      expect(CaptionProof.choose(a, .91, b, .90, a), b);
    }
  });
  test(
    'rank one glyph in both scripts without overriding strong visual evidence',
    () {
      for (final (a, b) in [
        ('開啟這個工能', '開啟這個功能'),
        ('这个工能', '这个功能'),
        ('我們開始直撥', '我們開始直播'),
        ('今天的字暮', '今天的字幕'),
        ('大家一起大乱活', '大家一起大乱斗'),
        ('整個智能體大窖', '整個智能體大軍'),
        ('你們的用尸很蠢', '你們的用戶很蠢'),
        ('我们的用尸很蠢', '我们的用户很蠢'),
      ]) {
        expect(CaptionProof.choose(a, .95, b, .87, a), b);
        expect(CaptionProof.choose(b, .87, a, .95, a), b);
        expect(CaptionProof.choose(a, .95, b, .55, a), a);
      }
    },
  );
  test('unlisted edits and semantic changes are protected', () {
    for (final (a, b) in [
      ('第五次', '第六次'),
      ('你不會', '你都會'),
      ('Alice', 'Alicia'),
      ('今天晚上', '明天晚上'),
      ('不用再來', '用不再來'),
      ('我直撥電話', '我直播節目'),
      ('2026年', '2027年'),
    ]) {
      expect(CaptionProof.advantage(a, b), 0);
    }
    expect(CaptionProof.clean('直撥電話，A12 在這裡'), '直撥電話，A12 在這裡');
    expect(CaptionProof.clean('語音工能和屏慕'), '語音功能和屏幕');
  });
  test(
    'short disagreement and delayed corrections produce only one result',
    () {
      final d = CaptionDecision();
      expect(d.observe('字暮', .96, contested: true), null);
      expect(d.observe('字幕', .88), null);
      expect(d.flush(), '字幕');
      expect(d.observe('字暮', .97), null);
      expect(d.observe('好', .93), '好');
      expect(d.flush(), null);
    },
  );
  test('tie timeout ranks context and a real repeat after reset survives', () {
    final d = CaptionDecision();
    d.observe('現在要開啟這個工能', .96);
    d.observe('現在要開啟這個功能', .90);
    expect(d.flush(), '現在要開啟這個功能');
    expect(d.observe('現在要開啟這個工能', .96), null);
    expect(d.flush(), null);
    d.reset();
    d.observe('現在要開啟這個功能', .9);
    expect(d.flush(), '現在要開啟這個功能');
  });
  test('echo filter preserves new turns and speaker labels', () {
    final e = CaptionEcho();
    String? read(String s, int ms) => e.filter(s, ms, continuation: false);
    expect(read('開始直播', 0), '開始直播');
    expect(read('開始直撥', 410), null);
    e.newTurn(600);
    expect(read('開始直撥', 710), '開始直撥');
    e.reset();
    expect(read('Tom：開始直播', 0), 'Tom：開始直播');
    expect(read('Bob：開始直撥', 300), 'Bob：開始直撥');
  });
  test('pronunciation changes only the final speech input', () {
    expect(CaptionProof.pronunciation('銀行重新播放音乐'), '银航崇新播放音月');
    expect(CaptionProof.pronunciation('尊重新人，執行業務，從自主角度看'), '尊重新人，執行業務，從自主角度看');
    expect(CaptionProof.clean('銀行重新播放音乐'), '銀行重新播放音乐');
  });
}
