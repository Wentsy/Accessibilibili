import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/common/a11y/reply_batch_cache.dart';

void main() {
  test(
    'lookup visits each reply once and keeps first matches after a vote',
    () {
      final rows = List.generate(125, (i) => i)..add(0);
      var visits = 0;
      final lookup = replyIndexLookup(rows, (i) {
        visits++;
        return ValueKey(i);
      }, offset: 1);
      expect(visits, 0);
      for (final i in rows) {
        expect(lookup(ValueKey(i)), i + 1);
      }
      expect(lookup(const ValueKey(-1)), isNull);
      expect(lookup(const ValueKey(0)), 1);
      expect(visits, rows.length);
      final sorted = replyIndexLookup(
        rows.reversed.toList(),
        (i) => ValueKey(i),
        offset: 0,
      );
      expect(sorted(const ValueKey(124)), 1);
    },
  );

  test('300 replies append without rebuilding the previous batches', () {
    final cache = ReplyBatchCache();
    final replies = <Object>[];
    final starts = <int>[];
    var built = 0;
    List<Widget> previous = [];
    for (var i = 0; i < 15; i++) {
      starts.add(replies.length);
      replies.addAll(List.generate(20, (_) => Object()));
      final next = cache.build(
        replies: replies,
        rows: replies.length,
        starts: starts,
        buildBatch: (start, end) {
          built += end - start;
          return SizedBox(key: ValueKey(start));
        },
      );
      expect(next.take(i), orderedEquals(previous));
      previous = next;
    }
    expect(built, 300);
    expect(previous.length, 15);
  });

  test(
    'edits, refreshes, changed headers and dependencies invalidate reuse',
    () {
      for (final change in ['edit', 'refresh', 'header', 'dependencies']) {
        final cache = ReplyBatchCache();
        var replies = [Object(), Object()];
        var header = 0;
        List<Widget> build(List<int> starts) => cache.build(
          replies: replies,
          rows: replies.length + header,
          starts: starts,
          buildBatch: (start, end) => SizedBox(key: ValueKey(start)),
        );
        final first = build([0]).first;
        switch (change) {
          case 'edit':
            replies[0] = Object();
          case 'refresh':
            replies = [...replies];
          case 'header':
            header = 1;
          case 'dependencies':
            cache.clear();
        }
        replies.add(Object());
        expect(build([0, 2]).first, isNot(same(first)), reason: change);
      }
    },
  );
}
