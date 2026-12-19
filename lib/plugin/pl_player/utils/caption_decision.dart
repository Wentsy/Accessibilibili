/// Select one OCR reading before sending it to the speech history.
/// No image data is held. A caller-owned deadline bounds the initial wait.
final class CaptionDecision {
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
    _anchor = _spoken = null;
    _samples = _blanks = 0;
  }

  static bool _related(String a, String b) {
    if (a == b) return true;
    final shorter = a.length < b.length ? a.length : b.length;
    if (shorter < 4 || shorter > 100) return false;
    // Preserve appended text and meaningful numbers/negations.
    if (b.startsWith(a)) return false;
    String meaning(String s) => _meaning.allMatches(s).map((m) => m[0]).join();
    if (meaning(a) != meaning(b)) return false;
    final limit = (shorter ~/ 3).clamp(1, 5);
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
    final key = _key(text);
    final anchor = _anchor;
    final related = anchor != null && (sameStrokes || _related(anchor, key));
    if (related && _spoken != null) {
      return null;
    }
    String? prior;
    if (anchor != null && !related) {
      prior = flush();
      reset();
    }
    _anchor ??= key;
    final vote = _votes[key];
    _votes[key] = (
      text: text,
      score: confidence,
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
    var best = _votes.values.first;
    for (final v in _votes.values.skip(1)) {
      if (v.count > best.count ||
          (v.count == best.count && v.score >= best.score)) {
        best = v;
      }
    }
    _votes.clear();
    _spoken = best.text;
    _anchor = _key(best.text);
    return best.text;
  }
}
