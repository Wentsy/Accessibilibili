import 'package:PiliPlus/plugin/pl_player/utils/caption_overlay.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CaptionRow row(String text, double y, [double height = 0.15]) =>
      (text: text, y: y, height: height);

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

  test(
    'strip intersecting prose with a parallel line or a learned baseline',
    () {
      final f = CaptionOverlay(null);
      const mixed = 'Please click the button 然後再試一次';
      expect(f.filter([row(mixed, .15)]), [mixed]);
      expect(f.filter([row('Please retry', .34), row(mixed, .15)]), ['然後再試一次']);
      expect(f.filter([row('現在換我說話了drag to resize window', .16)]), ['現在換我說話了']);
      f.resetPosition();
      expect(f.filter([row(mixed, .15)]), [mixed]);
      expect(f.filter([row('Fast-mode請快一點吧press here to start', .15)]), [
        '請快一點吧',
      ]);
    },
  );

  test(
    'keep names, speakers, quotes, paths and technical terms in dialogue',
    () {
      final f = CaptionOverlay(null);
      for (final text in [
        'Jo: Robin 是誰？',
        'Ada Lovelace 是哪一位',
        '這裡用 GPU 和 AI',
        '新版本支援 Visual Studio Code',
        '請輸入「open the new window」',
        r'預設位置 C:\Program Files',
        '這台電腦有 32 GB',
        '請問你認識 Sam 嗎click to open settings',
      ]) {
        expect(f.filter([row('Another spoken line', .34), row(text, .15)]), [
          text.split('click to open settings').first,
        ]);
      }
      expect(f.filter([row('English only text', .15)]), <String>[]);
    },
  );
}
