// Cards react only to metric changes of their own view.
import 'package:dashronym/dashronym.dart';
import 'package:dashronym/src/dashronym_inline.dart';
import 'package:dashronym/src/dashronym_tooltip_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashronym_test_host.dart';

Future<void> _openCard(WidgetTester tester) async {
  await tester.pumpWidget(
    testHost(
      const Center(
        child: DashronymInline(
          acronym: 'SDK',
          description: 'Software Development Kit',
          theme: DashronymTheme(enableHover: false),
          textStyle: TextStyle(),
        ),
      ),
    ),
  );
  await tester.tap(find.text('SDK'));
  await tester.pumpAndSettle();
  expect(find.byType(DashronymTooltipCard), findsOneWidget);
}

void main() {
  testWidgets('a term tapped while typing survives the keyboard sliding away', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 720);
    tester.view.viewPadding = const FakeViewPadding(bottom: 20);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    final input = TextEditingController();
    final focus = FocusNode();
    addTearDown(input.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      testHost(
        Column(
          children: [
            _field(input, focus),
            DashronymText(
              'SDK',
              registry: DashronymRegistry({'SDK': 'Kit. ' * 150}),
            ),
          ],
        ),
      ),
    );
    await tester.enterText(find.byType(EditableText), 'Query');
    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isFalse);
    final card = find.byType(DashronymTooltipCard);
    final before = tester.getSize(card);
    for (final bottom in [200.0, 100.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: bottom);
      if (bottom == 0) tester.view.padding = const FakeViewPadding(bottom: 20);
      await tester.pump(const Duration(milliseconds: 16));
      expect(card, findsOneWidget);
      expect(tester.getRect(card).bottom, lessThanOrEqualTo(720 - bottom));
    }
    await tester.pumpAndSettle();
    expect(tester.getSize(card).height, greaterThan(before.height));
    expect(tester.getRect(card).bottom, lessThanOrEqualTo(700));
    await tester.tap(find.byTooltip('Hide definition for SDK'));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
  });

  testWidgets('the keyboard can open and close inside a custom definition', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 720);
    final input = TextEditingController();
    final focus = FocusNode();
    addTearDown(input.dispose);
    addTearDown(focus.dispose);
    final body = SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 360),
          DashronymText(
            'SDK',
            registry: DashronymRegistry({'SDK': 'Kit'}),
            tooltipBuilder: (_, _) => _field(input, focus),
          ),
          const SizedBox(height: 1000),
        ],
      ),
    );
    await tester.pumpWidget(
      testHost(
        Builder(
          // Like a scaffold, consume the inset before it reaches the body.
          builder: (context) => MediaQuery.removeViewInsets(
            context: context,
            removeBottom: true,
            child: body,
          ),
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    final field = find.byType(EditableText);
    await tester.enterText(field, 'Before');
    for (final bottom in [100.0, 200.0, 340.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: bottom);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpAndSettle();
      expect(field, findsOneWidget);
      expect(focus.hasPrimaryFocus, isTrue);
      expect(tester.getRect(field).bottom, lessThanOrEqualTo(720 - bottom));
      expect(input.text, 'Before');
    }
    await tester.enterText(field, 'After');
    expect(input.text, 'After');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'DashronymInline');
  });

  testWidgets('a metrics change of another view keeps the card open', (
    tester,
  ) async {
    await _openCard(tester);

    // Every view's metric change notifies every binding observer; with this
    // view unchanged, the change must belong to another window.
    tester.binding.handleMetricsChanged();
    await tester.pumpAndSettle();

    expect(find.byType(DashronymTooltipCard), findsOneWidget);
  });

  testWidgets('resizing this view closes the card', (tester) async {
    addTearDown(tester.view.reset);
    await _openCard(tester);

    tester.view.physicalSize = tester.view.physicalSize * 1.25;
    await tester.pumpAndSettle();

    expect(find.byType(DashronymTooltipCard), findsNothing);
  });
}

Widget _field(TextEditingController controller, FocusNode focus) =>
    EditableText(
      controller: controller,
      focusNode: focus,
      style: hostTextStyle,
      cursorColor: const Color(0xff000000),
      backgroundCursorColor: const Color(0xff888888),
    );
