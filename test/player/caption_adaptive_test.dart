import 'package:PiliPlus/plugin/pl_player/utils/caption_context.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_decision.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_proof.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_scan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('extra survey covers a flash without shifting the regular survey', () {
    final scan = CaptionScan();
    final normal = scan.observe(
      [(text: '上一句字幕', y: .16, height: .1)],
      100,
      changed: true,
      elapsed: 100,
    );
    expect(normal, 500);
    final early = scan.surveyDelay(
      100,
      normal,
      100,
      changed: true,
      blank: false,
      pending: false,
    );
    int hits(List<int> offsets) {
      var hits = 0;
      for (var start = 10; start <= 500; start += 10) {
        final d = CaptionDecision();
        final output = <String?>[];
        for (final offset in offsets) {
          final tick = ((offset + 49) ~/ 50) * 50;
          output.add(
            tick >= start && tick < start + 180
                ? d.observe('短暂出现的字幕', .85)
                : d.blank(),
          );
        }
        output.add(d.blank());
        final count = output.whereType<String>().length;
        expect(count <= 1, true);
        hits += count;
      }
      return hits;
    }

    expect(hits([normal]), 18);
    expect(hits([early, normal]), 36);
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

  test('capture a flash on a quick scan and flush it at the next turn', () {
    final scan = CaptionScan();
    final d = CaptionDecision();
    final interval = scan.surveyDelay(
      100,
      500,
      100,
      changed: true,
      blank: false,
      pending: false,
    );
    expect(interval, 235);
    expect(d.observe('只出现一次', .85), null);
    expect(d.blank(), '只出现一次');
    expect(d.flush(), null);
    expect(
      scan.surveyDelay(
        440,
        500,
        100,
        changed: false,
        blank: true,
        pending: false,
      ),
      235,
    );
    expect(
      scan.surveyDelay(
        780,
        500,
        100,
        changed: false,
        blank: true,
        pending: false,
      ),
      235,
    );
    expect(
      scan.surveyDelay(
        1100,
        500,
        100,
        changed: true,
        blank: false,
        pending: false,
      ),
      500,
    );
    expect(
      scan.surveyDelay(
        3100,
        500,
        100,
        changed: false,
        blank: true,
        pending: false,
      ),
      500,
    );
    expect(
      scan.surveyDelay(
        4000,
        500,
        245,
        changed: true,
        blank: false,
        pending: false,
      ),
      500,
    );
    expect(
      scan.surveyDelay(
        4400,
        215,
        100,
        changed: true,
        blank: false,
        pending: true,
      ),
      215,
    );
    expect(scan.probeDelay(0, 100, 500, fresh: true), 185);
    expect(scan.probeDelay(200, 100, 500, fresh: true), null);
  });
}
