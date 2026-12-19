import 'package:PiliPlus/plugin/pl_player/utils/caption_band.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_overlay.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CaptionRow row(String text, [double y = .15, double height = .12]) =>
      (text: text, y: y, height: height);
  CaptionBand trained() {
    final b = CaptionBand();
    var now = 0;
    for (final text in ['我們開始吧', '今天談什麼', '這是另一句']) {
      expect(b.select([row(text)], now).single.text, text);
      now += 800;
    }
    return b;
  }

  test(
    'fixed desktop text, changing labels and incremental words cannot lock',
    () {
      final b = CaptionBand();
      for (final text in ['開啟檔案', '開啟檔案', 'Thariq: 開啟檔案', '開啟檔桉', '開啟檔案吧']) {
        b.select([row(text)], 100);
      }
      expect(b.learned, false);
    },
  );
  test('learn an observed baseline and ignore distant UI during gaps', () {
    final b = trained();
    expect(b.learned, true);
    expect(b.window(1700)!.top < .55, true);
    expect(b.retry(1750)!.high < .3, true);
    final ui = row('命令列工具', .8, .075);
    for (var i = 0; i < 12; i++) {
      expect(b.select([ui], 2000 + i * 500), <CaptionRow>[]);
    }
    expect(b.window(7800)!.top, 1.3);
    expect(b.retry(7800)!.high < .30, true);
    expect(b.select([ui, row('好')], 8000).single.text, '好');
    expect(b.window(8200)!.top < .55, true);
    expect(b.window(24000), null);
    b.select([], 24001);
    expect(b.learned, false);
  });
  test('do not lose a second line or the first new full size reply', () {
    final b = trained();
    expect(
      b
          .select([row('工具列', .7, .075), row('上排', .34), row('下排')], 1800)
          .map((r) => r.text),
      ['上排', '下排'],
    );
    for (final s in ['換到這裡', '你在哪裡', '終於找到了']) {
      expect(b.select([row(s, .9)], 2300).single.text, s);
    }
    expect(b.window(2500)!.bottom > .4, true);
    expect(b.retry(2500)!.low > .7, true);
  });
  test('stays inside native crop and retry bounds at both edges', () {
    for (final y in [.03, 1.27]) {
      final b = CaptionBand();
      for (final s in ['第一句話', '換個內容', '再試一次']) {
        b.select([row(s, y)], 100);
      }
      final w = b.window(500)!;
      final r = b.retry(500)!;
      expect(w.top - w.bottom >= .30 && w.bottom >= 0 && w.top <= 1.3, true);
      expect(r.high - r.low >= .08 && r.high - r.low <= .45, true);
    }
  });
}
