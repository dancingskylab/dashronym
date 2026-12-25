import 'package:dashronym/dashronym.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A sentence that names the control around it.
DashronymText titleText(bool explicit) => DashronymText(
  'Install the SDK',
  registry: DashronymRegistry({'SDK': 'Software Development Kit'}),
  semanticsLabel: explicit ? 'Install the SDK' : null,
);

/// Expects a control around [titleText] to take its name, and the term to
/// open on its own.
Future<void> expectNamedControl(
  WidgetTester tester,
  bool Function(SemanticsFlags flags) isControl,
) async {
  final stops = tester.semantics.simulatedAccessibilityTraversal().toList();
  expect([for (final stop in stops) stop.label], ['Install the SDK', 'SDK']);
  expect(isControl(stops.first.flagsCollection), isTrue);
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  tester.semantics.tap(find.semantics.byLabel('SDK'));
  await tester.pumpAndSettle();
  expect(openCard, findsOneWidget);
}

/// The open card, found through its public semantics label.
Finder get openCard => find.bySemanticsLabel('Definition for SDK');

/// The surface color of the open card.
Color cardSurface(WidgetTester tester) {
  return tester
      .widget<PhysicalShape>(
        find.descendant(of: openCard, matching: find.byType(PhysicalShape)),
      )
      .color;
}

/// Whether [color] is a dark surface.
bool isDark(Color color) => color.computeLuminance() < 0.179;
