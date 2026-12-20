import 'caption_decision.dart';
import 'caption_edge.dart';
import 'caption_overlay.dart';

enum CaptionPass { normal, white, color }

/// Coordinates use the original 32% strip as one unit, even after cropping.
final class CaptionScan {
  CaptionPass _candidate = CaptionPass.normal;
  String? _sample;
  bool _locked = false;
  int _checked = 0;

  // Periodically include a normal survey. Promote a narrow pass only after it
  // recovered different captions on the same baseline, never a static logo.
  Map<String, String> plan(int now) {
    final retry = _candidate != CaptionPass.normal
        ? _candidate
        : _misses.isEven
        ? CaptionPass.white
        : CaptionPass.color;
    final prefer = _locked && now - _checked < 3000 && now - _lastSeen < 1500;
    if (!prefer) _checked = now;
    return {
      'first': (prefer ? retry : CaptionPass.normal).name,
      'second': (prefer ? CaptionPass.normal : retry).name,
    };
  }

  void _learn(List<CaptionRow> rows, int now, CaptionPass pass, bool changed) {
    if (pass == CaptionPass.normal || rows.length != 1) {
      _candidate = CaptionPass.normal;
      _sample = null;
      _locked = false;
      return;
    }
    final row = rows.single;
    if (_candidate != pass ||
        now - _lastSeen > 1500 ||
        (row.y - _center).abs() > 0.08) {
      _candidate = pass;
      _sample = row.text;
      _locked = false;
    } else if (changed && _sample != row.text) {
      _locked = true;
    }
  }

  double bottom = 0;
  double top = 1;
  // Keep the last baseline while the wider search recovers from clutter.
  double _center = 0.16;
  double _radius = 0.11;
  int _lastSeen = -16000;

  Map<String, double> retryBand(int now) {
    final recent = now - _lastSeen <= 15000;
    final center = recent ? _center : 0.16;
    final radius = recent ? _radius : 0.11;
    return {
      'retryLow': (center - radius).clamp(0.0, 1.3),
      'retryHigh': (center + radius).clamp(0.0, 1.3),
    };
  }

  int _misses = 0;
  int _burst = 0;
  int _probeAfter = 0;

  // A probe is optional. Keep the original full scan appointment when
  // there is little spare time, an unresolved reading or a recent probe.
  int? probeDelay(int started, int elapsed, int interval) {
    if (interval < 500 || elapsed > 285 || started < _probeAfter) return null;
    _probeAfter = started + 500;
    return (elapsed + 65).clamp(230, 350);
  }

  // Expedite the next observation only while waiting for evidence.
  // Leave headroom between captures, including on slower devices.
  int _interval(int elapsed, bool pending, bool weak) {
    final retry = pending || (_misses > 0 && (_misses <= 2 || weak));
    if (!retry || elapsed >= 400 || _burst >= 3) {
      _burst = 0;
      return 500;
    }
    _burst++;
    return (elapsed + 75).clamp(255, 500);
  }

  // Try short and long lines, then survey the full frame. Allow one
  // immediate confirmation of faint text without starving other layouts.
  double? _repeatWidth;
  double get focusWidth =>
      _repeatWidth ??
      switch (_misses % 3) {
        1 => .35,
        2 => .58,
        _ => 0.0,
      };

  int _lastSurvey = 0;
  int _lastSpeech = -2000;
  bool _short = false;

  bool shouldAppend(int now, String text) {
    final length = CaptionDecision.dialogue(text).trim().length;
    final gap = now - _lastSpeech;
    // Faster confirmation can deliver two turns almost together. A lone
    // glyph should not cancel a sentence that has only just started.
    final follow =
        gap < 450 || (_short && gap <= 1200) || (length == 1 && gap <= 700);
    _short = length <= 12;
    _lastSpeech = now;
    return follow;
  }

  int observe(
    List<CaptionRow> rows,
    int now, {
    required bool changed,
    bool weak = false,
    bool pending = false,
    int elapsed = 500,
    CaptionPass pass = CaptionPass.normal,
  }) {
    _learn(rows, now, pass, changed);
    if (rows.isEmpty && weak && _repeatWidth == null && focusWidth > 0) {
      _repeatWidth = focusWidth;
    } else {
      _repeatWidth = null;
      if (rows.isEmpty) _misses++;
    }
    if (rows.isEmpty) {
      bottom = 0;
      top = _misses == 1 ? 1 : 1.3;
    } else {
      _misses = 0;
      // Leave room for another speaker above or below the current row.
      final upper = rows.first;
      final lower = rows.last;
      _center = lower.y;
      _radius = (lower.height * 0.83).clamp(0.10, 0.22);
      _lastSeen = now;
      bottom = (lower.y - (lower.height * 2.2).clamp(0.32, 0.55)).clamp(
        0.0,
        0.65,
      );
      top = (upper.y + (upper.height * 2.2).clamp(0.32, 0.55)).clamp(0.65, 1.3);
      if (now - _lastSurvey >= 3000) {
        _lastSurvey = now;
        bottom = 0;
        if (top < 1) top = 1;
      }
    }
    return _interval(elapsed, pending, weak);
  }
}

/// One white subtitle can yield different strings on successive OCR passes.
/// Reuse the selected reading only while the strokes remain in the same place.
final class CaptionInk {
  // Only compare hypotheses for the same line. A confident fragment
  // must not erase the rest of a sentence, including Latin names.
  static final _han = RegExp(r'\p{Script=Han}', unicode: true);
  static final _shortReply = RegExp(
    r'^[\p{Script=Han}]{2,3}[!！?？。]$',
    unicode: true,
  );
  static final _latin = RegExp(r'[A-Za-z]');
  static final _edge = RegExp(r'^[a-zA-Z\s“「.\-]+|[a-zA-Z\s”」.\-]+$');
  static final _acronym = RegExp(r'[A-Z]{2,}');
  static final _attachedNoise = RegExp(r'^[a-z]{1,6}$');
  static final _compactMixed = RegExp(
    r'^(?=.{3,11}$)[\u3400-\u9fff]{1,5}[A-Z]{2,5}[\u3400-\u9fff]{0,4}[。！？!?]?$',
  );

  // Only called on an isolated, centered colored subtitle.
  static bool compact(String text, num score, String? other, num otherScore) {
    final key = text.replaceAll(_space, '');
    if (!_compactMixed.hasMatch(key) ||
        _han.allMatches(key).length < 2 ||
        score < .45)
      return false;
    if (other == null) return score >= .8;
    return otherScore >= .45 && key == other.replaceAll(_space, '');
  }

  // Do not let the unfiltered pass put a smaller background label back.
  // Require agreement on all dialogue, including punctuation and numbers.
  static bool _layerMatch(String clear, String full) {
    if (_han.allMatches(clear).length < 3 ||
        clear.length >= full.length ||
        CaptionDecision.dialogue(full) != full)
      return false;
    final edge = _edge.allMatches(full).map((m) => m[0]!).join(' ');
    return _latin.allMatches(edge).length >= 2 &&
        !_acronym.hasMatch(edge) &&
        full.replaceAll(_edge, '') == clear;
  }

  static final _protected = RegExp(r'[〇零一二兩两三四五六七八九十百千萬万億亿不沒没無无未非別别]');
  static final _space = RegExp(r'\s+');

  // A near tie can be resolved by independent support from the other
  // pass. Never emit a runner-up that neither pass ranked first.
  static bool _oneGlyph(String a, String b) {
    if (a.length != b.length || a.length < 4 || a.length > 100) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] == b[i]) continue;
      return _han.hasMatch(a[i]) &&
          _han.hasMatch(b[i]) &&
          !_protected.hasMatch(a[i]) &&
          !_protected.hasMatch(b[i]) &&
          a.substring(i + 1) == b.substring(i + 1);
    }
    return false;
  }

  // Two independent views of this frame can confirm a complete line.
  // Keep the normal waiting period for partial, short or uncertain text.
  static bool agreed(String first, num score, String other, num otherScore) {
    if (score < .8 || otherScore < .8 || _han.allMatches(first).length < 4)
      return false;
    final a = first.replaceAll(_space, '');
    if (RegExp(r'[，,、：:…⋯.「（(]$').hasMatch(a)) return false;
    return a == other.replaceAll(_space, '');
  }

  static String choose(
    String first,
    num score,
    String other,
    num otherScore, {
    Iterable<String> choices = const [],
    Iterable<String> alternateChoices = const [],
    bool colorSeparated = false,
    bool isolated = false,
    bool alternateIsolated = false,
  }) {
    final a = first.replaceAll(RegExp(r'\s+'), '');
    final b = other.replaceAll(RegExp(r'\s+'), '');
    // A single unpunctuated glyph may be a partial read of a short reply.
    // Only replace it with a stronger, complete same-frame observation.
    if (a.length == 1 &&
        _han.hasMatch(a) &&
        _shortReply.hasMatch(b) &&
        otherScore >= .75 &&
        otherScore >= score + .05)
      return other;
    // Do not add background fragments back from the ordinary exposure
    // when the Han characters, numbers and existing Latin text agree.
    if (colorSeparated &&
        score >= .45 &&
        b.length > a.length &&
        _han.allMatches(a).length >= 3 &&
        a.replaceAll(_latin, '') == b.replaceAll(_latin, '') &&
        _attachedNoise.hasMatch(other.replaceFirst(first, '')))
      return first;
    if (isolated && score >= .45 && _layerMatch(a, b)) return first;
    if (alternateIsolated && otherScore >= .45 && _layerMatch(b, a))
      return other;
    if (a == b) return first;
    // Competing passes must agree on the entire line including numerals.
    // Do not override a layer isolated by the native image processor.
    if (!isolated &&
        !alternateIsolated &&
        score >= .70 &&
        otherScore >= .70 &&
        (score - otherScore).abs() <= .08 &&
        a.length != b.length) {
      if (CaptionEdge.prefer(first, other)) return first;
      if (CaptionEdge.prefer(other, first)) return other;
    }
    if (b.length < a.length * 0.8) return first;
    if (score >= .45 &&
        otherScore >= .45 &&
        (score - otherScore).abs() <= .08 &&
        _oneGlyph(a, b)) {
      final supportsOther = choices.any((v) => v.replaceAll(_space, '') == b);
      final supportsFirst = alternateChoices.any(
        (v) => v.replaceAll(_space, '') == a,
      );
      if (supportsOther != supportsFirst) return supportsOther ? other : first;
    }
    if (b.contains(a) && otherScore >= score && b.length > a.length)
      return other;
    if (otherScore < score + 0.05 || b.length > a.length * 1.3) return first;
    return other;
  }

  bool sameStrokes = false;
  List<int>? _reference;
  CaptionRow? _row;
  int _start = 0, _end = 448;

  void reset() {
    sameStrokes = false;
    _reference = null;
    _row = null;
  }

  List<String> stabilize(
    List<CaptionRow> rows,
    List<int>? profile, {
    double left = 0,
    double right = 1,
  }) {
    if (rows.length != 1 || profile == null || profile.length != 448) {
      reset();
      return rows.map((row) => row.text).toList();
    }
    sameStrokes = false;
    final row = rows.single;
    final before = _row;
    // Ignore unrelated changes outside the union of the two text boxes.
    final start = (left * 512 - 36).floor().clamp(0, 448);
    final end = (right * 512 - 28).ceil().clamp(0, 448);
    if (before != null &&
        (row.y - before.y).abs() < 0.045 &&
        _sameStrokes(
          _reference!,
          profile,
          start < _start ? start : _start,
          end > _end ? end : _end,
        )) {
      sameStrokes = true;
      return [before.text];
    }
    _start = start;
    _end = end;
    _row = row;
    _reference = profile;
    return [row.text];
  }

  static bool _sameStrokes(List<int> a, List<int> b, int start, int end) {
    int ink = 0, difference = 0, block = 0;
    for (var i = start; i < end; i++) {
      ink += a[i];
      final delta = (a[i] - b[i]).abs();
      difference += delta;
      block += delta;
      // A single changed character can be meaningful in a long sentence.
      if (block > 18) return false;
      if (i % 8 == 7) block = 0;
    }
    // Reject nearly blank strips and broad bright backgrounds.
    return ink >= 100 && ink < (end - start) * 13 && difference <= ink * 0.09;
  }
}
