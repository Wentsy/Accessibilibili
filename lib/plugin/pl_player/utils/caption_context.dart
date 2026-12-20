import 'caption_decision.dart';
import 'caption_overlay.dart';
import 'caption_proof.dart';
import 'chinese_caption.dart';

/// A short speech history across OCR layout changes. Compare whole lines,
/// not individual words in a running caption.
final class CaptionEcho {
  static final _noise = RegExp(
    r'(?<![0-9])[.．]|[.．](?![0-9])|[^\p{L}\p{N}.．]',
    unicode: true,
  );
  final _recent = <({String body, String speaker, int time})>[];

  // Coverage belongs to an observed, already delivered cue, not an
  // ever-growing speech cooldown. Keep one adjacent frame of uncertainty.
  static final _cueHan = RegExp(r'[\u3400-\u9fff]');
  static const _cueCaptureGapMs = 1400;
  ({String key, Set<String> clauses})? _visibleCue;
  final _retiredCues = <String, int>{};
  ({String key, int at})? _currentCue, _previousCue;
  int _visibleAt = -1;
  int _visibleMisses = 0;

  static String? _cueKey(String? text, {int minimum = 8}) {
    if (text == null || text.length > 160 ||
        CaptionDecision.dialogue(text) != text) return null;
    final key = _core(text);
    return key.length >= minimum && _cueHan.allMatches(key).length >= 3
        ? key
        : null;
  }

  // Derive coverage only from the delivered text. Never add OCR
  // guesses to the set: a chain of small edits could hide a new line.
  static Set<String> _clauses(String line, String whole) {
    final parts = <String>{};
    void add(String part) {
      final key = _cueKey(part, minimum: 6);
      if (key != null && whole.length >= key.length + 3) parts.add(key);
    }
    var start = 0;
    for (final cut in _separator.allMatches(line)) {
      add(line.substring(0, cut.start));
      add(line.substring(cut.end));
      if (start > 0) add(line.substring(start, cut.start));
      start = cut.end;
    }
    return parts;
  }

  static bool _covers(String whole, Set<String> clauses, String? key) {
    if (key == null) return false;
    if (whole == key || clauses.contains(key)) return true;
    if (key.length < 10) return false;
    // Only fold visually supported OCR edits against the original.
    // CaptionProof protects numbers, negations and Latin names.
    bool variant(String part) {
      if (part.length != key.length) return false;
      var edits = 0;
      for (var i = 0; i < part.length; i++) {
        if (part[i] != key[i] && ++edits > (key.length >= 18 ? 2 : 1)) return false;
      }
      return edits > 0 && CaptionProof.visualRevision(part, key);
    }
    return variant(whole) || clauses.any(variant);
  }

  void _retireVisible(int now) {
    final visible = _visibleCue;
    if (visible != null) {
      _retiredCues.remove(visible.key);
      _retiredCues[visible.key] = now;
      if (_retiredCues.length > 2) _retiredCues.remove(_retiredCues.keys.first);
    }
    _visibleCue = null;
    _visibleMisses = 0;
  }

  void _viewCue(String? text, int now) {
    _previousCue = _currentCue;
    final key = _cueKey(text, minimum: 6);
    _currentCue = key == null ? null : (key: key, at: now);
    final visible = _visibleCue;
    if (visible == null) return;
    if (now - _visibleAt > _cueCaptureGapMs) {
      _retireVisible(now);
      return;
    }
    if (_covers(visible.key, visible.clauses, key)) {
      _visibleAt = now;
      _visibleMisses = 0;
    } else if (++_visibleMisses >= 2 || (text != null && key == null)) {
      _retireVisible(now);
    }
  }

  bool visibleEcho(String text, int now) {
    final candidate = _cueKey(text, minimum: 6);
    final visible = _visibleCue;
    if (candidate == null || visible == null ||
        now - _visibleAt > _cueCaptureGapMs) return false;
    // Suppress before CaptionHistory can replace the complete sentence
    // with a crop. A timer flush need not wait for the whole line to return.
    if (_covers(visible.key, visible.clauses, candidate)) return true;
    final current = _currentCue, preceding = _previousCue;
    if (current == null || current.key != visible.key ||
        now - current.at > _cueCaptureGapMs) return false;
    // An old pending candidate can complete after a different cue was
    // delivered. Reject only with live evidence for that new spoken cue
    // and no adjacent observation of the older one.
    final retiredAt = _retiredCues[candidate];
    return retiredAt != null && now - retiredAt <= _cueCaptureGapMs &&
        preceding?.key != candidate;
  }

  bool _visibleReturn(String text, int now) {
    final candidate = _cueKey(text);
    final current = _currentCue, preceding = _previousCue;
    return candidate != null &&
        _retiredCues.containsKey(candidate) &&
        _visibleCue?.key != candidate &&
        current?.key == candidate &&
        preceding?.key == candidate &&
        now - current!.at <= _cueCaptureGapMs &&
        current.at - preceding!.at <= _cueCaptureGapMs;
  }

  // A single utterance can be split into a question and a short action
  // on the next scan. Keep its boundaries, not a global short-word ban.
  static final _clause = RegExp(r'[？?，,！!：:；;。]\s*');
  static final _action = RegExp(r'^[\u3400-\u9fff]{1,3}(?:一下|一遍|一次|看看|试试|試試)$');
  static final _switch = RegExp(r'^[换換搀攙掺摻挽焕]一下$');
  ({String head, String tail, String speaker, int time})? _split;

  void _rememberSplit(String line, String speaker, int now) {
    _split = null;
    final cut = _clause
        .allMatches(line)
        .where((m) => m.end < line.length)
        .lastOrNull;
    if (cut == null) return;
    final head = line
        .substring(0, cut.start)
        .toLowerCase()
        .replaceAll(_noise, '');
    final tail = line.substring(cut.end).replaceAll(_noise, '');
    if (head.length >= 5 && _action.hasMatch(tail)) {
      _split = (head: head, tail: tail, speaker: speaker, time: now);
    }
  }

  bool _clipped(String body, String speaker, int now) {
    final prior = _split;
    if (prior == null ||
        now - prior.time > 1450 ||
        (speaker.isNotEmpty && speaker != prior.speaker))
      return false;
    if (body == prior.head || body == prior.tail) return true;
    // Only accept a noisy action when the previously spoken verb is known.
    return (prior.tail == '换一下' || prior.tail == '換一下') &&
        _switch.hasMatch(body);
  }

  // Keep the actual output as the anchor, never the last rejected typo.
  // A corrected pass can be split, merged, or clipped at a clause boundary.
  ({String key, String original, String speaker, int time, Set<String> parts})?
  _spoken;

  void _rememberOutput(String line, String key, String speaker, int now) {
    final parts = <String>{};
    if (key.length >= 6 && key.length <= 120) {
      for (final part in line.split(_clause)) {
        final value = part.toLowerCase().replaceAll(_noise, '');
        if (value.length >= 3 &&
            value.length < key.length &&
            !_meaning.hasMatch(value) &&
            !_latin.hasMatch(value))
          parts.add(value);
      }
    }
    final current = _currentCue;
    final cueKey = _cueKey(line);
    if (_visibleCue != null && (speaker.isNotEmpty || cueKey != _visibleCue?.key)) {
      _retireVisible(now);
    }
    if (speaker.isEmpty && cueKey != null && current != null) {
      final clauses = _clauses(line, cueKey);
      // The first partial frame can flush the full pending sentence.
      // Seed from that full observation even when the live row is a crop.
      final prior = _previousCue;
      if (current.key == cueKey ||
          (prior != null && prior.key == cueKey &&
              current.at - prior.at <= _cueCaptureGapMs)) {
        final covered = _covers(cueKey, clauses, current.key);
        _visibleCue = (key: cueKey, clauses: clauses);
        _visibleAt = covered ? current.at : prior!.at;
        _visibleMisses = covered ? 0 : 1;
      }
    }
    _spoken = (
      key: key,
      original: line,
      speaker: speaker,
      time: now,
      parts: parts,
    );
  }

  // Compare before punctuation stripping: a horizontal stroke can alternate
  // between 一 and a dash. Never change the spoken text or fold numeric ranges.
  static final _stroke = RegExp(r'[-—–](?=[\u3400-\u9fff])');
  static final _numeric = RegExp(r'[0-9０-９〇零二两兩三四五六七八九十百千万萬亿億]');
  static String _strokeKey(String text) => text
      .toLowerCase()
      .replaceAll(_stroke, '一')
      .replaceAll(_noise, '')
      .replaceAll('旳', '的');

  // Compare only against the last accepted source. Require all content
  // characters (including quantities and negations) to align exactly.
  static final _particle = RegExp(r'[的旳昀]');
  static String _core(String line) =>
      _strokeKey(line).replaceAll(_particle, '');

  bool _covered(String line, String speaker, int now) {
    final last = _spoken;
    if (last == null ||
        last.speaker != speaker ||
        now - last.time > 4000 ||
        last.key.length < 9 ||
        last.original.length > 160 ||
        line.length < 8 ||
        line.length > 160)
      return false;
    final a = _core(last.original), b = _core(line);
    if (b.length < 8) return false;
    if (a == b) return true;
    // Require corroboration from a prior full reading. Never rewrite a
    // name or other standalone text based on the first glyph alone.
    if (now - last.time <= 3200 && a.length >= 10 && a.length == b.length &&
        a.substring(1) == b.substring(1) &&
        ((last.original.startsWith(RegExp(r'^首先[，,]')) &&
          line.startsWith(RegExp(r'^百先[，,]'))) ||
         (last.original.startsWith(RegExp(r'^百先[，,]')) &&
          line.startsWith(RegExp(r'^首先[，,]'))))) return true;
    // A second crop can contain only the last clause. Match complete
    // boundaries, including decimal points, before it replaces the anchor.
    if (now - last.time <= 3200 &&
        b.length >= 9 &&
        a.length >= b.length + 4 &&
        a.endsWith(b) &&
        _separator
            .allMatches(last.original)
            .any((cut) => _core(last.original.substring(cut.end)) == b))
      return true;
    if (now - last.time <= 1800 &&
        a.length >= 12 &&
        a.length == b.length &&
        CaptionProof.visualRevision(a, b))
      return true;
    // A clipped prefix can end at any comma, including the second
    // clause. Keep differences in numbers, negation and speaker intact.
    if (now - last.time <= 1800 &&
        a.startsWith(b) &&
        a.length > b.length &&
        RegExp(r'[，,、；;]$').hasMatch(line) &&
        _separator
            .allMatches(last.original)
            .any((cut) => _core(last.original.substring(0, cut.start)) == b))
      return true;
    return false;
  }

  // A later frame may recover a leading clause after we already read
  // the end of the line. Speak only the missing prefix, remember both.
  static final _separator = RegExp(r'[、，；;]|(?<![0-9]),|,(?![0-9])');
  String? _missingHead(String line, int now) {
    final last = _spoken;
    if (last == null ||
        last.speaker.isNotEmpty ||
        now - last.time > 1800 ||
        last.key.length < 8 ||
        line.length > 160 ||
        line.length <= last.key.length ||
        CaptionDecision.dialogue(line) != line)
      return null;
    for (final cut in _separator.allMatches(line)) {
      if (cut.start < 3 || line.length - cut.end < 8) continue;
      final tail = line.substring(cut.end).toLowerCase().replaceAll(_noise, '');
      final comparable = _core(tail);
      if ((tail == last.key ||
              (comparable.length >= 8 && comparable == _core(last.original))) &&
          RegExp(r'[一-鿿]').hasMatch(tail)) {
        final head = line.substring(0, cut.start).trim();
        if (head.replaceAll(_noise, '').length >= 3) return head;
      }
    }
    return null;
  }

  bool _sameSource(String line, String key, String speaker, int now) {
    final last = _spoken;
    if (last == null ||
        now - last.time > 1800 ||
        last.speaker != speaker ||
        key.length < 9 ||
        key.length > 120 ||
        last.key.length > 120)
      return false;
    final old = last.key;
    if ((key.length - old.length).abs() == 1 &&
        !_numeric.hasMatch(key) &&
        !_numeric.hasMatch(old) &&
        (_stroke.hasMatch(line) || _stroke.hasMatch(last.original))) {
      final a = _strokeKey(last.original), b = _strokeKey(line);
      if (a.length == b.length && (a == b || CaptionHistory.ocrVariant(a, b)))
        return true;
    }
    // Re-cropping can start inside a reduplicated expression, e.g. 一遍遍.
    if (key.length * 3 >= old.length * 2 &&
        old.endsWith(key) &&
        key[0] == key[1]) {
      final lost = old.substring(0, old.length - key.length);
      if (lost.endsWith('一') &&
          !_meaning.hasMatch(lost.substring(0, lost.length - 1)) &&
          !_latin.hasMatch(lost))
        return true;
    }
    return false;
  }

  // A recovered particle inside an already spoken sentence is not new
  // material. Require the complete trailing words to match.
  static bool _restoredParticle(String old, String key) {
    if (old.length < 10 || old.length > 120 || key.length != old.length + 1)
      return false;
    var i = 0;
    while (i < old.length && old[i] == key[i]) {
      i++;
    }
    return i >= 3 &&
        i <= old.length - 4 &&
        key[i] == '的' &&
        old.substring(i) == key.substring(i + 1);
  }

  bool _revision(String key, String speaker, int now) {
    final last = _spoken;
    if (last == null ||
        now - last.time > 1800 ||
        (speaker.isNotEmpty && speaker != last.speaker))
      return false;
    if (key.length == 3 && now - last.time <= 850 && last.key == key)
      return true;
    if (now - last.time <= 1150) {
      if (last.parts.contains(key)) return true;
      // Reflow may isolate one noisy clause alongside a genuinely new line.
      // Require a known boundary and visual support, never a fuzzy substring.
      if (key.length >= 5 &&
          last.parts.any((part) => CaptionProof.visualRevision(part, key)))
        return true;
    }
    if (key.length < 6 && now - last.time > 950) return false;
    return CaptionProof.visualRevision(last.key, key);
  }

  // A one-frame glitch around a quantity must not flush the previous
  // candidate as a fresh utterance. Require a stable parallel number
  // supporting the spoken value. Never rewrite or infer the new value.
  static final _digits = RegExp(r'[0-9]+(?:[.,][0-9]+)*');
  static final _quantity = RegExp(r'[零〇一二两兩三四五六七八九十百千萬万億亿0-9]+');
  static final _unsafe = RegExp(r'[不没沒无無未非别別否]');
  String? _held;
  int _heldTime = -1;

  // Compare whole integers only. Decimal values and compound units are
  // deliberately left to the usual quantity-sensitive dialogue path.
  static String _hanNumber(int n) {
    const chars = '零一二三四五六七八九';
    const units = ['', '十', '百', '千'];
    final result = StringBuffer();
    var zero = false;
    final digits = n.toString();
    for (var i = 0; i < digits.length; i++) {
      final place = digits.length - 1 - i;
      final digit = digits.codeUnitAt(i) - 48;
      if (digit == 0) {
        zero = true;
        continue;
      }
      if (zero) result.write('零');
      zero = false;
      if (i != 0 || place != 1 || digit != 1) result.write(chars[digit]);
      result.write(units[place]);
    }
    return result.toString();
  }

  bool holdQuantity(String line, int now, String? parallel, double score) {
    final last = _spoken;
    final previous = _held;
    _held = null;
    if (last == null ||
        last.speaker.isNotEmpty ||
        CaptionDecision.dialogue(line) != line ||
        now - last.time > 4000 ||
        score > .55 ||
        parallel == null ||
        line.length > 160 ||
        last.original.length > 160)
      return false;
    final before = _core(last.original), after = _core(line);
    if (before.length < 14 || before == after || before.length != after.length)
      return false;
    final numbers = _digits.allMatches(parallel);
    if (numbers.length != 1) return false;
    final value = numbers.single[0]!;
    final n = int.tryParse(value);
    if (n == null || n < 1 || n > 9999 || value != n.toString()) return false;
    final han = _hanNumber(n);
    for (final match in _quantity.allMatches(before)) {
      if (match[0] != value && match[0]!.replaceAll(RegExp('[兩两]'), '二') != han)
        continue;
      if ((match.start > 0 && '.．点點'.contains(before[match.start - 1])) ||
          (match.end < before.length && '.．点點'.contains(before[match.end])))
        continue;
      if (match.start < 4 ||
          before.length - match.end < 4 ||
          !after.startsWith(before.substring(0, match.start)) ||
          !after.endsWith(before.substring(match.end)))
        continue;
      final changed = after.substring(match.start, match.end);
      if (_unsafe.hasMatch(changed) || !_quantity.hasMatch(changed))
        return false;
      _held = after;
      final confirmed = previous == after && now - _heldTime <= 900;
      _heldTime = now;
      return !confirmed;
    }
    return false;
  }

  // A pending weak candidate can be flushed on the *next* frame, after
  // that frame has already returned to the spoken caption. Use the two
  // observed frames, not a longer global cooldown or a word blacklist.
  ({String key, int at, bool weak, bool once})? _frame, _beforeFrame;

  void observeFrame(
    String? line,
    double score,
    int now, {
    String? visibleLine,
  }) {
    _viewCue(visibleLine ?? line, now);
    final old = _frame;
    _beforeFrame = old;
    if (line == null || line.length > 160 ||
        CaptionDecision.dialogue(line) != line) {
      _frame = _beforeFrame = null;
      return;
    }
    final key = _core(line);
    _frame = (key: key, at: now, weak: score > 0 && score <= .55,
      once: old == null || old.key != key);
  }

  bool staleFrame(String line, int now) {
    final last = _spoken;
    final live = _frame;
    final past = _beforeFrame;
    if (last == null || live == null || past == null ||
        !past.weak || !past.once || last.speaker.isNotEmpty ||
        now - last.time > 4000 || now - live.at > 850 ||
        live.at - past.at > 1000 || line.length > 160 ||
        CaptionDecision.dialogue(line) != line) return false;
    final a = _core(last.original), b = _core(line);
    if (a.length < 14 || a.length > 100 || live.key != a ||
        past.key != b || b == a) return false;
    // One or two mixed ASCII glyphs picked up from a neighbouring label.
    if (b.endsWith(a) && b.length - a.length <= 3) {
      final prefix = b.substring(0, b.length - a.length);
      if (RegExp('[a-z]').hasMatch(prefix) && RegExp('[0-9]').hasMatch(prefix)
          && RegExp(r'^[a-z0-9]+$').hasMatch(prefix)) return true;
    }
    var l = 0, r = 0;
    while (l < a.length && l < b.length && a[l] == b[l]) { l++; }
    while (r < a.length-l && r < b.length-l &&
        a[a.length-1-r] == b[b.length-1-r]) { r++; }
    if (l < 3 || r < 3) return false;
    final lost = a.substring(l, a.length-r), gained = b.substring(l, b.length-r);
    if (lost.length > 1 || gained.length > 1 ||
        _unsafe.hasMatch(lost) || _unsafe.hasMatch(gained)) return false;
    if (lost.isEmpty || gained.isEmpty) {
      // A missing decimal digit plus an OCR-only stop in the middle of
      // the previous quantity. A well-formed new numeric cue still passes.
      if (gained.isNotEmpty || !RegExp('[0-9]').hasMatch(lost)) return false;
      final compact = line.replaceAll(RegExp(r'\s+'), '');
      return RegExp(r'[0-9]+[.．][0-9]+。').allMatches(compact).any(
        (m) => _core(compact.substring(0, m.end)).length == l,
      );
    }
    // Never conflate two valid quantities. Vision may replace one Han
    // numeral with a non-numeral inside a compound number.
    if (_quantity.hasMatch(lost) || _quantity.hasMatch(gained)) {
      return _quantity.hasMatch(lost) && !_quantity.hasMatch(gained) &&
          (_quantity.hasMatch(a[l-1]) || _quantity.hasMatch(a[l+1]));
    }
    return CaptionProof.visualRevision(a, b);
  }

  int _turnStart = -1;
  void reset() {
    _turnStart = -1;
    _visibleCue = null;
    _retiredCues.clear();
    _currentCue = _previousCue = null;
    _visibleMisses = 0;
    _frame = _beforeFrame = null;
    _held = null;
    _spoken = null;
    _split = null;
    _recent.clear();
  }

  // Still reject exact echoes across a change of translation, but do not
  // merge two similar Chinese sentences belonging to distinct turns.
  void newTurn(int now) {
    // A new utterance can be accepted in this very same millisecond.
    // Invalidate old anchors by event order, not a timestamp comparison.
    _turnStart = now;
    _retireVisible(now);
    _frame = _beforeFrame = null;
    _held = null;
    _spoken = null;
    _split = null;
  }

  String? filter(
    String text,
    int now, {
    required bool continuation,
    String? expanded,
  }) {
    _recent.removeWhere((entry) => now - entry.time > 4000);
    // Two independent captures after a different spoken cue are evidence
    // for a genuine repeated line, not the old callback.
    if (!continuation && _visibleReturn(text, now)) {
      final repeated = text.toLowerCase().replaceAll(_noise, '');
      _recent.removeWhere((entry) => entry.speaker.isEmpty && entry.body == repeated);
    }
    // A full line may be marked as a continuation after a layout reset.
    if (text == expanded) continuation = false;
    // After one unreadable frame history can emit the tail of a caption
    // as a continuation. Compare its full source before speaking that tail.
    if (continuation && expanded != null) {
      final whole = CaptionDecision.dialogue(expanded);
      final key = whole.toLowerCase().replaceAll(_noise, '');
      final label = expanded
          .substring(0, expanded.length - whole.length)
          .toLowerCase()
          .replaceAll(_noise, '');
      if (_covered(whole, label, now)) return null;
      // A re-read of a split caption can look like a new suffix. Check the
      // whole source, preserving actual extensions even by a single glyph.
      final last = _spoken;
      if (last != null &&
          last.speaker == label &&
          now - last.time <= 1800 &&
          _restoredParticle(last.key, key))
        return null;
      if (last != null &&
          key.length >= 4 &&
          last.key.length == key.length &&
          last.speaker == label &&
          now - last.time <= (key.length < 6 ? 950 : 1800) &&
          (last.key == key || CaptionProof.visualRevision(last.key, key)))
        return null;
      if (key.length >= 6 &&
          _recent.any(
            (e) =>
                e.time > _turnStart &&
                now - e.time <= 1800 &&
                e.speaker == label &&
                (e.body == key ||
                    (e.body.length == key.length &&
                        CaptionHistory.ocrVariant(e.body, key))),
          )) {
        return null;
      }
    }
    final result = <String>[];
    final lines = text.split('。').where((s) => s.trim().isNotEmpty).toList();
    // A line break may move on every pass. Remember both layouts.
    final joined = text.toLowerCase().replaceAll(_noise, '');
    final wrapped =
        lines.length > 1 &&
        joined.length >= 6 &&
        lines.every((s) => CaptionDecision.dialogue(s) == s);
    // A second recognition can split the same caption at a new line break.
    // Check the complete utterance before treating each piece as new speech.
    if (wrapped && !continuation && _revision(joined, '', now)) return null;
    if (wrapped &&
        _recent.any(
          (e) =>
              e.speaker.isEmpty &&
              (e.body == joined ||
                  (!continuation &&
                      e.time > _turnStart &&
                      now - e.time <= 1500 &&
                      joined.length == e.body.length &&
                      CaptionHistory.ocrVariant(e.body, joined))),
        )) {
      return null;
    }
    for (final line in lines) {
      final dialogue = CaptionDecision.dialogue(line);
      final speaker = line
          .substring(0, line.length - dialogue.length)
          .toLowerCase()
          .replaceAll(_noise, '');
      final body = dialogue.toLowerCase().replaceAll(_noise, '');
      if (!continuation &&
          (_covered(dialogue, speaker, now) ||
              _clipped(body, speaker, now) ||
              _revision(body, speaker, now) ||
              _sameSource(dialogue, body, speaker, now)))
        continue;
      final long = body.length >= 4;
      // A short corrected phrase can reappear after a blank or layout reset.
      // Do not extend this to ordinary replies or to a new dialogue turn.
      final brief = const {
        '白死',
        '白死了',
        '白死啊',
        '新东西',
        '新東西',
        '东西',
        '東西',
        '多干点',
        '多干點',
      }.contains(body);
      if (brief &&
          !continuation &&
          _recent.any(
            (e) =>
                (e.body == body || e.body.endsWith(body)) &&
                e.time > _turnStart &&
                now - e.time <= 950 &&
                e.speaker == speaker,
          ))
        continue;
      final duplicate =
          long &&
          _recent.any(
            (e) =>
                (speaker.isEmpty ||
                    e.speaker.isEmpty ||
                    speaker == e.speaker ||
                    (e.body == body &&
                        now - e.time <= 2000 &&
                        (CaptionDecision.similarLabel(speaker, e.speaker) ||
                            (now - e.time <= 650 &&
                                body.length >= 8 &&
                                speaker.length == 3 &&
                                e.speaker.length == 3 &&
                                speaker.replaceAll('q', 'o') ==
                                    e.speaker.replaceAll('q', 'o'))))) &&
                ((e.body == body &&
                        (body.length >= 6 || now - e.time <= 1500)) ||
                    (e.time > _turnStart &&
                        !continuation &&
                        now - e.time <= 2100 &&
                        !body.startsWith(e.body) &&
                        (CaptionHistory.ocrVariant(e.body, body) ||
                            (body.length < 6 &&
                                now - e.time <= 1100 &&
                                CaptionProof.advantage(e.body, body).abs() >=
                                    2))) ||
                    (e.time > _turnStart &&
                        !continuation &&
                        (body.length >= 6
                            ? now - e.time <= 2200
                            : now - e.time <= 1100 &&
                                  (e.body.endsWith(body) ||
                                      e.body.startsWith(body))) &&
                        e.body.length > body.length &&
                        e.body.contains(body) &&
                        body.length * 2 >= e.body.length &&
                        !_meaning.hasMatch(e.body.replaceFirst(body, '')) &&
                        !_latin.hasMatch(e.body))),
          );
      if (duplicate) continue;
      final head = !continuation && lines.length == 1
          ? _missingHead(line, now)
          : null;
      result.add(head ?? line);
      if (head != null) {
        _recent.add((
          body: head.toLowerCase().replaceAll(_noise, ''),
          speaker: speaker,
          time: now,
        ));
      }
      if (long || brief) _recent.add((body: body, speaker: speaker, time: now));
    }
    // Update the anchor only after checking all rows against the same
    // previous caption. Keep the full source when only the suffix was read.
    if (result.isNotEmpty) {
      final rolling = continuation && expanded != null;
      final line = rolling
          ? expanded
          : lines.length == 1
          ? lines.single
          : result.last;
      final dialogue = CaptionDecision.dialogue(line);
      final body = dialogue.toLowerCase().replaceAll(_noise, '');
      final speaker = line
          .substring(0, line.length - dialogue.length)
          .toLowerCase()
          .replaceAll(_noise, '');
      _rememberOutput(dialogue, body, speaker, now);
      _rememberSplit(dialogue, speaker, now);
      if (rolling && body.length >= 6)
        _recent.add((body: body, speaker: speaker, time: now));
    }
    if (result.length > 1 &&
        lines.length == result.length &&
        lines.every((s) => CaptionDecision.dialogue(s) == s)) {
      _rememberOutput(text, joined, '', now);
      _rememberSplit(text, '', now);
    }
    if (wrapped) _recent.add((body: joined, speaker: '', time: now));
    if (_recent.length > 16) _recent.removeRange(0, _recent.length - 16);
    return result.isEmpty ? null : result.join('。');
  }

  static final _latin = RegExp(r'[a-zａ-ｚ]');
  static final _meaning = RegExp(r'[0-9０-９不沒没無无未非別别零〇一二两兩三四五六七八九十百千万萬亿億]');
}

/// A logo stays put while nearby dialogue changes. Track upper and lower
/// marks independently. Never learn from time alone.
final class CaptionMarks {
  static final _noise = RegExp(r'[^\p{L}\p{N}]', unicode: true);
  final _marks = <String, _Mark>{};
  List<CaptionRow> filter(List<CaptionRow> rows, int now) {
    _marks.removeWhere((_, v) => now - v.last > 30000);
    final kept = <CaptionRow>[];
    for (final row in rows) {
      final key = row.text.toLowerCase().replaceAll(_noise, '');
      if (key.length < 2 || key.length > 40) {
        kept.add(row);
        continue;
      }
      var mark = _marks[key];
      if (mark == null ||
          (mark.y - row.y).abs() > .04 ||
          (mark.size - row.height).abs() > row.height * .4) {
        if (_marks.length >= 48) _marks.remove(_marks.keys.first);
        mark = _marks[key] = _Mark(row, now);
      }
      mark.last = now;
      if (!mark.learned) {
        for (final other in rows) {
          if ((row.y - other.y).abs() < other.height * .85 ||
              row.height > other.height * .88)
            continue;
          // Changing English OCR guesses cannot turn the smaller Chinese
          // translation underneath them into a permanent watermark.
          if (ChineseCaption.isChineseRow(row.text) &&
              !ChineseCaption.isChineseRow(other.text))
            continue;
          final partner = other.text.toLowerCase().replaceAll(_noise, '');
          if (partner.length >= 3 && partner != key) {
            if (mark.partners.length < 3) mark.partners.add(partner);
            break;
          }
        }
        mark.learned = mark.partners.length >= 3 && now - mark.first >= 2000;
      }
      if (!mark.learned) kept.add(row);
    }
    return kept;
  }
}

final class _Mark {
  _Mark(CaptionRow row, this.first)
    : y = row.y,
      size = row.height,
      last = first;
  final double y, size;
  final int first;
  int last;
  final partners = <String>{};
  bool learned = false;
}

/// English is eligible only when no Chinese dialogue survives filtering.
final class EnglishFallback {
  static final _word = RegExp(r"[A-Za-z]+(?:['’-][A-Za-z]+)*");
  static final _ui = RegExp(
    r'https?://|www\.|[\u3400-\u9fff@\\{}<>|=]|[a-z0-9]\.(com|org|net|exe|io|ai)\b|[A-Za-z]:/|[/]{2}',
    caseSensitive: false,
  );
  // A lone OCR icon followed by a title in a busy desktop view.
  // Keep pronouns and articles, and avoid filtering ordinary speech.
  static final _iconTitle = RegExp(r'^[B-HJ-Z]\s+[A-Z][a-z]+(?:\s+[A-Z][a-z]+){1,3}$');
  static final _plain = RegExp(r'''^[A-Za-z0-9\s.,!?:;…“”'"‘’()\-–—%+&/]+$''');
  static bool eligible(String text) =>
      _plain.hasMatch(text) &&
      !_ui.hasMatch(text) &&
      _word.hasMatch(text) &&
      text.length <= 160;

  bool newChineseTurn = false;
  String? stableParallel;
  static final _spacing = RegExp(r'\s+');
  int _parallelAt = -10000;
  static bool _differentSentence(String before, String after) {
    Set<String> words(String s) =>
        _word.allMatches(s.toLowerCase()).map((m) => m[0]!).toSet();
    // OCR can split a contraction while joining adjacent words.
    // Keep letters, order, digits and decimal points intact.
    final layout = RegExp(r"[\s'’]+");
    if (before.toLowerCase().replaceAll(layout, '') ==
        after.toLowerCase().replaceAll(layout, ''))
      return false;
    final a = words(before);
    final b = words(after);
    return a.difference(b).length >= 2 && b.difference(a).length >= 2;
  }

  CaptionRow? _primary;
  CaptionRow? _translation;
  // Compare vertical positions in the original strip, independent of zoom.
  static bool _near(CaptionRow a, CaptionRow b) =>
      (a.y - b.y).abs() < (a.height + b.height) * .31;

  bool _allowed(CaptionRow row) {
    final primary = _primary;
    final translation = _translation;
    if (primary == null) return true;
    if (translation != null && _near(row, translation)) return false;
    return _near(row, primary) && row.height >= primary.height * .62;
  }

  int _lastEnglish = -10000;
  CaptionRow? _previous;
  bool _established = false;
  void resetSamples() {
    _previous = null;
    _established = false;
  }

  List<CaptionRow> select(
    List<CaptionRow> rows,
    List<CaptionRow> chinese,
    int now,
  ) {
    newChineseTurn = false;
    stableParallel = null;
    if (chinese.isNotEmpty) {
      final primary = chinese.reduce((a, b) => a.height >= b.height ? a : b);
      final previous = _primary;
      _primary = primary;
      if (_translation != null && _near(primary, _translation!)) {
        _translation = null;
      }
      // Learn a parallel English row in either order. A missed Chinese
      // line must never promote that translation after a timeout.
      for (final other in rows) {
        final distance = (other.y - primary.y).abs();
        if (eligible(other.text) &&
            distance >= primary.height * .7 &&
            distance <= primary.height * 2.8 &&
            other.height >= primary.height * .55) {
          final prior = _translation;
          newChineseTurn =
              chinese.length == 1 &&
              previous != null &&
              previous.text != primary.text &&
              prior != null &&
              _near(prior, other) &&
              _differentSentence(prior.text, other.text);
          if (chinese.length == 1 &&
              prior != null &&
              now - _parallelAt <= 950 &&
              _near(prior, other) &&
              prior.text.toLowerCase().replaceAll(_spacing, '') ==
                  other.text.toLowerCase().replaceAll(_spacing, '')) {
            stableParallel = other.text;
          }
          _parallelAt = now;
          _translation = other;
          break;
        }
      }
      resetSamples();
      return chinese;
    }

    final possible = rows
        .where(
          (row) =>
              row.height >= .075 &&
              row.height <= .32 &&
              row.y <= .85 &&
              eligible(row.text) &&
              !(rows.length >= 3 && _iconTitle.hasMatch(row.text)) &&
              _allowed(row),
        )
        .toList();
    if (possible.isEmpty || possible.length > 2) {
      resetSamples();
      return const [];
    }
    final row = possible.last;
    final old = _previous;
    final same =
        old != null &&
        (old.y - row.y).abs() < row.height * .65 &&
        (old.height - row.height).abs() < row.height * .35 &&
        now - _lastEnglish < 1400;
    if (!same) _established = false;
    final sameText =
        same &&
        old.text.toLowerCase().replaceAll(CaptionEcho._noise, '') ==
            row.text.toLowerCase().replaceAll(CaptionEcho._noise, '');
    final words = _word.allMatches(row.text).length;
    if (!_established &&
        _primary == null &&
        words < 2 &&
        !RegExp(r'^[A-Z][A-Za-z0-9.+-]{1,18}$').hasMatch(row.text))
      return const [];
    _previous = row;
    _lastEnglish = now;
    if (!_established && !sameText) return const [];
    _established = true;
    return possible
        .where(
          (r) =>
              (r.y - row.y).abs() <= row.height * 2.2 &&
              r.height >= row.height * .75,
        )
        .toList();
  }
}

/// Require agreement from independent captures before promoting weak OCR.
/// Centered attempts can be separated by two ordinary misses.
final class CaptionRecovery {
  String? _key;
  int _seen = 0;
  double _y = 0;
  String? _deferred;

  bool confirm(String text, double y, int now) {
    if (!ChineseCaption.isChineseRow(text)) return false;
    final key = text.replaceAll(CaptionEcho._noise, '');
    final confirmed =
        key == _key &&
        now > _seen &&
        now - _seen <= 2600 &&
        (y - _y).abs() < .04;
    _key = key;
    _seen = now;
    _y = y;
    return confirmed;
  }

  void clearWeak() => _key = null;

  void defer(String? text) => _deferred = text;

  // Never replay from a timer. Retry only the very same visible sentence.
  String? take(List<CaptionRow> rows) {
    final value = _deferred;
    _deferred = null;
    if (value == null || rows.length != 1 || rows.single.text != value)
      return null;
    return value;
  }
}

/// Hold simultaneous rows in display order. Never carry a vote across a
/// speaker change, a scroll or a new layout. Use the same deadline as one row.
final class CaptionBlock {
  final _lines = <CaptionDecision>[];
  final _ready = <String?>[];
  final _positions = <double>[];

  bool get pending => _lines.isNotEmpty;
  bool get needsTieBreak => _lines.any((line) => line.needsTieBreak);

  bool accepts(List<CaptionRow> rows) {
    if (rows.length != _lines.length) return false;
    for (var i = 0; i < rows.length; i++) {
      if ((rows[i].y - _positions[i]).abs() > rows[i].height * .5 ||
          !_lines[i].sameReading(rows[i].text))
        return false;
    }
    return true;
  }

  void reset() {
    _lines.clear();
    _ready.clear();
    _positions.clear();
  }

  List<String> flush() {
    final result = <String>[];
    for (var i = 0; i < _lines.length; i++) {
      final line = _ready[i] ?? _lines[i].flush();
      if (line != null) result.add(line);
    }
    reset();
    return result;
  }

  List<String>? observe(List<CaptionRow> rows, Map<double, double> scores) {
    assert(rows.length > 1 && (!pending || accepts(rows)));
    if (!pending) {
      for (final row in rows) {
        _lines.add(CaptionDecision());
        _ready.add(null);
        _positions.add(row.y);
      }
    }
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      _ready[i] ??= _lines[i].observe(row.text, scores[row.y] ?? 0);
    }
    return _ready.contains(null) ? null : flush();
  }
}
