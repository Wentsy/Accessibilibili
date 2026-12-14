import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

// Only decorative transitions. Do not mute tickers for playback, scrolling,
// input or accessibility events that need a completed frame.
bool get instantIosUi =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

Duration uiMotion(Duration normal) => instantIosUi ? Duration.zero : normal;

bool reduceIosMotion(BuildContext context) =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.iOS &&
    (MediaQuery.accessibleNavigationOf(context) ||
        MediaQuery.disableAnimationsOf(context));

Future<void> moveAccessibilityPage(
  BuildContext context,
  ScrollPosition position,
  double target,
) async {
  if (reduceIosMotion(context)) {
    position.jumpTo(target);
    // Let the new rows enter the semantics tree before announcing the page.
    await WidgetsBinding.instance.endOfFrame;
  } else {
    await position.animateTo(
      target,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
    );
  }
}
