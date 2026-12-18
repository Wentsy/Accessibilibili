import 'dart:ui' show SemanticsAction;

import 'package:PiliPlus/pages/download/cache_actions.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the video row keeps play and exposes delete as an action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    addTearDown(semantics.dispose);
    var plays = 0;
    var deletes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: cacheActions(
            enabled: true,
            remove: () => deletes++,
            child: Material(
              child: InkWell(onTap: () => plays++, child: const Text('快取測試影片')),
            ),
          ),
        ),
      ),
    );
    final row = find.text('快取測試影片');
    final node = tester.getSemantics(row);
    final data = node.getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    final id = data.customSemanticsActionIds!.singleWhere(
      (id) => CustomSemanticsAction.getAction(id)?.label == '刪除',
    );
    await tester.tap(row);
    expect(plays, 1);
    expect(deletes, 0);
    tester.binding.pipelineOwner.semanticsOwner!.performAction(
      node.id,
      SemanticsAction.customAction,
      id,
    );
    expect(deletes, 1);
    expect(plays, 1);
  });
}
