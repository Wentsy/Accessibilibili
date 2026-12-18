import 'package:PiliPlus/plugin/pl_player/utils/caption_overlay.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_scan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
