import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/common/widgets/main_layout.dart';

void main() {
  testWidgets(
    'bottom destinations have separate bounds on launch and on late activation',
    (tester) async {
      const body = ValueKey('body');
      const nav = ValueKey('nav');
      Future<void> show(bool reserve) => tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MainLayout(
            reserveBottomNav: reserve,
            sideBar: null,
            body: const SizedBox.expand(key: body),
            bottomNav: Semantics(
              container: true,
              explicitChildNodes: true,
              child: const SizedBox(
                key: nav,
                height: 80,
                child: Row(children: [Text('首頁'), Text('動態'), Text('我的')]),
              ),
            ),
          ),
        ),
      );
      for (final reserve in [true, false, true]) {
        await show(reserve);
        final bounds = tester.getRect(find.byKey(nav));
        expect(
          tester.getRect(find.byKey(body)).bottom,
          reserve ? bounds.top : bounds.bottom,
        );
        for (final label in ['首頁', '動態', '我的']) {
          expect(find.bySemanticsLabel(label), findsOneWidget);
        }
      }
    },
  );
}
