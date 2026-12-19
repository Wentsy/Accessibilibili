/// Select one OCR reading before sending it to the speech history.
/// No image data is held. A caller-owned deadline bounds the initial wait.
final class CaptionDecision {
  // Vision sometimes includes the speaker on one pass but drops it on
  // the next. Keep the original for speech, compare the dialogue separately.
  static final _label = RegExp(
    r"""^\s*[-–—]?\s*([A-Za-z][A-Za-z.'’-]{0,19}(?: [A-Za-z][A-Za-z.'’-]{0,19})?)\s*[:：]\s*(?=.*[\u3400-\u9fff])""",
  );
  static String dialogue(String line) => line.replaceFirst(_label, '');
  String? _speaker;
  // Allow one more 500 ms sample plus recognition jitter before flushing.
  static const maxWaitMs = 620;
  static final _noise = RegExp(
    r'(?<![0-9])[.．]|[.．](?![0-9])|[^\p{L}\p{N}.．]',
    unicode: true,
  );
  static final _meaning = RegExp(r'[.．0-9０-９一二三四五六七八九十不沒没無无未非別别]');
  static String _key(String value) =>
      value.toLowerCase().replaceAll(_noise, '');
  final _votes = <String, ({String text, double score, int count})>{};
  // Keep observations for one visible turn, independent of the OCR pass.
  // Do not let fuzzy matches chain across successive dialogue.
  final _variants = <String>{};
  String? _anchor;
  String? _spoken;
  int _blanks = 0;
  int _samples = 0;

  bool get pending => _votes.isNotEmpty;

  void reset() {
    _votes.clear();
    _variants.clear();
    _speaker = null;
    _anchor = _spoken = null;
    _samples = _blanks = 0;
  }

  void _remember(String key) {
    if (key.length < 4 ||
        key.length > 100 ||
        key == _anchor ||
        _variants.contains(key))
      return;
    if (_variants.length >= 6) _variants.remove(_variants.first);
    _variants.add(key);
  }

  static String _meaningOf(String s) =>
      _meaning.allMatches(s).map((m) => m[0]).join();

  static bool _fragment(String full, String part) {
    if (part.length < 4 ||
        part.length >= full.length ||
        part.length * 2 < full.length)
      return false;
    // A reply such as "我願意" following "我不願意" is a new turn.
    return full.contains(part) && _meaningOf(full) == _meaningOf(part);
  }

  bool _known(String full, String key) {
    if (key.startsWith(full) || _meaningOf(full) != _meaningOf(key))
      return false;
    if (_variants.contains(key) || _fragment(full, key)) return true;
    // Compare noisy fragments only with a previously observed exact slice.
    // Never infer a new alias from an alias with spelling errors.
    return _variants.any(
      (v) =>
          _fragment(full, v) &&
          v.length >= 6 &&
          v.length == key.length &&
          _related(v, key, false),
    );
  }

  static bool _related(String a, String b, bool sameStrokes) {
    if (a == b) return true;
    final shorter = a.length < b.length ? a.length : b.length;
    if (shorter < 4 || shorter > 100) return false;
    // Preserve appended text and meaningful numbers/negations.
    if (b.startsWith(a)) return false;
    if (_meaningOf(a) != _meaningOf(b)) return false;
    final limit = (shorter ~/ (sameStrokes ? 2 : 3)).clamp(1, 5);
    if ((a.length - b.length).abs() > limit) return false;
    final cost = List.generate(b.length + 1, (i) => i);
    for (int i = 1; i <= a.length; i++) {
      int diagonal = cost[0];
      cost[0] = i;
      for (int j = 1; j <= b.length; j++) {
        final old = cost[j];
        final skip = (old < cost[j - 1] ? old : cost[j - 1]) + 1;
        final edit = diagonal + (a[i - 1] == b[j - 1] ? 0 : 1);
        cost[j] = skip < edit ? skip : edit;
        diagonal = old;
      }
    }
    return cost.last <= limit;
  }

  static final _han = RegExp(r'\p{Script=Han}', unicode: true);
  static final _initialName = RegExp(r'^[a-z]{3,20}(?=[\u3400-\u9fff])');

  // Only use after validating the original white strokes. Vision can split a
  // speaker name, misread its colon, or attach taskbar glyphs to the same row.
  bool matchesVisibleDialogue(String text) {
    final anchor = _anchor;
    if (anchor == null) return false;
    final label = _label.firstMatch(text);
    final speaker = label?.group(1)?.toLowerCase();
    final original = _speaker;
    if (speaker != null &&
        original != null &&
        speaker != original &&
        !similarLabel(speaker, original))
      return false;
    var a = anchor;
    var b = _key(text.substring(label?.end ?? 0));
    if (original != null && speaker == null) b = _dropLabel(b, original);
    if (speaker != null && original == null) a = _dropLabel(a, speaker);
    if (a == b) return true;
    if (_meaningOf(a) != _meaningOf(b) || b.startsWith(a)) return false;
    // Keep changes to embedded names, even when much of the line is static.
    if (a.replaceAll(_han, '') != b.replaceAll(_han, '')) return false;
    final left = _han.allMatches(a).map((m) => m[0]!).join();
    final right = _han.allMatches(b).map((m) => m[0]!).join();
    if (left.length < 3 || right.length < 3) return false;
    return left.contains(right) || right.contains(left) || _related(a, b, true);
  }

  static String _dropLabel(String body, String label) {
    final prefix = _initialName.firstMatch(body)?.group(0);
    if (prefix == null) return body;
    final name = _key(label);
    return prefix == name || similarLabel(prefix, name)
        ? body.substring(prefix.length)
        : body;
  }

  static bool similarLabel(String a, String b) {
    if (a == b) return true;
    if (a.length < 5 || b.length < 5 || (a.length - b.length).abs() > 1)
      return false;
    var i = 0;
    while (i < a.length && i < b.length && a[i] == b[i]) {
      i++;
    }
    return a.substring(i + (a.length >= b.length ? 1 : 0)) ==
        b.substring(i + (b.length >= a.length ? 1 : 0));
  }

  static final _questionMark = RegExp(r'[?？]');
  static final _question = RegExp(r'[?？]\s*$');
  static final _boundary = RegExp(r'[,，、\s]+');

  // A short question may be the last box of a longer sentence. Require a
  // visible separator so an unrelated short reply is not lost.
  static bool _tail(String full, String part) {
    if (part.length < 2 || part.length > 3 || !_question.hasMatch(full))
      return false;
    final body = dialogue(full);
    return _key(body).length >= part.length + 4 &&
        _key(body.split(_boundary).last) == part;
  }

  // A glyph substitution is not the same as inserting a negation. Wait for
  // a third vote only when the rest of a long line agrees exactly.
  static bool _ambiguous(String a, String b) {
    if (a.length < 6 || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] == b[i]) continue;
      return ((a[i] == '不' && b[i] == '个') || (a[i] == '个' && b[i] == '不')) &&
          a.substring(i + 1) == b.substring(i + 1);
    }
    return false;
  }

  bool get waitingForQuestion =>
      _anchor != null &&
      _anchor!.length <= 3 &&
      _votes.isNotEmpty &&
      _question.hasMatch(_votes.values.first.text);

  bool get needsTieBreak =>
      _votes.length == 2 &&
      _samples == 2 &&
      _ambiguous(_votes.keys.first, _votes.keys.last);

  // When OCR leaves a space in the middle of a Chinese word, compare
  // against the complete line instead of treating it as a new speaker.
  static bool _hole(String full, String text) {
    if (full.length < 6) return false;
    final parts = dialogue(text).trim().split(RegExp(r'\s+'));
    if (parts.length != 2) return false;
    final a = _key(parts.first), b = _key(parts.last);
    return a.isNotEmpty &&
        b.isNotEmpty &&
        full.length == a.length + b.length + 1 &&
        full.startsWith(a) &&
        full.endsWith(b) &&
        _han.hasMatch(full[a.length]) &&
        (!_meaning.hasMatch(full[a.length]) ||
            (full[a.length] == '一' && (b == '会' || b == '會')));
  }

  bool sameReading(String text) {
    final anchor = _anchor;
    if (anchor == null || _blanks != 0) return false;
    final speaker = _label.firstMatch(text)?.group(1)?.toLowerCase();
    if (speaker != null &&
        _speaker != null &&
        !similarLabel(speaker, _speaker!))
      return false;
    final key = _key(dialogue(text));
    if (key == anchor) return true;
    final prior = _spoken ?? _votes[anchor]?.text;
    if (prior != null &&
        (_tail(prior, key) ||
            (_spoken == null &&
                _question.hasMatch(prior) &&
                _tail(text, anchor))))
      return true;
    if (_hole(anchor, text)) return true;
    if (_spoken != null) return _fragment(anchor, key);
    return (anchor.length >= 4 && key.startsWith(anchor)) ||
        _ambiguous(anchor, key);
  }

  // Returns a completed line or null while waiting / already spoken.
  String? observe(String text, double confidence, {bool sameStrokes = false}) {
    final same = sameReading(text);
    _blanks = 0;

    final visualMatch = sameStrokes && matchesVisibleDialogue(text);
    if (visualMatch && _spoken != null) return null;
    final label = _label.firstMatch(text);
    final speaker = label?.group(1)?.toLowerCase();
    var key = _key(text.substring(label?.end ?? 0));
    final anchor = _anchor;
    // Also tolerate a dropped colon after a previously identified name.
    if (speaker == null && _speaker != null && anchor != null) {
      final prefix = _key(_speaker!);
      if (key == '$prefix$anchor') key = anchor;
    }
    if (same &&
        anchor != null &&
        _spoken == null &&
        _tail(_votes[anchor]?.text ?? '', key)) {
      return flush();
    }
    // A clipped question may have been spoken without its label. Keep
    // history aligned so a later expansion only appends the missing words.
    if (_spoken != null &&
        _speaker == null &&
        speaker != null &&
        anchor != null &&
        anchor.length >= 2 &&
        anchor.length <= 3 &&
        key.length > anchor.length &&
        key.startsWith(anchor) &&
        _question.hasMatch(_spoken!) &&
        _key(dialogue(text).split(_questionMark).first) == anchor) {
      text = dialogue(text);
    }
    // Promote the complete observation before sending a fragment to speech.
    if (same &&
        anchor != null &&
        _spoken == null &&
        key.length > anchor.length &&
        (key.startsWith(anchor) || _tail(text, anchor))) {
      _votes.clear();
      _anchor = key;
      _speaker = speaker;
      _votes[key] = (text: text, score: confidence, count: 1);
      return null;
    }
    final differentSpeaker =
        speaker != null && _speaker != null && speaker != _speaker;
    // A static background can produce the same white profile across a
    // speaker change. Once spoken, require textual evidence as well.
    final related =
        anchor != null &&
        (!differentSpeaker || visualMatch || same) &&
        (same ||
            visualMatch ||
            (_spoken != null && _known(anchor, key)) ||
            _related(anchor, key, sameStrokes) ||
            (_spoken == null &&
                (_fragment(anchor, key) || _fragment(key, anchor))) ||
            (sameStrokes &&
                _spoken == null &&
                _meaningOf(anchor) == _meaningOf(key)) ||
            (_spoken != null &&
                _speaker != null &&
                speaker == null &&
                key.length >= 4 &&
                _meaningOf(anchor) == _meaningOf(key) &&
                anchor.endsWith(key)));
    if (related && _spoken != null) {
      _speaker ??= speaker;
      _remember(key);
      return null;
    }
    String? prior;
    if (anchor != null && !related) {
      prior = flush();
      reset();
    }
    _speaker ??= speaker;
    _anchor ??= key;
    final vote = _votes[key];
    final retainLabel =
        vote != null && label == null && _label.hasMatch(vote.text);
    _votes[key] = (
      text: retainLabel ? vote.text : text,
      score: vote != null && vote.score > confidence ? vote.score : confidence,
      count: (vote?.count ?? 0) + 1,
    );
    _samples++;
    if (prior != null) return prior;
    final possibleTail =
        key.length >= 2 &&
        key.length <= 3 &&
        _question.hasMatch(text) &&
        _han.hasMatch(key);
    if ((key.length < 4 && !possibleTail) || vote != null || _samples >= 3)
      return flush();
    return null;
  }

  String? blank() {
    final prior = flush();
    if (++_blanks >= 2) reset();
    return prior;
  }

  String? flush() {
    if (!pending) return null;
    var best = _votes.entries.first;
    for (final v in _votes.entries.skip(1)) {
      if (_fragment(v.key, best.key) &&
          v.value.score >= best.value.score - 0.1) {
        best = v;
        continue;
      }
      if (_fragment(best.key, v.key) && best.value.score >= v.value.score - 0.1)
        continue;
      if (v.value.count > best.value.count ||
          (v.value.count == best.value.count &&
              v.value.score >= best.value.score)) {
        best = v;
      }
    }
    _spoken = best.value.text;
    _anchor = best.key;
    for (final key in _votes.keys) {
      _remember(key);
    }
    _votes.clear();
    return best.value.text;
  }
}
