import 'dart:async';

import 'package:canvas_danmaku/models/danmaku_item.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

class DanmakuSemantics<T> extends StatefulWidget {
  const DanmakuSemantics({
    super.key,
    required this.visibleItems,
    required this.clearGeneration,
    required this.isHidden,
  });

  final Iterable<(DanmakuItem<T>, Rect)> Function() visibleItems;
  final int Function() clearGeneration;
  final bool Function(DanmakuItem<T>) isHidden;

  @override
  State<DanmakuSemantics<T>> createState() => _DanmakuSemanticsState<T>();
}

class _DanmakuSemanticsState<T> extends State<DanmakuSemantics<T>> {
  Timer? _timer;
  var _entries = <DanmakuItem<T>, (Rect, double)>{};
  DanmakuItem<T>? _focused;
  double _nextOrder = 0;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    SemanticsBinding.instance.addSemanticsEnabledListener(_syncEnabled);
    _syncEnabled();
  }

  void _syncEnabled() {
    _timer?.cancel();
    if (SemanticsBinding.instance.semanticsEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && SemanticsBinding.instance.semanticsEnabled) _sample();
      });
      _timer = Timer.periodic(const Duration(milliseconds: 300), (_) => _sample());
    } else if (_entries.isNotEmpty) {
      setState(() {
        _focused = null;
        _entries.clear();
      });
    }
  }

  void _sample() {
    final viewport = Offset.zero & context.size!;
    final generation = widget.clearGeneration();
    if (_generation != generation) {
      _generation = generation;
      _focused = null;
    }

    final next = <DanmakuItem<T>, (Rect, double)>{};
    final focused = _focused;
    // Keep the focused node and its frame until VoiceOver moves away.
    if (focused != null && !widget.isHidden(focused)) {
      final entry = _entries[focused];
      if (entry != null && viewport.overlaps(entry.$1)) next[focused] = entry;
    }
    for (final (item, bounds) in widget.visibleItems()) {
      if (next.containsKey(item) || !bounds.overlaps(viewport) ||
          item.content.text.trim().isEmpty) continue;
      next[item] = (bounds.intersect(viewport), _entries[item]?.$2 ?? _nextOrder++);
    }
    if (!mapEquals(_entries, next)) setState(() => _entries = next);
  }

  @override
  Widget build(BuildContext context) {
    if (_entries.isEmpty) return const SizedBox.shrink();
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Stack(
        children: [
          for (final entry in _entries.entries)
            Positioned.fromRect(
              key: ObjectKey(entry.key),
              rect: entry.value.$1,
              child: Semantics(
                container: true,
                label: entry.key.content.text,
                sortKey: OrdinalSortKey(entry.value.$2),
                onDidGainAccessibilityFocus: () => _focused = entry.key,
                onDidLoseAccessibilityFocus: () {
                  if (identical(_focused, entry.key)) _focused = null;
                },
                child: const SizedBox.expand(),
              ),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    SemanticsBinding.instance.removeSemanticsEnabledListener(_syncEnabled);
    super.dispose();
  }
}
