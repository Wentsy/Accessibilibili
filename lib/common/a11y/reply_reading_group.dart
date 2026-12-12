import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/widgets.dart';

/// Keep the same accessibility parent across network pages. Each reply still
/// owns its label, actions and focus, while the cached columns are layout only.
class ReplyReadingGroup extends StatelessWidget {
  const ReplyReadingGroup({super.key, required this.batches});

  final List<Widget> batches;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Semantics(
      container: true,
      explicitChildNodes: true,
      sortKey: const OrdinalSortKey(2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: batches,
      ),
    ),
  );
}
