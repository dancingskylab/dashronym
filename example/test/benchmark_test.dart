import 'dart:ui' show FrameTiming;

import 'package:dashronym_example/benchmark.dart' as benchmark;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test(
    'a timing phase waits for its last frame and excludes neighbors',
    () async {
      FrameTiming frame(int number) => FrameTiming(
        frameNumber: number,
        vsyncStart: 0,
        buildStart: 0,
        buildFinish: 1,
        rasterStart: 1,
        rasterFinish: 2,
        rasterFinishWallTime: 2,
      );
      final frames = [frame(10), frame(11)];
      final pending = benchmark.phaseTimings(frames, 10, 12);
      frames.addAll([frame(12), frame(14)]);
      expect((await pending).map((f) => f.frameNumber), [11, 12]);
      // A later batch must not disguise a missing final frame.
      await expectLater(
        benchmark.phaseTimings(frames, 10, 13),
        throwsStateError,
      );
    },
  );

  test('p95 uses nearest rank and counts each over-budget frame once', () {
    final frames = [
      for (var ms = 1; ms <= 20; ms++)
        FrameTiming(
          vsyncStart: 0,
          buildStart: 0,
          buildFinish: ms * 1000,
          rasterStart: ms * 1000,
          rasterFinish: ms * 2000,
          rasterFinishWallTime: ms * 2000,
        ),
    ];
    expect(benchmark.summary(frames, 60), '20,19.000,19.000,4,20.00');
    expect(() => benchmark.summary([], 60), throwsStateError);
  });

  testWidgets('styled reference and zero matches skip the tooltip', (
    tester,
  ) async {
    benchmark.main();
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    for (final (entries, matches) in [(0, 100), (1, 0)]) {
      final article = benchmark.Article(
        mixed: false,
        matches: matches,
        entries: entries,
      );
      final done = article.play(nav);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ListView), findsOneWidget);
      expect(openCard, findsNothing);
      await tester.pumpAndSettle();
      expect((await done).keys, ['scroll']);
      expect(find.byType(ListView), findsNothing);
    }
  });

  testWidgets('interrupting a scroll rejects the run and removes the route', (
    tester,
  ) async {
    benchmark.main();
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    final article = benchmark.Article(mixed: false, matches: 0, entries: 1);
    final rejected = expectLater(article.play(nav), throwsStateError);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    expect(position.pixels, lessThan(position.maxScrollExtent));
    position.jumpTo(0);
    await tester.pumpAndSettle();
    await rejected;
    expect(find.byType(ListView), findsNothing);
  });

  for (final mixed in [false, true]) {
    testWidgets(
      'article scrolls, opens and closes its card, then leaves (mixed=$mixed)',
      (tester) async {
        final nav = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          TestWidgetsApp(
            navigatorKey: nav,
            home: const Text('Ready'),
          ),
        );
        final article = benchmark.Article(
          mixed: mixed,
          matches: 10,
          entries: 10000,
        );
        final done = article.play(nav.currentState!);
        await tester.pumpAndSettle();
        expect(openCard, findsOneWidget);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(openCard, findsNothing);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect((await done).keys, ['scroll', 'card']);
        expect(find.text('Ready'), findsOneWidget);
      },
    );
  }
}
