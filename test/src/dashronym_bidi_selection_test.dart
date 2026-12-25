// Acronyms in right-to-left and mixed-direction paragraphs keep their visual
// and reading order, and selecting a paragraph copies them in place.
import 'dart:ui' show Tristate;

import 'package:dashronym/dashronym.dart';
import 'package:flutter/rendering.dart' show RenderParagraph, SelectedContent;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashronym_test_host.dart';

final _registry = DashronymRegistry({
  'SDK': 'Software Development Kit',
  'API': 'Application Programming Interface',
});
const _bare = DashronymConfig(enableBareAcronyms: true);

Widget _rtl(String text) => _rtlWith(text, _registry);

Widget _rtlWith(String text, DashronymRegistry registry) {
  return testHost(
    TestPage(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: DashronymText(text, registry: registry, config: _bare),
      ),
    ),
  );
}

/// Labels of the acronym triggers, in screen-reader order.
List<String> _triggerReadingOrder(WidgetTester tester) {
  return [
    for (final node in tester.semantics.simulatedAccessibilityTraversal())
      if (node.getSemanticsData().flagsCollection.isButton) node.label,
  ];
}

double _x(WidgetTester tester, String acronym) {
  return tester.getCenter(find.bySemanticsLabel(acronym)).dx;
}

void main() {
  testWidgets('acronyms between Arabic words run right to left', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_rtl('استخدم SDK ثم API الآن'));

    expect(_x(tester, 'SDK'), greaterThan(_x(tester, 'API')));
    expect(_triggerReadingOrder(tester), ['SDK', 'API']);

    await tester.tap(find.bySemanticsLabel('API'));
    await tester.pumpAndSettle();
    expect(find.text('Application Programming Interface'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('acronyms in an English run keep left-to-right order', (
    tester,
  ) async {
    await tester.pumpWidget(_rtl('استخدم SDK and API الآن'));

    expect(_x(tester, 'SDK'), lessThan(_x(tester, 'API')));
    expect(_triggerReadingOrder(tester), ['SDK', 'API']);

    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    expect(find.text('Software Development Kit'), findsOneWidget);
  });

  testWidgets('right-to-left acronyms keep their order in English text', (
    tester,
  ) async {
    await tester.pumpWidget(
      testHost(
        TestPage(
          body: DashronymText(
            'Read (צהל) ו (מסד) now',
            registry: DashronymRegistry({
              'צהל': 'Israel Defense Forces',
              'מסד': 'Database',
            }),
          ),
        ),
      ),
    );

    // As plain text, the Hebrew run reads right to left.
    expect(_x(tester, 'צהל'), greaterThan(_x(tester, 'מסד')));
    expect(_triggerReadingOrder(tester), ['צהל', 'מסד']);
  });

  testWidgets('mixed paragraphs contain real terms without direction marks', (
    tester,
  ) async {
    final registry = DashronymRegistry({
      'SDK': 'Software Development Kit',
      '42': 'The answer',
    });
    String plainText() {
      return tester
          .widget<RichText>(find.byType(RichText).first)
          .text
          .toPlainText();
    }

    await tester.pumpWidget(
      testHost(TestPage(body: DashronymText('Use (SDK).', registry: registry))),
    );
    expect(plainText(), 'Use SDK.');

    await tester.pumpWidget(_rtlWith('(42) ثم (SDK)', registry));
    expect(plainText(), '42 ثم SDK');
  });

  // The complete 0.0.1 smoke case, plus plain text and both interactions.
  testWidgets('the original marked sentence still has two working terms', (
    tester,
  ) async {
    await tester.pumpWidget(
      testHost(
        const Text('This (SDK) exposes a stable (API).')
            .dashronyms(registry: _registry),
      ),
    );
    final paragraph = tester.widget<RichText>(find.byType(RichText).first);
    expect(paragraph.text.toPlainText(), 'This SDK exposes a stable API.');
    expect(_triggerReadingOrder(tester), ['SDK', 'API']);
    for (final term in ['SDK', 'API']) {
      await tester.tap(find.bySemanticsLabel(term));
      await tester.pumpAndSettle();
      expect(find.text(_registry[term]!), findsOneWidget);
      await tester.tap(find.byTooltip('Hide definition for $term'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Tab follows sentence order through the mixed run and card', (
    tester,
  ) async {
    await tester.pumpWidget(_rtl('استخدم SDK and API الآن'));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.text('Software Development Kit'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(
      tester
          .getSemantics(find.byTooltip('Hide definition for SDK'))
          .flagsCollection
          .isFocused,
      Tristate.isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.text('Application Programming Interface'), findsOneWidget);
  });

  testWidgets('rich text respects authored labels and UTF-16 offsets', (
    tester,
  ) async {
    const label = 'An accessible paragraph';
    const original = Text.rich(
      TextSpan(
        text: '📖 ',
        children: [
          TextSpan(text: 'API', semanticsLabel: 'Custom API'),
          WidgetSpan(child: SizedBox(width: 15)),
          TextSpan(
            text: ' ثم ',
            children: [
              TextSpan(text: '(SDK)', style: TextStyle(fontSize: 24)),
            ],
          ),
        ],
      ),
      semanticsLabel: label,
      textScaler: TextScaler.linear(1.5),
    );
    await tester.pumpWidget(testHost(original.dashronyms(registry: _registry)));
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText).first,
    );
    final raw = paragraph.text.toPlainText(includeSemanticsLabels: false);
    expect(raw, '📖 API\uFFFC ثم SDK');
    expect(find.bySemanticsLabel(label), findsOneWidget);
    expect(_triggerReadingOrder(tester), ['SDK']);
    final box = paragraph
        .getBoxesForSelection(
          TextSelection(
            baseOffset: raw.indexOf('SDK'),
            extentOffset: raw.length,
          ),
        )
        .single;
    await tester.tapAt(paragraph.localToGlobal(box.toRect().center));
    await tester.pumpAndSettle();
    expect(find.text('Software Development Kit'), findsOneWidget);
  });

  testWidgets('a clipped term has no focus or tap target', (tester) async {
    for (final lines in [1, 2]) {
      await tester.pumpWidget(
        testHost(
          Center(
            child: DashronymText(
              'استخدم SDK\nAPI',
              registry: _registry,
              maxLines: lines,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
      expect(
        _triggerReadingOrder(tester),
        lines == 1 ? ['SDK'] : ['SDK', 'API'],
      );
    }
  });

  testWidgets('a wrapped term only responds on its own fragments', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      testHost(
        Center(
          child: SizedBox(
            width: 112,
            child: SelectableRegion(
              focusNode: focus,
              selectionControls: emptyTextSelectionControls,
              child: DashronymText(
                'See (ABC DEF) now',
                registry: DashronymRegistry({'ABC DEF': 'Two parts'}),
              ),
            ),
          ),
        ),
      ),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText).first,
    );
    final pieces = paragraph.getBoxesForSelection(
      const TextSelection(baseOffset: 4, extentOffset: 11),
    );
    expect(pieces.length, greaterThan(1));
    final before = paragraph
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 3),
        )
        .single;
    await tester.tapAt(paragraph.localToGlobal(before.toRect().center));
    await tester.pumpAndSettle();
    expect(find.text('Two parts'), findsNothing);
    await tester.tapAt(paragraph.localToGlobal(pieces.last.toRect().center));
    await tester.pumpAndSettle();
    expect(find.text('Two parts'), findsOneWidget);
  });

  testWidgets('long press selects just the acronym in a mixed paragraph', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    SelectedContent? selected;
    await tester.pumpWidget(
      testHost(
        SelectableRegion(
          focusNode: focus,
          selectionControls: emptyTextSelectionControls,
          onSelectionChanged: (content) => selected = content,
          child: DashronymText(
            'استخدم SDK and API الآن',
            textDirection: TextDirection.rtl,
            registry: _registry,
          ),
        ),
      ),
    );
    await tester.longPress(find.bySemanticsLabel('API'));
    await tester.pumpAndSettle();
    expect(selected?.plainText, 'API');
    expect(find.text('Application Programming Interface'), findsNothing);
  });

  for (final custom in [false, true]) {
    testWidgets(
      'page selection skips an open ${custom ? 'custom' : 'stock'} card',
      (
        tester,
      ) async {
        SelectedContent? page;
        SelectedContent? card;
        await tester.pumpWidget(
          testHost(
            SelectableRegion(
              selectionControls: emptyTextSelectionControls,
              onSelectionChanged: (content) => page = content,
              child: Column(
                children: [
                  const Text('Getting started.'),
                  DashronymText(
                    'Install the SDK first.',
                    registry: _registry,
                    tooltipBuilder: custom
                        ? (context, details) => Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(details.acronym),
                              SelectableRegion(
                                selectionControls: emptyTextSelectionControls,
                                onSelectionChanged: (content) => card = content,
                                child: Text(details.description),
                              ),
                            ],
                          )
                        : null,
                  ),
                  const Text('Then sign in.'),
                ],
              ),
            ),
          ),
        );
        await tester.tap(find.bySemanticsLabel('SDK'));
        await tester.pumpAndSettle();
        expect(find.text(_registry['SDK']!), findsOneWidget);
        final regions = find.byType(SelectableRegion);
        tester.state<SelectableRegionState>(regions.first).selectAll();
        await tester.pumpAndSettle();
        expect(
          page?.plainText,
          'Getting started.Install the SDK first.Then sign in.',
        );
        if (custom) {
          expect(card, isNull);
          tester.state<SelectableRegionState>(regions.last).selectAll();
          await tester.pumpAndSettle();
          expect(card?.plainText, _registry['SDK']);
        }
      },
    );
  }

  for (final (direction, before, after) in [
    (TextDirection.ltr, 'Tap ', ' to install the SDK before you continue.'),
    (TextDirection.rtl, 'اضغط ', ' لتثبيت SDK قبل المتابعة الآن.'),
  ]) {
    testWidgets(
      'wrapped $direction text copies across embedded widgets in order',
      (
        tester,
      ) async {
        for (final embedded in [false, true]) {
          SelectedContent? selected;
          final span = TextSpan(
            children: [
              TextSpan(text: before),
              const WidgetSpan(child: SizedBox.square(dimension: 16)),
              if (embedded) const WidgetSpan(child: Text('OK')),
              TextSpan(text: after),
            ],
          );
          await tester.pumpWidget(
            testHost(
              Center(
                child: SizedBox(
                  width: 320,
                  child: SelectableRegion(
                    selectionControls: emptyTextSelectionControls,
                    onSelectionChanged: (content) => selected = content,
                    child: DashronymText.rich(
                      span,
                      registry: _registry,
                      textDirection: direction,
                    ),
                  ),
                ),
              ),
              textStyle: const TextStyle(fontSize: 16, height: 1.25),
            ),
          );
          await tester.longPress(find.bySemanticsLabel('SDK'));
          await tester.pumpAndSettle();
          expect(selected?.plainText, 'SDK');
          expect(find.text(_registry['SDK']!), findsNothing);
          final region = tester.state<SelectableRegionState>(
            find.byType(SelectableRegion),
          );
          region.selectAll();
          await tester.pumpAndSettle();
          expect(selected?.plainText, '$before${embedded ? 'OK' : ''}$after');
          region.clearSelection();
          await tester.pumpAndSettle();
        }
      },
    );
  }

  for (final (direction, source, expected) in [
    (
      TextDirection.ltr,
      'Use \u200E(SDK)\u200F now.',
      'Use \u200ESDK\u200F now.',
    ),
    (
      TextDirection.ltr,
      'Our SDK and API are selectable.',
      'Our SDK and API are selectable.',
    ),
    (
      TextDirection.ltr,
      'This (SDK) exposes a stable (API).',
      'This SDK exposes a stable API.',
    ),
    (TextDirection.ltr, 'Read (צהל) ו (מסד) now', 'Read צהל ו מסד now'),
    (TextDirection.rtl, 'استخدم SDK and API الآن', 'استخدم SDK and API الآن'),
    (TextDirection.rtl, 'استخدم SDK ثم API الآن', 'استخدم SDK ثم API الآن'),
  ]) {
    testWidgets('selecting $source copies terms in logical order', (
      tester,
    ) async {
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      SelectedContent? selected;
      await tester.pumpWidget(
        testHost(
          TestPage(
            body: SelectableRegion(
              focusNode: focusNode,
              selectionControls: emptyTextSelectionControls,
              onSelectionChanged: (content) => selected = content,
              child: Text(source, textDirection: direction).dashronyms(
                registry: DashronymRegistry({
                  ..._registry.entries,
                  'צהל': 'Israel Defense Forces',
                  'מסד': 'Database',
                }),
              ),
            ),
          ),
        ),
      );

      tester
          .state<SelectableRegionState>(find.byType(SelectableRegion))
          .selectAll(SelectionChangedCause.keyboard);
      await tester.pump();

      expect(selected?.plainText, expected);
    });
  }
}
