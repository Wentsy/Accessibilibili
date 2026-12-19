import 'package:PiliPlus/plugin/pl_player/utils/caption_overlay.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CaptionRow row(String text, double y, [double height = 0.15]) =>
      (text: text, y: y, height: height);

  test('ignore only a lateral chat extension of the visible caption', () {
    final side = CaptionSideMessage();
    const line = '你跟哥几个合伙开家麦当劳';
    const noisy = '• Nebulister: SHEEESSHH 你跟哥几个合伙开家麦当劳';
    side.remember(row(line, .16), .36, .64, 100);
    expect(side.clean(noisy, .15, .06, .64, 400), line);
    expect(side.clean('$line Alice：太有趣了', .16, .36, .91, 450), line);
    for (final other in [
      'Alex：$line',
      'CPU $line',
      'Viewer: ok 不一樣的字幕',
      'Lauren 和 $line',
    ]) {
      expect(side.clean(other, .16, .06, .64, 500), other);
    }
    expect(side.clean(noisy, .16, .06, .76, 500), noisy);
    expect(side.clean(noisy, .31, .06, .64, 500), noisy);
    expect(side.clean(noisy, .16, .06, .64, 1200), noisy);
    side.reset();
    expect(side.clean(noisy, .16, .06, .64, 500), noisy);
  });

  test('keep internal English and full-width speaker punctuation', () {
    final side = CaptionSideMessage();
    const mixed = 'Thariq：我和 Lauren 都同意';
    side.remember(row(mixed, .15), .32, .68, 100);
    expect(
      side.clean('用戶01：支持！ Thariq：我和Lauren都同意', .15, .08, .68, 350),
      mixed,
    );
    expect(side.clean('Thariq：我和 Lauren 都同意', .15, .32, .68, 350), mixed);
  });

  test('console prompts and stray characters do not become dialogue', () {
    final f = CaptionOverlay(null);
    for (final text in [
      r'C:\Program Files',
      r'C:\Program Files 口',
      r'PS C:\Users\測試者> git status',
      r'D：＼工作目錄＞執行',
    ]) {
      expect(f.filter([row(text, 0.4)]), <String>[]);
    }
    for (final text in [
      r'請開啟 C:\Program Files',
      r'C:\Program Files 是安裝目錄',
      '這個是 PowerShell 和 VS Code',
    ]) {
      expect(f.filter([row(text, 0.17)]), [text]);
    }
  });

  test('learn the subtitle band, ignore distant small UI and reacquire', () {
    final f = CaptionOverlay(null);
    f.filter([row('第一句', 0.17)]);
    f.filter([row('第二句', 0.16)]);
    final ui = row('命令提示字元', 0.65, 0.07);
    expect(f.filter([ui, row('第三句', 0.16)]), ['第三句']);
    expect(f.filter([row(r'路徑 C:\Program Files', 0.6, 0.09)]), <String>[]);
    expect(f.filter([row('上排', 0.34, 0.11), row('下排', 0.16)]), ['上排', '下排']);
    expect(f.filter([row('位置上移', 0.75)]), ['位置上移']);
    f.resetPosition();
    expect(f.filter([ui]), ['命令提示字元']);
    f.filter([row('位置上移', 0.75)]);
    f.filter([row('位置上移', 0.75)]);
    for (var i = 0; i < 6; i++) {
      f.filter([]);
    }
    expect(f.filter([row('另一個場景', 0.16, 0.07)]), ['另一個場景']);
  });

  test('suppress uploader credits including a single misread glyph', () {
    final f = CaptionOverlay('不吃鱼的熊404');
    expect(f.filter([row('今天在 HBO 試鏡 字校：不吃鱼的熊404', 0.35)]), ['今天在 HBO 試鏡']);
    for (final footer in ['字幕：不吃鱼的熊404', '@不吃鱼的熊404', '字校 不吃魚的熊404']) {
      expect(f.filter([row('我在 HBO 試鏡', 0.5), row(footer, 0.12)]), [
        '我在 HBO 試鏡',
      ]);
      expect(f.filter([row(footer, 0.12)]), <String>[]);
    }
  });
  test('credit on the foreign line cannot steal narration', () {
    final f = CaptionOverlay(null);
    expect(
      f.filter([
        row('我在 HBO 試鏡', 0.55),
        row('字校 不吃鱼的熊404 and then I got the role', 0.28),
      ]),
      ['我在 HBO 試鏡'],
    );
    expect(f.filter([row('字幕顯示錯誤404', 0.28)]), ['字幕顯示錯誤404']);
    expect(f.filter([row('字幕@不吃魚的熊404', 0.28)]), <String>[]);
    expect(f.filter([row('字幕@不吃鱼的熊404 今天看 HBO', 0.28)]), ['今天看 HBO']);
  });

  test('preserve dialogue at the bottom and ignore small lower branding', () {
    final f = CaptionOverlay(null);
    expect(f.filter([row('第一行', 0.45), row('第二行', 0.15)]), ['第一行', '第二行']);
    expect(f.filter([row('今天', 0.5), row('某某頻道', 0.1, 0.08)]), ['今天']);
    expect(f.filter([row('底部字幕', 0.08)]), ['底部字幕']);
    expect(f.filter([row('翻譯：某某', 0.12)]), <String>[]);
  });
  test('learn a persistent footer and forget it on source change', () {
    final f = CaptionOverlay(null);
    for (final name in ['嘉賓甲', '嘉賓乙', '嘉賓丙']) {
      f.filter([row(name, 0.5), row('固定標誌', 0.12)]);
    }
    expect(f.filter([row('固定標誌', 0.12)]), <String>[]);
    expect(CaptionOverlay(null).filter([row('固定標誌', 0.12)]), ['固定標誌']);
  });
}
