import 'dart:io';

import 'package:PiliPlus/common/a11y/a11y_focus_scroll.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:flutter/services.dart';

const MethodChannel _accessibilityChannel = MethodChannel(
  'accessibilibili/accessibility',
);

int _lastPageScrolledNotificationMs = 0;

Future<void> initIosAccessibilityActions() async {
  if (!Platform.isIOS) return;

  _accessibilityChannel.setMethodCallHandler((call) async {
    if (call.method == 'readingFocus' && call.arguments is int) {
      voiceOverNativeFocus(call.arguments as int);
    } else if (call.method == 'replyFocusCheck' && call.arguments is int) {
      checkNativeReplyFocus(call.arguments as int);
    } else if (call.method == 'magicTap') {
      await PlPlayerController.instance?.togglePlaybackAccessible();
    }
  });
  try {
    final enabled = await _accessibilityChannel.invokeMethod<bool>('enableEdgeReading');
    setVoiceOverEdgeReading(enabled == true);
  } catch (_) {
    // Keep the existing focus behavior if the native bridge is unavailable.
  }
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

Future<String> iosReplyNeighborStatus(String current, String next) async {
  try {
    return await _accessibilityChannel.invokeMethod<String>(
      'replyNeighborStatus', [current, next],
    ).timeout(const Duration(milliseconds: 500)) ?? '無資料';
  } catch (_) {
    return '無法讀取';
  }
}
