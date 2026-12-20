import 'package:PiliPlus/plugin/pl_player/utils/caption_context.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_overlay.dart';
import 'package:PiliPlus/plugin/pl_player/utils/chinese_caption.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CaptionRow row(String text, [double y = .25, double height = .13]) =>
      (text: text, y: y, height: height);
  test(
    'vote independently across Chinese dialogue and mixed-language rows',
    () {
      final b = CaptionBlock();
      List<CaptionRow> rows(String first, String second) => [
        row(first, .36),
        row(second, .15),
      ];
      final a = rows('我們現在來看新開', 'AI 字幕朗讀功能');
      final v = rows('我們現在來看新聞', 'AI 字幕朗讀功熊');
      final c = rows('我們現在來看新聞', 'AI 字幕朗讀功能');
      expect(b.observe(a, {.36: .98, .15: .85}), null);
      expect(b.accepts(v), true);
      expect(b.observe(v, {.36: .86, .15: .98}), null);
      expect(b.needsTieBreak, true);
      expect(b.observe(c, {.36: .81, .15: .76}), ['我們現在來看新聞', 'AI 字幕朗讀功能']);
      expect(b.pending, false);
    },
  );
  test('keep short replies on layout changes and discard votes on seek', () {
    final b = CaptionBlock();
    final rows = [row('請問這裡有人嗎', .35), row('有', .16)];
    expect(b.observe(rows, {}), null);
    expect(b.accepts([row('下一句話')]), false);
    expect(b.accepts([row('請問這裡有人嗎', .22), row('有', .09)]), false);
    expect(b.flush(), ['請問這裡有人嗎', '有']);
    b.observe(rows, {});
    b.reset();
    expect(b.flush(), []);
  });
  test('different digits and speakers must close the old block', () {
    final b = CaptionBlock();
    final rows = [row('Ada: 我今天搭飛機', .4), row('航班編號是123', .2)];
    b.observe(rows, {});
    expect(b.accepts([rows.first, row('航班編號是124', .2)]), false);
    expect(b.accepts([row('Bob: 我今天搭飛機', .4), rows.last]), false);
  });
  final echo = CaptionEcho();
  setUp(echo.reset);
  test('weak centered Chinese needs two independent matching frames', () {
    final r = CaptionRecovery();
    expect(r.confirm('「请问您有没有……', .15, 500), false);
    expect(r.confirm('请问您有没有', .15, 500), false);
    expect(r.confirm('请问您有没有', .16, 2000), true);
    expect(r.confirm('请问您有没有', .16, 5000), false);
    expect(r.confirm('请问您有没有', .36, 5500), false);
    r.clearWeak();
    expect(r.confirm('请问您有没有', .36, 6000), false);
    expect(r.confirm('Do you have any', .36, 6500), false);
  });
  test('VoiceOver rejection retries only on the same visible line', () {
    final r = CaptionRecovery();
    const text = '请问您有没有';
    r.defer(text);
    expect(r.take([row(text)]), text);
    expect(r.take([row(text)]), isNull);
    r.defer(text);
    expect(r.take([row('兴趣，或者空闲时间')]), isNull);
    expect(r.take([row(text)]), isNull);
    r.defer(text);
    expect(r.take([]), isNull);
    expect(r.take([row(text)]), isNull);
  });
  test('changing English text cannot teach a Chinese subtitle as a logo', () {
    final marks = CaptionMarks();
    final cn = row('這裡有中文', .15, .09);
    for (final t in [0, 500, 1000, 1500, 2000, 2500]) {
      expect(marks.filter([row('New caption $t', .35), cn], t).last, cn);
    }
  });
  String? read(String line, int now) =>
      echo.filter(line, now, continuation: false);
  test('a different parallel sentence protects similar Chinese dialogue', () {
    final f = EnglishFallback();
    void pair(String chinese, String english, int t) {
      final cn = row(chinese, .15);
      expect(f.select([row(english, .35), cn], [cn], t), [cn]);
      if (f.newChineseTurn) echo.newTurn(t);
    }

    pair('我們今天去北京', 'Today we go to Beijing', 0);
    read('我們今天去北京', 0);
    pair('我們今天去北亰', 'Today we go to Beijng', 500);
    expect(f.newChineseTurn, false);
    expect(read('我們今天去北亰', 500), isNull);
    pair('我們明天去北京', 'Leaving for Beijing tomorrow', 1000);
    expect(f.newChineseTurn, true);
    expect(read('我們明天去北京', 1000), '我們明天去北京');
    expect(read('我們明天去北京', 1500), isNull);
  });
  test(
    'noisy speaker after a layout reset is still the same recent speech',
    () {
      read('Thariq：我和 Lauren', 0);
      expect(read('Tharig：我和Lauren', 550), null);
      expect(read('Lauren：我和 Lauren', 1100), 'Lauren：我和 Lauren');
      expect(read('Tharig：另一個問題', 1600), 'Tharig：另一個問題');
    },
  );
  test('reflow does not repeat a sentence in either direction', () {
    read('今天我們。來看新聞', 0);
    expect(read('今天我們來看新聞', 300), isNull);
    expect(read('今天。 我們來看新聞', 750), isNull);
  });
  test('single to double and back keeps the new line', () {
    expect(read('今天我們來測試', 0), '今天我們來測試');
    expect(read('今天我們來測試！。下一段對話', 800), '下一段對話');
    expect(read('今天我們來測試', 2300), isNull);
    echo.reset();
    expect(read('今天我們來測試', 2500), '今天我們來測試');
  });
  test('preserve speaker changes, short replies and later repetitions', () {
    read('Tom: 這個問題很重要', 0);
    expect(read('這個問題很重要', 400), isNull);
    expect(read('Jane: 這個問題很重要', 600), 'Jane: 這個問題很重要');
    read('對', 700);
    expect(read('對', 900), '對');
    expect(read('這個問題很重要', 6000), '這個問題很重要');
  });
  test('preserve negation, version numbers and new suffixes', () {
    read('我不喜歡這個想法', 0);
    expect(read('我喜歡這個想法', 100), '我喜歡這個想法');
    read('GPT 5.1 發布', 500);
    expect(read('GPT 5.2 發布', 700), 'GPT 5.2 發布');
    read('現在開始介紹新功能', 800);
    expect(read('開始介紹新功能', 1000), isNull);
    expect(echo.filter('開始介紹新功能', 1100, continuation: true), '開始介紹新功能');
  });
  test('learn smaller stationary marks above and below changing captions', () {
    final marks = CaptionMarks();
    for (final t in [0, 1000, 2000]) {
      final lines = marks.filter([
        row('新聞台', .63, .08),
        row('新聞內容$t'),
        row('製作人', .08, .08),
      ], t);
      expect(lines.length, t == 2000 ? 1 : 3);
    }
    expect(marks.filter([row('新聞台', .63, .08)], 3000).length, 0);
    expect(marks.filter([row('新聞台', .63, .08)], 34000).length, 1);
  });
  test('stable dialogue is not a logo by duration alone', () {
    final marks = CaptionMarks();
    for (final t in [0, 1000, 2000, 3000]) {
      expect(marks.filter([row('我還在說話'), row('另一句$t', .08)], t).length, 2);
    }
  });
  test('Chinese takes priority through temporary translation loss', () {
    final f = EnglishFallback();
    final cn = row('今天談 OpenAI');
    final en = row('Today we discuss OpenAI', .1);
    expect(f.select([cn, en], [cn], 0), [cn]);
    expect(f.select([en], [], 500), []);
    expect(f.select([en], [], 1100), []);
    expect(f.select([en], [], 2200), []);
    expect(f.select([en], [], 2500), []);
    f.resetSamples();
    expect(f.select([en], [], 8000), []);
    expect(f.select([en], [], 8500), []);
  });
  test(
    'stream: English above Chinese stays silent through missing Chinese',
    () {
      final f = EnglishFallback();
      final cn = row('但這又不是實時渲染的畫面', .15);
      final en = row('Okay, but this is not, like, live frames, though.', .35);
      expect(f.select([en, cn], [cn], 0), [cn]);
      for (int t = 500; t < 5000; t += 500) {
        expect(f.select([en], [], t), []);
      }
      final next = row('This is just photos.', .34);
      expect(f.select([next], [], 5000), []);
      expect(f.select([next], [], 5500), []);
      expect(
        f
            .select([row('不就幾張照片嗎', .15)], [row('不就幾張照片嗎', .15)], 6000)
            .single
            .text,
        '不就幾張照片嗎',
      );
    },
  );
  test(
    'a standalone English sentence on the Chinese baseline needs no long gap',
    () {
      final f = EnglishFallback();
      final cn = row('現在開始示範');
      final en = row('Let us get started.', .26);
      expect(f.select([cn], [cn], 0), [cn]);
      expect(f.select([en], [], 500), []);
      expect(f.select([en], [], 1000), [en]);
      expect(f.select([cn], [cn], 1500), [cn]);
    },
  );
  test('do not confirm unrelated English in the same place', () {
    final f = EnglishFallback();
    expect(f.select([row('Post a reply')], [], 0), []);
    expect(f.select([row('See more')], [], 500), []);
  });
  test(
    'remember a rolling caption after a gap and a minor spelling change',
    () {
      read('但這又不是', 0);
      expect(
        echo.filter(
          '實時渲染的畫面',
          500,
          continuation: true,
          expanded: '但這又不是實時渲染的畫面',
        ),
        '實時渲染的畫面',
      );
      expect(read('但這又不是實時渲染的畫面', 2000), isNull);
      expect(read('但這又不是實時渲染的畫靣', 2500), isNull);
      expect(read('但這又是實時渲染的畫面', 2550), '但這又是實時渲染的畫面');
    },
  );
  test('short echoes expire quickly', () {
    read('這是照片', 0);
    expect(read('這是照片', 1000), isNull);
    expect(read('這是照片', 2000), '這是照片');
  });
  test('read standalone English AI terms and block URLs, paths, uploader', () {
    for (final text in ['AI', 'GPT-5', 'OpenAI', 'This is a test.']) {
      final f = EnglishFallback();
      expect(f.select([row(text)], [], 0), []);
      expect(f.select([row(text)], [], 300), [row(text)]);
      expect(
        CaptionHistory(
          ocr: true,
          englishFallback: true,
        ).update([text], confirmed: true),
        text,
      );
    }
    expect(EnglishFallback.eligible('https://example.org'), false);
    expect(EnglishFallback.eligible(r'D:\Program Files'), false);
    expect(
      CaptionOverlay('News Channel').canReadEnglish(row('News Channel')),
      false,
    );
  });

  test('short visually ambiguous labels only merge immediate identical lines', () {
    read('BQT：今天我們一起去看電影', 0);
    expect(read('BOT：今天我們一起去看電影', 334), null);
    expect(read('BOT：這次我們決定留在家裡', 580), 'BOT：這次我們決定留在家裡');
    expect(read('BQT：這次我們決定留在家裡', 1700), 'BQT：這次我們決定留在家裡');
  });
  test('ignore icon titles among desktop rows but keep English questions', () {
    final f = EnglishFallback();
    final cn = row('開始測試');
    f.select([cn], [cn], 0);
    final ui = [row('Open', .89),row('Search', .72),row('P Account Settings')];
    expect(f.select(ui, [], 300), []);
    expect(f.select(ui, [], 750), []);
    expect(f.select([ui.last], [], 1050), []);
    final en = row('Who is Robin?');
    expect(f.select([en], [], 1400), []);
    expect(f.select([en], [], 1800), [en]);
  });
}
