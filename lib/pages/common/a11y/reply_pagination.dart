import 'package:PiliPlus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:PiliPlus/common/a11y/reply_reading_layout.dart';
import 'dart:async' show scheduleMicrotask;
import 'package:PiliPlus/common/a11y/reply_batch_cache.dart';
import 'package:PiliPlus/common/a11y/a11y_focus_scroll.dart' show resumeReplyReading, voiceOverCacheExtent, useWindowedReplyList;
import 'package:PiliPlus/common/a11y/ios_accessibility_actions.dart';
import 'package:PiliPlus/common/a11y/voiceover_paged_scroll.dart';
import 'package:PiliPlus/pages/common/reply_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:get/get.dart';

/// Only explicit page requests emit pageScrolled, never background prefetch.
class ReplyPagedScroll extends StatelessWidget {
  const ReplyPagedScroll({super.key, required this.controller, required this.child,
    this.allowRefresh = false, this.scrollController});
  final ReplyController controller;
  final ScrollController? scrollController;
  final Widget child;
  // Non-iOS callers opt in to refresh; iOS exposes both viewport edges.
  final bool allowRefresh;

  @override
  Widget build(BuildContext context) => useIosReplyReading(context)
      ? VoiceOverPagedScroll(
          controller: scrollController ?? controller.scrollController,
          nativeFeedScroll: true,
          replyScrollMetrics: true,
          onScrollBackwardAtStart: () => controller.onA11yRefresh(label: '評論'),
          onScrollForwardAtEnd: controller.onA11yReplyLoadMore,
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
                return false;
              }
              if (notification is ScrollEndNotification) {
                final scroll = scrollController ?? controller.scrollController;
                // Flutter sends ScrollEnd before it marks the position idle.
                scheduleMicrotask(() {
                  if (context.mounted && !controller.isClosed && scroll.positions.length == 1) {
                    resumeReplyReading(scroll.position);
                  }
                });
              }
              // Read All need not send a focus event for every row. Start a
              // silent page fetch with more than the two cached screens left.
              if (notification is ScrollUpdateNotification &&
                  (notification.scrollDelta ?? 0) > 0 &&
                  notification.metrics.extentAfter < notification.metrics.viewportDimension * 5) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (context.mounted && !controller.isClosed &&
                      ModalRoute.of(context)?.isCurrent != false) {
                    controller.onLoadMore();
                  }
                });
              }
              return false;
            },
            child: child,
          ),
        )
      : Obx(() {
    final data = controller.loadingState.value.dataOrNull;
    return VoiceOverPagedScroll(
      controller: scrollController ?? controller.scrollController,
      replyScrollMetrics: true,
      replyHasMore: data != null && !controller.isEnd,
      onScrollBackwardAtStart: allowRefresh
          ? () { controller.onA11yRefresh(label: '評論'); }
          : null,
      onScrollForwardAtEnd: () async {
        final before = controller.loadingState.value.dataOrNull?.length ?? 0;
        await controller.retryLoadMore();
        if (!context.mounted || controller.isClosed ||
            ModalRoute.of(context)?.isCurrent == false ||
            !MediaQuery.accessibleNavigationOf(context)) return;
        if ((controller.loadingState.value.dataOrNull?.length ?? 0) > before) {
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!context.mounted || controller.isClosed ||
                ModalRoute.of(context)?.isCurrent == false) return;
            final scroll = scrollController ?? controller.scrollController;
            if (!scroll.hasClients) return;
            final position = scroll.position;
            final target = (position.pixels + position.viewportDimension * 0.85)
                .clamp(position.minScrollExtent, position.maxScrollExtent);
            if (useIosReplyReading(context)) {
              position.jumpTo(target.toDouble());
            } else {
              await scroll.animateTo(
                target.toDouble(),
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
              );
            }
            await WidgetsBinding.instance.endOfFrame;
            if (context.mounted && !controller.isClosed &&
                ModalRoute.of(context)?.isCurrent != false &&
                MediaQuery.accessibleNavigationOf(context)) {
              notifyIosVoiceOverPageScrolled();
            }
          });
          WidgetsBinding.instance.ensureVisualUpdate();
        }
      },
      child: child,
    );
  });
}

/// Status only: no retry button or tap action is added to comment traversal.
class ReplyPaginationStatus extends StatelessWidget {
  const ReplyPaginationStatus({super.key, required this.controller});
  final ReplyController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final failed = controller.loadMoreFailed.value;
    controller.loadingState.value; // Observe append/end changes as well.
    if (controller.isEnd) {
      return Semantics(
        sortKey: OrdinalSortKey(double.maxFinite),
        child: Text('没有更多了'),
      );
    }
    // A transient loading row must not become Read All's current position:
    // newly appended replies would then be inserted before that position.
    if (useIosReplyReading(context) && !failed) {
      return const ExcludeSemantics(child: Text('正在載入更多評論'));
    }
    return Semantics(
      sortKey: OrdinalSortKey(double.maxFinite),
      onDidGainAccessibilityFocus: () {
        if (failed) controller.retryLoadMore();
      },
      child: Text(failed ? '評論暫時載入失敗' : '正在載入更多評論'),
    );
  });
}

/// Shared viewport for article/music/match/general comment entry points.
class ReplyScrollView extends StatelessWidget {
  const ReplyScrollView({super.key, required this.replyController,
    required this.slivers, this.physics});
  final ReplyController replyController;
  final List<Widget> slivers;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    final accessible = MediaQuery.accessibleNavigationOf(context);
    return ReplyPagedScroll(
      controller: replyController,
      allowRefresh: true,
      child: CustomScrollView(
        controller: accessible ? replyController.scrollController : null,
        cacheExtent: accessible ? voiceOverCacheExtent(context) : null,
        physics: physics,
        slivers: slivers,
      ),
    );
  }
}

bool useIosReplyReading(BuildContext context) =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS &&
    MediaQuery.accessibleNavigationOf(context);

/// A floating sort bar can re-enter VoiceOver traversal halfway back
/// through a thread. Keep it in document order like the nested reply header.
class ReplySortHeader extends StatelessWidget {
  const ReplySortHeader({
    super.key,
    required this.backgroundColor,
    required this.child,
    this.pinned = false,
  });

  final Color backgroundColor;
  final Widget child;
  final bool pinned;

  @override
  Widget build(BuildContext context) {
    if (useIosReplyReading(context)) return SliverToBoxAdapter(child: child);
    if (pinned) {
      return SliverPinnedHeader(backgroundColor: backgroundColor, child: child);
    }
    return SliverFloatingHeaderWidget(backgroundColor: backgroundColor, child: child);
  }
}

/// Keep nearby rows mounted while VoiceOver traverses the list. Network
/// pagination is driven by focus/scroll progress, never by building the footer.
class ReplyReadingSliver extends StatefulWidget {
  const ReplyReadingSliver({
    super.key,
    required this.controller,
    required this.itemBuilder,
    required this.itemCount,
    this.findChildIndexCallback,
  });

  final ReplyController controller;
  final IndexedWidgetBuilder itemBuilder;
  final int itemCount;
  final int? Function(Key)? findChildIndexCallback;

  @override
  State<ReplyReadingSliver> createState() => _ReplyReadingSliverState();
}

class _ReplyReadingSliverState extends State<ReplyReadingSliver> {
  // The final item is the pagination footer. Reuse earlier slivers on append
  // without introducing a VoiceOver container at every page break.
  final _batchStarts = <int>[0];
  final _cache = ReplyBatchCache();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cache.clear();
  }

  @override
  void didUpdateWidget(ReplyReadingSliver oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldRows = oldWidget.itemCount - 1;
    if (widget.controller != oldWidget.controller || widget.itemCount < oldWidget.itemCount) {
      _cache.clear();
      _batchStarts
        ..clear()
        ..add(0);
    } else if (widget.itemCount > oldWidget.itemCount && oldRows > _batchStarts.last) {
      _batchStarts.add(oldRows);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!useIosReplyReading(context)) {
      return SliverList.builder(
        itemBuilder: widget.itemBuilder,
        itemCount: widget.itemCount,
        findChildIndexCallback: widget.findChildIndexCallback,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.controller.isClosed) return;
      widget.controller.bufferRepliesForReading(0, () => context.mounted &&
          ModalRoute.of(context)?.isCurrent != false && useIosReplyReading(context));
    });
    final footer = widget.itemCount - 1;
    if (useWindowedReplyList) {
      return WindowedReplyList(
        rows: footer,
        itemBuilder: widget.itemBuilder,
        findChildIndexCallback: widget.findChildIndexCallback,
        footer: widget.itemBuilder(context, footer),
      );
    }
    return ReplyReadingSequence(
      slivers: [
        ..._cache.build(
          replies: widget.controller.loadingState.value.dataOrNull,
          rows: footer,
          starts: _batchStarts,
          buildBatch: (start, end) => SliverToBoxAdapter(
            key: ValueKey(start),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = start; index < end; index++)
                  widget.itemBuilder(context, index),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          key: const ValueKey('reading-footer'),
          child: widget.itemBuilder(context, footer),
        ),
      ],
    );
  }
}

