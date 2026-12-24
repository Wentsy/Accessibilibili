import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart' show AttributedString;

// Shared Han characters stay readable in Chinese. Keep Latin, Bopomofo,
// punctuation, numbers and emoji. Include kana marks with Common/Inherited
// script so a lone prolonged sound mark cannot trigger Japanese speech.
final _foreignRun = RegExp(
  r'(?:[\u3031-\u3035\u3099-\u309c\u30fc\uff70\uff9e\uff9f]'
  r'|[^\p{Script=Han}\p{Script=Latin}\p{Script=Bopomofo}'
  r'\p{Script=Common}\p{Script=Inherited}\p{N}\p{P}\p{S}])+',
  unicode: true,
);
final _readable = RegExp(r'[\p{L}\p{N}\p{Extended_Pictographic}]', unicode: true);

/// Only filter the spoken label. Do not pass source offsets to VoiceOver
/// after filtering or set a locale that would force a voice change.
AttributedString voiceOverLabel(String text) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS ||
      !_foreignRun.hasMatch(text)) {
    return AttributedString(text);
  }
  final spoken = text.replaceAll(_foreignRun, ' ').trim();
  return AttributedString(_readable.hasMatch(spoken) ? spoken : '外語內容');
}
