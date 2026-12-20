import 'package:PiliPlus/plugin/pl_player/utils/caption_context.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_decision.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_proof.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_scan.dart';
import 'package:PiliPlus/plugin/pl_player/utils/chinese_caption.dart';
import 'package:test/test.dart';

void main() {
  test('decimal clause crops do not replace the full spoken anchor', () {
    final e = CaptionEcho();
    String? read(String s, int t) => e.filter(s, t, continuation: false);
    const tail = '終點距離車站還有2.35公里';
    const line = '起點距離海邊1.25公里，$tail';
    expect(read(line, 100), line);
    expect(read(tail, 2202), null);
    expect(read(line, 2802), null);
    final changed = tail.replaceFirst('2.35', '2.36');
    expect(read(changed, 3000), changed);
    e.reset();
    read(line, 0);
    e.newTurn(300);
    expect(read(tail, 450), tail);
    e.reset();
    read(line, 0);
    expect(read('距離車站還有2.35公里', 400), '距離車站還有2.35公里');
  });
  test('weak conflicting counts need stable parallel evidence', () {
    final e = CaptionEcho();
    const line = '這條路沿途總共有四十五座橋梁需要維修';
    const en = 'There are 45 bridges in need of repair.';
    e.filter(line, 0, continuation: false);
    bool hold(String v, int t, [String? other = en, double score = .5]) =>
        e.holdQuantity(line.replaceFirst('四十五', v), t, other, score);
    expect(hold('四十六', 100, null), false);
    expect(hold('四十六', 200, '46 bridges'), false);
    expect(hold('四十六', 300, en, 1), false);
    expect(hold('四十六', 400, '45 bridges and 2 tunnels'), false);
    expect(hold('不十五', 500), false);
    expect(hold('工十五', 2400), true);
    expect(hold('三十五', 2700), true);
    expect(hold('三十五', 3000), false);
    expect(hold('三十六', 5000), false);
    e.reset();
    expect(hold('三十五', 5100), false);
  });
  test('parallel evidence expires at gaps and changes', () {
    final f = EnglishFallback();
    const cn = (text: '所有車廂都完成了檢查', y: .48, height: .12);
    void scan(String en, int t) {
      f.select([cn, (text: en, y: .30, height: .12)], [cn], t);
    }

    const s = 'All 120 vehicles passed the checks.';
    scan(s, 0);
    expect(f.stableParallel, null);
    scan(s, 300);
    expect(f.stableParallel, s);
    scan(s.replaceFirst('120', '121'), 500);
    expect(f.stableParallel, null);
    scan(s, 2100);
    expect(f.stableParallel, null);
    f.select([cn], [cn], 2300);
    expect(f.stableParallel, null);
  });

  test('keep one anchor through clipped clauses and later OCR repairs', () {
    final echo = CaptionEcho();
    String? read(String s, int t) => echo.filter(s, t, continuation: false);
    read('整座城市像变魔法似，又亮了起来', 0);
    expect(read('整座城市像变魔法似昀，', 567), null);
    expect(read('整座城市像变魔法似的，又亮了起来', 1301), null);
    read('现场的机器喷出来昀是蒸汽', 3000);
    expect(read('现场的机器喷出来的是蒸汽', 5336), null);
    read('他们拿出一条会动的机械手臂', 6000);
    expect(read('他们拿出—条会动机械手臂', 7368), null);
    expect(read('他们拿出两条会动的机械手臂', 7500), '他们拿出两条会动的机械手臂');
    expect(read('他们拿出两条不会动的机械手臂', 7700), '他们拿出两条不会动的机械手臂');
  });
  test('recover a missing list item without replaying the spoken end', () {
    final echo = CaptionEcho();
    String? read(String s, int t) => echo.filter(s, t, continuation: false);
    const tail = '三百个可以发光的气球';
    read(tail, 0);
    expect(read('买了两套设备、$tail', 1168), '买了两套设备');
    expect(read('买了两套设备、$tail', 1300), null);
    expect(
      echo.filter(
        '还有彩带',
        1500,
        continuation: true,
        expanded: '买了两套设备、$tail，还有彩带',
      ),
      '还有彩带',
    );
    echo.reset();
    read(tail, 0);
    echo.newTurn(450);
    expect(read('另外还有、$tail', 950), '另外还有、$tail');
  });
  test('only trim displaced OCR copies and repair words in context', () {
    const line = '关于这次活动，我们算过了，已经有五百多个人报名';
    expect(CaptionProof.clean('$line 我们算过了，'), line);
    expect(CaptionProof.clean('$line 还有人报名，'), '$line 还有人报名，');
    expect(CaptionProof.clean('进门还要下楼样才到店里'), '进门还要下楼梯才到店里');
    expect(CaptionProof.clean('上樓様要小心'), '上樓梯要小心');
    expect(CaptionProof.clean('像變眼法似的'), '像變眼法似的');
    expect(CaptionProof.clean('眼法和步法，採用膜法，樓樣板'), '眼法和步法，採用膜法，樓樣板');
  });

  test(
    'brief stroke, clipped repeat and internal particle are not new cues',
    () {
      final echo = CaptionEcho();
      String? read(String s, int ms) => echo.filter(s, ms, continuation: false);
      read('大家都看着一条会动旳机械尾巴', 0);
      expect(read('大家都看着—条会动的机械尾巴', 1468), null);
      read('一看就知道这次测试已经结束了', 3000);
      expect(read('—看就知道这次测试已经结束了', 3267), null);
      read('大家一遍遍检查设备时用的就是它', 6000);
      expect(read('遍遍检查设备时用的就是它', 7435), null);
      read('那片森林像变魔法似，又长了回来', 9000);
      expect(
        echo.filter(
          '的，又长了回来',
          10001,
          continuation: true,
          expanded: '那片森林像变魔法似的，又长了回来',
        ),
        null,
      );
      expect(
        echo.filter(
          '了',
          10100,
          continuation: true,
          expanded: '那片森林像变魔法似，又长了回来了',
        ),
        '了',
      );
    },
  );
  test('do not suppress another speaker, turn or quantity', () {
    final echo = CaptionEcho();
    String? read(String s, int ms) => echo.filter(s, ms, continuation: false);
    read('Sam：一看就知道这次测试已经结束了', 0);
    expect(read('Alex：—看就知道这次测试已经结束了', 300), 'Alex：—看就知道这次测试已经结束了');
    echo.reset();
    read('一看就知道这次测试已经结束了', 0);
    echo.newTurn(200);
    expect(read('—看就知道这次测试已经结束了', 300), '—看就知道这次测试已经结束了');
    read('这里一共需要一台新的机器', 2000);
    expect(read('这里一共需要两台新的机器', 2300), '这里一共需要两台新的机器');
  });

  test('reflow keeps the new flash whichever row comes first', () {
    for (final block in ['走吧。我们开始伯摄', '我们开始伯摄。走吧']) {
      final e = CaptionEcho();
      e.filter('请大家准备好，我们开始拍摄', 0, continuation: false);
      expect(e.filter(block, 480, continuation: false), '走吧');
    }
    final e = CaptionEcho();
    e.filter('请大家准备好，我们开始拍摄', 0, continuation: false);
    e.newTurn(300);
    expect(e.filter('我们开始伯摄', 480, continuation: false), '我们开始伯摄');
  });
  test('rolling corrections stay silent but real suffixes still play', () {
    final e = CaptionEcho();
    e.filter('请大家伶静开始伯摄', 0, continuation: false);
    expect(
      e.filter('开始拍摄', 500, continuation: true, expanded: '请大家冷静开始拍摄'),
      null,
    );
    expect(e.filter('吧', 690, continuation: true, expanded: '请大家伶静开始伯摄吧'), '吧');
    expect(
      e.filter('好', 880, continuation: true, expanded: '请大家伶静开始伯摄吧好'),
      '好',
    );
  });

  test('trained preference only breaks close single-glyph OCR ties', () {
    for (final (right, wrong) in [
      ('我真的不知道他是誰', '我算的不知道他是誰'),
      ('我还以为你已经走了', '我还以力你已经走了'),
      ('跟剛剛有什麼不同', '跟剛剛有什麼不网'),
    ]) {
      expect(CaptionProof.advantage(right, wrong), 0);
      expect(CaptionProof.choose(wrong, .94, right, .92, wrong), right);
      expect(CaptionProof.choose(right, .92, wrong, .94, wrong), right);
      expect(CaptionProof.choose(wrong, .94, right, .83, wrong), wrong);
      expect(CaptionProof.variant(right, wrong), false);
      expect(CaptionProof.clean(wrong), wrong);
    }
    expect(CaptionProof.preference('我真的不知道他是誰', '我算的也知道他是誰'), 0);
    expect(CaptionProof.preference('版本號是123', '版本號是124'), 0);
  });

  test('stable cadence after a fresh line, a tie and a blank', () {
    final scan = CaptionScan();
    const row = (text: '準備出發', y: .16, height: .1);
    expect(scan.observe([row], 100, changed: true, elapsed: 100), 500);
    expect(scan.probeDelay(0, 100, 500), 230);
    expect(scan.probeDelay(230, 100, 500), null);
    expect(
      scan.observe([row], 600, changed: false, elapsed: 100, pending: true),
      255,
    );
    expect(scan.observe([], 855, changed: false, elapsed: 100), 255);
    expect(scan.observe([], 1110, changed: false, elapsed: 100), 255);
    expect(scan.observe([], 1365, changed: false, elapsed: 100), 500);
  });

  test(
    'public visual pairs need a close alternative and local word evidence',
    () {
      for (final (wrong, right) in [
        ('开始伯摄视频', '开始拍摄视频'),
        ('開始伯攝影片', '開始拍攝影片'),
        ('大家保持伶静', '大家保持冷静'),
        ('我们正在付论', '我们正在讨论'),
      ]) {
        expect(CaptionProof.clean(wrong), wrong);
        expect(CaptionProof.choose(wrong, .94, right, .92, wrong), right);
        expect(CaptionProof.choose(right, .92, wrong, .94, wrong), right);
        expect(CaptionProof.choose(wrong, .97, right, .80, wrong), wrong);
        expect(CaptionProof.variant(wrong, right), false);
      }
      expect(CaptionProof.advantage('今天他要开始', '今天我要开始'), 0);
      expect(CaptionProof.advantage('我想伯伯了', '我想拍拍了'), 0);
    },
  );

  test('two later glyph corrections do not replay the spoken line', () {
    final e = CaptionEcho();
    String? say(String s, int ms) => e.filter(s, ms, continuation: false);
    const first = '请大家伶静开始伯摄';
    const later = '请大家冷静开始拍摄';
    expect(say(first, 0), first);
    expect(say(later, 650), null);
    expect(say('请大家冷静。开始拍摄', 900), null);
    e.newTurn(1050);
    expect(say(later, 1150), later);
    e.reset();
    expect(say(first, 1300), first);
    expect(say('请大家不要开始拍摄', 1550), '请大家不要开始拍摄');
    expect(say('版本是3.5', 1700), '版本是3.5');
    expect(say('版本是3.6', 1900), '版本是3.6');
  });

  test('a brief clause or gap does not start another reading', () {
    final e = CaptionEcho();
    String? say(String s, int ms) => e.filter(s, ms, continuation: false);
    say('准备出发，跟我走', 0);
    expect(say('跟我走', 650), null);
    expect(say('往前看', 750), '往前看');
    expect(say('往前看', 1150), null);
    expect(say('往前看', 2000), '往前看');
    expect(say('Sam：往前看', 2100), 'Sam：往前看');
    expect(say('Liz：往前看', 2400), 'Liz：往前看');
  });

  test('discard one weak stale frame only after the spoken source returns', () {
    final e = CaptionEcho();
    const good = '他們每次要用二十個軸承才能把整座機器重新裝好';
    const bad = '他們每次要用工十個軸承才能把整座機器重新裝好';
    e.filter(good, 500, continuation: false);
    e.observeFrame(good, .9, 550);
    e.observeFrame(bad, .5, 2780);
    expect(e.staleFrame(bad, 2780), false);
    e.observeFrame(good, .5, 3100);
    expect(e.staleFrame(bad, 3250), true);
    expect(e.staleFrame('下一個展間介紹了彩色玻璃的製程', 3250), false);
    // A corroborating second scan, a strong reading, or a new speaker wins.
    e.observeFrame(bad, .5, 3300);
    e.observeFrame(bad, .5, 3420);
    e.observeFrame(good, .5, 3500);
    expect(e.staleFrame(bad, 3500), false);
    e.observeFrame(bad, .95, 3600);
    e.observeFrame(good, .95, 3720);
    expect(e.staleFrame(bad, 3720), false);
    e.observeFrame(bad, .5, 3800);
    e.observeFrame(good, .5, 3920);
    e.newTurn(3920);
    expect(e.staleFrame(bad, 3920), false);
  });

  test('decimal damage and margin stamps do not hide valid quantities', () {
    const good = '染色流程使用 2.15 公升清水和十種材料製作新顏料';
    for (final entry in <(String, bool)>[
      ('染色流程使用 2.1。 公升清水和十種材料製作新顏料', true),
      ('染色流程使用 2.1 公升清水和十種材料製作新顏料', false),
      ('染色流程使用 2.16 公升清水和十種材料製作新顏料', false),
      ('K4染色流程使用 2.15 公升清水和十種材料製作新顏料', true),
      ('並非染色流程使用 2.15 公升清水和十種材料製作新顏料', false),
    ]) {
      final e = CaptionEcho();
      e.filter(good, 1000, continuation: false);
      e.observeFrame(entry.$1, .5, 1800);
      e.observeFrame(good, .8, 2100);
      expect(e.staleFrame(entry.$1, 2250), entry.$2);
      e.observeFrame(null, 0, 2300);
      expect(e.staleFrame(entry.$1, 2400), false);
    }
  });

  test('internal particle is a revision but appended words stay new', () {
    final d = CaptionDecision();
    const clipped = '設計師整理新展場所有圖紙才能開工';
    const full = '設計師整理新展場的所有圖紙才能開工';
    expect(d.observe(clipped, .5), null);
    expect(d.sameReading(full, changedTranslation: true), true);
    expect(d.observe(full, 1), null);
    expect(d.flush(), full);
    expect(d.observe(clipped, .5), null);
    expect(d.sameReading('$full了', changedTranslation: true), false);
    expect(d.sameReading(full.replaceFirst('整理', '不整理')), false);
    d.reset();
    d.observe('Sam：$clipped', .5);
    expect(d.sameReading('Katie：$full', changedTranslation: true), false);
  });

  test('a long visible cue is not resent on the first missed frame', () {
    final e = CaptionEcho();
    const line = '所有參觀者都可以帶著自備的餐具進場';
    e.observeFrame(line, .8, 100);
    expect(e.filter(line, 150, continuation: false), line);
    for (int t = 500; t <= 6000; t += 500) {
      e.observeFrame(line, .8, t);
    }
    expect(e.visibleEcho(line, 6200), true);
    e.observeFrame(null, 0, 6450);
    expect(e.visibleEcho(line, 6500), true);
    e.observeFrame(null, 0, 6700);
    e.observeFrame(line, .8, 6900);
    expect(e.visibleEcho(line, 6900), false);
    e.reset();
    expect(e.visibleEcho(line, 6900), false);
  });

  test('a missing stroke in a discourse marker is not another cue', () {
    final e = CaptionEcho();
    const line = '首先，參觀者會收到展覽的說明資料';
    const variation = '百先，參觀者會收到展覽的說明資料';
    expect(e.filter(line, 500, continuation: false), line);
    expect(e.filter(variation, 2400, continuation: false), null);
    e.newTurn(3200);
    expect(e.filter('百先，留下來整理設備好嗎', 3500, continuation: false),
        '百先，留下來整理設備好嗎');
  });

  test('context repairs aspect glyphs without replacing the look verb', () {
    expect(CaptionProof.clean('要記看那句話'), '要記著那句話');
    expect(CaptionProof.clean('我就當看你的面。'), '我就當著你的面。');
    for (final literal in [
      '拿筆記看看',
      '每當看他的臉就想笑',
      '我仔細看這些展品',
      '拉扯時應適當看她的面色',
      '發行百先科技',
    ]) {
      expect(CaptionProof.clean(literal), literal);
    }
  });

  test('covered boundary crops stay silent before and after complete return', () {
    final e = CaptionEcho();
    const head = '第一段路離水庫只有1.24公里';
    const tail = '接著正式路段還有4.72公里';
    const whole = '$head，$tail';
    e.observeFrame(whole, .8, 100);
    expect(e.filter(whole, 150, continuation: false), whole);
    for (int t = 500; t <= 6000; t += 500) {
      e.observeFrame(whole, .8, t);
    }
    e.observeFrame(tail, .5, 6400);
    expect(e.visibleEcho(tail, 6500), true);
    e.observeFrame(whole, .5, 6800);
    expect(e.visibleEcho(tail, 6850), true);
    expect(e.visibleEcho(whole, 6850), true);
    expect(e.visibleEcho(tail.replaceFirst('4.72', '4.73'), 6850), false);
    e.observeFrame(head, .5, 7200);
    e.observeFrame(whole, .5, 7600);
    expect(e.visibleEcho(head, 7650), true);
    e.observeFrame(tail, .5, 8000);
    e.observeFrame(tail, .5, 8400);
    expect(e.visibleEcho(tail, 8450), true);
    e.reset();
    e.observeFrame(whole, .8, 9100);
    expect(e.visibleEcho(whole, 9200), false);
  });

  test('continuous fragments preserve history and only the extension plays', () {
    final e = CaptionEcho();
    final history = CaptionHistory(ocr: true, englishFallback: true);
    String? read(String line, int t) {
      e.observeFrame(line, .5, t);
      if (e.visibleEcho(line, t) || e.staleFrame(line, t)) return null;
      final raw = history.update([line], confirmed: true);
      return raw == null ? null : e.filter(
        raw, t, continuation: history.continuation, expanded: line,
      );
    }
    const head = '請在入口領取參觀地圖';
    const middle = '跟隨導覽員前進';
    const tail = '離開以前務必交還語音設備';
    const whole = '$head，$middle，$tail';
    expect(read(whole, 0), whole);
    for (var t = 500; t <= 10000; t += 500) {
      expect(read(t < 6000 ? tail : t < 8000 ? head : middle, t), null);
    }
    expect(read(whole, 10500), null);
    expect(read('$whole，謝謝合作', 11000), '謝謝合作');
  });

  test('a crop flushing the original vote can seed coverage', () {
    final e = CaptionEcho();
    const tail = '船上配備十二組救生設備';
    const full = '旅客登船前請先報到，$tail';
    e.observeFrame(full, .5, 0);
    e.observeFrame(tail, .5, 350);
    expect(e.filter(full, 360, continuation: false), full);
    expect(e.visibleEcho(tail, 900), true);
    expect(e.visibleEcho('船上配備十三組救生設備', 900), false);
    expect(e.visibleEcho('船上不配備十二組救生設備', 900), false);
    expect(e.visibleEcho('Bob：$tail', 900), false);
    expect(e.visibleEcho('救生設備', 900), false);
    e.newTurn(950);
    expect(e.visibleEcho(tail, 980), false);
  });

  test('only a continuous cue retains coverage', () {
    const tail = '決賽選手準備進入會場';
    const whole = '比賽即將開始，$tail';
    final e = CaptionEcho();
    void start() {
      e.reset();
      e.observeFrame(whole, .8, 0);
      e.filter(whole, 10, continuation: false);
    }
    start();
    e.observeFrame(null, 0, 400);
    e.observeFrame(null, 0, 800);
    expect(e.visibleEcho(tail, 900), false);
    start();
    e.observeFrame(tail, .8, 2000);
    expect(e.visibleEcho(tail, 2000), false);
    start();
    e.observeFrame('這裡是另外一組選手的休息室', .8, 500);
    e.filter('這裡是另外一組選手的休息室', 510, continuation: false);
    expect(e.visibleEcho(tail, 750), false);
  });

  test('a corrected reading stays silent until a seek', () {
    final e = CaptionEcho();
    const wrong = '這次我們準備開始伯攝新的教學影片';
    const right = '這次我們準備開始拍攝新的教學影片';
    e.observeFrame(wrong, .5, 100);
    expect(e.filter(wrong, 200, continuation: false), wrong);
    for (int t = 500; t <= 7500; t += 500) {
      e.observeFrame(right, 1, t);
      expect(e.visibleEcho(right, t), true);
    }
    e.reset();
    e.observeFrame(right, 1, 7800);
    expect(e.visibleEcho(right, 7850), false);
    expect(e.filter(right, 7850, continuation: false), right);
  });

  test('translation spacing and apostrophes do not split a cue', () {
    final f = EnglishFallback();
    void scan(String zh, String en, int t) {
      final cn = (text: zh, y: .48, height: .12);
      f.select([cn, (text: en, y: .30, height: .12)], [cn], t);
    }
    scan('今天我參觀了他的工作室', "Ivisited the artist's studio", 0);
    scan('今天我參觀了他工作室', 'I visited the artist s studio', 350);
    expect(f.newChineseTurn, false);
    scan('接著我們去看展覽', 'Then we saw the exhibition', 700);
    expect(f.newChineseTurn, true);
  });

  test('retired speech is stale only while the new spoken cue is visible', () {
    final e = CaptionEcho();
    final history = CaptionHistory(ocr: true, englishFallback: true);
    String? deliver(String candidate, int t) {
      if (e.visibleEcho(candidate, t) || e.staleFrame(candidate, t)) {
        return null;
      }
      final raw = history.update([candidate], confirmed: true);
      return raw == null ? null : e.filter(
        raw, t, continuation: history.continuation, expanded: candidate,
      );
    }
    const a = '遊客請把登山用品收好準備出發';
    const b = '接下來由講師示範急救包的用法';
    e.observeFrame(a, .8, 100);
    expect(deliver(a, 150), a);
    e.observeFrame(a, .8, 500);
    e.observeFrame(b, .8, 800);
    e.newTurn(801);
    e.observeFrame(b, .8, 1120);
    expect(deliver(b, 1150), b);
    expect(deliver(a, 1200), null);
    e.observeFrame(a, .8, 1500);
    expect(e.visibleEcho(a, 1550), false);
    e.observeFrame(a, .8, 1800);
    expect(e.visibleEcho(a, 1850), false);
    expect(deliver(a, 1850), a);
    e.reset();
    history.reset();
    e.observeFrame(a, .8, 2000);
    expect(deliver(a, 2050), a);
  });

  test('partial first reading does not mark untouched leading words as heard', () {
    final e = CaptionEcho();
    const head = '第一段路離水庫只有1.24公里';
    const tail = '接著正式路段還有4.72公里';
    const whole = '$head，$tail';
    e.observeFrame(tail, .8, 100);
    expect(e.filter(tail, 150, continuation: false), tail);
    e.observeFrame(whole, .8, 500);
    expect(e.visibleEcho(whole, 550), false);
    expect(e.filter(whole, 550, continuation: false), head);
    expect(e.visibleEcho(whole, 600), true);
  });

  test('a flash still flushes once on the next blank', () {
    final d = CaptionDecision();
    expect(d.observe('只出现一次', .85), null);
    expect(d.blank(), '只出现一次');
    expect(d.flush(), null);
  });
}
