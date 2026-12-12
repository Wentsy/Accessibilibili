import 'package:flutter/widgets.dart';

/// Reuse the mounted batch widgets only for a pure append. Changes to earlier
/// replies, sorting, a new result list or a header change rebuild normally.
class ReplyBatchCache {
  List<Object?>? _source;
  List<Object?> _snapshot = const [];
  int _headerCount = 0;
  List<Widget> _batches = const [];

  void clear() {
    _source = null;
    _snapshot = const [];
    _batches = const [];
  }

  List<Widget> build({
    required List<Object?>? replies,
    required int rows,
    required List<int> starts,
    required Widget Function(int start, int end) buildBatch,
  }) {
    final headerCount = rows - (replies?.length ?? 0);
    var append =
        replies != null &&
        identical(replies, _source) &&
        replies.length > _snapshot.length &&
        headerCount == _headerCount &&
        starts.length == _batches.length + 1 &&
        starts.last == _snapshot.length + headerCount;
    if (append) {
      for (var i = 0; i < _snapshot.length; i++) {
        if (!identical(replies[i], _snapshot[i])) {
          append = false;
          break;
        }
      }
    }
    final result = <Widget>[
      if (append) ..._batches,
      for (var i = append ? _batches.length : 0; i < starts.length; i++)
        buildBatch(starts[i], i + 1 == starts.length ? rows : starts[i + 1]),
    ];
    _source = replies;
    _snapshot = replies?.toList(growable: false) ?? const [];
    _headerCount = headerCount;
    _batches = result;
    return result;
  }
}
