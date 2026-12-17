import 'package:PiliPlus/plugin/pl_player/utils/chinese_caption.dart';
import 'package:PiliPlus/plugin/pl_player/utils/cc_speech_timeline.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('select Chinese and suppress repeated video captions', () {
    expect(ChineseCaption.language('ai-zh-Hans'), true);
    expect(ChineseCaption.language('zh_TW'), true);
    expect(ChineseCaption.language('en'), false);
    expect(ChineseCaption.extract('Hello\n你好'), '你好');
    expect(ChineseCaption.extract('今天是第3天\nDay 3'), '今天是第3天');
    expect(ChineseCaption.extract('ありがとう世界\nEnglish only'), '');
    expect(ChineseCaption.extract('第一行\n第二行'), '第一行。第二行');
    final history = CaptionHistory();
    expect(history.update(['晚安', 'Good night']), '晚安');
    expect(history.update(['晚安。']), null);
    expect(history.update([]), null);
    expect(history.update(['晚安']), null);
    history.update([]);
    history.update([]);
    expect(history.update(['晚安']), '晚安');
    history.reset();
    expect(history.update(['晚安']), '晚安');
    final cues = CcSpeechCue.fromBilibili([
      {'from': 0, 'to': 2, 'content': '你好\nHello'},
      {'from': 2, 'to': 4, 'content': 'English'},
    ], chineseOnly: true);
    expect(cues.single.text, '你好');
    expect(cues.single.endMs, 2000);
  });
}
