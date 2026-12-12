import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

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
