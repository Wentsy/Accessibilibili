import 'caption_edge_weights.dart';

/// Rank a complete second OCR observation. Never crop the actual string.
abstract final class CaptionEdge {
  static final _spaces = RegExp(r'\s+');
  static final _prompt = RegExp(
    r'^(?:choose|press|select|click|open|cancel|close|start|search|settings)[a-z]+$',
    caseSensitive: false,
  );
  static final _symbol = RegExp(r'^[.，,。—\s-]*$');
  static final _word = RegExp('[A-Za-z]+');
  static final _upper = RegExp('[A-Z]');
  static final _vowel = RegExp('[aeiou]', caseSensitive: false);
  static final _debris = RegExp(r'[_|=~<>]');
  static final _allowed = RegExp(r'^[A-Za-z\s“”「」.,—_~|=<>-]+$');
  static final _han = RegExp(r'[\u3400-\u9fff]');

  static bool _noise(String edge) {
    if (edge.length > 24 || !_allowed.hasMatch(edge)) return false;
    final words = _word.allMatches(edge).map((m) => m[0]!).toList();
    final s = words.join();
    final capitals = _upper.allMatches(s).length;
    // A possible name, acronym or mixed-case product is not expendable.
    if (capitals >= 2 || (capitals == 1 && !_upper.hasMatch(s[0])))
      return false;
    if (s.isEmpty && !_debris.hasMatch(edge)) return false;
    if (s.isNotEmpty &&
        edge.trim() != edge &&
        words.length == 1 &&
        !_debris.hasMatch(edge))
      return false;
    if (capitals == 1 && words.length == 1 && !_prompt.hasMatch(s))
      return false;
    final bits = [
      s.isNotEmpty && capitals == 0,
      s.length <= 3,
      !_vowel.hasMatch(s),
      words.length > 1,
      edge.contains('-'),
      capitals >= 2,
      capitals == 1 && s.length > 1,
      s.length >= 7,
      words.length > 1 &&
          _upper.hasMatch(words.first[0]) &&
          !_upper.hasMatch(words.last),
      _prompt.hasMatch(s),
      _debris.hasMatch(edge),
      s.isEmpty,
    ];
    var sum = edgeWeights.first;
    for (var i = 0; i < bits.length; i++) {
      if (bits[i]) sum += edgeWeights[i + 1];
    }
    return sum >= 100;
  }

  static bool prefer(String clear, String other) {
    if (other.length > 160 || clear.length < 4) return false;
    final raw = other.trim();
    final full = raw.replaceAll(_spaces, '');
    final core = clear.replaceAll(_spaces, '');
    if (core.length >= full.length || !_han.hasMatch(core)) return false;
    if (!full.contains(core) || _han.allMatches(core).take(4).length < 4)
      return false;
    // Keep the original spacing in the margin for word-boundary features.
    final start = raw.indexOf(core[0], 0);
    final end = raw.lastIndexOf(core[core.length - 1]);
    if (start < 0 ||
        end < start ||
        raw.substring(start, end + 1).replaceAll(_spaces, '') != core)
      return false;
    final left = raw.substring(0, start);
    final right = raw.substring(end + 1);
    if (left.isEmpty && right.isEmpty) return false;
    // Stray punctuation on its own is not proof of interference.
    final l = _noise(left), r = _noise(right);
    return (l && (r || _symbol.hasMatch(right))) ||
        (r && _symbol.hasMatch(left));
  }
}
