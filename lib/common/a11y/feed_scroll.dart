import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

bool useIosFeedReading(BuildContext context) =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.iOS &&
    MediaQuery.accessibleNavigationOf(context);

// Keep neighbors built on both sides, including tall video cards.
double? memberCacheExtent(BuildContext context) =>
    useIosFeedReading(context) ? MediaQuery.sizeOf(context).height * 2 : null;

bool shouldLoadMemberPage(BuildContext context, int index, int count) {
  if (index == count - 1) return true;
  return index >= count - 4 && useIosFeedReading(context);
}
