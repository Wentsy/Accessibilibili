import 'dart:io' show Platform;

import 'package:PiliPlus/common/a11y/a11y_focus_scroll.dart';
import 'package:PiliPlus/common/a11y/ios_accessibility_actions.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';

const Set<PointerDeviceKind> desktopDragDevices = {
  .touch,
  .mouse,
  .trackpad,
  .stylus,
  .invertedStylus,
  .unknown,
};

class CustomScrollBehavior extends MaterialScrollBehavior {
  const CustomScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    Widget result = child;

    if (Platform.isAndroid) {
      result = StretchingOverscrollIndicator(
        axisDirection: details.direction,
        clipBehavior: details.decorationClipBehavior ?? .hardEdge,
        child: result,
      );
    }

    // Apply the VoiceOver paging bridge app-wide to every vertical Scrollable.
    // This covers CustomScrollView, ListView, GridView and future list pages
    // without requiring each screen to opt in separately.
    return _wrapVoiceOverPaging(result, details);
  }

  @override
  Set<PointerDeviceKind> get dragDevices => desktopDragDevices;
}

class RefreshableScrollController extends ScrollController {
  RefreshableScrollController(this.refresh, {this.loadMore});
  final VoidCallback? loadMore;
  final VoidCallback refresh;
}

/// A refreshable viewport can be empty (no Scrollable semantics yet).
/// Keep its edge action available and let a mounted list page normally.
class VoiceOverRefreshScope extends InheritedWidget {
  const VoiceOverRefreshScope({super.key, this.refresh, this.loadMore, required super.child});
  final VoidCallback? refresh;
  final VoidCallback? loadMore;

  static VoiceOverRefreshScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VoiceOverRefreshScope>();

  @override
  bool updateShouldNotify(VoiceOverRefreshScope oldWidget) => refresh != oldWidget.refresh || loadMore != oldWidget.loadMore;
}

class _VoiceOverGlobalScrollBridge extends StatelessWidget {
  const _VoiceOverGlobalScrollBridge({
    required this.direction,
    required this.controller,
    required this.child,
  });

  final AxisDirection direction;
  final ScrollController? controller;
  final Widget child;

  AxisDirection get _oppositeDirection => switch (direction) {
    AxisDirection.up => AxisDirection.down,
    AxisDirection.down => AxisDirection.up,
    AxisDirection.left => AxisDirection.right,
    AxisDirection.right => AxisDirection.left,
  };

  void _page(BuildContext context, {required bool forward}) {
    if (!MediaQuery.accessibleNavigationOf(context)) return;

    final scrollController = controller;
    final position = scrollController != null && scrollController.positions.length == 1
        ? scrollController.position
        : Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (position != null && position.hasContentDimensions) {
      final amount = position.viewportDimension * 0.85;
      final sign = switch (direction) {
        AxisDirection.down => 1.0,
        AxisDirection.right => 1.0,
        AxisDirection.up => -1.0,
        AxisDirection.left => -1.0,
      };
      final delta = amount * sign * (forward ? 1.0 : -1.0);
      final target = (position.pixels + delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      final atTop = direction == AxisDirection.up
          ? position.extentAfter <= 0
          : position.extentBefore <= 0;
      final atBottom = direction == AxisDirection.up
          ? position.extentBefore <= 0
          : position.extentAfter <= 0;
      if (forward ? atBottom : atTop) {
        final scope = VoiceOverRefreshScope.of(context);
        final list = scrollController is RefreshableScrollController ? scrollController : null;
        voiceOverPageEdge(forward, forward
            ? scope?.loadMore ?? list?.loadMore
            : scope?.refresh ?? list?.refresh);
        return;
      }
      position
          .animateTo(
            target.toDouble(),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(notifyIosVoiceOverPageScrolled);
      return;
    }

    // ScrollViews with an internally-created controller can still use
    // Flutter's standard page ScrollAction. It scrolls the nearest Scrollable
    // and falls back to the PrimaryScrollController when appropriate.
    ScrollAction().invoke(
      ScrollIntent(
        direction: forward ? direction : _oppositeDirection,
        type: ScrollIncrementType.page,
      ),
      context,
    );
    Future<void>.delayed(
      const Duration(milliseconds: 120),
      notifyIosVoiceOverPageScrolled,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!MediaQuery.accessibleNavigationOf(context)) {
      return child;
    }

    return Semantics(
      tagForChildren: voiceOverViewportTag(context),
      identifier: 'a11y-refresh-scroll|list',
      container: true,
      explicitChildNodes: true,
      onScrollUp: () => _page(context, forward: true),
      onScrollDown: () => _page(context, forward: false),
      child: child,
    );
  }
}

Widget _wrapVoiceOverPaging(
  Widget child,
  ScrollableDetails details,
) {
  if (Platform.isIOS &&
      axisDirectionToAxis(details.direction) == Axis.vertical) {
    return _VoiceOverGlobalScrollBridge(
      direction: details.direction,
      controller: details.controller,
      child: child,
    );
  }
  return child;
}

class NoOverscrollIndicator extends CustomScrollBehavior {
  const NoOverscrollIndicator();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => _wrapVoiceOverPaging(child, details);
}
