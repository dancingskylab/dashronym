import 'package:dashronym/dashronym.dart';
import 'package:dashronym/src/dashronym_inline.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'support/dashronym_test_host.dart';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

Iterable<InlineSpan> _walkSpans(InlineSpan span) sync* {
  yield span;
  if (span case final TextSpan textSpan) {
    for (final child in textSpan.children ?? const <InlineSpan>[]) {
      yield* _walkSpans(child);
    }
  }
}

void main() {
  testWidgets('Text.dashronyms wraps strings with tooltip spans', (
    tester,
  ) async {
    final registry = DashronymRegistry({
      'API': 'Application Programming Interface',
    });
    final widget = const Text(
      'Our (API) is public.',
    ).dashronyms(registry: registry, config: const DashronymConfig());

    await tester.pumpWidget(TestWidgetsApp(home: TestPage(body: widget)));

    expect(find.byType(DashronymInline), findsOneWidget);
  });

  testWidgets('Text.dashronyms preserves an unmatched rich source tree', (
    tester,
  ) async {
    final original = Text.rich(
      const TextSpan(text: 'Hello'),
      textScaler: const TextScaler.linear(1.2),
    );

    final result =
        original.dashronyms(registry: DashronymRegistry({})) as DashronymText;

    expect(result.text, isEmpty);
    expect(result.inlineSpan, same(original.textSpan));
    expect(result.textScaler, const TextScaler.linear(1.2));
    await tester.pumpWidget(testHost(result));
    final rendered = tester.widget<RichText>(find.byType(RichText));
    expect(
      (rendered.text as TextSpan).children!.single,
      same(original.textSpan),
    );
  });

  testWidgets(
    'bare terms cannot match part of a word across rich text spans',
    (tester) async {
      const source = TextSpan(
        text: 'CAF',
        children: [
          TextSpan(
            text: 'É ',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          TextSpan(
            text: 'in',
            children: [TextSpan(text: 'SDK ')],
          ),
          TextSpan(
            text: 'SDK',
            children: [TextSpan(text: '2 ')],
          ),
          TextSpan(text: 'SDK'),
          TextSpan(text: ''),
          TextSpan(text: '_ '),
          TextSpan(text: 'e'),
          TextSpan(text: '\u0301'),
          TextSpan(text: 'SDK '),
          TextSpan(text: 'SDK'),
          TextSpan(text: '\u0301 '),
          TextSpan(text: 'SD'),
          TextSpan(text: 'K '),
          TextSpan(text: 'x', semanticsLabel: 'letter '),
          TextSpan(text: 'SDK'),
        ],
      );
      await tester.pumpWidget(
        testHost(
          const Text.rich(source).dashronyms(
            registry: DashronymRegistry({
              'CAF': 'Prefix',
              'SD': 'Partial',
              'SDK': 'Kit',
            }),
          ),
        ),
      );
      expect(find.byType(DashronymInline), findsNothing);
      final rendered = tester.widget<RichText>(find.byType(RichText));
      expect((rendered.text as TextSpan).children!.single, same(source));
    },
  );

  testWidgets(
    'rich boundaries respect markers, other scripts, accents and widgets',
    (tester) async {
      const source = TextSpan(
        children: [
          TextSpan(text: 'この'),
          TextSpan(text: 'SDK'),
          TextSpan(text: 'を x'),
          TextSpan(text: '(API)'),
          TextSpan(text: 'y', semanticsLabel: 'letter'),
          WidgetSpan(child: SizedBox.square(dimension: 10)),
          TextSpan(text: 'SDK'),
          WidgetSpan(child: SizedBox.square(dimension: 10)),
          TextSpan(text: '❤'),
          TextSpan(text: '\uFE0FAPI'),
          TextSpan(text: '.'),
        ],
      );
      await tester.pumpWidget(
        testHost(
          const Text.rich(source).dashronyms(
            registry: DashronymRegistry({'SDK': 'Kit', 'API': 'Interface'}),
          ),
        ),
      );
      final terms = tester.widgetList<DashronymInline>(
        find.byType(DashronymInline),
      );
      expect(terms.map((term) => term.acronym), ['SDK', 'API', 'SDK', 'API']);
    },
  );

  testWidgets(
    'rich text reuses unchanged branches and respects each term style',
    (
      tester,
    ) async {
      const prose = TextSpan(
        text: ' and ',
        children: [TextSpan(text: 'then ')],
      );
      const source = TextSpan(
        children: [
          TextSpan(text: 'SDK', style: TextStyle(fontSize: 18)),
          prose,
          TextSpan(text: '(API)', style: TextStyle(fontSize: 24)),
        ],
      );
      await tester.pumpWidget(
        testHost(
          const Text.rich(source).dashronyms(
            registry: DashronymRegistry({'SDK': 'Kit', 'API': 'Interface'}),
          ),
        ),
      );
      final rendered = tester.widget<RichText>(find.byType(RichText));
      expect(_walkSpans(rendered.text).any((s) => identical(s, prose)), isTrue);
      final terms = tester.widgetList<DashronymInline>(
        find.byType(DashronymInline),
      );
      expect(terms.map((term) => term.textStyle!.fontSize), [18, 24]);
      expect(source.toPlainText(), 'SDK and then (API)');
    },
  );

  testWidgets(
    'Text.rich processes nested text and preserves authored span metadata',
    (tester) async {
      final semantics = tester.ensureSemantics();
      var recognizerInvoked = false;
      final recognizer = TapGestureRecognizer()
        ..onTap = () => recognizerInvoked = true;
      addTearDown(recognizer.dispose);
      const existingWidget = WidgetSpan(
        child: SizedBox(
          key: ValueKey('existing-widget-span'),
          width: 12,
          height: 12,
        ),
      );
      const labelledSpan = TextSpan(
        text: 'SDK',
        semanticsLabel: 'Author SDK label',
      );
      final source = TextSpan(
        style: const TextStyle(color: Color(0xFFF44336)),
        children: [
          TextSpan(
            text: 'Use API now. ',
            style: const TextStyle(fontWeight: FontWeight.bold),
            recognizer: recognizer,
            locale: const Locale('en'),
            spellOut: true,
          ),
          existingWidget,
          labelledSpan,
        ],
      );
      final original = Text.rich(
        source,
        textScaler: const TextScaler.linear(1.2),
        semanticsIdentifier: 'rich-copy',
      );
      final result = original.dashronyms(
        registry: DashronymRegistry({
          'API': 'Application Programming Interface',
          'SDK': 'Software Development Kit',
        }),
        config: const DashronymConfig(enableBareAcronyms: true),
      );

      await tester.pumpWidget(
        TestWidgetsApp(home: TestPage(body: result)),
      );

      expect(find.byType(DashronymInline), findsOneWidget);
      expect(
        find.byKey(const ValueKey('existing-widget-span')),
        findsOneWidget,
      );
      final richText = tester
          .widgetList<RichText>(find.byType(RichText))
          .firstWhere(
            (widget) => widget.text
                .toPlainText(includePlaceholders: true)
                .contains('Use '),
          );
      final flattened = _walkSpans(richText.text).toList();
      final term = flattened.whereType<TextSpan>().singleWhere(
        (span) => span.text == 'API',
      );
      expect(
        term.style,
        isA<TextStyle>()
            .having((style) => style.color, 'color', Color(0xFFF44336))
            .having(
              (style) => style.fontWeight,
              'fontWeight',
              FontWeight.bold,
            ),
      );

      final embedded = flattened.whereType<WidgetSpan>().single;
      expect(embedded.alignment, existingWidget.alignment);
      expect(find.byWidget(existingWidget.child), findsOneWidget);
      expect(flattened.any((span) => identical(span, labelledSpan)), isTrue);

      final preservedPlain = flattened.whereType<TextSpan>().firstWhere(
        (span) => span.text == 'Use ',
      );
      expect(preservedPlain.recognizer, same(recognizer));
      expect(preservedPlain.locale, const Locale('en'));
      expect(preservedPlain.spellOut, isTrue);
      recognizer.onTap!();
      expect(recognizerInvoked, isTrue);

      expect(
        labelledSpan.toPlainText(includeSemanticsLabels: true),
        'Author SDK label',
      );
      expect(find.bySemanticsIdentifier('rich-copy'), findsOneWidget);
      semantics.dispose();
    },
  );

  testWidgets('Text.dashronyms inherits registry and config from scope', (
    tester,
  ) async {
    await tester.pumpWidget(
      TestWidgetsApp(
        home: DashronymScope(
          registry: DashronymRegistry({
            'API': 'Application Programming Interface',
          }),
          config: const DashronymConfig(enableBareAcronyms: true),
          child: TestPage(
            body: const Text('Use API').dashronyms(),
          ),
        ),
      ),
    );

    expect(find.byType(DashronymInline), findsOneWidget);
  });

  testWidgets(
    'a split span gives its identifier to the first spoken run only',
    (tester) async {
      final registry = DashronymRegistry({'SDK': 'Kit'});
      for (final (text, label, first) in [
        (' SDK and SDK', null, 'SDK'),
        ('Use SDK and SDK', null, 'Use'),
        ('Use SDK and SDK', 'Our kits', 'SDK'),
      ]) {
        await tester.pumpWidget(
          testHost(
            Center(
              child: DashronymText.rich(
                TextSpan(text: text, semanticsIdentifier: 'source'),
                semanticsLabel: label,
                registry: registry,
              ),
            ),
          ),
        );
        final nodes = tester.semantics.simulatedAccessibilityTraversal();
        expect(
          nodes
              .where((node) => node.identifier == 'source')
              .map(
                (node) => node.label.trim(),
              ),
          [first],
          reason: 'Text "$text" with paragraph label "$label"',
        );
        final terms = nodes.where((node) => node.label == 'SDK');
        expect(terms.map((node) => node.identifier), [
          first == 'SDK' ? 'source' : '',
          '',
        ]);
      }
    },
  );

  testWidgets(
    'a paragraph label replaces labeled prose but preserves labeled links',
    (tester) async {
      var taps = 0;
      final link = TapGestureRecognizer()..onTap = () => taps++;
      addTearDown(link.dispose);
      for (final registry in [
        DashronymRegistry({'SDK': 'Kit'}),
        DashronymRegistry.empty(),
      ]) {
        await tester.pumpWidget(
          testHost(
            Center(
              child: DashronymText.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Use ', semanticsLabel: 'Use our'),
                    const TextSpan(text: 'SDK '),
                    TextSpan(
                      text: 'docs',
                      semanticsLabel: 'documentation',
                      recognizer: link,
                    ),
                  ],
                ),
                semanticsLabel: 'Use our',
                registry: registry,
              ),
            ),
          ),
        );
        final nodes = tester.semantics.simulatedAccessibilityTraversal();
        expect(
          nodes.map((node) => node.label.trim()).where((s) => s.isNotEmpty),
          ['Use our', if (registry.isNotEmpty) 'SDK', 'documentation'],
        );
        tester.semantics.tap(find.semantics.byLabel('documentation'));
      }
      expect(taps, 2);
    },
  );

  testWidgets('a link made entirely of terms keeps its action and text', (
    tester,
  ) async {
    var taps = 0;
    final link = TapGestureRecognizer()..onTap = () => taps++;
    addTearDown(link.dispose);
    final registry = DashronymRegistry({'SDK': 'Kit', 'API': 'Interface'});
    for (final text in ['SDK', ' (SDK) ', 'SDK API']) {
      await tester.pumpWidget(
        testHost(
          Center(
            child: DashronymText.rich(
              TextSpan(
                text: text,
                recognizer: link,
                semanticsIdentifier: 'link',
              ),
              registry: registry,
            ),
          ),
        ),
      );
      final node = find.semantics.byLabel(text).evaluate().single;
      expect(node.identifier, 'link');
      expect(node.flagsCollection.isLink, isTrue);
      await tester.tap(find.byType(DashronymText));
      tester.semantics.tap(find.semantics.byLabel(text));
      await tester.pumpAndSettle();
      expect(find.byType(DashronymInline), findsNothing);
    }
    expect(taps, 6);
  });

  testWidgets('a mixed link keeps its prose action and term disclosure', (
    tester,
  ) async {
    var taps = 0;
    final link = TapGestureRecognizer()..onTap = () => taps++;
    addTearDown(link.dispose);
    await tester.pumpWidget(
      testHost(
        Center(
          child: DashronymText.rich(
            TextSpan(
              text: 'Read the (SDK)',
              recognizer: link,
              semanticsIdentifier: 'link',
            ),
            semanticsLabel: 'Documentation',
            registry: DashronymRegistry({'SDK': 'Kit'}),
          ),
        ),
      ),
    );
    final prose = find.semantics.byLabel('Read the ');
    expect(prose.evaluate().single.identifier, 'link');
    tester.semantics.tap(prose);
    final start = tester.getTopLeft(find.byType(DashronymText));
    await tester.tapAt(start + const Offset(4, 6));
    expect(taps, 2);
    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    expect(find.text('Kit'), findsOneWidget);
    expect(taps, 2);
  });

  testWidgets(
    'matched rich span keeps inherited locale, spellOut, and one identifier',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final source = TextSpan(
        locale: const Locale('fr'),
        spellOut: true,
        children: const [
          TextSpan(
            text: 'API',
            semanticsIdentifier: 'authored-api',
          ),
        ],
      );

      await tester.pumpWidget(
        TestWidgetsApp(
          home: TestPage(
            body: Text.rich(source).dashronyms(
              registry: DashronymRegistry({
                'API': 'Application Programming Interface',
              }),
              config: const DashronymConfig(enableBareAcronyms: true),
            ),
          ),
        ),
      );

      final inline = tester.widget<DashronymInline>(
        find.byType(DashronymInline),
      );
      expect(inline.locale, const Locale('fr'));
      expect(inline.spellOut, isTrue);
      expect(inline.semanticsIdentifier, 'authored-api');
      final inlineSemanticsFinder = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.identifier == 'authored-api',
      );
      expect(inlineSemanticsFinder, findsOneWidget);
      final inlineSemantics = tester.widget<Semantics>(inlineSemanticsFinder);
      expect(inlineSemantics.container, isTrue);
      expect(find.bySemanticsIdentifier('authored-api'), findsOneWidget);

      final node = tester.getSemantics(
        find.bySemanticsIdentifier('authored-api'),
      );
      expect(node.attributedLabel.string, 'API');
      expect(
        node.attributedLabel.attributes.whereType<SpellOutStringAttribute>(),
        hasLength(1),
      );
      expect(
        node.attributedLabel.attributes.whereType<LocaleStringAttribute>(),
        hasLength(1),
      );

      semantics.dispose();
    },
  );

  testWidgets('Text.dashronyms merges inherited style and bold text', (
    tester,
  ) async {
    final registry = DashronymRegistry({'SDK': 'Software Development Kit'});

    await tester.pumpWidget(
      TestWidgetsApp(
        home: MediaQuery(
          data: const MediaQueryData(boldText: true),
          child: DefaultTextStyle(
            style: const TextStyle(fontSize: 14),
            child: TestPage(
              body: const Text(
                'SDK launch successful',
              ).dashronyms(registry: registry),
            ),
          ),
        ),
      ),
    );

    await tester.pump();

    final richText = tester
        .widgetList<RichText>(find.byType(RichText))
        .singleWhere(
          (widget) => _walkSpans(widget.text).any(
            (span) => span is TextSpan && span.text == 'SDK',
          ),
        );
    expect(richText.text.style?.fontWeight, FontWeight.bold);
  });

  testWidgets('Text.dashronyms keeps explicit non-inherited style', (
    tester,
  ) async {
    final registry = DashronymRegistry({'SDK': 'Software Development Kit'});

    await tester.pumpWidget(
      TestWidgetsApp(
        home: TestPage(
          body: const Text(
            'SDK ready',
            style: TextStyle(inherit: false, fontSize: 22),
          ).dashronyms(registry: registry),
        ),
      ),
    );

    final richText = tester
        .widgetList<RichText>(find.byType(RichText))
        .singleWhere(
          (widget) => _walkSpans(widget.text).any(
            (span) => span is TextSpan && span.text == 'SDK',
          ),
        );
    expect(richText.text.style?.fontSize, 22);
  });
}
