import 'package:PiliPlus/common/a11y/reduced_motion.dart';
import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('iOS stops shimmer while VoiceOver or Reduce Motion is on', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      Future<void> show(MediaQueryData data) => tester.pumpWidget(
        MediaQuery(
          data: data,
          child: const Skeleton(child: SizedBox.square(dimension: 50)),
        ),
      );

      await show(const MediaQueryData());
      expect(find.byType(ShaderMask), findsOneWidget);
      await show(const MediaQueryData(accessibleNavigation: true));
      expect(find.byType(ShaderMask), findsNothing);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      await show(const MediaQueryData(disableAnimations: true));
      expect(find.byType(ShaderMask), findsNothing);
      await show(const MediaQueryData());
      expect(find.byType(ShaderMask), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('VoiceOver paging jumps before announcing the updated frame', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final controller = ScrollController();
    addTearDown(controller.dispose);
    try {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(accessibleNavigation: true),
            child: ListView.builder(
              controller: controller,
              itemExtent: 100,
              itemCount: 50,
              itemBuilder: (_, i) => Text('Row $i'),
            ),
          ),
        ),
      );
      var done = false;
      final result = moveAccessibilityPage(
        tester.element(find.byType(ListView)),
        controller.position,
        900,
      )..then((_) => done = true);
      expect(controller.offset, 900);
      expect(done, isFalse);
      await tester.pump();
      await result;
      expect(done, isTrue);
      expect(find.text('Row 9'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
