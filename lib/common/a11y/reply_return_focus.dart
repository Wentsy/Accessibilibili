import 'package:PiliPlus/common/a11y/a11y_focus_scroll.dart' show focusedVoiceOverNodeId;
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// Capture the parent route before pushing a detail page or showing a sheet.
/// The original semantics node can be destroyed while the panel is open.
VoidCallback? captureReplyFocus(BuildContext context, Object oid, Object rpid) {
  if (defaultTargetPlatform != TargetPlatform.iOS ||
      !SemanticsBinding.instance.semanticsEnabled) {
    return null;
  }
  final route = ModalRoute.of(context);
  if (route == null || !route.isCurrent) return null;
  final view = View.of(context);
  final focusedId = focusedVoiceOverNodeId;
  final identifier = 'a11y-list-reply|$oid|$rpid';

  return () {
    // The sheet's close future fires before its exit animation. Dispose runs
    // during frame finalization, after the parent is back in the semantics tree.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!route.isCurrent || !SemanticsBinding.instance.semanticsEnabled) {
        return;
      }
      for (final renderView in WidgetsBinding.instance.renderViews) {
        if (renderView.flutterView != view) continue;
        final owner = renderView.owner?.semanticsOwner;
        // The parent list often survives a sheet. Verify identity and
        // visibility before reusing the node; rebuilt lists use the scan.
        if (focusedId != null && owner != null) {
          final saved = owner.getSemanticsNode(focusedId);
          if (saved != null && saved.attached && !saved.isInvisible &&
              saved.identifier == identifier &&
              !saved.getSemanticsData().flagsCollection.isHidden) {
            saved.sendEvent(const FocusSemanticEvent());
            return;
          }
        }
        final root = owner?.rootSemanticsNode;
        if (root == null) return;
        SemanticsNode? target;
        bool visit(SemanticsNode node) {
          if (node.isInvisible || !node.attached) return true;
          if (node.identifier == identifier &&
              !node.getSemanticsData().flagsCollection.isHidden) {
            target = node;
            return false;
          }
          node.visitChildren(visit);
          return target == null;
        }

        visit(root);
        target?.sendEvent(const FocusSemanticEvent());
        return;
      }
    });
  };
}
