import 'package:flutter/rendering.dart' show RenderSliverList;
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/material.dart';

class CompactReplyPreview extends StatelessWidget {
  const CompactReplyPreview({
    super.key,
    required this.label,
    this.onTap,
    this.onLongPress,
  });
  final String label;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    onLongPress: onLongPress,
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

/// Keep separate layout/cache slivers but expose a single traversal order.
/// The root reply and sort controls precede this list.
class ReplyReadingSequence extends StatelessWidget {
  const ReplyReadingSequence({super.key, required this.slivers});

  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) => SliverSemantics(
    container: true,
    explicitChildNodes: true,
    sortKey: const OrdinalSortKey(2),
    sliver: SliverMainAxisGroup(slivers: slivers),
  );
}

/// Network pages do not participate in layout. Keep one semantics node per
/// reply, without adding an IndexedSemantics wrapper around each row.
class WindowedReplyList extends StatelessWidget {
  const WindowedReplyList({
    super.key,
    required this.rows,
    required this.itemBuilder,
    this.findChildIndexCallback,
    required this.footer,
  });
  final int rows;
  final IndexedWidgetBuilder itemBuilder;
  final int? Function(Key)? findChildIndexCallback;
  final Widget footer;

  @override
  Widget build(BuildContext context) => ReplyReadingSequence(
    slivers: [
      _ReplyRows(
        itemCount: rows,
        itemBuilder: itemBuilder,
        findChildIndexCallback: findChildIndexCallback,
      ),
      SliverToBoxAdapter(child: footer),
    ],
  );
}

// When an append changes only offscreen rows, the visible children can keep
// their exact sizes. Refresh the extent without replacing the focused sliver.
class _ReplyRows extends SliverList {
  _ReplyRows({
    required int itemCount,
    required IndexedWidgetBuilder itemBuilder,
    required int? Function(Key)? findChildIndexCallback,
  }) : super.builder(
         itemCount: itemCount,
         itemBuilder: itemBuilder,
         findChildIndexCallback: findChildIndexCallback,
         addSemanticIndexes: false,
         addAutomaticKeepAlives: false,
       );

  @override
  void updateRenderObject(BuildContext context, RenderSliverList renderObject) {
    super.updateRenderObject(context, renderObject);
    renderObject.markNeedsLayout();
  }
}
