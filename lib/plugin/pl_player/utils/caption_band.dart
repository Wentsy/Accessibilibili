import 'caption_decision.dart';
import 'caption_overlay.dart';

/// One playback session. Coordinates are relative to the original 32% strip.
final class CaptionBand {
  final _tracks = <_Track>[];
  _Track? _active;
  int _survey = 0;
  bool _missing = false;

  bool get learned => _active != null;

  /// A wide search is a probe, not permission to forget the last baseline.
  ({double bottom, double top})? window(int now) {
    final active = _active;
    if (active == null || now - active.last > 15000) return null;
    if (_missing || now - _survey >= 4000) {
      _survey = now;
      return (bottom: 0.0, top: 1.3);
    }
    // Leave space on both sides for a second speaker. Apple's native
    // recognizer requires a strip at least 0.30 units high.
    final radius = (active.height * 2.35).clamp(0.32, 0.52);
    return (
      bottom: (active.y - radius).clamp(0.0, 1.3),
      top: (active.y + radius).clamp(0.0, 1.3),
    );
  }

  ({double low, double high})? retry(int now) {
    final active = _active;
    if (active == null || now - active.last > 15000) return null;
    final pad = (active.height * 0.9).clamp(0.10, 0.22);
    return (
      low: (active.y - pad).clamp(0.0, 1.3),
      high: (active.y + pad).clamp(0.0, 1.3),
    );
  }

  List<CaptionRow> select(List<CaptionRow> rows, int now) {
    _tracks.removeWhere((t) => now - t.last > 15000);
    if (!_tracks.contains(_active)) _active = null;
    final old = _active;
    final hits = <_Track>{};
    for (final row in rows) {
      if (row.height < 0.055 || row.height > 0.35) continue;
      _Track? match;
      for (final t in _tracks) {
        if (t.fits(row) &&
            (match == null || (t.y - row.y).abs() < (match.y - row.y).abs())) {
          match = t;
        }
      }
      if (match == null) {
        if (_tracks.length >= 8) {
          final stale = _tracks.where((t) => t != old && !hits.contains(t));
          if (stale.isEmpty) continue;
          _tracks.remove(stale.reduce((a, b) => a.last < b.last ? a : b));
        }
        match = _Track(row);
        _tracks.add(match);
      }
      if (hits.add(match)) match.record(row, now);
    }
    if (!hits.contains(old)) {
      final eligible = hits.where((t) => t.keys.length >= 3);
      if (eligible.isNotEmpty) {
        _active = eligible.reduce((a, b) => a.height > b.height ? a : b);
        if (_active != old) _survey = now;
      }
    }
    final active = _active;
    if (active == null) return rows;
    _missing = !hits.contains(active);
    return rows.where((row) {
      if (active.fits(row)) return true;
      final distance = (row.y - active.y).abs();
      if (distance <= active.height * 2.15 &&
          row.height >= active.height * 0.62)
        return true;
      // Read a plausible relocation immediately. Smaller interface text
      // must demonstrate changing dialogue before it can take over.
      return _missing && row.height >= active.height * 0.78;
    }).toList();
  }
}

final class _Track {
  _Track(CaptionRow row) : y = row.y, height = row.height;
  double y, height;
  int last = 0;
  final keys = <String>{};
  static final _noise = RegExp(r'[^\p{L}\p{N}]', unicode: true);

  bool fits(CaptionRow row) =>
      (row.y - y).abs() < height * 0.6 &&
      (row.height - height).abs() < height * 0.38;

  void record(CaptionRow row, int now) {
    last = now;
    y += (row.y - y) * 0.2;
    height += (row.height - height) * 0.2;
    if (keys.length >= 3) return;
    final key = CaptionDecision.dialogue(row.text)
        .toLowerCase()
        .replaceAll(_noise, '');
    if (key.length < 2 || key.length > 120) return;
    for (final old in keys) {
      if (old.startsWith(key) || key.startsWith(old)) return;
      if (old.length != key.length) continue;
      int errors = 0;
      for (var i = 0; i < key.length; i++) {
        if (key[i] != old[i]) errors++;
      }
      if (errors <= 1) return;
    }
    keys.add(key);
  }
}
