import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

Widget voiceOverTabs({
  required int Function() index,
  required int length,
  required ValueChanged<int> select,
  required Widget child,
}) => Builder(builder: (context) {
  if (!Platform.isIOS || !MediaQuery.accessibleNavigationOf(context) || length < 2) {
    return child;
  }
  void move(int delta) {
    final next = index() + delta;
    if (next >= 0 && next < length) select(next);
  }

  final forward = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
  return Semantics(
    container: true,
    explicitChildNodes: true,
    identifier: 'a11y-tabs',
    onScrollLeft: () => move(forward),
    onScrollRight: () => move(-forward),
    child: child,
  );
});

Widget voiceOverTabController(TabController? controller, Widget child) =>
    Builder(builder: (context) {
      final tabs = controller ?? DefaultTabController.of(context);
      return voiceOverTabs(
        index: () => tabs.index,
        length: tabs.length,
        select: tabs.animateTo,
        child: child,
      );
    });

extension VoiceOverTabView on TabBarView {
  Widget withVoiceOverTabs() => voiceOverTabController(controller, this);
}

extension VoiceOverTabBar on TabBar {
  PreferredSizeWidget withVoiceOverTabs() => PreferredSize(
    preferredSize: preferredSize,
    child: voiceOverTabController(controller, this),
  );
}
