import 'caption_overlay.dart';

/// Coordinates use the original 32% strip as one unit, even after cropping.
final class CaptionScan {
  double bottom = 0;
  double top = 1;
  int _activeUntil = 0;
  int _misses = 0;
  int _lastSurvey = 0;
  int _lastSpeech = -2000;
  bool _short = false;

  bool shouldAppend(int now, String text) {
    final follow = _short && now - _lastSpeech <= 1200;
    _short = text.length <= 12;
    _lastSpeech = now;
    return follow;
  }

  int observe(List<CaptionRow> rows, int now, {required bool changed}) {
    if (changed) _activeUntil = now + 1800;
    if (rows.isEmpty) {
      _misses++;
      bottom = 0;
      top = _misses == 1 ? 1 : 1.3;
    } else {
      _misses = 0;
      // Leave room for another speaker above or below the current row.
      final upper = rows.first;
      final lower = rows.last;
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
    return now < _activeUntil ? 275 : 500;
  }
}
