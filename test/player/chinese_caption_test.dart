import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/plugin/pl_player/utils/chinese_caption.dart';
import 'package:PiliPlus/plugin/pl_player/utils/cc_speech_timeline.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('resume a short question after one missing OCR sample', () {
    final h = CaptionHistory(ocr: true);
    expect(h.update(['你懂吧？'], confirmed: true), '你懂吧？');
    expect(h.update([]), null);
    expect(h.update(['你懂吧？就是…'], confirmed: true), '就是…');
    expect(h.continuation, true);
    h.reset();
    h.update(['你懂吧？'], confirmed: true);
    h.update([]);
    h.update([]);
    expect(h.update(['你懂吧？就是…'], confirmed: true), '你懂吧？就是…');
  });
  test('OCR stabilizes alternating spellings independently for each row', () {
    for (final pair in [
      ['我得找高人指点两下', '我得找高人指占两下'],
      ['我今天下午要去台北吃飯', '我今天下午要去台北吃飲'],
      ['你怎么看 X 上那些人', '你怎么看 Ｘ 上那些人'],
    ]) {
      final h = CaptionHistory(ocr: true);
      expect(h.update([pair.first]), pair.first);
      for (final i in [0, 1, 1, 0, 0, 1, 1, 0, 0]) {
        expect(h.update([pair[i]]), null);
      }
      expect(h.update([pair.last, '請進']), '請進');
      expect(h.update([pair.first, '你好']), '你好');
      h.reset();
      expect(h.update([pair.first]), pair.first);
    }
  });

  test('keep real changes and prevent repeated flips after confirmation', () {
    final h = CaptionHistory(ocr: true);
    const a = '我今天要去台北吃飯';
    const b = '我今天要去台南吃飯';
    expect(h.update([a]), a);
    expect(h.update([a]), null);
    expect(h.update([b]), null);
    expect(h.update([b]), null);
    expect(h.update([b]), b);
    for (final s in [a, a, a, b, b, a, a, a]) {
      expect(h.update([s]), null);
    }
    expect(h.update(['下一位請進']), '下一位請進');
    expect(h.update([a]), a);
    expect(h.update([b, a]), b);
  });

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

  test('keep Latin words inside Chinese and ignore separate translation', () {
    expect(
      ChineseCaption.extract(
        '今天用 iPhone 16 Pro 測試 VoiceOver\nTesting VoiceOver',
      ),
      '今天用 iPhone 16 Pro 測試 VoiceOver',
    );
    expect(ChineseCaption.extract('AI 怎麼用？'), 'AI 怎麼用？');
    expect(ChineseCaption.extract('Just English'), '');
    expect(ChineseCaption.language('AI_CHS'), true);
    final sub = Subtitle.fromJson({
      'subtitle_url': 'https://example.com/a',
      'subtitle_url_v2': '//example.com/b',
    });
    expect(sub.captionUrls, ['https://example.com/a', 'https://example.com/b']);
    expect(
      Subtitle.fromJson({
        'subtitle_url': '',
        'subtitle_url_v2': '//example.com/c',
      }).captionUrls,
      ['https://example.com/c'],
    );
  });

  test('incremental text, partial drops, scrolling and reset', () {
    final h = CaptionHistory();
    expect(h.update(['今天用 iPhone']), '今天用 iPhone');
    expect(h.update(['今天用iPhone 測試']), '測試');
    expect(h.continuation, true);
    expect(h.update(['今天用 iPhone']), null);
    expect(h.update(['今天用 iPhone 測試 VoiceOver']), 'VoiceOver');
    expect(h.update(['這是第一行', '這是第二行']), '這是第一行。這是第二行');
    expect(h.update(['這是第二行', '最後一行']), '最後一行');
    expect(h.update(['最後一行']), null);
    expect(h.update(['完全不同的新句子']), '完全不同的新句子');
    expect(h.continuation, false);
    h.reset();
    expect(h.update(['完全不同的新句子']), '完全不同的新句子');
  });

  test('OCR keeps a fixed bilingual line through cuts and missed frames', () {
    final h = CaptionHistory(ocr: true);
    const first = '罗琳的文字里有一种特别英式的荒诞幽默';
    const second = '可说到拍剧本身，还有我们一路建立起来的合作关系';
    expect(h.update([first, 'English translation']), first);
    expect(h.update([first.replaceFirst('诞', '廷')]), null);
    expect(h.update([first]), null);
    expect(h.update([]), null);
    expect(h.update([]), null);
    expect(h.update([first]), null);
    expect(h.update([second]), second);
    expect(
      h.update([second.replaceFirst('我们', '我').replaceFirst('作', '昨')]),
      null,
    );
    expect(h.update([second]), null);
    expect(h.update(['$second很重要']), '很重要');
    expect(h.continuation, true);
    h.reset();
    expect(h.update([second]), second);
    for (var i = 0; i < 4; i++) {
      h.update([]);
    }
    expect(h.update([second]), second);
  });

  test('OCR preserves changed numbers, names, negations and short replies', () {
    final h = CaptionHistory(ocr: true);
    for (final line in [
      '今天用 iPhone 16 Pro 測試',
      '今天用 iPhone 17 Pro 測試',
      '今天用 iPhone 17 ProX 測試',
      '今天不用 iPhone 17 ProX 測試',
      '是我',
      '是他',
    ]) {
      expect(h.update([line]), line);
    }
    final cc = CaptionHistory();
    const line = '這是一句足夠長的測試字幕';
    expect(cc.update([line]), line);
    expect(cc.update([line.replaceFirst('句', '段')]), '這是一段足夠長的測試字幕');
  });

  test('OCR classifies each assembled row by text, including rare Han', () {
    final h = CaptionHistory(ocr: true);
    expect(h.update(['2026', 'Hello world', 'ありがとう世界', '한글中文']), null);
    expect(
      h.update(['English first', '用 iPhone 16 Pro Max 和 Café']),
      '用 iPhone 16 Pro Max 和 Café',
    );
    expect(h.update(['用 iPhone 16 Pro Max 和 Café', 'English second']), null);
    expect(h.update(['𠮷']), '𠮷');
    expect(h.update(['〇']), '〇');
    expect(h.update(['長度為 3.5 公分']), '長度為 3.5 公分');
    expect(h.update(['長度為 35 公分']), '長度為 35 公分');
  });

  test('OCR confirms persistent edits and lets short replies return', () {
    final h = CaptionHistory(ocr: true);
    const a = '我今天下午要去台北吃飯';
    const b = '我今天下午要去台南吃飯';
    expect(h.update([a]), a);
    expect(h.update([b]), null);
    expect(h.update([b]), b);
    expect(h.update(['吃飯']), null);
    expect(h.update(['吃飯']), '吃飯');
    h.update([]);
    h.update([]);
    expect(h.update(['吃飯']), '吃飯');
    h.reset();
    expect(h.update([a]), a);
  });

  test('OCR tracks retained rows, temporary drops, reflow and scrolling', () {
    final h = CaptionHistory(ocr: true);
    expect(h.update(['你在哪裡', '在這裡']), '你在哪裡。在這裡');
    expect(h.update(['你在哪裡']), null);
    expect(h.update(['你在哪裡', '在這裡']), null);
    expect(h.update(['快點過來', '在這裡']), '快點過來');
    expect(h.update(['在這裡', '一起回家']), '一起回家');
    expect(h.update(['在這裡一起回家']), null);
    expect(h.update(['一起回家吃飯']), '吃飯');
    expect(h.continuation, true);
    expect(h.update(['一起回家吃飯吧']), '吧');
  });

  test(
    'overlapping Chinese CC reads only the extension, then replays after seek',
    () {
      final spoken = <String>[];
      final t = CcSpeechTimeline(
        speak: (s, _) => spoken.add(s),
        append: (s) => spoken.add('+$s'),
        stop: () {},
      );
      t.setTrack(const [
        CcSpeechCue(0, 1000, '我用'),
        CcSpeechCue(500, 1800, '我用 iOS'),
      ], 'zh');
      for (final ms in [100, 600, 1200]) {
        t.update(Duration(milliseconds: ms), playing: true);
      }
      t.silence();
      t.update(const Duration(milliseconds: 1200), playing: true);
      expect(spoken, ['我用', '+iOS', '我用 iOS']);
    },
  );
}
