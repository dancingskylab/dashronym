import 'dart:ui' show Tristate;

import 'package:dashronym/dashronym.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashronym_test_host.dart';

final _terms = DashronymRegistry({
  'SDK': 'Software Development Kit',
  'API': 'Application Programming Interface',
});

List<String> _labels(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    if (node.label.trim().isNotEmpty) node.label.trim(),
];

/// The label TalkBack or VoiceOver finds under a finger. The last child is on
/// top, as in Flutter's accessibility bridges.
String? _touched(WidgetTester tester, Offset finger) {
  String? visit(SemanticsNode node, Offset position) {
    final point = node.transform == null
        ? position
        : MatrixUtils.transformPoint(
            Matrix4.inverted(node.transform!),
            position,
          );
    if (!node.rect.contains(point)) return null;
    final children = <SemanticsNode>[];
    node.visitChildren((child) {
      children.add(child);
      return true;
    });
    for (final child in children.reversed) {
      if (visit(child, point) case final label?) return label;
    }
    return node.label.trim().isEmpty ? null : node.label.trim();
  }

  final owner = tester.binding.renderViews.single.owner!.semanticsOwner!;
  return visit(owner.rootSemanticsNode!, finger * tester.view.devicePixelRatio);
}

/// Wraps [text] the way a list tile or a text button wraps its title.
Widget _tile(Widget text, {VoidCallback? onTap}) => testHost(
  Center(
    child: SizedBox(
      width: 240,
      child: Semantics(
        container: true,
        button: true,
        onTap: onTap ?? () {},
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [text, const Text('Posted by Ana')],
        ),
      ),
    ),
  ),
);

class _Counter extends StatefulWidget {
  const _Counter({super.key});

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => count++),
    child: Text('Count $count'),
  );
}

void main() {
  for (final (sentence, expected) in [
    (
      'Use the SDK to call the API.',
      ['Use the', 'SDK', 'to call the', 'API', '.'],
    ),
    ('استخدم SDK and API الآن', ['استخدم', 'SDK', 'and', 'API', 'الآن']),
  ]) {
    testWidgets('reading follows all of "$sentence"', (tester) async {
      await tester.pumpWidget(
        testHost(
          Center(
            child: DashronymText(
              sentence,
              registry: _terms,
              textDirection: sentence.startsWith('Use')
                  ? TextDirection.ltr
                  : TextDirection.rtl,
            ),
          ),
        ),
      );
      expect(_labels(tester), expected);
      await tester.tap(find.bySemanticsLabel('SDK'));
      await tester.pumpAndSettle();
      final open = _labels(tester);
      expect(open, contains('Definition for SDK'));
      // On web the engine links the overlay in the DOM via aria-owns.
      if (!kIsWeb) {
        expect(open[open.indexOf('SDK') + 1], 'Definition for SDK');
      }
      await tester.tap(find.byTooltip('Hide definition for SDK'));
      await tester.pumpAndSettle();
      expect(_labels(tester), expected);
    });
  }

  testWidgets(
    'adding and removing matches preserves embedded state and focus',
    (
      tester,
    ) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      const counter = ValueKey('counter');
      final span = TextSpan(
        children: [
          const WidgetSpan(child: _Counter(key: counter)),
          const TextSpan(text: ' Use (SDK) here '),
          WidgetSpan(
            child: Focus(focusNode: focus, child: const Text('Next')),
          ),
        ],
      );
      Future<void> show(DashronymRegistry registry) async {
        await tester.pumpWidget(
          testHost(Center(child: DashronymText.rich(span, registry: registry))),
        );
        await tester.pumpAndSettle();
      }

      await show(DashronymRegistry.empty());
      final initial = tester.state(find.byKey(counter));
      await tester.tap(find.text('Count 0'));
      focus.requestFocus();
      await tester.pumpAndSettle();
      expect(focus.hasPrimaryFocus, isTrue);
      for (final registry in [_terms, DashronymRegistry.empty()]) {
        await show(registry);
        expect(tester.state(find.byKey(counter)), same(initial));
        expect(focus.hasPrimaryFocus, isTrue);
        expect(
          _labels(tester),
          registry.isEmpty
              // One stop, as in Text.rich.
              ? ['Count 1\n Use (SDK) here \nNext']
              : ['Count 1', 'Use', 'SDK', 'here', 'Next'],
        );
      }
    },
  );

  testWidgets('a title joins its subtitle before the individual terms', (
    tester,
  ) async {
    await tester.pumpWidget(
      testHost(
        Semantics(
          container: true,
          child: Column(
            children: [
              DashronymText.rich(
                const TextSpan(
                  children: [
                    TextSpan(text: 'Get ', semanticsLabel: 'Install '),
                    TextSpan(text: '(SDK) first'),
                  ],
                ),
                registry: _terms,
              ),
              const Text('Posted by Ana'),
            ],
          ),
        ),
      ),
    );
    expect(_labels(tester), ['Install SDK first\nPosted by Ana', 'SDK']);
  });

  testWidgets('separate list entries keep their own reading order', (
    tester,
  ) async {
    await tester.pumpWidget(
      testHost(
        Semantics(
          container: true,
          explicitChildNodes: true,
          child: ListView(
            children: [
              Semantics(
                container: true,
                child: DashronymText('SDK', registry: _terms),
              ),
              DashronymText('استخدم SDK and API الآن', registry: _terms),
            ],
          ),
        ),
      ),
    );
    expect(_labels(tester), ['SDK', 'استخدم', 'SDK', 'and', 'API', 'الآن']);
  });

  testWidgets('gestures, headings and links get the name outside the ID', (
    tester,
  ) async {
    final text = DashronymText(
      'Install SDK',
      registry: _terms,
      semanticsIdentifier: 'title',
    );
    for (final host in [
      GestureDetector(onTap: () {}, child: text),
      Semantics(headingLevel: 1, child: text),
      Semantics(link: true, child: text),
    ]) {
      await tester.pumpWidget(testHost(Center(child: host)));
      expect(_labels(tester), ['Install SDK', 'SDK']);
      expect(find.bySemanticsIdentifier('title'), findsOneWidget);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }
  });

  testWidgets('replaced prose leaves no empty identifier stop', (tester) async {
    for (final text in ['plain', 'plain SDK']) {
      await tester.pumpWidget(
        testHost(
          DashronymText.rich(
            TextSpan(text: text, semanticsIdentifier: 'source'),
            semanticsIdentifier: 'paragraph',
            semanticsLabel: 'Caption',
            registry: _terms,
          ),
        ),
      );
      expect(
        find.semantics.byLabel('Caption').evaluate().single.identifier,
        'paragraph',
      );
      final source = find.semantics
          .byPredicate((node) => node.identifier == 'source')
          .evaluate();
      expect(source.map((node) => node.label), [
        if (text.contains('SDK')) 'SDK',
      ]);
    }
  });

  for (final (sentence, direction) in [
    ('Install the SDK first.', TextDirection.ltr),
    ('استخدم SDK and API الآن', TextDirection.rtl),
  ]) {
    testWidgets('a label on "$sentence" names the tile around it', (
      tester,
    ) async {
      var presses = 0;
      await tester.pumpWidget(
        _tile(
          DashronymText(
            sentence,
            semanticsLabel: sentence,
            registry: _terms,
            textDirection: direction,
          ),
          onTap: () => presses++,
        ),
      );
      final stops = _labels(tester);
      expect(stops.first, allOf(contains(sentence), contains('Posted by Ana')));
      expect(stops.skip(1), [
        'SDK',
        if (sentence.contains('API')) 'API',
      ]);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      // The term and the tile stay separate buttons.
      tester.semantics.tap(find.semantics.byLabel('SDK'));
      await tester.pumpAndSettle();
      expect(find.text(_terms['SDK']!), findsOneWidget);
      expect(presses, 0);
      tester.semantics.tap(
        find.semantics.byPredicate((node) => node.label.contains(sentence)),
      );
      expect(presses, 1);
    });
  }

  for (final maxLines in [null, 1]) {
    testWidgets('text with a widget and no term reads like Text.rich at '
        '${maxLines ?? "any number of"} lines', (tester) async {
      final span = TextSpan(
        children: [
          const TextSpan(text: 'Open '),
          WidgetSpan(
            child: Semantics(label: 'gear', child: const Text('*')),
          ),
          const TextSpan(text: ' settings, then read the rest of the guide'),
        ],
      );
      Future<List<String>> read(Widget text) async {
        await tester.pumpWidget(_tile(text));
        return _labels(tester);
      }

      final overflow = maxLines == null ? null : TextOverflow.ellipsis;
      final expected = await read(
        Text.rich(span, maxLines: maxLines, overflow: overflow),
      );
      expect(expected.join(' '), contains('the rest of the guide'));
      expect(
        await read(
          DashronymText.rich(
            span,
            registry: _terms,
            maxLines: maxLines,
            overflow: overflow,
          ),
        ),
        expected,
      );
    });
  }

  for (final (sentence, width) in [
    (
      'Read the guide, install the SDK and then (A long name) before you '
          'call the API from your own app.',
      200.0,
    ),
    // A short term on the line where the long one starts.
    ('Go SDK (A long name) API now', 140.0),
  ]) {
    testWidgets('a finger finds each term and each word in "$sentence"', (
      tester,
    ) async {
      await tester.pumpWidget(
        testHost(
          Center(
            child: SizedBox(
              width: width,
              child: DashronymText(
                sentence,
                registry: DashronymRegistry({
                  'SDK': 'Kit',
                  'API': 'Interface',
                  'A long name': 'Wraps onto a second line',
                }),
                config: const DashronymConfig(maxLen: 11),
              ),
            ),
          ),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byType(RichText).first,
      );
      final text = paragraph.text.toPlainText(includeSemanticsLabels: false);
      List<Rect> boxes(int start, int end) => [
        for (final box in paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: end),
        ))
          box.toRect(),
      ];
      String? at(Rect box) =>
          _touched(tester, paragraph.localToGlobal(box.center));
      final terms = {
        for (final term in ['SDK', 'A long name', 'API'])
          term: (text.indexOf(term), text.indexOf(term) + term.length),
      };
      for (final term in ['SDK', 'API']) {
        final (start, end) = terms[term]!;
        for (final box in boxes(start, end)) {
          expect(at(box), term);
        }
      }
      // A wrapped term is found on the line that holds most of it.
      final (start, end) = terms['A long name']!;
      final wrapped = boxes(start, end);
      expect(wrapped, hasLength(greaterThan(1)), reason: 'the term wraps');
      expect(
        at(wrapped.reduce((a, b) => a.width >= b.width ? a : b)),
        'A long name',
      );
      // Every other word finds the prose it belongs to, also on the lines of
      // the wrapped term.
      for (final word in RegExp(r'[^\s()]+').allMatches(text)) {
        if (terms.values.any((t) => word.start < t.$2 && t.$1 < word.end)) {
          continue;
        }
        for (final box in boxes(word.start, word.end)) {
          expect(at(box), contains(word[0]!), reason: 'on "${word[0]}"');
        }
      }
    });
  }

  testWidgets('a link after a wrapped term stays under the finger', (
    tester,
  ) async {
    var taps = 0;
    final link = TapGestureRecognizer()..onTap = () => taps++;
    addTearDown(link.dispose);
    await tester.pumpWidget(
      testHost(
        Center(
          child: SizedBox(
            width: 200,
            child: DashronymText.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Read it then (A long name) '),
                  TextSpan(text: 'web', recognizer: link),
                  const TextSpan(text: '.'),
                ],
              ),
              registry: DashronymRegistry({'A long name': 'Wraps'}),
              config: const DashronymConfig(maxLen: 11),
            ),
          ),
        ),
      ),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText).first,
    );
    final text = paragraph.text.toPlainText(includeSemanticsLabels: false);
    final start = text.indexOf('web');
    final word = paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + 3),
        )
        .single
        .toRect();
    expect(_touched(tester, paragraph.localToGlobal(word.center)), 'web');
    await tester.tapAt(paragraph.localToGlobal(word.center));
    expect(taps, 1);
  });

  testWidgets('authored controls keep their place in speech and Tab order', (
    tester,
  ) async {
    final middle = FocusNode(debugLabel: 'middle');
    addTearDown(middle.dispose);
    await tester.pumpWidget(
      testHost(
        Center(
          child: DashronymText.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'SDK '),
                WidgetSpan(
                  child: FocusTraversalOrder(
                    order: const LexicalFocusOrder('between'),
                    child: Focus(focusNode: middle, child: const Text('or')),
                  ),
                ),
                const TextSpan(text: ' API'),
              ],
            ),
            registry: _terms,
          ),
        ),
      ),
    );
    expect(_labels(tester), ['SDK', 'or', 'API']);
    Future<void> tab() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }

    await tab();
    expect(find.text(_terms['SDK']!), findsOneWidget);
    await tab();
    expect(
      tester
          .getSemantics(find.byTooltip('Hide definition for SDK'))
          .flagsCollection
          .isFocused,
      Tristate.isTrue,
    );
    await tab();
    expect(middle.hasPrimaryFocus, isTrue);
    await tab();
    expect(find.text(_terms['API']!), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tab();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(middle.hasPrimaryFocus, isTrue);
  });

  testWidgets('authored links and labels stay between disclosures', (
    tester,
  ) async {
    var followed = false;
    final link = TapGestureRecognizer()..onTap = () => followed = true;
    addTearDown(link.dispose);
    await tester.pumpWidget(
      testHost(
        Center(
          child: DashronymText.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'SDK '),
                TextSpan(
                  text: 'docs',
                  recognizer: link,
                  semanticsIdentifier: 'link',
                ),
                const TextSpan(text: ' vs ', semanticsLabel: ' versus '),
                const TextSpan(text: 'API'),
              ],
            ),
            registry: _terms,
          ),
        ),
      ),
    );
    expect(_labels(tester), ['SDK', 'docs', 'versus', 'API']);
    tester.semantics.tap(find.semantics.byLabel('docs'));
    expect(followed, isTrue);
    expect(find.semantics.byLabel('docs').evaluate().single.identifier, 'link');
  });

  testWidgets('a paragraph label preserves authored link names and actions', (
    tester,
  ) async {
    var taps = 0;
    final link = TapGestureRecognizer()..onTap = () => taps++;
    addTearDown(link.dispose);
    for (final registry in [_terms, DashronymRegistry.empty()]) {
      await tester.pumpWidget(
        testHost(
          Center(
            child: DashronymText.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Use SDK '),
                  TextSpan(text: 'docs', recognizer: link),
                  const TextSpan(text: ' or API.'),
                ],
              ),
              semanticsLabel: 'Getting started',
              registry: registry,
            ),
          ),
        ),
      );
      expect(_labels(tester), [
        'Getting started',
        if (registry.isNotEmpty) 'SDK',
        'docs',
        if (registry.isNotEmpty) 'API',
      ]);
      tester.semantics.tap(find.semantics.byLabel('docs'));
    }
    expect(taps, 2);
  });

  testWidgets('a label names its control without the widgets in the text', (
    tester,
  ) async {
    for (final registry in [DashronymRegistry.empty(), _terms]) {
      await tester.pumpWidget(
        testHost(
          Center(
            child: Semantics(
              container: true,
              button: true,
              onTap: () {},
              child: DashronymText.rich(
                TextSpan(
                  children: [
                    WidgetSpan(
                      child: Semantics(
                        label: 'Starred',
                        child: const SizedBox.square(dimension: 12),
                      ),
                    ),
                    const TextSpan(text: ' Favorite SDK'),
                  ],
                ),
                semanticsLabel: 'Favorite SDK',
                registry: registry,
              ),
            ),
          ),
        ),
      );
      // The same name whether or not the glossary has a match.
      expect(_labels(tester), [
        'Favorite SDK',
        'Starred',
        if (registry.isNotEmpty) 'SDK',
      ]);
    }
  });

  testWidgets('a labeled span keeps its embedded widget in reading order', (
    tester,
  ) async {
    await tester.pumpWidget(
      testHost(
        Center(
          child: DashronymText.rich(
            const TextSpan(
              children: [
                TextSpan(text: 'SDK '),
                TextSpan(
                  text: 'API ',
                  semanticsLabel: 'custom ',
                  children: [WidgetSpan(child: Text('inserted'))],
                ),
                TextSpan(text: ' API'),
              ],
            ),
            registry: _terms,
          ),
        ),
      ),
    );
    expect(_labels(tester), ['SDK', 'custom', 'inserted', 'API']);
  });

  testWidgets('an authored label can change without changing the letters', (
    tester,
  ) async {
    for (final label in ['first', 'second']) {
      await tester.pumpWidget(
        testHost(
          Center(
            child: DashronymText.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'SDK '),
                  TextSpan(
                    text: 'docs',
                    semanticsLabel: label,
                    semanticsIdentifier: label,
                  ),
                ],
              ),
              registry: _terms,
            ),
          ),
        ),
      );
      expect(_labels(tester), ['SDK', label]);
      expect(find.semantics.byLabel(label).evaluate().single.identifier, label);
    }
  });

  testWidgets('replacing a term closes its definition', (tester) async {
    Future<void> show(String word, String definition) => tester.pumpWidget(
      testHost(
        Center(
          child: DashronymText(
            word,
            registry: DashronymRegistry({word: definition}),
          ),
        ),
      ),
    );
    await show('SDK', 'Old definition');
    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    expect(find.text('Old definition'), findsOneWidget);
    await show('SDK', 'New definition');
    await tester.pumpAndSettle();
    expect(find.text('New definition'), findsOneWidget);
    await show('API', 'Other term');
    await tester.pumpAndSettle();
    expect(find.text('New definition'), findsNothing);
    expect(find.text('Other term'), findsNothing);
  });

  testWidgets('plain and selectable terms wrap like styled Flutter text', (
    tester,
  ) async {
    const style = TextStyle(fontSize: 14, height: 1, letterSpacing: 0);
    const termStyle = TextStyle(
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
    );
    final focus = FocusNode();
    addTearDown(focus.dispose);
    for (final width in [98.0, 105.0, 140.0]) {
      for (final scale in [1.0, 2.0]) {
        final sample = DashronymText(
          'Use SDK/API to work.',
          style: style,
          registry: _terms,
        );
        await tester.pumpWidget(
          testHost(
            MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Center(
                child: SizedBox(
                  width: width,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: 'Use '),
                            TextSpan(text: 'SDK', style: termStyle),
                            TextSpan(text: '/'),
                            TextSpan(text: 'API', style: termStyle),
                            TextSpan(text: ' to work.'),
                          ],
                        ),
                        style: style,
                      ),
                      sample,
                      SelectableRegion(
                        focusNode: focus,
                        selectionControls: emptyTextSelectionControls,
                        child: sample,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        final paragraphs = tester
            .renderObjectList<RenderParagraph>(find.byType(RichText))
            .toList();
        expect(paragraphs, hasLength(3));
        for (final paragraph in paragraphs.skip(1)) {
          expect(
            paragraph.text.toPlainText(includeSemanticsLabels: false),
            'Use SDK/API to work.',
          );
          expect(
            paragraph.size,
            paragraphs.first.size,
            reason: 'width $width, scale $scale',
          );
          for (final start in [4, 8]) {
            final term = TextSelection(
              baseOffset: start,
              extentOffset: start + 3,
            );
            expect(
              paragraph.getBoxesForSelection(term),
              paragraphs.first.getBoxesForSelection(term),
            );
          }
        }
      }
    }
  });
}
