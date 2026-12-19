/// Select entire Chinese lines so names and acronyms inside them survive.
abstract final class ChineseCaption {
  static final _han = RegExp(r'[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]');
  static final _kanaOrHangul = RegExp(r'[\u3040-\u30ff\uac00-\ud7af]');
  static final _language = RegExp(
    r'^(ai-)?(zh|yue|cmn|zho|chi|chs|cht|cn)(-|$)',
  );

  // Like visAware's Chinese mode, classify the assembled row, not its
  // screen position or the ratio of Latin words to Chinese characters.
  static final _ideograph = RegExp(
    r'[\p{Unified_Ideograph}\uf900-\ufaff\u{2f800}-\u{2fa1f}〇]',
    unicode: true,
  );
  static final _hanOrLatin = RegExp(
    r'[\p{Script=Han}\p{Script=Latin}]',
    unicode: true,
  );
  static final _letter = RegExp(r'\p{L}', unicode: true);

  static bool isChineseRow(String text) =>
      _ideograph.hasMatch(text) &&
      !_letter.hasMatch(text.replaceAll(_hanOrLatin, ''));

  static bool language(String code) =>
      _language.hasMatch(code.trim().toLowerCase().replaceAll('_', '-'));

  static final _latin = RegExp(r'[A-Za-zＡ-Ｚａ-ｚ]');
  static final _latinScript = RegExp(r'\p{Script=Latin}', unicode: true);

  // CC has reliable timing, so short replies and names need no OCR voting.
  static String english(String text) {
    if (!_latin.hasMatch(text) ||
        _letter.hasMatch(text.replaceAll(_latinScript, '')))
      return '';
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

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
  CaptionHistory({this.ocr = false, this.englishFallback = false});

  final bool ocr;
  final bool englishFallback;
  static final _symbol = RegExp(
    r'[\u3400-\u9fff\uf900-\ufaffA-Za-z0-9０-９Ａ-Ｚａ-ｚ]',
  );
  static final _ocrSymbol = RegExp(
    r'[\p{Script=Han}\p{Script=Latin}0-9０-９]|(?<=[0-9０-９])[.．](?=[0-9０-９])',
    unicode: true,
  );
  List<String> _rows = const [];
  List<String> _missing = const [];
  String? _pending;
  // Scoped to currently visible rows. Never cache lines across a seek.
  Map<String, _Reading> _readings = {};

  static String _foldWidth(String value) => String.fromCharCodes(
    value.runes.map((c) => c >= 0xff01 && c <= 0xff5e ? c - 0xfee0 : c),
  );
  int _blanks = 0;
  String _last = '';
  bool continuation = false;

  void reset() {
    _rows = const [];
    _missing = const [];
    _pending = null;
    _readings.clear();
    _last = '';
    _blanks = 0;
    continuation = false;
  }

  String? update(List<String> lines, {bool confirmed = false}) {
    continuation = false;
    if (ocr) return _updateOcr(lines, confirmed);
    final content = lines.join('\n');
    var text = ChineseCaption.extract(content);
    if (englishFallback && text.isEmpty) text = ChineseCaption.english(content);
    if (text.isEmpty) {
      if (++_blanks >= 2) reset();
      return null;
    }
    _blanks = 0;
    final symbols = _symbol.allMatches(text).toList();
    final key = symbols.map((m) => m[0]!).join().toLowerCase();
    // A standalone "OpenAI" following "這是 OpenAI" is a new cue.
    if (englishFallback &&
        ChineseCaption._han.hasMatch(_last) !=
            ChineseCaption._han.hasMatch(key)) {
      _last = '';
    }
    final previous = _last;
    if (key.isEmpty || key == previous) return null;
    // A partial OCR dropout or the previous top line scrolling away.
    if (key.length >= 2 &&
        (previous.startsWith(key) || previous.endsWith(key))) {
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

  String? _updateOcr(List<String> lines, bool confirmed) {
    final pending = _pending;
    _pending = null;
    final rows = <String, String>{};
    final input = <String, String>{};
    final english = englishFallback && !lines.any(ChineseCaption.isChineseRow);
    for (final line in lines) {
      if (!ChineseCaption.isChineseRow(line) &&
          !(english && RegExp(r'[A-Za-z]').hasMatch(line)))
        continue;
      final text = line.trim().replaceAll(RegExp(r'\s+'), ' ');
      final key = _ocrSymbol
          .allMatches(_foldWidth(text))
          .map((m) => m[0]!)
          .join()
          .toLowerCase();
      input.putIfAbsent(key, () => text);
    }
    final next = <String, _Reading>{};
    for (final MapEntry(:key, value: text) in input.entries) {
      // Match one observation per row even if the other speaker changes.
      var reading = _readings.remove(key);
      if (!confirmed && reading == null && _blanks == 0) {
        for (final old in _readings.keys.toList()) {
          if (input.containsKey(old)) continue;
          if (!key.startsWith(old) &&
              !old.startsWith(key) &&
              !old.endsWith(key) &&
              ocrVariant(old, key)) {
            reading = _readings.remove(old);
            break;
          }
        }
      }
      reading ??= _Reading(key, text);
      reading.observe(key, text);
      next[reading.key] = reading;
      rows[reading.key] = reading.text;
    }
    if (rows.isEmpty) {
      _missing = const [];
      // A short answer after a pause can be a new turn in dialogue.
      if (++_blanks >= (_last.length <= 4 ? 2 : 4)) reset();
      return null;
    }
    _readings = next;
    final gap = _blanks;
    _blanks = 0;
    final key = rows.keys.join();
    final previous = _last;
    final before = _rows;
    if (key == previous) {
      _missing = const [];
      _rows = rows.keys.toList();
      return null;
    }
    // Compare complete rows first. A new short reply can be embedded in
    // the previous sentence, and a retained row can move up or down.
    final fresh = rows.keys
        .where((k) => !before.contains(k) && !_missing.contains(k))
        .toList();
    // Keep a dropped line for one sample only when another row remains.
    _missing = before.length > 1 && before.any(rows.containsKey)
        ? before.where((k) => !rows.containsKey(k)).toList()
        : const [];
    if (fresh.isEmpty) {
      _rows = rows.keys.toList();
      _last = key;
      return null;
    }
    final single = before.length == 1 && rows.length == 1;
    if (!confirmed &&
        single &&
        gap == 0 &&
        !key.startsWith(previous) &&
        (previous.startsWith(key) || previous.endsWith(key)) &&
        pending != key) {
      // A transient misread disappears on the next sample. A stable edit
      // must not be suppressed for the entire duration of a new subtitle.
      _pending = key;
      return null;
    }
    _last = key;
    _rows = rows.keys.toList();
    if (fresh.length < rows.length) {
      continuation = true;
      return fresh.map((k) => rows[k]!).join('。');
    }
    final text = rows.values.join('。');
    var overlap = 0;
    // One missed frame can hide an expansion of a short question. Require
    // the entire question before the punctuation to match, not just a prefix.
    final resumedQuestion =
        gap == 1 &&
        single &&
        confirmed &&
        previous.length >= 2 &&
        previous.length <= 3 &&
        text.contains(RegExp('[?？]')) &&
        _ocrSymbol
                .allMatches(_foldWidth(text.split(RegExp('[?？]')).first))
                .map((m) => m[0]!)
                .join()
                .toLowerCase() ==
            previous;
    if ((gap == 0 || resumedQuestion) && previous.isNotEmpty) {
      if (key.startsWith(previous)) {
        overlap = previous.length;
      } else if (single) {
        // A running caption may discard the beginning as new words arrive.
        for (var n = key.length - 1; n >= 4; n--) {
          if (previous.endsWith(key.substring(0, n))) {
            overlap = n;
            break;
          }
        }
      }
    }
    if (overlap > 0) {
      var offset = 0;
      for (final symbol in _ocrSymbol.allMatches(text)) {
        if (offset == overlap) {
          continuation = true;
          return text.substring(symbol.start);
        }
        offset += symbol[0]!.toLowerCase().length;
      }
    }
    return text;
  }

  // Preserve changes to numbers, Latin names and common negations.
  static final _significant = RegExp(
    r'[.．0-9０-９a-zａ-ｚ零〇一二两兩三四五六七八九十百千万萬亿億不没沒无無未非别別]',
  );

  static bool ocrVariant(String a, String b) {
    final shorter = a.length < b.length ? a.length : b.length;
    if (shorter < 6) return false;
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

/// Ignore oscillation without delaying unrelated dialogue or word extensions.
final class _Reading {
  _Reading(this.key, this.text);
  String key;
  String text;
  String? _candidate;
  int _hits = 0;
  int _confirmed = 0;
  final _spoken = <String, int>{};

  void observe(String value, String original) {
    // Retire old spellings so a genuine later return can be spoken.
    _spoken.removeWhere((_, age) => age >= 8);
    _spoken.updateAll((_, age) => age + 1);
    if (value == key || _spoken.containsKey(value)) {
      if (value != key) _spoken[value] = 0;
      _candidate = null;
      _confirmed++;
      return;
    }
    _hits = value == _candidate ? _hits + 1 : 1;
    _candidate = value;
    // A well-established reading needs stronger evidence to be replaced.
    if (_hits < (_confirmed >= 2 ? 3 : 2)) return;
    _spoken[key] = 0;
    key = value;
    text = original;
    _confirmed = _hits;
    _candidate = null;
  }
}
