import 'dart:io';

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show ScrollPosition, AxisDirection;

const MethodChannel _accessibilityChannel = MethodChannel(
  'accessibilibili/accessibility',
);

int _lastPageScrolledNotificationMs = 0;

void initIosAccessibilityActions() {
  if (!Platform.isIOS) return;

  _accessibilityChannel.setMethodCallHandler((call) async {
    if (call.method == 'magicTap') {
      await PlPlayerController.instance?.togglePlaybackAccessible();
    }
  });
}

/// Tells iOS that a VoiceOver page-scroll gesture has completed.
///
/// UIKit uses UIAccessibility.Notification.pageScrolled for its native
/// VoiceOver scroll feedback. The short debounce prevents a nested local and
/// global scroll bridge from producing duplicate feedback for one gesture.
Future<void> notifyIosVoiceOverPageScrolled({String? announcement}) async {
  if (!Platform.isIOS) return;

  final now = DateTime.now().millisecondsSinceEpoch;
  if (announcement == null && now - _lastPageScrolledNotificationMs < 120) return;
  _lastPageScrolledNotificationMs = now;

  try {
    await _accessibilityChannel.invokeMethod<void>('pageScrolled', announcement);
  } catch (_) {
    // Accessibility feedback must never interfere with scrolling itself.
  }
}


void voiceOverPageEdge(bool forward, void Function()? action) {
  notifyIosVoiceOverPageScrolled(announcement: action == null
      ? (forward ? '沒有更多內容' : '已到頂端')
      : null);
  action?.call();
}

void announceVerticalPage(ScrollPosition position, bool forward) {
  final direction = forward ? '往下翻頁' : '往回翻頁';
  final range = position.maxScrollExtent - position.minScrollExtent;
  var message = direction;
  if (range.isFinite && range > 0) {
    final offset = position.axisDirection == AxisDirection.up
        ? position.maxScrollExtent - position.pixels
        : position.pixels - position.minScrollExtent;
    final percent = (100 * offset / range).clamp(0, 100).round();
    message = '$direction，$percent%';
  }
  notifyIosVoiceOverPageScrolled(announcement: message);
}
