import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/common/a11y/reply_reading_group.dart';
import '../lib/common/widgets/main_layout.dart';

void main() {
  testWidgets(
    'replies 18 and 19 share an accessibility parent across appends',
    (tester) async {
      final scroll = ScrollController(initialScrollOffset: 1500);
      addTearDown(scroll.dispose);
      final batches = <Widget>[];
      Future<void> append() async {
        final start = batches.length * 18;
        batches.add(
          Column(
            key: ValueKey('page$start'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = start; i < start + 18; i++)
                Semantics(
                  key: ValueKey(i),
                  container: true,
                  sortKey: OrdinalSortKey(i + 1.0),
                  label: 'Comment ${i + 1}',
                  child: const SizedBox(height: 100),
                ),
            ],
          ),
        );
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: CustomScrollView(
              controller: scroll,
              slivers: [
                SliverMainAxisGroup(
                  slivers: [
                    ReplyReadingGroup(batches: List.of(batches)),
                    const SliverToBoxAdapter(child: SizedBox(height: 300)),
                  ],
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await append();
      SemanticsNode row(int n) =>
          tester.getSemantics(find.byKey(ValueKey(n - 1)));
      final lastId = row(18).id;
      final groupId = row(18).parent!.id;
      await append();
      expect(row(18).id, lastId);
      expect(row(19).parent!.id, groupId);
      for (var page = 2; page <= 5; page++) {
        await append();
        scroll.jumpTo((18 * page - 3) * 100.0);
        await tester.pumpAndSettle();
        expect(row(18 * page).parent!.id, groupId);
        expect(row(18 * page + 1).parent!.id, groupId);
      }
    },
  );

  testWidgets(
    'bottom destinations have separate bounds on launch and on late activation',
    (tester) async {
      const body = ValueKey('body');
      const nav = ValueKey('nav');
      Future<void> show(bool reserve) => tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MainLayout(
            reserveBottomNav: reserve,
            sideBar: null,
            body: const SizedBox.expand(key: body),
            bottomNav: Semantics(
              container: true,
              explicitChildNodes: true,
              child: const SizedBox(
                key: nav,
                height: 80,
                child: Row(children: [Text('首頁'), Text('動態'), Text('我的')]),
              ),
            ),
          ),
        ),
      );
      for (final reserve in [true, false, true]) {
        await show(reserve);
        final bounds = tester.getRect(find.byKey(nav));
        expect(
          tester.getRect(find.byKey(body)).bottom,
          reserve ? bounds.top : bounds.bottom,
        );
        for (final label in ['首頁', '動態', '我的']) {
          expect(find.bySemanticsLabel(label), findsOneWidget);
        }
      }
    },
  );
}
