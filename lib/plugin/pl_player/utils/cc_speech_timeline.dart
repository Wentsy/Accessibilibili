import 'chinese_caption.dart';

/// A cue from Bilibili's caption JSON. Times are in the media's clock.
final class CcSpeechCue {
  const CcSpeechCue(this.startMs, this.endMs, this.text);

  final int startMs;
  final int endMs;
  final String text;

  static List<CcSpeechCue> fromBilibili(
    List<dynamic> body, {
    bool chineseOnly = false,
    bool preferChinese = false,
  }) {
    final cues = <CcSpeechCue>[];
    final english = <CcSpeechCue>[];
    for (final entry in body) {
      if (entry is! Map) continue;
      final start = entry['from'];
      final end = entry['to'];
      final text = entry['content'];
      if (start is! num ||
          end is! num ||
          !start.isFinite ||
          !end.isFinite ||
          start < 0 ||
          end <= start ||
          text is! String) {
        continue;
      }
      final startMs = (start * 1000).round();
      final endMs = (end * 1000).round();
      if (startMs >= endMs) continue;
      final printable = chineseOnly || preferChinese
          ? ChineseCaption.extract(text.replaceAll(_lineBreak, '\n'))
          : text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (printable.isNotEmpty) {
        cues.add(CcSpeechCue(startMs, endMs, printable));
      } else if (preferChinese && !chineseOnly) {
        final line = ChineseCaption.english(text.replaceAll(_lineBreak, ' '));
        if (line.isNotEmpty) english.add(CcSpeechCue(startMs, endMs, line));
      }
    }
    cues.sort((a, b) => a.startMs.compareTo(b.startMs));
    // Do not let a wholly English track displace Chinese OCR. Some bilingual
    // tracks encode the translation separately with slightly different times.
    if (cues.isEmpty || english.isEmpty) return cues;
    english.sort((a, b) => a.startMs.compareTo(b.startMs));
    var index = 0;
    final extra = <CcSpeechCue>[];
    for (final line in english) {
      while (index < cues.length && cues[index].endMs <= line.startMs) {
        index++;
      }
      var start = line.startMs;
      var end = line.endMs;
      // Trim minor boundary jitter, suppress parallel translations entirely.
      final tolerance = ((end - start) ~/ 4).clamp(0, 150);
      for (var i = index; i < cues.length && cues[i].startMs < end; i++) {
        final cn = cues[i];
        if (cn.endMs <= start) continue;
        if (cn.endMs <= line.startMs + tolerance) {
          start = cn.endMs;
        } else if (cn.startMs >= line.endMs - tolerance) {
          end = cn.startMs;
        } else {
          end = start;
          break;
        }
      }
      if (start < end) extra.add(CcSpeechCue(start, end, line.text));
    }
    cues
      ..addAll(extra)
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    return cues;
  }

  static final _lineBreak = RegExp(r'<br\s*/?>|\\[Nn]', caseSensitive: false);
}

/// Keeps speech synchronized without building an utterance backlog.
final class CcSpeechTimeline {
  CcSpeechTimeline({required this.speak, required this.stop, this.append});

  final void Function(String, String) speak;
  final void Function() stop;
  final void Function(String)? append;
  final _history = CaptionHistory(englishFallback: true);

  List<CcSpeechCue> _cues = const [];
  List<int> _endHighWater = const [];
  String _language = '';
  String? _spoken;

  void setTrack(List<CcSpeechCue> cues, String language) {
    silence();
    _cues = cues;
    _language = language;
    var high = 0;
    _endHighWater = [
      for (final cue in cues) high = cue.endMs > high ? cue.endMs : high,
    ];
  }

  void silence() {
    _history.reset();
    if (_spoken == null) return;
    _spoken = null;
    stop();
  }

  void update(Duration position, {required bool playing}) {
    if (!playing || _cues.isEmpty) {
      silence();
      return;
    }

    final ms = position.inMilliseconds;
    var lo = 0;
    var hi = _cues.length;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (_endHighWater[mid] <= ms) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final active = <String>{};
    for (var i = lo; i < _cues.length && _cues[i].startMs <= ms; i++) {
      if (ms < _cues[i].endMs) active.add(_cues[i].text);
    }
    if (active.isEmpty) {
      silence();
      return;
    }
    final text = active.join('。');
    if (_spoken == text) return;
    _spoken = text;
    if (append == null) {
      speak(text, _language);
      return;
    }
    // Overlapping cumulative cues may contain both a prefix and its expansion.
    final lines = active.where(
      (line) => !active.any((other) => other != line && other.startsWith(line)),
    );
    final addition = _history.update(lines.toList());
    if (addition == null) return;
    if (_history.continuation) {
      append!(addition);
    } else {
      speak(addition, _language);
    }
  }
}
