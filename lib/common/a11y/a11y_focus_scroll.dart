import 'dart:async';

import 'reply_reading_trace.dart';

import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/material.dart';

bool _edgeReading = false;
bool get useWindowedReplyList => _edgeReading;
int _focusGeneration = 0;
final _lastCenter = Expando<double>();

// Flutter lays out this much content on EACH side. On iOS 27 the edge
// reader advances before the last visible row, so we can keep two screens
// ready for paging without retaining eight screens of offscreen rows.
double voiceOverCacheExtent(BuildContext context) =>
    MediaQuery.sizeOf(context).height * (_edgeReading ? 2.0 : 8.0);

// Compact reply rows are at least 64 points high. Keep the first hundred
// within reach while reading forward, without mounting unbounded threads.
// Other feeds and older systems retain their existing cache policy.
double voiceOverReplyCacheExtent(BuildContext context) =>
    _edgeReading ? 100 * 64.0 : voiceOverCacheExtent(context);

void setVoiceOverEdgeReading(bool enabled) {
  if (_edgeReading == enabled) return;
  _queuedCheck = null;
  _queuedContext = null;
  _focusedNode = null;
  _edgeReading = enabled;
  _focusGeneration++;
  if (enabled) {
    SemanticsBinding.instance.addSemanticsActionListener(_onFocus);
  } else {
    SemanticsBinding.instance.removeSemanticsActionListener(_onFocus);
  }
}

// The tag stays inside Flutter. It does not change the native identifier,
// introduce another accessibility element or claim a scroll action.
class _ReadingViewport extends SemanticsTag {
  _ReadingViewport(this.context) : super('VoiceOver reading viewport');
  final BuildContext context;
}

SemanticsTag? voiceOverViewportTag(BuildContext context) =>
    _edgeReading ? _ReadingViewport(context) : null;

// UIKit confirmed the reply is still focused. Only replay a missing Dart
// callback, never request a UIKit focus change or a page announcement.
bool _nativeReplyRecovery = false;

void checkNativeReplyFocus(int id) {
  if (!_edgeReading || _focusedNode == id) return;
  final binding = WidgetsBinding.instance;
  final view = binding.platformDispatcher.implicitView;
  if (view == null) return;
  for (final renderView in binding.renderViews) {
    if (renderView.flutterView.viewId != view.viewId) continue;
    final owner = renderView.owner?.semanticsOwner;
    final node = owner?.getSemanticsNode(id);
    if (owner == null || node == null || !node.attached ||
        !node.identifier.startsWith('a11y-list-reply|') ||
        !node.getSemanticsData().hasAction(SemanticsAction.didGainAccessibilityFocus)) return;
    _focusedNode = id;
    _nativeReplyRecovery = true;
    try {
      owner.performAction(id, SemanticsAction.didGainAccessibilityFocus);
    } finally {
      _nativeReplyRecovery = false;
    }
    return;
  }
}

// A row with a custom handler may already call a11yEnsureVisible. Its
// synchronous request supersedes the fallback before the frame runs.
void voiceOverNativeFocus(int id) {
  if (!_edgeReading) return;
  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  if (view == null) return;
  for (final renderView in WidgetsBinding.instance.renderViews) {
    if (renderView.flutterView.viewId != view.viewId) continue;
    final node = renderView.owner?.semanticsOwner?.getSemanticsNode(id);
    if (node == null ||
        node.getSemanticsData().hasAction(
          SemanticsAction.didGainAccessibilityFocus,
        ))
      return;
    _onFocus(
      SemanticsActionEvent(
        type: SemanticsAction.didGainAccessibilityFocus,
        viewId: view.viewId,
        nodeId: id,
      ),
    );
    return;
  }
}

// Both the global listener and the row can report the same swipe. Only
// the latest check can pass the generation guard during edge reading.
VoidCallback? _queuedCheck;
BuildContext? _queuedContext;
bool _checkScheduled = false;

void _runFocusCheck() {
  final check = _queuedCheck;
  _queuedCheck = null;
  _queuedContext = null;
  _checkScheduled = false;
  check?.call();
}

void _afterFocus(VoidCallback check, {BuildContext? owner}) {
  final binding = WidgetsBinding.instance;
  if (!_edgeReading) {
    binding.addPostFrameCallback((_) => check());
    binding.ensureVisualUpdate();
    return;
  }
  _queuedCheck = check;
  _queuedContext = owner;
  if (_checkScheduled) return;
  _checkScheduled = true;
  if (binding.schedulerPhase == SchedulerPhase.idle &&
      !binding.hasScheduledFrame) {
    scheduleMicrotask(() {
      if (binding.hasScheduledFrame) {
        binding.addPostFrameCallback((_) => _runFocusCheck());
      } else {
        _runFocusCheck();
      }
    });
    return;
  }
  binding.addPostFrameCallback((_) => _runFocusCheck());
  binding.ensureVisualUpdate();
}

void _onFocus(SemanticsActionEvent event) {
  if (event.type == SemanticsAction.didLoseAccessibilityFocus) {
    if (event.nodeId == _focusedNode) {
      _focusedNode = null;
      _focusGeneration++;
    }
    return;
  }
  if (event.type != SemanticsAction.didGainAccessibilityFocus) return;
  _focusedNode = event.nodeId;
  final generation = ++_focusGeneration;
  final binding = WidgetsBinding.instance;
  _afterFocus(() {
    if (generation != _focusGeneration ||
        DateTime.now().millisecondsSinceEpoch <
            _a11yFocusScrollSuppressedUntilMs)
      return;
    for (final view in binding.renderViews) {
      if (view.flutterView.viewId != event.viewId) continue;
      final node = view.owner?.semanticsOwner?.getSemanticsNode(event.nodeId);
      if (node == null || !node.attached) return;
      var rect = node.rect;
      for (
        SemanticsNode? current = node;
        current != null;
        current = current.parent
      ) {
        final transform = current.transform;
        if (transform != null)
          rect = MatrixUtils.transformRect(transform, rect);
        final tag = current.tags?.whereType<_ReadingViewport>().firstOrNull;
        if (tag == null) continue;
        final context = tag.context;
        if (!context.mounted ||
            ModalRoute.of(context)?.isCurrent == false ||
            !MediaQuery.accessibleNavigationOf(context))
          return;
        final state = context.findAncestorStateOfType<ScrollableState>();
        if (state != null) _revealNeighbor(state.position, rect);
        return;
      }
    }
  });
}

int? _focusedNode;

// Inspect only on explicit copy, never during normal swipe navigation.
String replyNeighborStatus({ValueChanged<String>? onNext}) {
  final id = _focusedNode;
  if (id == null) return '無目前焦點';
  for (final view in WidgetsBinding.instance.renderViews) {
    if (view.flutterView != WidgetsBinding.instance.platformDispatcher.implicitView) continue;
    final row = view.owner?.semanticsOwner?.getSemanticsNode(id);
    if (row == null || !row.identifier.startsWith('a11y-list-reply|')) continue;
    final key = row.sortKey;
    if (key is! OrdinalSortKey) return '無排序資料';
    final group = row.parent;
    if (group == null) break;
    var first = key.order;
    var last = key.order;
    final visibleHeights = <int, int>{};
    SemanticsNode? next;
    void inspect(SemanticsNode node) {
      final order = node.sortKey;
      if (order is OrdinalSortKey &&
          node.identifier.startsWith('a11y-list-reply|')) {
        if (node.parent == group) {
          if (order.order < first) first = order.order;
          if (order.order > last) last = order.order;
        }
        final delta = order.order - key.order;
        if (delta == 1) next = node;
        if (delta >= 1 && delta <= 3 && delta == delta.round() &&
            !node.flagsCollection.isHidden && !node.isInvisible) {
          visibleHeights[delta.toInt()] = node.rect.height.round();
        }
        return;
      }
      node.visitChildren((child) {
        inspect(child);
        return true;
      });
    }
    inspect(group);
    if (next == null && group.parent != null) inspect(group.parent!);
    final match = next;
    final range = '同群組序位 ${first.round()} 至 ${last.round()}';
    if (match == null) return '鄰近群組未找到下一則\n$range';
    onNext?.call(match.identifier);
    return '下一則 ${match.flagsCollection.isHidden || match.isInvisible ? "隱藏" : "可見"} '
        '${match.parent == group ? "同群組" : "跨群組"} 高度 ${match.rect.height.round()}\n'
        '後三則可見高度 ${visibleHeights[1] ?? 0}/${visibleHeights[2] ?? 0}/${visibleHeights[3] ?? 0}\n$range';
  }
  return '未找到評論焦點';
}

// Keep the adjacent row exposed before VoiceOver runs out of visible nodes.
// Compare content coordinates so our own jump does not reverse the direction.
void _revealNeighbor(
  ScrollPosition position,
  Rect rect, {
  bool forwardOnly = false,
  bool readingReply = false,
}) {
  if (!position.hasContentDimensions ||
      !position.hasPixels ||
      !position.hasViewportDimension ||
      position.axis != Axis.vertical ||
      position.isScrollingNotifier.value ||
      position.outOfRange ||
      !rect.isFinite ||
      rect.isEmpty)
    return;
  final height = position.viewportDimension;
  if (height <= 0) return;
  final sign = position.axisDirection == AxisDirection.up ? -1.0 : 1.0;
  final center = rect.center.dy + sign * position.pixels;
  final previous = _lastCenter[position];
  _lastCenter[position] = center;
  final movement = previous == null
      ? rect.center.dy - height / 2
      : center - previous;
  if (previous != null &&
      movement.abs() < 0.5 &&
      rect.bottom > 0 &&
      rect.top < height)
    return;
  final down = rect.top >= height || (rect.bottom > 0 && movement >= 0);
  final gap = down ? height - rect.bottom : rect.top;
  // When five compact rows fit, leave two complete successors even on
  // frames without a jump. Advance by two rows at a time and keep at least
  // one row above the focus. Preserve reverse swipes and other feeds.
  final compactForward = readingReply && down && rect.height * 5 <= height;
  final double preview;
  if (compactForward) {
    if (gap >= rect.height * 2) return;
    preview = (rect.height * 3.25).clamp(0.0, height - rect.height * 2);
  } else {
    final tallReply = readingReply && rect.height >= height * 0.55;
    preview = tallReply ? (height * 0.15).clamp(0.0, 48.0) : height * 0.46;
    if (gap >= preview || gap > height * 0.18) return;
  }
  final delta = (preview - gap) * (down ? sign : -sign);
  if (forwardOnly && delta < 0) return;
  final target = (position.pixels + delta)
      .clamp(position.minScrollExtent, position.maxScrollExtent)
      .toDouble();
  if ((target - position.pixels).abs() >= 0.5) position.jumpTo(target);
}

// Read All can reach the last loaded row before the next page has layout,
// or hand us a row during native scrolling. Keep only that unresolved focus.
// A later scroll-end or extent change must never replay an earlier row.
final _replyWait = Expando<({WeakReference<BuildContext> row, int generation})>();

void resumeReplyReading(ScrollPosition position) {
  final pending = _replyWait[position];
  if (pending == null || position.isScrollingNotifier.value) return;
  _replyWait[position] = null;
  final row = pending.row.target;
  if (!_edgeReading || row == null || !row.mounted ||
      pending.generation != _focusGeneration ||
      ModalRoute.of(row)?.isCurrent == false ||
      Scrollable.maybeOf(row)?.position != position) return;
  a11yEnsureVisible(row, readingReply: true, forwardRecovery: true,
      recoverAfterSuppression: true, nearestScrollableOnly: true,
      scrollOnlyWhenOutside: true);
}

int _a11yFocusScrollSuppressedUntilMs = 0;
final _pendingReplyFocus = <BuildContext, Object>{};
final _deferredReplyFocus = <BuildContext, Timer>{};

void cancelDeferredReplyFocus(BuildContext context) {
  if (identical(_queuedContext, context)) {
    _queuedCheck = null;
    _queuedContext = null;
  }
  _deferredReplyFocus.remove(context)?.cancel();
  _pendingReplyFocus.remove(context);
}

/// Temporarily suppresses focus-driven scrolling while a paged list rebuilds.
///
/// iOS VoiceOver may briefly restore accessibility focus to the first semantic
/// node while Flutter rebuilds a list after appending another page. If the
/// first node immediately calls ensureVisible, the viewport is pulled back to
/// the top. A short suppression window lets the semantics tree settle first.
void suppressA11yFocusScroll([
  Duration duration = const Duration(milliseconds: 500),
]) {
  _a11yFocusScrollSuppressedUntilMs =
      DateTime.now().millisecondsSinceEpoch + duration.inMilliseconds;
}

/// Keeps VoiceOver's accessibility focus and Flutter's real viewport aligned.
///
/// Flutter can move accessibility focus to an offscreen semantic node without
/// automatically scrolling that node into the visible viewport. When that
/// happens, swipe navigation and touch exploration describe different content.
/// Call this from Semantics.onDidGainAccessibilityFocus for list items.
void a11yEnsureVisible(
  BuildContext context, {
  bool immediate = true,
  bool readingReply = false,
  bool recoverAfterSuppression = false,
  bool forwardRecovery = false,
  bool nearestScrollableOnly = false,
  bool scrollOnlyWhenOutside = false,
}) {
  if (!MediaQuery.accessibleNavigationOf(context)) return;
  final generation = ++_focusGeneration;
  final suppressed = DateTime.now().millisecondsSinceEpoch <
      _a11yFocusScrollSuppressedUntilMs;
  // During an append, protect against restoration to an old row above us,
  // but keep following the current reply toward the next page.
  final followReply = readingReply && _edgeReading;
  final recovered = _nativeReplyRecovery;
  if (suppressed && !followReply) {
    if (recoverAfterSuppression) {
      cancelDeferredReplyFocus(context);
      final delay =
          _a11yFocusScrollSuppressedUntilMs -
          DateTime.now().millisecondsSinceEpoch;
      _deferredReplyFocus[context] = Timer(
        Duration(milliseconds: delay > 0 ? delay : 1),
        () {
          _deferredReplyFocus.remove(context);
          if (context.mounted &&
              (!_edgeReading || generation == _focusGeneration)) {
            a11yEnsureVisible(
              context,
              immediate: immediate,
              readingReply: readingReply,
              recoverAfterSuppression: true,
              forwardRecovery: true,
              nearestScrollableOnly: nearestScrollableOnly,
              scrollOnlyWhenOutside: scrollOnlyWhenOutside,
            );
          }
        },
      );
    }
    return;
  }

  // Do not react to accessibility-focus restoration while a route is being
  // pushed or popped. During a transition VoiceOver may temporarily focus an
  // old semantic node, which must not be allowed to pull the previous page
  // back to the top.
  final route = ModalRoute.of(context);
  if (route != null) {
    final animation = route.animation;
    final secondaryAnimation = route.secondaryAnimation;
    if ((animation != null && animation.status != AnimationStatus.completed) ||
        (secondaryAnimation != null &&
            secondaryAnimation.status != AnimationStatus.dismissed)) {
      return;
    }
  }

  final request = _edgeReading ? null : Object();
  if (request != null) _pendingReplyFocus[context] = request;
  _afterFocus(() {
    // Focus may have moved while this frame was waiting to run. An old
    // request must not scroll the newly focused comment out of view.
    if (request != null) {
      if (_pendingReplyFocus[context] != request) return;
      _pendingReplyFocus.remove(context);
    }
    if (!context.mounted || (_edgeReading && generation != _focusGeneration))
      return;

    final renderObject = context.findRenderObject();
    final scrollable = Scrollable.maybeOf(context);
    if (renderObject == null ||
        !renderObject.attached ||
        scrollable == null ||
        !scrollable.position.hasPixels) {
      return;
    }

    // Only scroll when the focused semantic node is actually outside the
    // visible viewport. Previously every focus event used alignment 0.5,
    // which could move an already-visible item and could reset a page when
    // VoiceOver restored focus after navigating back.
    final viewportRenderObject = scrollable.context.findRenderObject();
    if (viewportRenderObject == null || !viewportRenderObject.attached) {
      return;
    }

    final itemRect = MatrixUtils.transformRect(
      renderObject.getTransformTo(viewportRenderObject),
      renderObject.paintBounds,
    );
    final viewportRect = viewportRenderObject.paintBounds;
    // A restored old/top node must never be replayed as a backwards jump.
    final forwardOnly = forwardRecovery || (followReply && suppressed);
    if (forwardOnly && itemRect.top < viewportRect.top &&
        (!followReply || itemRect.bottom <= viewportRect.bottom)) return;

    final position = scrollable.position;
    if (_edgeReading && position.axis == Axis.vertical) {
      final rect = itemRect.translate(0, -viewportRect.top);
      final before = position.pixels;
      if (followReply && position.isScrollingNotifier.value) {
        ReplyReadingTrace.of(position).record('捲動中等待');
        _replyWait[position] = (row: WeakReference(context), generation: generation);
        return;
      }
      _revealNeighbor(position, rect,
          forwardOnly: forwardOnly, readingReply: followReply);
      if (followReply && position.hasContentDimensions && rect.isFinite &&
          position.maxScrollExtent.isFinite) {
        ReplyReadingTrace.of(position).record(
          '${recovered ? "補焦點" : forwardRecovery ? "接續" : "焦點"} '
          '上下緣 ${rect.top.round()}/${rect.bottom.round()} 捲動 ${before.round()}→${position.pixels.round()}/${position.maxScrollExtent.round()}',
        );
      }
      if (followReply && position.hasContentDimensions &&
          position.extentAfter < 0.5 &&
          rect.bottom >= position.viewportDimension * 0.82) {
        // A clamped jump did not necessarily expose a following comment.
        // Re-evaluate this row once there is real content below it.
        _lastCenter[position] = null;
        _replyWait[position] = (row: WeakReference(context), generation: generation);
      }
      return;
    }

    Future<void> ensureVisible({
      required double alignment,
      required Duration duration,
    }) {
      // Nested pages such as an UP's contribution grid have both an inner
      // content viewport and an outer profile/header viewport. Flutter's
      // Scrollable.ensureVisible walks every scrollable ancestor, which can
      // move both viewports during a VoiceOver backward swipe and invalidate
      // the semantic focus handoff. Opted-in callers constrain the adjustment
      // to the nearest viewport that actually owns the focused item.
      if (nearestScrollableOnly) {
        return scrollable.position.ensureVisible(
          renderObject,
          alignment: alignment,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
      }
      return Scrollable.ensureVisible(
        context,
        alignment: alignment,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    }

    // If VoiceOver somehow lands on a semantic node that is already outside
    // the real viewport, bring it back to the middle immediately.
    if (!viewportRect.overlaps(itemRect)) {
      ensureVisible(
        alignment: 0.5,
        duration: immediate ? Duration.zero : const Duration(milliseconds: 220),
      );
      return;
    }

    // Feed cards already inside the viewport keep their geometry while
    // VoiceOver hands focus to the adjacent card. Moving visible edge cards
    // can make UIKit restore the previous node and trap left/right swipes.
    if (scrollOnlyWhenOutside) return;

    // VoiceOver swipe navigation can reach the last semantic node currently
    // built by a lazy Sliver/List/Grid before Flutter has created the next
    // offscreen nodes. Pre-scroll when focus enters the top/bottom edge zone
    // so layout builds the next batch before VoiceOver reaches that boundary.
    final viewportHeight = viewportRect.height;
    if (viewportHeight <= 0) return;

    final edgeZone = viewportHeight * 0.20;
    final nearTop = itemRect.top <= viewportRect.top + edgeZone;
    final nearBottom = itemRect.bottom >= viewportRect.bottom - edgeZone;

    if (!nearTop && !nearBottom) return;

    // Pull the focused item slightly inward instead of centering it. This
    // keeps reading direction natural and causes Flutter to lay out semantic
    // nodes just beyond the visible edge.
    ensureVisible(
      alignment: nearBottom ? 0.68 : 0.32,
      duration: immediate ? Duration.zero : const Duration(milliseconds: 180),
    );
  }, owner: context);
}
