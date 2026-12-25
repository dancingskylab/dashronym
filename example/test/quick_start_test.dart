import 'package:dashronym_example/quick_start.dart' as example;
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the quick start opens and dismisses both definitions', (
    tester,
  ) async {
    example.main();
    await tester.pumpAndSettle();

    for (final (term, description) in const [
      ('SDK', 'Software Development Kit'),
      ('C++', 'A programming language used to build native apps.'),
    ]) {
      await tester.tap(find.bySemanticsLabel(term));
      await tester.pumpAndSettle();
      expect(find.text(description), findsOneWidget);

      await tester.tap(find.byTooltip('Hide definition for $term'));
      await tester.pumpAndSettle();
      expect(find.text(description), findsNothing);
    }
  });
}
