import 'package:PiliPlus/plugin/pl_player/utils/caption_decision.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_context.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_proof.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('prefer supported glyphs without rewriting valid words', () {
    expect(
      CaptionProof.choose('而一早失去方向', .5, '而一旦失去方向', .5, '而一早失去方向'),
      '而一旦失去方向',
    );
    expect(CaptionProof.choose('一旦失去机会', .5, '一早失去机会', .5, '一早失去机会'), '一旦失去机会');
    expect(CaptionProof.clean('明天一早出门'), '明天一早出门');
    expect(CaptionProof.clean('我國队的选手'), '我國队的选手');
    expect(CaptionProof.clean('我们几于没时间了'), '我们几乎没时间了');
    expect(CaptionProof.clean('他们飽能力'), '他们的能力');
    expect(CaptionProof.clean('两个國队合作'), '两个团队合作');
    expect(CaptionProof.clean('疯狂约朋友'), '疯狂约朋友');
  });
  test('contextual glyph repairs preserve names, cotton and real 看', () {
    for (final (raw, expected) in [
      ('沿看河岸走，路上亮看灯', '沿着河岸走，路上亮着灯'),
      ('樓棉旁鋪看軟墊', '樓梯旁鋪著軟墊'),
      ('阶棉教室的餮桌', '阶梯教室的餐桌'),
      ('䬸厅里点看油灯', '餐厅里点着油灯'),
      ('里面臧看一堆玩具', '里面藏着一堆玩具'),
      ('常见朐设备，刺眼昀光', '常见的设备，刺眼的光'),
      ('这个画面是买拍旳', '这个画面是实拍的'),
      ('樓棉被、張昀、饕餮桌遊、照看孩子、再看一眼', '樓棉被、張昀、饕餮桌遊、照看孩子、再看一眼'),
    ]) {
      expect(CaptionProof.clean(raw), expected);
      expect(CaptionProof.clean(expected), expected);
    }
  });
  test('log votes need competing evidence and preserve meaning', () {
    const a = '这里昀空气很好', b = '这里的空气很好';
    expect(CaptionProof.choose(a, .5, b, .5, a), b);
    expect(CaptionProof.choose(b, .5, a, .5, a), b);
    expect(CaptionProof.choose(a, .95, b, .5, a), a);
    expect(CaptionProof.choose('今天不想出门', .5, '今天很想出门', .5, '今天不想出门'), '今天不想出门');
  });
  test('same tick anchor, restored prefix, and real additions', () {
    final e = CaptionEcho();
    String? read(String s, int t) => e.filter(s, t, continuation: false);
    e.newTurn(400);
    read('花园里真的有五百株玫瑰', 400);
    expect(read('前面有水池、花园里真有五百株玫瑰', 1100), '前面有水池');
    expect(read('前面有水池、花园里真的有五百株玫瑰', 1200), null);
    expect(read('前面有水池、花园里真的有六百株玫瑰', 1300), '前面有水池、花园里真的有六百株玫瑰');
    e.reset();
    read('大家准备出发，先检查设备，再关灯', 2000);
    expect(read('大家准备出发，先检查设备，', 2300), null);
    expect(
      e.filter(
        '再锁门',
        2400,
        continuation: true,
        expanded: '大家准备出发，先检查设备，再关灯，再锁门',
      ),
      '再锁门',
    );
  });

  test('correct OCR by word and object while preserving real verbs', () {
    for (final (raw, expected) in [
      ('桌上摆看 42 本书', '桌上摆着 42 本书'),
      ('角落裡藏看幾把鑰匙', '角落裡藏著幾把鑰匙'),
      ('紙上標看價格', '紙上標著價格'),
      ('宝箱里藏看小礼物', '宝箱里藏着小礼物'),
      ('使用魇法打开宝箱', '使用魔法打开宝箱'),
      ('揮動魘杖', '揮動魔杖'),
      ('换了三套面帘', '换了三套窗帘'),
      ('拉開商簾', '拉開窗簾'),
      ('她吃昀食物', '她吃的食物'),
      ('墙上点亮眗灯', '墙上点亮的灯'),
      ('外面钓每件展品', '外面的每件展品'),
      ('无法形谷', '无法形容'),
    ]) {
      expect(CaptionProof.clean(raw), expected);
      expect(CaptionProof.clean(expected), expected);
    }
    for (final s in [
      '夢魘法師',
      '梦魇杖',
      '照看小孩',
      '看著我',
      '去西藏看雪',
      '收藏看过的视频',
      '目标看起来很好',
      '衣摆看起来很长',
      '門口釣魚',
      '看看再說',
      '下摆看上去不错',
      'U形谷',
    ]) {
      expect(CaptionProof.clean(s), s);
    }
    expect(CaptionProof.choose('漏看章节', .5, '漏看的章节', .5, '漏看章节'), '漏看的章节');
    expect(CaptionProof.choose('不去看电影', .5, '去看电影', .5, '不去看电影'), '不去看电影');
  });
  test('alternate glyphs do not requeue a corrected caption', () {
    final echo = CaptionEcho();
    String? read(String line, int time) =>
        echo.filter(CaptionProof.clean(line), time, continuation: false);
    expect(read('货架上摆看23个魇杖模型', 0), '货架上摆着23个魔杖模型');
    expect(read('货架上摆着23个魔杖模型', 550), null);
    expect(read('货架上摆着24个魔杖模型', 900), '货架上摆着24个魔杖模型');
  });

  test('stairs work across noun phrases without requiring a motion verb', () {
    for (final (input, expected) in [
      ('楼样口见', '楼梯口见'),
      ('這座樓樣很陡', '這座樓梯很陡'),
      ('旋轉樓様旁邊', '旋轉樓梯旁邊'),
      ('从楼样间出来', '从楼梯间出来'),
      ('這棟大樓樣式不同', '這棟大樓樣式不同'),
      ('一楼样板间', '一楼样板间'),
      ('看看新楼样子', '看看新楼样子'),
      ('样本和樣品', '样本和樣品'),
      ('張昀在釣魚', '張昀在釣魚'),
    ]) {
      expect(CaptionProof.clean(input), expected);
    }
  });
  test('repair corrupted particles but require evidence for omissions', () {
    expect(CaptionProof.clean('看过昀画展'), '看过的画展');
    expect(CaptionProof.clean('打開钓卻是另一扇窗'), '打開的卻是另一扇窗');
    for (final (raw, target) in [
      ('維修師背包', '維修師的背包'),
      ('站在会动平台上', '站在会动的平台上'),
      ('打开礼物很特别', '打开的礼物很特别'),
    ]) {
      expect(CaptionProof.clean(raw), raw);
      expect(CaptionProof.choose(raw, .92, target, .91, raw), target);
      expect(CaptionProof.choose(target, .91, raw, .92, raw), target);
      expect(CaptionProof.choose(raw, .99, target, .65, raw), raw);
    }
    expect(CaptionProof.preference('这位演员不在', '这位演员在'), 0);
    expect(CaptionProof.preference('我们看电影', '我们看的电影'), 0);
  });

  test('use verb context and independent OCR support for 配合', () {
    for (final other in ['请配台一下', '请配各一下', '请配含一下']) {
      expect(CaptionProof.choose(other, .94, '请配合一下', .90, other), '请配合一下');
      expect(CaptionProof.clean(other), other);
    }
    expect(CaptionProof.pronunciation('謝謝配合'), '謝謝配盒');
    expect(CaptionProof.clean('謝謝配合'), '謝謝配合');
    for (final text in ['分配各項任務', '搭配各種工具', '分配合格的人員', '按需分配各组']) {
      expect(CaptionProof.clean(text), text);
      expect(CaptionProof.pronunciation(text), text);
      expect(CaptionProof.advantage(text, text.replaceFirst('配各', '配合')), 0);
    }
    expect(CaptionProof.advantage('请配角一下', '请配合一下'), 0);
  });

  test('restaurant OCR variants vote for a single reading', () {
    final d = CaptionDecision();
    final heard = <String>[];
    for (final glyph in ['䬸', '餮', '賓', '餐']) {
      final line = CaptionProof.clean('就麦当劳啊！快${glyph}店打工模拟器！');
      final ready = d.observe(line, .92);
      if (ready != null) heard.add(ready);
    }
    expect(heard, ['就麦当劳啊！快餐店打工模拟器！']);
    expect(d.flush(), null);
    expect(CaptionProof.clean('饕餮盛宴，貴賓到場'), '饕餮盛宴，貴賓到場');
  });
  test('shape table breaks close ties only and never edits a lone result', () {
    for (final (wrong, right) in [
      ('请稍后等侍', '请稍后等待'),
      ('現在開始側試', '現在開始測試'),
      ('开始侧试', '开始测试'),
      ('大家都很块乐', '大家都很快乐'),
    ]) {
      expect(CaptionProof.clean(wrong), wrong);
      expect(CaptionProof.choose(wrong, .94, right, .92, wrong), right);
      expect(CaptionProof.choose(right, .92, wrong, .94, wrong), right);
      expect(CaptionProof.choose(wrong, .97, right, .86, wrong), wrong);
      expect(CaptionProof.variant(wrong, right), false);
    }
    expect(CaptionProof.advantage('你开始侧试', '我开始测试'), 0);
    expect(CaptionProof.advantage('等侍', '等待'), 0);
  });

  test('shape neighbors require matching context or a second reading', () {
    expect(CaptionProof.clean('我没让你千的事，多午点'), '我没让你干的事，多干点');
    expect(CaptionProof.clean('这游戏可不能曰死啊'), '这游戏可不能白死啊');
    expect(CaptionProof.clean('放手去午！'), '放手去干！');
    expect(CaptionProof.choose('他在午活', .92, '他在干活', .90, '他在午活'), '他在干活');
    for (final s in [
      '多千点',
      '东四十条',
      '东面',
      '东有',
      '东右',
      '不能字死啊',
      '我没让你於的事',
      '明日死守',
      '数字死亡',
      '你有一千点',
      '今天中午干活',
    ]) {
      expect(CaptionProof.clean(s), s);
    }
    expect(CaptionProof.choose('东四', .94, '东西', .9, '东四'), '东四');
    expect(CaptionProof.choose('东有', .94, '东西', .9, '东有'), '东有');
  });

  test('a returning full line does not repeat just its suffix', () {
    final e = CaptionEcho();
    const whole = '给我调二十个智能体过来';
    expect(e.filter(whole, 100, continuation: false), whole);
    expect(e.filter('智能体过来', 800, continuation: true, expanded: whole), null);
    expect(
      e.filter('智能体过来', 900, continuation: true, expanded: '给我调三十个智能体过来'),
      '智能体过来',
    );
    expect(
      e.filter('好吧', 1000, continuation: true, expanded: '给我调二十个智能体过来好吧'),
      '好吧',
    );
  });
  test('short clipped tails are distinct from a change in meaning', () {
    final e = CaptionEcho();
    String? say(String s, int t) => e.filter(s, t, continuation: false);
    say('其实还行啊', 0);
    expect(say('实还行啊', 600), null);
    e.reset();
    say('不需要再试', 0);
    expect(say('需要再试', 600), '需要再试');
    e.reset();
    say('认真考虑一下', 0);
    e.newTurn(450);
    expect(say('考虑一下', 700), '考虑一下');
  });
  test('BV1V5UczYEG8: 25:00 through 25:34, simulated alternate frames', () {
    final e = CaptionEcho();
    for (final (ms, raw, caption) in [
      (0, '我没让你于的事，多于点', '我没让你干的事，多干点'),
      (7000, '“净瞎编些我们没问的东酉”', '“净瞎编些我们没问的东西”'),
      (9000, '我就要你编，能编多离谱编多离谱', '我就要你编，能编多离谱编多离谱'),
      (12000, 'Search 给我打开脑洞！', '给我打开脑洞！'),
      (23000, '新概念，新东酉，放手去于！', '新概念，新东西，放手去干！'),
      (29000, '好好珍惜，因为于完你就被炒了', '好好珍惜，因为干完你就被炒了'),
      (32000, '兄弟们，这游戏可不能自死啊', '兄弟们，这游戏可不能白死啊'),
    ]) {
      expect(
        e.filter(CaptionProof.clean(raw), ms, continuation: false),
        caption,
      );
      expect(e.filter(caption, ms + 500, continuation: false), null);
      if (ms == 0) expect(e.filter('多干点', ms + 820, continuation: false), null);
    }
    expect(CaptionProof.clean('Google Search 可以用'), 'Google Search 可以用');
    expect(CaptionProof.choose('房東有事', .91, '房東西事', .90, '房東有事'), '房東有事');
  });

  test('action and noun confusions normalize before the first vote', () {
    for (final (raw, expected) in [
      ('我没让你于的是多于点', '我没让你干的是多干点'),
      ('我沒讓你于的，是多于一點', '我沒讓你干的，是多干一點'),
      ('你多于点活', '你多干点活'),
      ('他不能自死啊', '他不能白死啊'),
      ('又自死了', '又白死了'),
      ('这东酉真好', '这东西真好'),
      ('什麼東酉？', '什麼東西？'),
      ('拿个东酉', '拿个东西'),
    ]) {
      expect(CaptionProof.clean(raw), expected);
      expect(CaptionProof.clean(expected), expected);
    }
  });
  test('avoid blindly changing place names, quantities or normal words', () {
    for (final text in [
      '山东有很多人',
      '房東有事',
      '股東有意見',
      '多于三次',
      '多於點數',
      '我沒讓你於明天離開',
      '把名字寫好',
      '文字死板',
      '数字死机',
      '魚和乾糧',
      '有東有西',
    ]) {
      expect(CaptionProof.clean(text), text);
    }
    expect(CaptionProof.choose('這是啥東酉', .9, '這是啥東西', .87, '這是啥東酉'), '這是啥東西');
    expect(CaptionProof.choose('他自死了', .88, '他白死了', .89, '他自死了'), '他白死了');
  });
  test('brief corrections after an OCR gap are silent within one turn', () {
    final e = CaptionEcho();
    String? say(String s, int t) =>
        e.filter(CaptionProof.clean(s), t, continuation: false);
    expect(say('多于点', 50), '多干点');
    expect(say('多干点', 650), null);
    e.newTurn(700);
    expect(say('多干点', 830), '多干点');
    expect(say('Tom：白死', 1000), 'Tom：白死');
    expect(say('Jane：白死', 1200), 'Jane：白死');
    expect(say('对', 1400), '对');
    expect(say('对', 1550), '对');
  });
  test('reflow plus one recognition error keeps a single reading', () {
    final e = CaptionEcho();
    String? say(String s, int t) => e.filter(s, t, continuation: false);
    expect(say('現在開始介紹新功能', 0), '現在開始介紹新功能');
    expect(say('現在開始。介紹新工能', 550), null);
    expect(say('現在開始。介紹新功能2', 900), '現在開始。介紹新功能2');
  });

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
      ('“狂怒回旋”“旋风冲锋龙凤卷风”', '“狂怒回旋”“旋风冲锋龙凤卷风”'),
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
