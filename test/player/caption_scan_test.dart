import 'package:PiliPlus/plugin/pl_player/utils/caption_overlay.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_scan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('brief mixed cues require agreement or a strong isolated reading', () {
    expect(CaptionInk.compact('更新 API 了', .5, '更新API了', .5), true);
    expect(CaptionInk.compact('打開 GPS', .9, null, 0), true);
    expect(CaptionInk.compact('打開 GPS', .5, null, 0), false);
    expect(CaptionInk.compact('更新 API', .9, '更新 ABI', .9), false);
    expect(CaptionInk.compact('按 A', .95, null, 0), false);
  });
  test('retain a color layer without swallowing genuine terms', () {
    String pick(String b) => CaptionInk.choose(
      '先試試這個',
      .5,
      b,
      .5,
      colorSeparated: true,
      isolated: true,
    );
    expect(pick('先試試這個nts'), '先試試這個');
    expect(pick('先試試這個 AI'), '先試試這個 AI');
    expect(pick('先試試這個 3'), '先試試這個 3');
    expect(pick('先試試這個工具'), '先試試這個工具');
  });
  test('edge model requires an intact alternative and a close vote', () {
    for (final (full, clear) in [
      ('Select ite今天準備出發', '今天準備出發'),
      ('Selecta接下來往右走', '接下來往右走'),
      ('xt試著重新開始', '試著重新開始'),
      ('_ 我有 12 個選項 | —_', '我有12個選項'),
      ('-Sam: 這遊戲太難了 -> =', 'Sam: 這遊戲太難了'),
      ('系統的 GPU 用量 ~ —_', '系統的GPU用量'),
    ]) {
      expect(CaptionInk.choose(full, .92, clear, .90), clear);
      expect(CaptionInk.choose(clear, .90, full, .92), clear);
      expect(CaptionInk.choose(full, .99, clear, .68), full);
    }
  });
  test(
    'protect names, mixed speech, quantities and uncertain alternatives',
    () {
      const clean = '今天準備出發';
      for (final full in [
        'Lauren今天準備出發',
        'Alex：今天準備出發',
        'Canada今天準備出發',
        'Pressa今天準備出發',
        'CPU今天準備出發',
        'v3今天準備出發',
        '今天準備出發 AI',
        '今天準備出發 12:30',
        '不今天準備出發',
        '_今天準備出發了_',
        '今天準備出發？',
        '_今天準備出門_',
        '今天準備出發 Moonveil',
        '今天準備出發嗎',
        '我今天準備出發',
        '今天準備出發，不是嗎？',
      ]) {
        expect(CaptionInk.choose(full, .92, clean, .9), full);
      }
      expect(CaptionInk.choose('Selecta好的', .92, '好的', .9), 'Selecta好的');
    },
  );

  test('probe only between full surveys when time permits', () {
    final scan = CaptionScan();
    expect(scan.probeDelay(0, 105, 500), 230);
    expect(scan.probeDelay(300, 105, 500), null);
    expect(scan.probeDelay(500, 285, 500), 350);
    expect(scan.probeDelay(1000, 286, 500), null);
    expect(scan.probeDelay(1000, 145, 255), null);
    expect(scan.probeDelay(1000, 220, 500), 285);
  });

  test('short bursts for pending turns only when processing has headroom', () {
    final scan = CaptionScan();
    const rows = [(text: '字幕換得很快', y: .16, height: .12)];
    int step(int ms, bool waiting) =>
        scan.observe(rows, 1000, changed: false, elapsed: ms, pending: waiting);
    expect(step(135, false), 500);
    expect(step(135, true), 255);
    expect(step(300, true), 375);
    expect(step(380, true), 455);
    expect(step(125, true), 500);
    expect(step(455, true), 500);
    expect(step(185, false), 500);
  });
  test('recover quickly after misses then return to normal on a long gap', () {
    final scan = CaptionScan();
    for (var i = 0; i < 5; i++) {
      expect(
        scan.observe([], i * 500, changed: false, elapsed: 150),
        i < 2 ? 255 : 500,
      );
    }
  });
  test('same frame requires strong agreement on a full caption', () {
    expect(CaptionInk.agreed('他在使用 AI 工具', .9, '他在使用AI工具', .92), true);
    for (final text in ['好嗎？', '未完成的一句，', '他還在說……', '這個數字是：']) {
      expect(CaptionInk.agreed(text, .99, text, .99), false);
    }
    expect(CaptionInk.agreed('他在使用工具', .7, '他在使用工具', .95), false);
    expect(CaptionInk.agreed('他在使用工具', .97, '他在試用工具', .95), false);
  });
  test(
    'a fast turn or lone glyph cannot interrupt a just-started long line',
    () {
      for (final (delay, reply) in [(350, '輪到下一位發言'), (550, '好')]) {
        final scan = CaptionScan();
        expect(scan.shouldAppend(0, '這個故事要從很久很久以前開始說起'), false);
        expect(scan.shouldAppend(delay, reply), true);
      }
    },
  );

  test('another pass corroborates one glyph before speech', () {
    for (final (a, b) in [
      ('大家一起大乱活', '大家一起大乱斗'),
      ('整個智能體大窖', '整個智能體大軍'),
      ('今天看直撥', '今天看直播'),
    ]) {
      expect(CaptionInk.choose(a, .91, b, .89, choices: [b]), b);
      expect(CaptionInk.choose(b, .88, a, .94, alternateChoices: [b]), b);
      expect(
        CaptionInk.choose(a, .91, b, .89, choices: [b], alternateChoices: [a]),
        a,
      );
      expect(CaptionInk.choose(a, .91, b, .66, choices: [b]), a);
      expect(CaptionInk.choose(a, .91, b, .89), a);
    }
  });
  test(
    'candidate support cannot change numbers, polarity, names or two glyphs',
    () {
      for (final (a, b) in [
        ('第八個車站', '第六個車站'),
        ('這次不會', '這次都會'),
        ('Hello Lily', 'Hello Lili'),
        ('全新功能', '最新工能'),
        ('今年是2026', '今年是2025'),
      ]) {
        expect(CaptionInk.choose(a, .9, b, .9, choices: [b]), a);
      }
    },
  );
  test('ignore fragment boundaries but preserve original speech spelling', () {
    expect(
      CaptionInk.choose('測試 AI 直撥', .91, '測試 AI 直播', .9, choices: ['測試AI直播']),
      '測試 AI 直播',
    );
  });

  test('a stronger complete reply can replace an isolated glyph', () {
    expect(CaptionInk.choose('米', .58, '來了！', .91), '來了！');
    expect(CaptionInk.choose('好', .98, '好的！', .8), '好');
    expect(CaptionInk.choose('對', .62, '下一個選項', .96), '對');
  });
  test('prefer isolated dialogue only with overlapping smaller type', () {
    for (final pair in [
      ('看啊，游戏一开始，', 'wk看啊，游戏一开始，'),
      ('上来就打三头狼？', '「nsi上来就打三头狼？Wi-cky'),
      ('去问号碰碰运气？', 'Choosea去问号碰碰运气？'),
      ('請選下一站', 'Select請選下一站'),
    ]) {
      final (clear, full) = pair;
      expect(CaptionInk.choose(clear, .8, full, .95, isolated: true), clear);
      expect(
        CaptionInk.choose(full, .95, clear, .8, alternateIsolated: true),
        clear,
      );
      expect(CaptionInk.choose(clear, .8, full, .95), full);
    }
  });
  test(
    'do not remove speakers, abbreviations, numbers or internal English',
    () {
      for (final text in [
        'Alex：開始測試',
        'GPU開始測試',
        'v2開始測試',
        '開始測試 AI',
        '開始測試',
      ]) {
        expect(
          CaptionInk.choose(text, .95, '開始測試', .7, alternateIsolated: true),
          text,
        );
      }
      expect(
        CaptionInk.choose(
          '開始使用 Dart 測試',
          .95,
          '開始使用測試',
          .7,
          alternateIsolated: true,
        ),
        '開始使用 Dart 測試',
      );
      expect(
        CaptionInk.choose('開始更新', .95, '開始測試', .7, alternateIsolated: true),
        '開始更新',
      );
    },
  );
  test('center recovery rotates with wide retries and stops on a hit', () {
    final scan = CaptionScan();
    expect(scan.focusWidth, 0);
    for (var i = 0; i < 4; i++) {
      scan.observe([], i * 500, changed: false);
      expect(scan.focusWidth, [.35, .58, 0, .35][i]);
    }
    scan.observe(
      [(text: '「请问您有没有……', y: .15, height: .13)],
      2000,
      changed: true,
      pass: CaptionPass.white,
    );
    expect(scan.focusWidth, 0);
  });

  test('a faint candidate gets one immediate repeat then coverage resumes', () {
    final scan = CaptionScan();
    scan.observe([], 0, changed: false);
    for (var i = 1; i <= 4; i++) {
      scan.observe([], i * 500, changed: false, weak: true);
      expect(scan.focusWidth, [.35, .58, .58, 0][i - 1]);
    }
  });

  test('a speaker name does not make a short response interruptible', () {
    final scan = CaptionScan();
    expect(scan.shouldAppend(0, 'Thariq：它能看整段录像'), false);
    expect(scan.shouldAppend(450, 'Lauren：对'), true);
  });

  test('choose one reading before speech, rejecting clipped alternatives', () {
    expect(CaptionInk.choose('同行的作口', 0.65, '同行的作品', 0.92), '同行的作品');
    expect(CaptionInk.choose('同行的作品', 0.95, '同行的作口', 0.65), '同行的作品');
    expect(CaptionInk.choose('我得找高人指點兩下', 0.72, '指點兩下', 0.98), '我得找高人指點兩下');
    expect(CaptionInk.choose('他在玩', 0.78, '他在玩 GTA 6', 0.92), '他在玩 GTA 6');
  });

  test(
    'unchanged white strokes survive different readings and icon motion',
    () {
      final ink = CaptionInk();
      final pixels = List.generate(448, (i) => i >= 160 && i < 280 ? 6 : 0);
      List<String> feed(String text, List<int> data) => ink.stabilize(
        [(text: text, y: 0.15, height: 0.12)],
        data,
        left: 0.35,
        right: 0.61,
      );
      expect(feed('同行的作品', pixels), ['同行的作品']);
      final noise = [...pixels]
        ..[10] = 23
        ..[201] = 5;
      expect(feed('同行的作口', noise), ['同行的作品']);
      expect(feed('同行的作', pixels), ['同行的作品']);
      ink.reset();
      expect(feed('下一句', pixels), ['下一句']);
    },
  );

  test('a local edit, a blank or multiple rows bypass visual suppression', () {
    final ink = CaptionInk();
    final a = List.filled(448, 5);
    final b = [...a]..fillRange(160, 168, 9);
    CaptionRow row(String s) => (text: s, y: 0.16, height: 0.12);
    expect(ink.stabilize([row('第3次')], a), ['第3次']);
    expect(ink.stabilize([row('第4次')], b), ['第4次']);
    ink.stabilize([], null);
    expect(ink.stabilize([row('換句')], b), ['換句']);
    expect(ink.stabilize([row('上行'), row('下行')], b), ['上行', '下行']);
    final dark = List.filled(448, 0);
    ink.stabilize([row('第一句')], dark);
    expect(ink.stabilize([row('第二句')], dark), ['第二句']);
  });

  test('keep the half-second capture cadence even on a new line', () {
    final scan = CaptionScan();
    const rows = [(text: '沒問題', y: 0.16, height: 0.12)];
    expect(scan.observe(rows, 0, changed: true), 500);
    expect(scan.observe(rows, 140, changed: false), 500);
    for (final t in [275, 550]) {
      expect(scan.observe(rows, t, changed: false), 500);
    }
    expect(scan.observe(rows, 825, changed: false), 500);
    expect(scan.observe(rows, 1325, changed: true), 500);
  });

  test('rotate retry styles on misses and reset on new playback', () {
    final scan = CaptionScan();
    expect(scan.plan(0)['second'], 'white');
    scan.observe([], 100, changed: false);
    expect(scan.plan(500)['second'], 'color');
    scan.observe([], 600, changed: false);
    expect(scan.plan(1000)['second'], 'white');
    expect(CaptionScan().plan(0)['first'], 'normal');
  });

  for (final pass in [CaptionPass.color, CaptionPass.white]) {
    test('learn ${pass.name} from distinct dialogue and recheck wide area', () {
      final scan = CaptionScan();
      void see(String text, int time, {double y = 0.16}) {
        scan.observe(
          [(text: text, y: y, height: 0.12)],
          time,
          changed: true,
          pass: pass,
        );
      }

      see('同一行', 100);
      see('同一行', 400);
      expect(scan.plan(500)['first'], 'normal');
      see('字幕換了', 700);
      expect(scan.plan(900)['first'], pass.name);
      expect(scan.plan(905)['second'], 'normal');
      see('另一句', 1900);
      see('再來一句', 3100);
      expect(scan.plan(3600)['first'], 'normal');
      see('位置改變', 3700, y: 0.65);
      expect(scan.plan(3800)['first'], 'normal');
      see('新的對話', 3900, y: 0.65);
      expect(scan.plan(4000)['first'], pass.name);
      scan.observe([], 4100, changed: false);
      expect(scan.plan(4300)['first'], 'normal');
    });
  }

  test('retry targets the lower Chinese line, survives gaps and expires', () {
    final scan = CaptionScan();
    final initial = scan.retryBand(0);
    expect(initial['retryLow']! < 0.10 && initial['retryHigh']! > 0.22, true);
    final rows = CaptionOverlay(null).select([
      (
        text: "Lauren: that's my husband. He's playing GTA 6.",
        y: 0.35,
        height: 0.13,
      ),
      (text: 'Lauren：那是我老公，他在玩 GTA 6', y: 0.15, height: 0.12),
    ]);
    expect(rows.length, 1);
    scan.observe(rows, 100, changed: true);
    final band = scan.retryBand(200);
    expect(band['retryLow']! < 0.09 && band['retryHigh']! < 0.29, true);
    scan.observe([], 500, changed: false);
    expect(scan.retryBand(8000)['retryHigh'], band['retryHigh']);
    expect(scan.retryBand(16000)['retryHigh'], initial['retryHigh']);
  });

  test('retry follows raised subtitles without leaving the scan area', () {
    final scan = CaptionScan();
    scan.observe([(text: '同行的作品', y: 1.20, height: 0.27)], 100, changed: true);
    expect(scan.retryBand(200)['retryHigh'], 1.3);
    expect(scan.retryBand(200)['retryLow']! > 0.9, true);
    scan.observe([(text: '請進', y: 0.06, height: 0.1)], 300, changed: true);
    expect(scan.retryBand(400)['retryLow'], 0);
  });

  test('keep nearby smaller dialogue but reject separated tiny footer', () {
    final overlay = CaptionOverlay(null);
    final selected = overlay.select([
      (text: '我可以進來嗎', y: 0.42, height: 0.15),
      (text: '請進', y: 0.23, height: 0.09),
      (text: '某某頻道', y: 0.08, height: 0.08),
    ]);
    expect(selected.map((r) => r.text), ['我可以進來嗎', '請進']);
  });

  test('follow rows, reopen on misses, periodically survey and slow down', () {
    final scan = CaptionScan();
    const rows = [(text: '好的', y: 0.44, height: 0.12)];
    expect(scan.observe(rows, 100, changed: true), 500);
    expect(scan.top < 1 && scan.bottom > 0, true);
    expect(scan.observe([], 400, changed: false), 500);
    expect(scan.bottom, 0);
    expect(scan.top, 1);
    scan.observe([], 700, changed: false);
    expect(scan.top, 1.3);
    expect(scan.observe(rows, 1950, changed: false), 500);
    scan.observe(rows, 3200, changed: false);
    expect(scan.bottom, 0);
    expect(scan.top, 1);
  });

  test('quick turns can finish short speech, long gaps do not enqueue', () {
    final scan = CaptionScan();
    expect(scan.shouldAppend(0, '你好'), false);
    expect(scan.shouldAppend(400, '誰呀'), true);
    expect(scan.shouldAppend(1900, '這個故事要從很久很久以前開始說起'), false);
    expect(scan.shouldAppend(2400, '知道了'), false);
  });
}
