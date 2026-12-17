import 'dart:ui' show SemanticsAction;

import 'package:PiliPlus/pages/video/widgets/cc_speech_menu.dart';
import 'package:PiliPlus/plugin/pl_player/utils/cc_speech_rate.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('rate storage normalizes the default, range, and step', () {
    expect(CcSpeechRate.normalize(null), 150);
    expect(CcSpeechRate.normalize(25), 50);
    expect(CcSpeechRate.normalize(176), 180);
    expect(CcSpeechRate.normalize(999), 200);
  });

  testWidgets('one item has default tap and a custom rate action', (tester) async {
    final handle = tester.ensureSemantics();
    addTearDown(handle.dispose);
    var toggles = 0;
    var adjustments = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PopupMenuButton<dynamic>(
          tooltip: '更多選項',
          itemBuilder: (context) => [
            ccSpeechMenuItem(
              enabled: false,
              rate: 150,
              toggle: () => toggles++,
              adjust: () => adjustments++,
            ),
          ],
        ),
      ),
    ));
    await tester.tap(find.byTooltip('更多選項'));
    await tester.pumpAndSettle();
    final item = find.text('字幕朗讀：關閉，語速 150%');
    final data = tester.getSemantics(item).getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(data.customSemanticsActionIds?.map(
      (id) => CustomSemanticsAction.getAction(id)?.label,
    ), contains('調整語速'));
    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(toggles, 1);
    expect(adjustments, 0);
    await tester.tap(find.byTooltip('更多選項'));
    await tester.pumpAndSettle();
    await tester.longPress(item);
    await tester.pumpAndSettle();
    expect(toggles, 1);
    expect(adjustments, 1);
  });
}
