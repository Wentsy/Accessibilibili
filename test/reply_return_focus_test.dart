import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/common/a11y/reply_return_focus.dart';

void main() {
  for (final scenario in ['reordered', 'deleted', 'covered']) {
    testWidgets('return from replies, origin $scenario', (tester) async {
      final events = <int>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<
        dynamic
      >(SystemChannels.accessibility, (message) async {
        if (message['type'] == 'focus') events.add(message['nodeId'] as int);
        return null;
      });
      final nav = GlobalKey<NavigatorState>();
      final open = ValueNotifier(false);
      addTearDown(open.dispose);
      late BuildContext origin;
      var changed = false;
      late VoidCallback restore;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: Builder(
            builder: (context) {
              origin = context;
              return ValueListenableBuilder<bool>(
                valueListenable: open,
                builder: (_, shown, _) => ExcludeSemantics(
                  excluding: shown,
                  child: Column(
                    children: [
                      for (final id in [
                        if (!changed) '7|42',
                        '8|42',
                        '7|41',
                        if (changed && scenario != 'deleted') '7|42',
                      ])
                        Semantics(
                          container: true,
                          identifier: 'a11y-list-reply|$id',
                          label: id,
                          child: const SizedBox(width: 100, height: 64),
                        ),
                      if (shown) _Panel(restore),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
      restore = captureReplyFocus(origin, 7, 42)!;
      open.value = true;
      await tester.pump();
      if (scenario == 'covered') {
        nav.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const SizedBox()),
        );
        await tester.pumpAndSettle();
      }
      changed = true;
      open.value = false;
      expect(events, isEmpty);
      await tester.pump();
      if (scenario == 'reordered') {
        expect(events, [
          tester
              .getSemantics(find.bySemanticsIdentifier('a11y-list-reply|7|42'))
              .id,
        ]);
      } else {
        expect(events, isEmpty);
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }
}

class _Panel extends StatefulWidget {
  const _Panel(this.restore);
  final VoidCallback restore;
  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  @override
  Widget build(BuildContext context) => const SizedBox();
  @override
  void dispose() {
    widget.restore();
    super.dispose();
  }
}
