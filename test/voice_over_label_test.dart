import 'dart:ui' as ui;

import 'package:PiliPlus/common/a11y/voice_over_label.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  List<String> spans(String text) {
    final label = voiceOverLabel(text);
    expect(label.string, text);
    return label.attributes.cast<ui.LocaleStringAttribute>().map((a) {
      return '${a.locale.languageCode}:${text.substring(a.range.start, a.range.end)}';
    }).toList();
  }

  test('nickname does not change the language of the reply', () {
    const reply = '出来た-摸鱼怪 說：沉浸在自己的创作中了。劳动真的能使人快乐，前提是你当老板，而不是给别人干活。，87 個讚，2天前評論';
    expect(spans(reply), ['ja:出来た', 'zh:${reply.substring(3)}']);
  });

  test('mixed scripts preserve UTF-16 offsets and resume Chinese', () {
    expect(spans('中文🎵かな後한글跟Привет結尾'), [
      'zh:中文🎵', 'ja:かな', 'zh:後', 'ko:한글', 'zh:跟', 'ru:Привет', 'zh:結尾',
    ]);
    expect(spans('前ไทย中γειά後'), ['zh:前', 'th:ไทย', 'zh:中', 'el:γειά', 'zh:後']);
    expect(spans('中文た中文'), ['zh:中文', 'ja:た', 'zh:中文']);
    expect(spans('作者：出来た-摸鱼怪'), ['zh:作者：', 'ja:出来た', 'zh:-摸鱼怪']);
    expect(spans('한국어Привет中文'), ['ko:한국어', 'ru:Привет', 'zh:中文']);
    expect(spans('中文 ABC'), isEmpty);
    expect(spans('こんにちは'), isEmpty);
  });

  test('other platforms keep plain labels', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(spans('中文かな'), isEmpty);
  });
}
