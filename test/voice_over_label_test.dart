import 'package:PiliPlus/common/a11y/voice_over_label.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  void check(String original, String expected) {
    final label = voiceOverLabel(original);
    expect(label.string, expected);
    expect(label.attributes, isEmpty);
  }

  test('mixed nickname preserves Han, reply and timestamp', () {
    const tail = '-摸鱼怪 說：沉浸在自己的创作中了。劳动真的能使人快乐，前提是你当老板，而不是给别人干活。，87 個讚，2天前評論';
    check('出来た$tail', '出来 $tail');
  });

  test('omit intervening scripts without joining English words', () {
    check('中文🎵かな後한글跟Привет結尾', '中文🎵 後 跟 結尾');
    check('前ไทย中γειά後', '前 中 後');
    check('Hello한국어World', 'Hello World');
    check('通知ー中文', '通知 中文');
    check('中文العربيةABC', '中文 ABC');
    check('こんにちは！', '外語內容');
    check('한국어123', '123');
    check('日本語🎵', '日本語🎵');
    check('中文 ABC 12:30 👩‍💻', '中文 ABC 12:30 👩‍💻');
    check('𠀀かな測試', '𠀀 測試');
  });

  test('other platforms keep original text', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    check('中文かな', '中文かな');
  });
}
