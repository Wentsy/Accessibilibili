import 'package:PiliPlus/plugin/pl_player/utils/caption_decision.dart';
import 'package:PiliPlus/plugin/pl_player/utils/caption_preview.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('later agreement corrects the first sample without speaking early', () {
    final clock = CaptionPreviewClock()..position = 1000;
    final decision = CaptionDecision();
    final heard = <String>[];
    void send(String text, bool append) => heard.add(text);
    for (final (ms, text, score) in [
      (1520, '我們今天去北亰', .72),
      (1770, '我們今天去北京', .93),
      (1980, '我們今天去北京', .94),
      (2240, '我們今天去北京', .94),
    ]) {
      expect(clock.sample(ms), true);
      final result = decision.observe(text, score, sameStrokes: true);
      if (result != null) clock.enqueue(result, false);
      clock.finish(decision.pending);
    }
    clock.position = 1519;
    clock.drain(send);
    expect(heard, <String>[]);
    clock.position = 1520;
    clock.drain(send);
    clock.position = 2400;
    clock.drain(send);
    expect(heard, ['我們今天去北京']);
  });

  test(
    'successive short turns keep separate times and reject stale frames',
    () {
      final clock = CaptionPreviewClock();
      final heard = <String>[];
      void send(String text, bool append) => heard.add(text);
      clock.sample(1200);
      clock.enqueue('好', false);
      clock.sample(1450);
      clock.enqueue('走吧', true);
      expect(clock.sample(1230), false);
      clock.position = 1300;
      clock.drain(send);
      expect(heard, ['好']);
      clock.position = 1450;
      clock.drain(send);
      expect(heard, ['好', '走吧']);
    },
  );
}
