import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:PiliPlus/common/a11y/ios_accessibility_actions.dart';

final _labels = Expando<String? Function(int)>();

String? _mountedTabLabel(BuildContext bar, Widget tab) {
  if (tab is Tab && tab.text != null) return tab.text;
  if (tab is Semantics && tab.properties.label != null) return tab.properties.label;
  if (!bar.mounted) return null;
  String? label;
  void visit(Element e, bool inside) {
    if (label != null) return;
    inside = inside || identical(e.widget, tab);
    if (inside) {
      label = switch (e.widget) {
        Tab(:final text) => text,
        Semantics(:final properties) => properties.label,
        Text(:final data, :final textSpan) => data ?? textSpan?.toPlainText(),
        _ => null,
      };
      if (label?.trim().isEmpty == true) label = null;
    }
    if (label == null) e.visitChildElements((child) => visit(child, inside));
  }
  bar.visitChildElements((e) => visit(e, false));
  return label;
}

Widget voiceOverTabs({
  required int Function() index,
  required int length,
  required ValueChanged<int> select,
  String? Function(int)? labelAt,
  required Widget child,
}) => Builder(builder: (context) {
  if (!Platform.isIOS || !MediaQuery.accessibleNavigationOf(context) || length < 2) {
    return child;
  }
  void move(int delta) {
    final next = index() + delta;
    if (next < 0 || next >= length) {
      notifyIosVoiceOverPageScrolled(announcement: next < 0 ? '已到第一個標籤' : '已到最後一個標籤');
      return;
    }
    final label = labelAt?.call(next);
    select(next);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (index() != next) return;
      final position = '第 ${next + 1} 个标签，共 $length 个';
      notifyIosVoiceOverPageScrolled(announcement: label == null ? position : '已选定 $label，$position');
    });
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

Widget voiceOverTabController(TabController? controller, Widget child, {
  String? Function(int)? labelAt,
  bool indexedStack = false,
}) =>
    Builder(builder: (context) {
      final tabs = controller ?? DefaultTabController.of(context);
      if (!Platform.isIOS || !MediaQuery.accessibleNavigationOf(context)) return child;
      if (labelAt != null) {
        _labels[tabs] = labelAt;
      } else if (child is TabBar) {
        _labels[tabs] = (i) => _mountedTabLabel(context, child.tabs[i]);
      }
      return voiceOverTabs(
        labelAt: (i) => _labels[tabs]?.call(i),
        index: () => tabs.index,
        length: tabs.length,
        // TabBarView observes indexIsChanging. Keep its notification cycle,
        // but finish the controller transition within a single frame.
        select: (next) {
          if (indexedStack) {
            tabs.index = next;
          } else {
            tabs.animateTo(next, duration: const Duration(milliseconds: 1));
          }
        },
        child: child,
      );
    });

extension VoiceOverTabView on TabBarView {
  Widget withVoiceOverTabs({String? Function(int)? labelAt}) =>
      voiceOverTabController(controller, this, labelAt: labelAt);
}

extension VoiceOverTabBar on TabBar {
  PreferredSizeWidget withVoiceOverTabs() => PreferredSize(
    preferredSize: preferredSize,
    child: voiceOverTabController(controller, this),
  );
}
