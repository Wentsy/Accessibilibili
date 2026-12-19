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
  static const maxWaitMs = 460;
  static final _noise = RegExp(
    r'(?<![0-9])[.．]|[.．](?![0-9])|[^\p{L}\p{N}.．]',
    unicode: true,
  );
  static final _meaning = RegExp(r'[.．0-9０-９一二三四五六七八九十不沒没無无未非別别]');
  static String _key(String value) =>
      value.toLowerCase().replaceAll(_noise, '');
  final _votes = <String, ({String text, double score, int count})>{};
  String? _anchor;
  String? _spoken;
  int _blanks = 0;
  int _samples = 0;

  bool get pending => _votes.isNotEmpty;

  void reset() {
    _votes.clear();
    _speaker = null;
    _anchor = _spoken = null;
    _samples = _blanks = 0;
  }

  static bool _related(String a, String b, bool sameStrokes) {
    if (a == b) return true;
    final shorter = a.length < b.length ? a.length : b.length;
    if (shorter < 4 || shorter > 100) return false;
    // Preserve appended text and meaningful numbers/negations.
    if (b.startsWith(a)) return false;
    String meaning(String s) => _meaning.allMatches(s).map((m) => m[0]).join();
    if (meaning(a) != meaning(b)) return false;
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

  // Returns a completed line or null while waiting / already spoken.
  String? observe(String text, double confidence, {bool sameStrokes = false}) {
    _blanks = 0;
    final label = _label.firstMatch(text);
    final speaker = label?.group(1)?.toLowerCase();
    var key = _key(text.substring(label?.end ?? 0));
    final anchor = _anchor;
    // Also tolerate a dropped colon after a previously identified name.
    if (speaker == null && _speaker != null && anchor != null) {
      final prefix = _key(_speaker!);
      if (key == '$prefix$anchor') key = anchor;
    }
    final differentSpeaker =
        speaker != null && _speaker != null && speaker != _speaker;
    // A static background can produce the same white profile across a
    // speaker change. Once spoken, require textual evidence as well.
    final related =
        anchor != null &&
        !differentSpeaker &&
        (_related(anchor, key, sameStrokes) ||
            (sameStrokes && _spoken == null) ||
            (_spoken != null &&
                _speaker != null &&
                speaker == null &&
                key.length >= 4 &&
                anchor.endsWith(key)));
    if (related && _spoken != null) {
      _speaker ??= speaker;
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
    if (key.length < 4 || vote != null || _samples >= 3) return flush();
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
      if (v.value.count > best.value.count ||
          (v.value.count == best.value.count &&
              v.value.score >= best.value.score)) {
        best = v;
      }
    }
    _votes.clear();
    _spoken = best.value.text;
    _anchor = best.key;
    return best.value.text;
  }
}
