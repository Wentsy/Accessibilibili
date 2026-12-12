import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/common/a11y/a11y_focus_scroll.dart';
import '../lib/common/a11y/reply_reading_trace.dart';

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
      final report = ReplyReadingTrace.of(controller.position)
          .report(controller.position);
      expect(report, contains('補焦點'));
      expect(report, isNot(contains('private comment')));
      expect(report, isNot(contains('a11y-list-reply')));
      expect(report.split('\n').length, lessThanOrEqualTo(27));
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
