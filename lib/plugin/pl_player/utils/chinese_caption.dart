/// Keep the Chinese line of bilingual subtitles, including numbers and punctuation.
abstract final class ChineseCaption {
  static final _han = RegExp(r'[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]');
  static final _other = RegExp(
    r'[^\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff0-9０-９，。！？、：；「」『』…,.!?%％\s]+',
  );
  static final _kanaOrHangul = RegExp(r'[\u3040-\u30ff\uac00-\ud7af]');

  static bool language(String code) =>
      RegExp(r'^(ai-)?(zh|yue|cmn)(-|$)')
          .hasMatch(code.toLowerCase().replaceAll('_', '-'));

  static String extract(String text) {
    final lines = <String>{};
    for (final line in text.split(RegExp(r'[\r\n]+'))) {
      if (!_han.hasMatch(line) || _kanaOrHangul.hasMatch(line)) continue;
      final cleaned = line
          .replaceAll(_other, ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (cleaned.isNotEmpty) lines.add(cleaned);
    }
    return lines.join('。');
  }
}

/// A single missed frame should not make the same subtitle play twice.
final class CaptionHistory {
  int _blanks = 0;
  String _last = '';

  void reset() {
    _last = '';
    _blanks = 0;
  }

  String? update(List<String> lines) {
    final text = ChineseCaption.extract(lines.join('\n'));
    if (text.isEmpty) {
      if (++_blanks >= 2) _last = '';
      return null;
    }
    _blanks = 0;
    final key = text.replaceAll(RegExp(r'[\s，。！？、：；…,.!?]'), '');
    if (key == _last) return null;
    _last = key;
    return text;
  }
}
