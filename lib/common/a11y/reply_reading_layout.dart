import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/material.dart';

/// One layout choice per open thread. Keep the original semantics node and
/// full label in both layouts. Only its excluded visual child changes.
class ReplyReadingLayout extends StatefulWidget {
  const ReplyReadingLayout({super.key, required this.child});
  final Widget child;

  @override
  State<ReplyReadingLayout> createState() => _LayoutState();
}

class _LayoutState extends State<ReplyReadingLayout> {
  bool compact = false;

  void toggle(BuildContext row) {
    final scroll = Scrollable.maybeOf(row);
    if (scroll == null) return;
    final position = scroll.position;
    setState(() => compact = !compact);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !row.mounted ||
          !scroll.mounted ||
          scroll.position != position ||
          !position.hasContentDimensions ||
          position.isScrollingNotifier.value ||
          ModalRoute.of(row)?.isCurrent == false)
        return;
      final item = row.findRenderObject();
      if (item == null || !item.attached) return;
      final viewport = RenderAbstractViewport.maybeOf(item);
      if (viewport == null) return;
      // Offstage batches may not have a current paint transform. Use their
      // layout offsets even when the restored row is several pages away.
      final alignment = item.paintBounds.height >= position.viewportDimension
          ? 0.0
          : 0.25;
      final offset = viewport.getOffsetToReveal(item, alignment).offset;
      if (!offset.isFinite) return;
      final target = offset.clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((target - position.pixels).abs() >= 0.5)
        position.jumpTo(target.toDouble());
    });
  }

  @override
  Widget build(BuildContext context) =>
      ReplyLayoutScope(compact: compact, toggle: toggle, child: widget.child);
}

class ReplyLayoutScope extends InheritedWidget {
  const ReplyLayoutScope({
    super.key,
    required this.compact,
    required this.toggle,
    required super.child,
  });
  final bool compact;
  final void Function(BuildContext) toggle;

  static ReplyLayoutScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReplyLayoutScope>();

  @override
  bool updateShouldNotify(ReplyLayoutScope oldWidget) =>
      compact != oldWidget.compact;
}

class CompactReplyPreview extends StatelessWidget {
  const CompactReplyPreview({super.key, required this.label, this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      alignment: AlignmentDirectional.centerStart,
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor, width: 0.5),
        ),
      ),
      child: Text(
        label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ),
  );
}
