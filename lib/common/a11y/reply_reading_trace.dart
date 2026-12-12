import 'dart:collection';

import 'package:flutter/widgets.dart';

/// Short, in-memory history per viewport. Never retain labels, IDs or text.
class ReplyReadingTrace {
  static final _history = Expando<ReplyReadingTrace>();
  static ReplyReadingTrace of(ScrollPosition position) =>
      _history[position] ??= ReplyReadingTrace();

  String _page = '';
  void page(int count, int batches, bool end) {
    final next = '已載入 $count 批次 $batches ${end ? "到底" : "可續載"}';
    if (_page != next) record(next);
    _page = next;
  }

  final _entries = Queue<String>();
  final _clock = Stopwatch()..start();

  void record(String event) {
    if (_entries.length >= 24) _entries.removeFirst();
    _entries.add('${_clock.elapsedMilliseconds}ms $event');
  }

  String report(ScrollPosition position) => [
    'Accessibilibili 6127',
    _page,
    ..._entries,
    if (position.hasContentDimensions &&
        position.hasPixels &&
        position.maxScrollExtent.isFinite)
      '目前 ${position.pixels.round()}/${position.maxScrollExtent.round()} 視窗 ${position.viewportDimension.round()}',
  ].join('\n');
}
