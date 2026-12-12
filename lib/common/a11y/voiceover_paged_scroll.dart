import 'package:PiliPlus/common/a11y/a11y_focus_scroll.dart' show resumeReplyReading;
import 'package:PiliPlus/common/a11y/reduced_motion.dart';
import 'package:PiliPlus/common/a11y/ios_accessibility_actions.dart';
import 'package:flutter/material.dart';
import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:flutter/rendering.dart';

/// Bridges VoiceOver's standard scroll semantic actions to the real Flutter
/// scroll position so three-finger page gestures move the visible viewport.
class VoiceOverPagedScroll extends StatelessWidget {
  const VoiceOverPagedScroll({
    super.key,
    this.controller,
    this.positionForGesture,
    required this.child,
    this.pageFraction = 0.85,
    this.onScrollBackwardAtStart,
    this.onScrollForwardAtEnd,
    this.nativeFeedScroll = false,
    this.replyHasMore,
    this.replyScrollMetrics = false,
  });

  final ScrollController? controller;
  final ScrollPosition? Function()? positionForGesture;
  final Widget child;
  final double pageFraction;
  final VoidCallback? onScrollBackwardAtStart;
  final VoidCallback? onScrollForwardAtEnd;

  /// Opt in only for feeds whose native iOS scroll view must forward vertical
  /// gestures to this node even at an edge. Leave proven reply/live paths alone.
  final bool nativeFeedScroll;
  /// null leaves non-comment scroll paths unchanged.
  final bool? replyHasMore;
  final bool replyScrollMetrics;

  void _page(BuildContext context, {required bool forward}) {
    void edge() {
      final scope = VoiceOverRefreshScope.of(context);
      final scroll = controller;
      final list = scroll is RefreshableScrollController ? scroll : null;
      voiceOverPageEdge(forward, forward
          ? onScrollForwardAtEnd ?? scope?.loadMore ?? list?.loadMore
          : onScrollBackwardAtStart ?? scope?.refresh ?? list?.refresh);
    }
    final ScrollPosition position;
    if (positionForGesture case final resolve?) {
      final inner = resolve();
      if (inner == null || !inner.hasContentDimensions) {
        edge();
        return;
      }
      position = inner;
    } else {
      final scrollController = controller ?? PrimaryScrollController.maybeOf(context);
      if (scrollController == null || !scrollController.hasClients) {
        edge();
        return;
      }
      position = scrollController.position;
    }
    final delta = position.viewportDimension * pageFraction;
    final target = (position.pixels + (forward ? delta : -delta)).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );

    if (forward ? position.extentAfter <= 0 : position.extentBefore <= 0) {
      edge();
      return;
    }

    moveAccessibilityPage(context, position, target.toDouble())
        .whenComplete(notifyIosVoiceOverPageScrolled);
  }

  @override
  Widget build(BuildContext context) {
    if (!MediaQuery.accessibleNavigationOf(context) ||
        (!nativeFeedScroll && !replyScrollMetrics && onScrollBackwardAtStart == null && onScrollForwardAtEnd == null)) {
      return child;
    }

    if (replyScrollMetrics) {
      return Builder(
        builder: (metricsContext) => NotificationListener<ScrollMetricsNotification>(
          // Appends can change the inner viewport's extent without laying out
          // this outer proxy or changing its controller's pixel position.
          onNotification: (notification) {
            if (notification.depth == 0) {
              metricsContext.findRenderObject()?.markNeedsSemanticsUpdate();
              final scroll = controller!;
              if (nativeFeedScroll && scroll.positions.length == 1) {
                resumeReplyReading(scroll.position);
              }
            }
            return false;
          },
          child: _ReplyScrollSemantics(
            controller: controller!,
            identifier: replyHasMore != null
                ? 'a11y-reply-scroll|${replyHasMore! ? 'more' : 'end'}'
                : nativeFeedScroll
                    ? 'a11y-feed-scroll|replies'
                    : 'a11y-feed-scroll|viewport',
            forward: () => _page(context, forward: true),
            backward: () => _page(context, forward: false),
            child: child,
          ),
        ),
      );
    }

    return Semantics(
      identifier: replyHasMore != null
          ? 'a11y-reply-scroll|${replyHasMore! ? 'more' : 'end'}'
          : nativeFeedScroll ? 'a11y-feed-scroll|viewport' : null,
      container: true,
      explicitChildNodes: true,
      // Preserve the app's established gesture mapping for feeds as well:
      // three-finger down pages backward / refreshes at the start, while
      // three-finger up pages forward / loads more at the end. The native
      // feed bridge is routing-only; opting in must not invert the actions.
      onScrollUp: () => _page(context, forward: true),
      onScrollDown: () => _page(context, forward: false),
      child: child,
    );
  }
}

class _ReplyScrollSemantics extends SingleChildRenderObjectWidget {
  const _ReplyScrollSemantics({
    required this.controller,
    required this.identifier,
    required this.forward,
    required this.backward,
    required super.child,
  });

  final ScrollController controller;
  final String identifier;
  final VoidCallback forward;
  final VoidCallback backward;

  @override
  _RenderReplyScrollSemantics createRenderObject(BuildContext context) =>
      _RenderReplyScrollSemantics(controller, identifier, forward, backward);

  @override
  void updateRenderObject(BuildContext context, _RenderReplyScrollSemantics renderObject) {
    renderObject.update(controller, identifier, forward, backward);
  }
}

class _RenderReplyScrollSemantics extends RenderProxyBox {
  _RenderReplyScrollSemantics(this.controller, this.identifier, this.forward, this.backward);

  ScrollController controller;
  String identifier;
  VoidCallback forward;
  VoidCallback backward;

  void update(ScrollController next, String id, VoidCallback up, VoidCallback down) {
    if (controller != next) {
      if (attached) controller.removeListener(markNeedsSemanticsUpdate);
      controller = next;
      if (attached) controller.addListener(markNeedsSemanticsUpdate);
    }
    identifier = id;
    forward = up;
    backward = down;
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    controller.addListener(markNeedsSemanticsUpdate);
  }

  @override
  void detach() {
    controller.removeListener(markNeedsSemanticsUpdate);
    super.detach();
  }

  @override
  void performLayout() {
    super.performLayout();
    // Appended rows and viewport resizing change extents without scrolling.
    markNeedsSemanticsUpdate();
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..explicitChildNodes = true
      ..identifier = identifier
      ..onScrollUp = forward
      ..onScrollDown = backward;
    if (controller.hasClients && controller.position.hasContentDimensions) {
      final position = controller.position;
      // The iOS bridge constructs contentSize from scrollExtentMax. Missing
      // metrics otherwise produce a zero-range native scroll container.
      config
        ..scrollPosition = position.pixels
        ..scrollExtentMin = position.minScrollExtent
        ..scrollExtentMax = position.maxScrollExtent;
    }
  }
}
