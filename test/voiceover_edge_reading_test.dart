import '../lib/common/a11y/reply_reading_layout.dart';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/common/a11y/a11y_focus_scroll.dart';

class _Paging extends ScrollBehavior {
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => Builder(
    builder: (context) => Semantics(
      container: true,
      explicitChildNodes: true,
      tagForChildren: voiceOverViewportTag(context),
      child: child,
    ),
  );
}

void main() {
  late ScrollController controller;
  setUp(() {
    controller = ScrollController();
    setVoiceOverEdgeReading(true);
    suppressA11yFocusScroll(Duration.zero);
  });
  tearDown(() {
    setVoiceOverEdgeReading(false);
    controller.dispose();
  });

  Future<void> show(
    WidgetTester tester, {
    bool explicit = true,
    bool readingReply = false,
    int rowCount = 100,
    bool tall = false,
    bool grid = false,
    bool reverse = false,
  }) async {
    Widget row(BuildContext _, int i) => Builder(
      builder: (context) => Semantics(
        key: ValueKey(i),
        label: 'Row $i',
        container: true,
        onDidGainAccessibilityFocus: explicit
            ? () => a11yEnsureVisible(
                context,
                readingReply: readingReply,
                recoverAfterSuppression: readingReply,
                nearestScrollableOnly: true,
                scrollOnlyWhenOutside: true,
              )
            : null,
        child: SizedBox(height: tall && i == 3 ? 750 : 100),
      ),
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(400, 400),
          accessibleNavigation: true,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 400,
              height: 400,
              child: ScrollConfiguration(
                behavior: _Paging(),
                child: Builder(
                  builder: (context) => grid
                      ? GridView.builder(
                          controller: controller,
                          cacheExtent: voiceOverCacheExtent(context),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisExtent: 100,
                              ),
                          itemCount: 70,
                          itemBuilder: row,
                        )
                      : ListView.builder(
                          controller: controller,
                          cacheExtent: voiceOverCacheExtent(context),
                          reverse: reverse,
                          itemCount: rowCount,
                          itemBuilder: row,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void focus(WidgetTester tester, int i, {bool lose = false}) {
    final node = tester.getSemantics(
      find.byKey(ValueKey(i), skipOffstage: false),
    );
    if (!node.getSemanticsData().hasAction(
      SemanticsAction.didGainAccessibilityFocus,
    )) {
      voiceOverNativeFocus(node.id);
      return;
    }
    tester.binding.platformDispatcher.onSemanticsActionEvent!(
      SemanticsActionEvent(
        type: lose
            ? SemanticsAction.didLoseAccessibilityFocus
            : SemanticsAction.didGainAccessibilityFocus,
        viewId: tester.view.viewId,
        nodeId: node.id,
      ),
    );
    if (!lose) voiceOverNativeFocus(node.id);
  }

  for (final explicit in [true, false]) {
    testWidgets(
      'read both ways across multiple screens, explicit handler $explicit',
      (tester) async {
        await show(tester, explicit: explicit);
        for (var i = 0; i < 22; i++) {
          expect(controller.offset, lessThanOrEqualTo(i * 100));
          expect(controller.offset + 400, greaterThan(i * 100));
          focus(tester, i);
          await tester.pumpAndSettle();
        }
        for (var i = 20; i >= 0; i--) {
          expect(controller.offset, lessThan((i + 1) * 100));
          focus(tester, i);
          await tester.pumpAndSettle();
        }
        expect(controller.offset, 0);
      },
    );
  }
  testWidgets('retain two screens on either side only with edge reading', (
    tester,
  ) async {
    await show(tester);
    controller.jumpTo(4050);
    await tester.pumpAndSettle();
    int rows() => find
        .byWidgetPredicate(
          (w) => w is Semantics && w.key is ValueKey<int>,
          skipOffstage: false,
        )
        .evaluate()
        .length;
    expect(rows(), 21);
    setVoiceOverEdgeReading(false);
    await show(tester);
    expect(rows(), 69);
  });

  testWidgets(
    'Read All keeps advancing during page append but never restores an old row',
    (tester) async {
      await show(tester, readingReply: true);
      suppressA11yFocusScroll(const Duration(seconds: 10));
      focus(tester, 3);
      await tester.pumpAndSettle();
      expect(controller.offset, 184);
      focus(tester, 0);
      await tester.pumpAndSettle();
      expect(controller.offset, 184);
    },
  );

  for (final lost in [false, true]) {
    testWidgets(
      'last reply resumes only if still focused after append, lost=$lost',
      (tester) async {
        await show(tester, readingReply: true, rowCount: 4);
        focus(tester, 3);
        await tester.pumpAndSettle();
        expect(controller.offset, 0);
        if (lost) focus(tester, 3, lose: true);
        await show(tester, readingReply: true, rowCount: 12);
        resumeReplyReading(controller.position);
        await tester.pumpAndSettle();
        expect(controller.offset, lost ? 0 : 184);
      },
    );
  }

  testWidgets(
    'focus received during a native scroll gets a second chance at rest',
    (tester) async {
      await show(tester, readingReply: true);
      controller.position.isScrollingNotifier.value = true;
      focus(tester, 3);
      await tester.pumpAndSettle();
      expect(controller.offset, 0);
      controller.position.isScrollingNotifier.value = false;
      resumeReplyReading(controller.position);
      await tester.pumpAndSettle();
      expect(controller.offset, 184);
    },
  );

  testWidgets(
    'native fallback crosses 18-row batches without manual scrolling',
    (tester) async {
      final callbacks = <int>[];
      final batches = <Widget>[];
      Future<void> append() async {
        final start = batches.length * 18;
        batches.add(
          SliverToBoxAdapter(
            key: ValueKey('page$start'),
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              sortKey: OrdinalSortKey(start + 2.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = start; i < start + 18; i++)
                    Builder(
                      builder: (context) => Semantics(
                        key: ValueKey(i),
                        container: true,
                        label: 'private comment $i',
                        identifier: 'a11y-list-reply|123|$i',
                        sortKey: OrdinalSortKey(i + 1.0),
                        onDidGainAccessibilityFocus: () {
                          callbacks.add(i);
                          a11yEnsureVisible(context, readingReply: true);
                        },
                        child: SizedBox(height: i % 6 == 0 ? 185 : 100),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(400, 400),
              accessibleNavigation: true,
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: SizedBox(
                  width: 400,
                  height: 400,
                  child: CustomScrollView(
                    controller: controller,
                    cacheExtent: 800,
                    slivers: [SliverMainAxisGroup(slivers: List.of(batches))],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await append();
      for (var i = 0; i < 90; i++) {
        if (i % 18 == 12) await append();
        final node = tester.getSemantics(find.byKey(ValueKey(i)));
        expect(node.getSemanticsData().label, 'private comment $i');
        if (i % 18 < 14) focus(tester, i);
        checkNativeReplyFocus(node.id);
        checkNativeReplyFocus(node.id);
        await tester.pumpAndSettle();
        expect(callbacks.length, i + 1);
      }
      expect(callbacks, List.generate(90, (i) => i));
    },
  );

  testWidgets('reply recovery ignores ordinary controls', (tester) async {
    await show(tester);
    checkNativeReplyFocus(
      tester.getSemantics(find.byKey(const ValueKey(3))).id,
    );
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  });

  testWidgets(
    '347-point reply viewport retains the tenth comment after native reveal',
    (tester) async {
      // Heights from the differences between successive content-space bottoms.
      const heights = <double>[
        428,
        347,
        283,
        318,
        306,
        231,
        257,
        409,
        306,
        360,
        300,
        500,
      ];
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 347),
            accessibleNavigation: true,
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 390,
                height: 347,
                child: CustomScrollView(
                  controller: controller,
                  cacheExtent: 694,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Semantics(
                        container: true,
                        explicitChildNodes: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < heights.length; i++)
                              Builder(
                                builder: (context) => Semantics(
                                  key: ValueKey(i + 1),
                                  label: 'Reply $i',
                                  identifier: 'a11y-list-reply|1|$i',
                                  sortKey: OrdinalSortKey(i + 1.0),
                                  container: true,
                                  onDidGainAccessibilityFocus: () =>
                                      a11yEnsureVisible(
                                        context,
                                        readingReply: true,
                                      ),
                                  child: SizedBox(height: heights[i]),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      for (final (row, offset) in [
        (8, 2170.0),
        (9, 2538.0),
        (10, 2885.0),
        (9, 2579.0),
        (10, 2885.0),
      ]) {
        controller.jumpTo(offset);
        await tester.pumpAndSettle();
        focus(tester, row);
        await tester.pumpAndSettle();
        final box = tester.getRect(find.byKey(ValueKey(row)));
        final viewport = tester.getRect(find.byType(CustomScrollView));
        expect(viewport.contains(box.center), isTrue);
        if (row == 10) {
          expect(controller.offset, 2946);
          final next = tester.getRect(find.byKey(const ValueKey(11)));
          expect(viewport.intersect(next).height, 48);
          expect(
            tester
                .getSemantics(find.byKey(const ValueKey(11)))
                .flagsCollection
                .isHidden,
            isFalse,
          );
        }
      }
    },
  );

  testWidgets(
    'compact replies expose all 79 rows across four batches without toggling',
    (tester) async {
      final label = '完整評論內容' * 50;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 390,
                height: 378,
                child: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(390, 378),
                    accessibleNavigation: true,
                  ),
                  child: CustomScrollView(
                    controller: controller,
                    slivers: [
                      ReplyReadingSequence(
                        slivers: [
                          for (final (start, end) in [
                            (1, 21),
                            (22, 41),
                            (42, 60),
                            (61, 79),
                          ])
                            SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var i = start; i <= end; i++)
                                    Builder(
                                      builder: (context) {
                                        return Semantics(
                                          key: ValueKey(i),
                                          container: true,
                                          identifier: 'a11y-list-reply|1|$i',
                                          sortKey: OrdinalSortKey(i.toDouble()),
                                          label: label,
                                          onDidGainAccessibilityFocus: () =>
                                              a11yEnsureVisible(
                                                context,
                                                readingReply: true,
                                              ),
                                          child: ExcludeSemantics(
                                            child: CompactReplyPreview(
                                              label: label,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Finder row(int i) => find.byKey(ValueKey(i), skipOffstage: false);
      expect(tester.getSize(row(1)).height, 64);
      final viewport = tester.getRect(find.byType(CustomScrollView));
      for (var i = 1; i <= 79; i++) {
        final node = tester.getSemantics(row(i));
        expect(node.label, label);
        expect(node.flagsCollection.isHidden, isFalse, reason: 'reply $i');
        expect(
          viewport.contains(tester.getRect(row(i)).center),
          isTrue,
          reason: 'reply $i',
        );
        focus(tester, i);
        await tester.pumpAndSettle();
        if (i <= 77) {
          for (final index in [i, i + 1, i + 2]) {
            expect(
              viewport.intersect(tester.getRect(row(index))).height,
              closeTo(64, 0.01),
              reason: 'focus $i, row $index',
            );
          }
        }
      }
    },
  );

  testWidgets(
    '6132 stop at 39: append without page containers and preserve reverse order',
    (tester) async {
      Finder row(int i) => find.byKey(ValueKey(i), skipOffstage: false);
      Future<void> showPages(int count) async {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              accessibleNavigation: true,
              size: Size(390, 347),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: SizedBox(
                  width: 390,
                  height: 347,
                  child: CustomScrollView(
                    controller: controller,
                    slivers: [
                      const SliverToBoxAdapter(child: SizedBox(height: 40)),
                      WindowedReplyList(
                        rows: count == 3 ? 58 : 74,
                        footer: const SizedBox(height: 159),
                        itemBuilder: (_, index) {
                          final i = index + 1;
                          return Builder(
                            builder: (context) => Semantics(
                              key: ValueKey(i),
                              container: true,
                              label: 'Reply $i',
                              identifier: 'a11y-list-reply|1|$i',
                              sortKey: OrdinalSortKey(i.toDouble()),
                              onDidGainAccessibilityFocus: () =>
                                  a11yEnsureVisible(
                                    context,
                                    readingReply: true,
                                  ),
                              child: const SizedBox(height: 64),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await showPages(3);
      controller.jumpTo(2157);
      await tester.pumpAndSettle();
      focus(tester, 37);
      await tester.pumpAndSettle();
      final id = tester.getSemantics(row(37)).id;
      await showPages(4);
      expect(tester.getSemantics(row(37)).id, id);
      expect(controller.position.maxScrollExtent, 4588);
      var firstPass = true;
      for (final i in [38, 39, 40, 39, 38, 39, 40, 41]) {
        final node = tester.getSemantics(row(i));
        expect(node.flagsCollection.isHidden, isFalse);
        focus(tester, i);
        await tester.pumpAndSettle();
        if (i == 39) {
          if (firstPass) {
            expect(controller.position.maxScrollExtent, 4588);
            expect(controller.offset, closeTo(2397, 0.5));
            for (final i in [40, 41, 42]) {
              final node = tester.getSemantics(row(i));
              expect(node.flagsCollection.isHidden, isFalse);
              expect(node.rect.height, 64);
            }
            expect(row(74), findsNothing);
          }
          firstPass = false;
          final current = tester.getSemantics(row(39));
          final next = tester.getSemantics(row(40));
          expect(next.parent, same(current.parent));
          final ordered = current.parent!.debugListChildrenInOrder(
            DebugSemanticsDumpOrder.traversalOrder,
          );
          expect(ordered[ordered.indexOf(current) + 1], same(next));
        }
      }
      for (var i = 42; i <= 74; i++) {
        expect(tester.getSemantics(row(i)).flagsCollection.isHidden, isFalse);
        focus(tester, i);
        await tester.pumpAndSettle();
      }
      // The remaining 15 points are part of the footer, not another reply.
      expect(controller.position.extentAfter, 15);
      expect(tester.getSemantics(row(74)).rect.height, 64);
    },
  );

  testWidgets(
    'compact reply long press opens only its menu, tap still replies',
    (tester) async {
      final events = <String>[];
      void reply() => events.add('reply');
      void menu() => events.add('menu');
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: Semantics(
              container: true,
              label: 'comment',
              onTap: reply,
              onLongPress: menu,
              child: ExcludeSemantics(
                child: CompactReplyPreview(
                  label: 'comment',
                  onTap: reply,
                  onLongPress: menu,
                ),
              ),
            ),
          ),
        ),
      );
      final preview = find.byType(CompactReplyPreview);
      await tester.longPress(preview);
      expect(events, ['menu']);
      await tester.tap(preview);
      expect(events, ['menu', 'reply']);
      final node = tester.getSemantics(find.bySemanticsLabel('comment'));
      tester.binding.platformDispatcher.onSemanticsActionEvent!(
        SemanticsActionEvent(
          type: SemanticsAction.longPress,
          viewId: tester.view.viewId,
          nodeId: node.id,
        ),
      );
      await tester.pump();
      expect(events, ['menu', 'reply', 'menu']);
    },
  );

  testWidgets('6134: retain the reply prefix when focus moves from 33 to 34', (
    tester,
  ) async {
    Finder row(int i) => find.byKey(ValueKey(i), skipOffstage: false);
    Future<void> mount(bool stable, int count) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            accessibleNavigation: true,
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 390,
                height: 347,
                child: Builder(
                  builder: (context) => CustomScrollView(
                    controller: controller,
                    cacheExtent: stable
                        ? voiceOverReplyCacheExtent(context)
                        : voiceOverCacheExtent(context),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Semantics(
                          key: const ValueKey('sort'),
                          container: true,
                          sortKey: const OrdinalSortKey(1),
                          label: 'sort by date',
                          onTap: () {},
                          child: const SizedBox(height: 40),
                        ),
                      ),
                      WindowedReplyList(
                        rows: count,
                        footer: const SizedBox(height: 159),
                        itemBuilder: (_, index) {
                          final i = index + 1;
                          return Builder(
                            builder: (context) => Semantics(
                              key: ValueKey(i),
                              container: true,
                              label: 'row $i',
                              identifier: 'a11y-list-reply|1|$i',
                              sortKey: OrdinalSortKey(i.toDouble()),
                              onDidGainAccessibilityFocus: () =>
                                  a11yEnsureVisible(
                                    context,
                                    readingReply: true,
                                  ),
                              child: const SizedBox(height: 64),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    List<int> window() {
      final parent = tester.getSemantics(row(33)).parent!;
      return parent
          .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
          .where((n) => n.identifier.startsWith('a11y-list-reply|'))
          .map((n) => (n.sortKey as OrdinalSortKey).order.toInt())
          .toList();
    }

    await mount(false, 76);
    controller.jumpTo(1885);
    await tester.pumpAndSettle();
    final old = window();
    focus(tester, 33);
    await tester.pumpAndSettle();
    expect(controller.offset, 2013);
    expect([old.first, old.last], [3, 61]);
    expect([window().first, window().last], [5, 63]);
    await mount(true, 76);
    final id = tester.getSemantics(row(33)).id;
    for (final offset in [1885.0, 2013.0, 2397.0]) {
      controller.jumpTo(offset);
      await tester.pumpAndSettle();
      expect(window(), List.generate(76, (i) => i + 1));
      expect(tester.getSemantics(row(33)).id, id);
    }
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    for (var i = 1; i <= 76; i++) {
      expect(tester.getSemantics(row(i)).flagsCollection.isHidden, isFalse);
      focus(tester, i);
      await tester.pumpAndSettle();
      if (i == 33) {
        expect(controller.offset, 2013);
      }
      expect(window().indexOf(i), i - 1);
    }
    await mount(true, 125);
    for (var i = 77; i <= 125; i++) {
      noteExploredNode(tester.getSemantics(row(i)).id);
      expect(tester.getSemantics(row(i)).flagsCollection.isHidden, isFalse);
      focus(tester, i);
      await tester.pumpAndSettle();
    }
    for (var i = 124; i >= 1; i--) {
      expect(tester.getSemantics(row(i)).flagsCollection.isHidden, isFalse);
      focus(tester, i);
      await tester.pumpAndSettle();
      if (i == 39 || i == 33) {
        final sort = tester.getSemantics(
          find.byKey(const ValueKey('sort'), skipOffstage: false),
        );
        expect(sort.flagsCollection.isHidden, isTrue);
        expect(
          tester.getSemantics(row(i - 1)).flagsCollection.isHidden,
          isFalse,
        );
      }
      if (i > 2) {
        expect(tester.getSemantics(row(i - 2)).rect.height, 64);
      }
    }
    expect(controller.offset, 0);
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey('sort')))
          .flagsCollection
          .isHidden,
      isFalse,
    );
    controller.jumpTo(2013);
    await tester.pumpAndSettle();
    await mount(true, 500);
    expect(row(500), findsNothing);
    expect(window().length, lessThan(220));
  });

  for (final explicit in [true, false]) {
    testWidgets(
      'backward card swipe exposes previous card early, explicit $explicit',
      (tester) async {
        await show(tester, explicit: explicit);
        controller.jumpTo(415);
        await tester.pumpAndSettle();
        focus(tester, 6);
        await tester.pumpAndSettle();
        expect(controller.offset, 415);
        focus(tester, 5);
        await tester.pumpAndSettle();
        expect(controller.offset, lessThanOrEqualTo(400));
        expect(
          tester.getSemantics(find.byKey(const ValueKey(4))).rect.height,
          100,
        );
      },
    );
  }

  for (final explicit in [true, false]) {
    for (final top in [true, false]) {
      testWidgets(
        'exploration holds edge, next swipe advances: top=$top explicit=$explicit',
        (tester) async {
          await show(tester, explicit: explicit, readingReply: explicit);
          controller.jumpTo(450);
          await tester.pumpAndSettle();
          final edge = top ? 5 : 7;
          noteExploredNode(tester.getSemantics(find.byKey(ValueKey(edge))).id);
          focus(tester, edge);
          await tester.pumpAndSettle();
          expect(controller.offset, 450);
          focus(tester, top ? 4 : 8);
          await tester.pumpAndSettle();
          expect(controller.offset, top ? lessThan(450) : greaterThan(450));
        },
      );
    }
  }
  for (final explicit in [true, false]) {
    testWidgets(
      'hit-tested swipes keep paging in both directions, explicit $explicit',
      (tester) async {
        await show(tester, explicit: explicit, readingReply: explicit);
        for (final i in [
          for (var j = 0; j < 36; j++) j,
          for (var j = 34; j >= 0; j--) j,
        ]) {
          final node = tester.getSemantics(find.byKey(ValueKey(i)));
          expect(node.flagsCollection.isHidden, isFalse, reason: 'row $i');
          noteExploredNode(node.id);
          focus(tester, i);
          await tester.pumpAndSettle();
        }
        expect(controller.offset, 0);
        await tester.pump(const Duration(milliseconds: 350));
      },
    );
  }
  testWidgets('a direct jump to the other edge stays put', (tester) async {
    await show(tester);
    controller.jumpTo(450);
    await tester.pumpAndSettle();
    for (final i in [4, 8, 4]) {
      noteExploredNode(tester.getSemantics(find.byKey(ValueKey(i))).id);
      focus(tester, i);
      await tester.pumpAndSettle();
      expect(controller.offset, 450);
    }
    await tester.pump(const Duration(milliseconds: 350));
  });

  testWidgets('unused direct hit expires before a later swipe', (tester) async {
    await show(tester);
    noteExploredNode(tester.getSemantics(find.byKey(const ValueKey(3))).id);
    await tester.pump(const Duration(milliseconds: 350));
    focus(tester, 3);
    await tester.pumpAndSettle();
    expect(controller.offset, 184);
  });

  testWidgets(
    'touch exploration can move from bottom to top without scrolling',
    (tester) async {
      await show(tester, readingReply: true);
      controller.jumpTo(450);
      await tester.pumpAndSettle();
      for (final i in [8, 7, 6, 5, 4, 5, 6, 7, 8]) {
        noteExploredNode(
          tester.getSemantics(find.byKey(ValueKey(i))).id,
          tracing: true,
        );
        focus(tester, i);
        await tester.pumpAndSettle();
        expect(controller.offset, 450);
      }
      await tester.pump(const Duration(milliseconds: 400));
      expect(controller.offset, 450);
    },
  );

  testWidgets('middle row focus does not request a rendering frame', (
    tester,
  ) async {
    await show(tester);
    focus(tester, 1);
    await tester.idle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(controller.offset, 0);
  });

  testWidgets('20 swipes need at most nine scroll updates', (tester) async {
    await show(tester);
    var jumps = 0;
    controller.addListener(() => jumps++);
    for (var i = 0; i < 20; i++) {
      expect(controller.offset + 400, greaterThan(i * 100));
      focus(tester, i);
      await tester.pumpAndSettle();
    }
    expect(jumps, inInclusiveRange(1, 9));
  });

  testWidgets('same-row grid swipes keep the viewport stable', (tester) async {
    await show(tester, grid: true);
    for (var i = 0; i < 40; i += 2) {
      expect(controller.offset + 400, greaterThan(i * 50));
      focus(tester, i);
      await tester.pumpAndSettle();
      final offset = controller.offset;
      focus(tester, i + 1);
      await tester.pumpAndSettle();
      expect(controller.offset, offset);
    }
  });
  testWidgets('a tall comment leaves the next row visible', (tester) async {
    await show(tester, tall: true);
    focus(tester, 3);
    await tester.pumpAndSettle();
    expect(controller.offset, inExclusiveRange(650, 1050));
    focus(tester, 4);
    await tester.pumpAndSettle();
    focus(tester, 3);
    await tester.pumpAndSettle();
    expect(controller.offset, lessThan(300));
  });
  testWidgets('rapid focus changes and lost focus cancel stale jumps', (
    tester,
  ) async {
    await show(tester);
    focus(tester, 3);
    focus(tester, 1);
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
    focus(tester, 3);
    focus(tester, 3, lose: true);
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  });
  testWidgets('latest swipe survives cancellation of a different row', (
    tester,
  ) async {
    await show(tester);
    tester.binding.scheduleFrame();
    focus(tester, 1);
    focus(tester, 3);
    focus(tester, 1, lose: true);
    await tester.pumpAndSettle();
    expect(controller.offset, 184);
  });

  testWidgets('reverse list advances at the upper edge', (tester) async {
    await show(tester, reverse: true);
    focus(tester, 3);
    await tester.pumpAndSettle();
    expect(controller.offset, 184);
  });
  testWidgets('manual paging allows the next swipe to resume', (tester) async {
    await show(tester);
    controller.jumpTo(340);
    await tester.pumpAndSettle();
    focus(tester, 6);
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(400));
    focus(tester, 7);
    await tester.pumpAndSettle();
    expect(controller.offset + 400, greaterThan(800));
  });
  testWidgets('older system keeps the visible edge fixed', (tester) async {
    setVoiceOverEdgeReading(false);
    await show(tester);
    focus(tester, 3);
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  });
}
