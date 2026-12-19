import 'package:PiliPlus/plugin/pl_player/utils/caption_overlay.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_scan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('slow down stable subtitles and speed up again on dialogue', () {
    final scan = CaptionScan();
    const rows = [(text: '沒問題', y: 0.16, height: 0.12)];
    expect(scan.observe(rows, 0, changed: true), 275);
    for (final t in [275, 550]) {
      expect(scan.observe(rows, t, changed: false), 275);
    }
    expect(scan.observe(rows, 825, changed: false), 500);
    expect(scan.observe(rows, 1325, changed: true), 275);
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
    expect(scan.observe(rows, 100, changed: true), 275);
    expect(scan.top < 1 && scan.bottom > 0, true);
    expect(scan.observe([], 400, changed: false), 275);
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
