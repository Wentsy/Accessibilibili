import 'package:PiliPlus/plugin/pl_player/utils/caption_context.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_decision.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_proof.dart';
import 'package:PiliPlus/plugin/pl_player/utils/chinese_caption.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> play(List<String> frames) {
  final decision = CaptionDecision();
  final echo = CaptionEcho();
  final history = CaptionHistory(ocr: true, englishFallback: true);
  final heard = <String>[];
  var now = 0;
  void submit(String? line) {
    if (line == null) return;
    final raw = history.update([line], confirmed: true);
    if (raw == null) return;
    final text = echo.filter(
      raw,
      now,
      continuation: history.continuation,
      expanded: line,
    );
    if (text != null) heard.add(text);
  }

  for (final frame in frames) {
    submit(decision.observe(CaptionProof.clean(frame), .92));
    now += 300;
  }
  submit(decision.flush());
  return heard;
}

void main() {
  test('multiple glyph errors, clipped questions and action echoes', () {
    const full = 'Lauren：看见那个文件夹了吗？换一下';
    const wrong = 'Lauren：看见那个文件来了吗？搀一下';
    for (final tail in ['换一下', '搀一下', '文件夹了吗？换一下', 'Lauren：看见那个文件夹了吗？', full]) {
      expect(play([wrong, wrong, tail, tail]), [full]);
    }
    expect(
      CaptionProof.choose('看见那个文件来了吗？', .94, '看见那个文件夹了吗？', .89, '看见那个文件来了吗？'),
      '看见那个文件夹了吗？',
    );
  });
  test('independent topics and both scripts', () {
    expect(CaptionProof.clean('请打开这个文件来'), '请打开这个文件夹');
    expect(CaptionProof.clean('請選擇這個文件來'), '請選擇這個文件夾');
    expect(CaptionProof.clean('把头像搀一下'), '把头像换一下');
    expect(CaptionProof.clean('輸入法，攙一下'), '輸入法，換一下');
    expect(play(['这台机器修好了，试一下', '这台机器修好了，试一下', '试一下']), ['这台机器修好了，试一下']);
  });
  test('preserve ordinary verb uses and full changes', () {
    for (final s in [
      '文件來了',
      '那个文件来源不明',
      '文件失效了',
      '请搀一下老人',
      '掺一下水',
      '把文件来回移动',
      '攙一下',
      '換一下',
    ]) {
      expect(CaptionProof.clean(s), s);
    }
    expect(CaptionProof.choose('文件来了', .95, '文件夹了', .91, '文件来了'), '文件来了');
    expect(play(['我需要换一下', '我需要换一下', '不要换一下', '不要换一下']), ['我需要换一下', '不要换一下']);
  });
  test('boundary, time, speaker, continuation and seek guards', () {
    final e = CaptionEcho();
    String? read(String s, int t, {bool continuation = false}) =>
        e.filter(s, t, continuation: continuation);
    const full = 'Mia：声音太小了，调一下';
    read(full, 0);
    expect(read('调一下', 500), null);
    expect(read('Ben：调一下', 800), 'Ben：调一下');
    read(full, 5000);
    expect(read('调一下', 5200, continuation: true), '调一下');
    read(full, 10000);
    e.newTurn(10100);
    expect(read('调一下', 10200), '调一下');
    read(full, 15000);
    expect(read('调一下', 17000), '调一下');
    read(full, 20000);
    e.reset();
    expect(read('调一下', 20300), '调一下');
    read('请核对这份清单。读一遍', 21000);
    expect(read('读一遍', 21500), null);
  });
}
