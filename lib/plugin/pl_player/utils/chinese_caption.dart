/// Select entire Chinese lines so names and acronyms inside them survive.
abstract final class ChineseCaption {
  static final _han = RegExp(r'[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]');
  static final _kanaOrHangul = RegExp(r'[\u3040-\u30ff\uac00-\ud7af]');
  static final _language = RegExp(
    r'^(ai-)?(zh|yue|cmn|zho|chi|chs|cht|cn)(-|$)',
  );

  static bool language(String code) =>
      _language.hasMatch(code.trim().toLowerCase().replaceAll('_', '-'));

  static String extract(String text) {
    final lines = <String>{};
    for (final line in text.split(RegExp(r'[\r\n]+'))) {
      if (!_han.hasMatch(line) || _kanaOrHangul.hasMatch(line)) continue;
      lines.add(line.replaceAll(RegExp(r'\s+'), ' ').trim());
    }
    return lines.join('。');
  }
}

/// Match without punctuation, but speak the original spelling of the suffix.
final class CaptionHistory {
  CaptionHistory({this.ocr = false});

  final bool ocr;
  static final _symbol = RegExp(
    r'[\u3400-\u9fff\uf900-\ufaffA-Za-z0-9０-９Ａ-Ｚａ-ｚ]',
  );
  int _blanks = 0;
  String _last = '';
  bool continuation = false;

  void reset() {
    _last = '';
    _blanks = 0;
    continuation = false;
  }

  String? update(List<String> lines) {
    continuation = false;
    final text = ChineseCaption.extract(lines.join('\n'));
    if (text.isEmpty) {
      if (++_blanks >= (ocr ? 4 : 2)) reset();
      return null;
    }
    _blanks = 0;
    final symbols = _symbol.allMatches(text).toList();
    final key = symbols.map((m) => m[0]!).join().toLowerCase();
    final previous = _last;
    if (key.isEmpty || key == previous) return null;
    // A partial OCR dropout or the previous top line scrolling away.
    if (key.length >= 2 &&
        (previous.startsWith(key) || previous.endsWith(key))) {
      return null;
    }
    // Keep the spoken reference stable when Vision alternates between
    // spellings across a cut. A real append must still reach suffix handling.
    if (ocr && !key.startsWith(previous) && _ocrVariant(previous, key)) {
      return null;
    }
    _last = key;
    if (previous.isEmpty) return text;

    int overlap = 0;
    if (key.startsWith(previous)) {
      overlap = previous.length;
    } else {
      // Require a substantial overlap unless a complete short line rolled up.
      final firstLine = text.split('。').first;
      final lineKey = _symbol
          .allMatches(firstLine)
          .map((m) => m[0]!)
          .join()
          .toLowerCase();
      for (
        var n = previous.length < key.length ? previous.length : key.length - 1;
        n >= 2;
        n--
      ) {
        if (n < 4 && (n != lineKey.length || !text.contains('。'))) continue;
        if (previous.endsWith(key.substring(0, n))) {
          overlap = n;
          break;
        }
      }
    }
    if (overlap == 0) return text;
    continuation = true;
    return text.substring(symbols[overlap].start);
  }

  // Preserve changes to numbers, Latin names and common negations.
  static final _significant = RegExp(
    r'[0-9０-９a-zａ-ｚ零〇一二两兩三四五六七八九十百千万萬亿億不没沒无無未非别別]',
  );

  static bool _ocrVariant(String a, String b) {
    final shorter = a.length < b.length ? a.length : b.length;
    if (shorter < 9) return false;
    final limit = shorter >= 18 ? 2 : 1;
    if ((a.length - b.length).abs() > limit) return false;
    String significant(String s) =>
        _significant.allMatches(s).map((m) => m[0]!).join();
    if (significant(a) != significant(b)) return false;

    // At most two edits. Walk equal runs without a quadratic distance table.
    bool matches(int i, int j, int remaining) {
      while (i < a.length && j < b.length && a[i] == b[j]) {
        i++;
        j++;
      }
      if (i == a.length || j == b.length) {
        return (a.length - i) + (b.length - j) <= remaining;
      }
      if (remaining == 0) return false;
      return matches(i + 1, j + 1, remaining - 1) ||
          matches(i + 1, j, remaining - 1) ||
          matches(i, j + 1, remaining - 1);
    }

    return matches(0, 0, limit);
  }
}
