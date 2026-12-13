import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/material.dart';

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
