/// All times are media milliseconds. Results may arrive before their cue.
/// Keep only text, never decoder surfaces, across playback ticks.
final class CaptionPreviewClock {
  int position = 0;
  int _frame = -1;
  int? _pending;
  final _queue = <(int, String, bool)>[];

  bool get active => _frame > position;

  bool sample(int ms) {
    if (ms <= _frame) return false;
    _frame = ms;
    return true;
  }

  void finish(bool pending) {
    if (pending) {
      _pending ??= _frame;
    } else {
      _pending = null;
    }
  }

  int takeTime() {
    final at = _pending ?? _frame;
    _pending = null;
    return at;
  }

  void enqueue(String text, bool append, {int? at}) {
    _queue.add((at ?? takeTime(), text, append));
  }

  void drain(void Function(String, bool) send) {
    while (_queue.isNotEmpty && _queue.first.$1 <= position) {
      final (_, text, append) = _queue.removeAt(0);
      send(text, append);
    }
  }
}
