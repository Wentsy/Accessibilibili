import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart' show AttributedString;

// Keep shared Han characters Chinese except in a short, delimited Japanese
// token such as 出来た- at the start of a nickname.
const _kana = r'[\u3041-\u3096\u3099-\u309f\u30a1-\u30fa\u30fc-\u30ff\uff66-\uff9f]';
final _runs = RegExp(
  '($_kana+)'
  r'|([\u1100-\u11ff\u3131-\u318e\uac00-\ud7a3]+)'
  r'|([А-Яа-яЁё]+)'
  r'|([\u0e01-\u0e3a\u0e40-\u0e4e]+)'
  r'|([\u0386-\u03ce\u1f00-\u1fff]+)',
  unicode: true,
);
final _shortPrefix = RegExp(r'(?:^|[\s，。：、（「【_-])([\u3400-\u9fff]{1,2})$');
final _boundary = RegExp(r'[\s，。：、）」】!?！？_-]');
final _han = RegExp(r'[\u3400-\u9fff]');
const _languages = ['ja', 'ko', 'ru', 'th', 'el'];

AttributedString voiceOverLabel(String text) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS ||
      !_han.hasMatch(text)) {
    return AttributedString(text);
  }

  // RegExp offsets and Flutter TextRange both use UTF-16 code units.
  final attributes = <ui.StringAttribute>[];
  void mark(int start, int end, String language) {
    if (start >= end) return;
    attributes.add(ui.LocaleStringAttribute(
      range: ui.TextRange(start: start, end: end),
      locale: ui.Locale(language),
    ));
  }

  var cursor = 0;
  for (final run in _runs.allMatches(text)) {
    var group = 1;
    while (run.group(group) == null) {
      group++;
    }
    var start = run.start;
    if (group == 1 && start > cursor &&
        (run.end == text.length || _boundary.hasMatch(text[run.end]))) {
      // Include one preceding character to check the left boundary.
      final left = text.substring(start > 3 ? start - 3 : 0, start);
      final prefix = _shortPrefix.firstMatch(left)?.group(1);
      if (prefix != null) start -= prefix.length;
    }
    mark(cursor, start, 'zh');
    mark(start, run.end, _languages[group - 1]);
    cursor = run.end;
  }
  if (cursor != 0) mark(cursor, text.length, 'zh');
  return AttributedString(text, attributes: attributes);
}
