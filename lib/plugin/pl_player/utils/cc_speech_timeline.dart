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
  }) {
    final cues = <CcSpeechCue>[];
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
      final printable = chineseOnly
          ? ChineseCaption.extract(text)
          : text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (startMs < endMs && printable.isNotEmpty) {
        cues.add(CcSpeechCue(startMs, endMs, printable));
      }
    }
    cues.sort((a, b) => a.startMs.compareTo(b.startMs));
    return cues;
  }
}

/// Keeps speech synchronized without building an utterance backlog.
final class CcSpeechTimeline {
  CcSpeechTimeline({required this.speak, required this.stop, this.append});

  final void Function(String, String) speak;
  final void Function() stop;
  final void Function(String)? append;
  final _history = CaptionHistory();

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
