import 'chinese_caption.dart';

typedef CaptionRow = ({String text, double y, double height});

/// Coordinates are relative to the bottom strip, with y growing upwards.
final class CaptionOverlay {
  CaptionOverlay(String? uploader) : _owner = _key(uploader ?? '');
  final String _owner;
  static final _noise = RegExp(r'[^a-z0-9\u3400-\u9fff]');
  static final _credit = RegExp(
    r'(?:字幕(?:翻译|翻譯|制作|製作|组|組|校对|校對)?|翻译|翻譯|译制|譯製|翻校|字校|校对|校對|压制|壓製|搬运|搬運|up主|出品|製作|制作)\s*[:：丨|/@＠]+\s*\S+',
    caseSensitive: false,
  );
  // Vision sometimes returns the corner credit and translation as one box.
  static final _leadingCredit = RegExp(
    r'^(?:字幕|字校|翻校|翻译|翻譯)(?:\s*[@＠:：]\s*|\s+)[\u3400-\u9fffA-Za-z0-9_]{2,20}\d{2,}(?=\s|$)',
  );
  static String _key(String s) => s.toLowerCase().replaceAll(_noise, '');
  final _seen = <String, ({double y, String above, int changes, int frame})>{};
  int _frame = 0;

  static final _drive = RegExp(r'\b[A-Za-z]\s*[:：]\s*[\\/＼]');
  static final _prompt = RegExp(
    r'^(?:PS\s+)?[a-z]\s*[:：]\s*[\\/＼][^>＞\n]*[>＞]',
    caseSensitive: false,
  );
  static final _han = RegExp(r'[\u3400-\u9fff]');
  CaptionRow? _baseline;
  int _samples = 0;
  int _lastHit = 0;

  void resetPosition() {
    _baseline = null;
    _samples = 0;
  }

  bool _interface(CaptionRow row, String text) {
    // A path with a stray OCR glyph is not a mixed-language sentence.
    final drive = _drive.firstMatch(text);
    if (drive != null) {
      if (_prompt.hasMatch(text)) return true;
      final prefix = text.substring(0, drive.start);
      if (!_han.hasMatch(prefix) && _han.allMatches(text).length < 2)
        return true;
    }
    final base = _baseline;
    if (base == null || _samples < 2) return false;
    final distance = (row.y - base.y).abs();
    if (distance < base.height * 0.85) return false;
    if (drive != null && row.height < base.height * 0.8) return true;
    return distance > base.height * 2.2 && row.height < base.height * 0.62;
  }

  void _track(List<CaptionRow> rows) {
    if (rows.isEmpty) return;
    final base = _baseline;
    final row = rows.reduce((a, b) => a.height >= b.height ? a : b);
    if (base != null && _samples >= 2 && row.height < base.height * 0.65) {
      return;
    }
    final consistent =
        base != null &&
        (row.y - base.y).abs() < base.height * 0.65 &&
        (row.height - base.height).abs() < base.height * 0.35;
    _samples = consistent ? _samples + 1 : 1;
    _baseline = row;
    _lastHit = _frame;
  }

  bool canReadEnglish(CaptionRow row) =>
      !_signature(row.text) && !_interface(row, row.text);

  bool _signature(String line) {
    if (line.length <= 36 && _credit.matchAsPrefix(line) != null) return true;
    final key = _key(line);
    if (_owner.length < 3) return false;
    if (key == _owner ||
        (key.endsWith(_owner) && key.length <= _owner.length + 6)) {
      return true;
    }
    // Allow a single OCR substitution in long uploader names.
    if (_owner.length < 6 ||
        key.length < _owner.length ||
        key.length > _owner.length + 6)
      return false;
    final offset = key.length - _owner.length;
    var errors = 0;
    for (var i = 0; i < _owner.length; i++) {
      if (_owner[i] != key[i + offset] && ++errors > 1) return false;
    }
    return true;
  }

  List<String> filter(List<CaptionRow> rows) =>
      select(rows).map((row) => row.text).toList();

  List<CaptionRow> select(List<CaptionRow> rows) {
    ++_frame;
    if (_frame - _lastHit > 5) resetPosition();
    _seen.removeWhere((_, v) => _frame - v.frame > 16);
    final result = <CaptionRow>[];
    CaptionRow? main;
    for (final row in rows) {
      var text = row.text.trim();
      if (row.y < 0.40) {
        text = text.replaceFirst(_leadingCredit, '').trimLeft();
      }
      // A footer can be joined to the end of dialogue by Vision.
      final marker = _credit.firstMatch(text);
      if (marker != null &&
          marker.start > 0 &&
          text.length - marker.start <= 28 &&
          (text[marker.start - 1].trim().isEmpty ||
              _signature(
                text
                    .substring(marker.start)
                    .replaceFirst(RegExp(r'^[^:：@＠]+[:：@＠]'), ''),
              ))) {
        text = text.substring(0, marker.start).trimRight();
      }
      if (_signature(text) || !ChineseCaption.isChineseRow(text)) continue;
      if (_interface(row, text)) continue;
      final key = _key(text);
      final old = _seen[key];
      final stable = old != null && (old.y - row.y).abs() < 0.035;
      final upper = main;
      final below = upper != null && upper.y - row.y > upper.height * 0.6;
      final above = below ? _key(upper.text) : '';
      final changes = stable
          ? old.changes +
                (above.isNotEmpty && old.above.isNotEmpty && above != old.above
                    ? 1
                    : 0)
          : 0;
      _seen[key] = (
        y: row.y,
        above: above.isEmpty && stable ? old.above : above,
        changes: changes,
        frame: _frame,
      );
      // Keep equal-sized two-line dialogue. Learn fixed footers only when
      // multiple different captions have appeared above the same text.
      // Nearby lines often use different font sizes for different speakers.
      // Only infer an unknown footer in the lowest part of the picture.
      if (row.y < 0.30 &&
          (changes >= 2 ||
              (below &&
                  upper.y - row.y > upper.height * 2 &&
                  row.height < upper.height * 0.67)))
        continue;
      result.add((text: text, y: row.y, height: row.height));
      main ??= row;
    }
    _track(result);
    return result;
  }
}

/// When Vision returns just one box, compare it with the last accepted
/// centered subtitle. An edge message must leave the opposite edge fixed.
final class CaptionSideMessage {
  static final _space = RegExp(r'\s+');
  static final _han = RegExp(r'\p{Script=Han}', unicode: true);
  static final _message = RegExp(r'[^\s:：]{2,}\s*[:：]\s*[^\s:：]{2,}');
  CaptionRow? _row;
  double _left = 0, _right = 0;
  int _time = 0;

  void reset() => _row = null;

  void remember(CaptionRow row, double left, double right, int now) {
    if (((left + right) / 2 - .5).abs() > .075 ||
        right - left < .08 ||
        _han.allMatches(row.text).length < 4)
      return;
    _row = row;
    _left = left;
    _right = right;
    _time = now;
  }

  String clean(String text, double y, double left, double right, int now) {
    final row = _row;
    if (row == null || now - _time > 850 || (row.y - y).abs() > .05)
      return text;
    final before = row.text.replaceAll(_space, '');
    final full = text.replaceAll(_space, '');
    if (full.length <= before.length) return text;
    String extra;
    if (left < .2 &&
        _left - left > .12 &&
        (right - _right).abs() < .04 &&
        full.endsWith(before)) {
      extra = full.substring(0, full.length - before.length);
    } else if (right > .8 &&
        right - _right > .12 &&
        (left - _left).abs() < .04 &&
        full.startsWith(before)) {
      extra = full.substring(before.length);
    } else {
      return text;
    }
    return _message.hasMatch(extra) ? row.text : text;
  }
}
