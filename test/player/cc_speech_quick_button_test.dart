import 'dart:ui' show SemanticsAction, Tristate;

import 'package:PiliPlus/pages/video/widgets/cc_speech_quick_button.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction, SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Quick subtitle toggle has one enabled VoiceOver target', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    addTearDown(handle.dispose);
    var speechOn = false;
    var toggles = 0;
    var rates = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, update) => CcSpeechQuickButton(
            speechOn: speechOn,
            onToggle: () => update(() {
              toggles++;
              speechOn = !speechOn;
            }),
            onAdjustRate: () => rates++,
          ),
        ),
      ),
    ));

    final control = find.byType(CcSpeechQuickButton);
    final rateId = CustomSemanticsAction.getIdentifier(
      const CustomSemanticsAction(label: '調整語速'),
    );
    SemanticsNode check(bool on) {
      final node = tester.getSemantics(control);
      final data = node.getSemanticsData();
      expect(data.label, '字幕朗讀');
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.flagsCollection.isEnabled, Tristate.isTrue);
      expect(data.flagsCollection.isToggled, on ? Tristate.isTrue : Tristate.isFalse);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(data.customSemanticsActionIds, contains(rateId));
      var children = 0;
      node.visitChildren((child) {
        children++;
        return true;
      });
      expect(children, 0, reason: 'Do not expose the inner visual button separately.');
      return node;
    }

    var node = check(false);
    final originalId = node.id;
    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    node = check(true);
    expect(node.id, originalId);
    expect(toggles, 1);
    node.owner!.performAction(node.id, SemanticsAction.customAction, rateId);
    await tester.pumpAndSettle();
    expect(rates, 1);
    expect(toggles, 1);
    expect(check(true).id, originalId);

    await tester.tap(find.text('字幕朗讀'));
    await tester.pumpAndSettle();
    expect(check(false).id, originalId);
    expect(toggles, 2);
    await tester.longPress(find.text('字幕朗讀'));
    await tester.pumpAndSettle();
    expect(rates, 2);
    expect(toggles, 2);
    check(false);
  });
}
