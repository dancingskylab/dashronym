import 'package:dashronym/dashronym.dart';
import 'package:dashronym/src/dashronym_inline.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';

import 'support/dashronym_test_host.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('DashronymText keeps the text scaler and the original letters', (
    tester,
  ) async {
    final widget = DashronymText(
      'Our (SDK) is stable.',
      registry: DashronymRegistry({'SDK': 'Software Development Kit'}),
      config: const DashronymConfig(),
      theme: const DashronymTheme(),
      textScaler: const TextScaler.linear(1.5),
    );

    await tester.pumpWidget(TestWidgetsApp(home: TestPage(body: widget)));

    final richText = tester.widgetList<RichText>(find.byType(RichText)).first;
    final span = richText.text as TextSpan;

    expect(richText.textScaler, const TextScaler.linear(1.5));
    expect(
      span.toPlainText(includeSemanticsLabels: false),
      'Our SDK is stable.',
    );
    expect(span.children?.whereType<WidgetSpan>(), isEmpty);
  });

  testWidgets(
    'only changed controls rebuild and an open definition stays current',
    (tester) async {
      Future<void> render({
        String description = 'Kit',
        String identifier = 'sdk',
        DashronymTooltipBuilder? builder,
      }) async {
        await tester.pumpWidget(
          testHost(
            Center(
              child: DashronymText.rich(
                TextSpan(
                  children: [
                    TextSpan(text: 'SDK', semanticsIdentifier: identifier),
                    const TextSpan(text: ' and API'),
                  ],
                ),
                registry: DashronymRegistry({
                  'SDK': description,
                  'API': 'Interface',
                }),
                tooltipBuilder: builder,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      List<DashronymInline> controls() => tester
          .widgetList<DashronymInline>(find.byType(DashronymInline))
          .toList();

      await render();
      final initial = controls();
      await tester.tap(find.bySemanticsLabel('SDK'));
      await tester.pumpAndSettle();
      await render();
      expect(controls().first, same(initial.first));
      expect(find.text('Kit'), findsOneWidget);

      await render(description: 'Updated');
      expect(controls().last, same(initial.last));
      expect(find.text('Updated'), findsOneWidget);
      await render(description: 'Updated', identifier: 'new-sdk');
      expect(find.bySemanticsIdentifier('new-sdk'), findsOneWidget);
      expect(find.bySemanticsIdentifier('sdk'), findsNothing);
      var prefix = 'Custom';
      Widget card(BuildContext context, DashronymTooltipDetails details) =>
          Text('$prefix ${details.description}');
      await render(
        description: 'Updated',
        identifier: 'new-sdk',
        builder: card,
      );
      expect(find.text('Custom Updated'), findsOneWidget);
      prefix = 'Revised';
      await render(
        description: 'Updated',
        identifier: 'new-sdk',
        builder: card,
      );
      expect(find.text('Revised Updated'), findsOneWidget);
    },
  );

  testWidgets(
    'a large registry edit rebuilds only the affected term occurrences',
    (tester) async {
      final definitions = {
        for (var i = 0; i < 10000; i++) 'T$i': 'Definition $i',
      };
      // Each of 50 terms appears twice in separate spans.
      final paragraph = DashronymText.rich(
        TextSpan(
          children: [
            for (var i = 0; i < 100; i++) TextSpan(text: '(T${i % 50}) '),
          ],
        ),
      );
      Future<void> render() => tester.pumpWidget(
        testHost(
          DashronymScope(
            registry: DashronymRegistry(definitions),
            child: paragraph,
          ),
        ),
      );

      await render();
      expect(find.byType(DashronymInline), findsNWidgets(100));

      final rebuilt = <String>[];
      final previous = debugOnRebuildDirtyWidget;
      addTearDown(() => debugOnRebuildDirtyWidget = previous);
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        previous?.call(element, builtOnce);
        if (element.widget case DashronymInline(:final acronym)) {
          rebuilt.add(acronym);
        }
      };

      definitions['T9999'] = 'Outside this paragraph';
      await render();
      expect(rebuilt, isEmpty);

      definitions['T42'] = 'Revised';
      await render();
      expect(rebuilt, ['T42', 'T42']);
    },
  );

  testWidgets('a term follows its letters when an image loads in a fixed box', (
    tester,
  ) async {
    final imageWidth = ValueNotifier<double>(20);
    addTearDown(imageWidth.dispose);
    await tester.pumpWidget(
      testHost(
        Center(
          // Grid tiles, pages and fixed-height rows size their text like this.
          child: SizedBox(
            width: 400,
            height: 80,
            child: DashronymText.rich(
              TextSpan(
                children: [
                  WidgetSpan(
                    child: ValueListenableBuilder(
                      valueListenable: imageWidth,
                      builder: (_, width, _) =>
                          SizedBox(width: width, height: 9),
                    ),
                  ),
                  const TextSpan(text: ' The SDK'),
                ],
              ),
              registry: DashronymRegistry({'SDK': 'Kit'}),
            ),
          ),
        ),
      ),
    );
    imageWidth.value = 200;
    await tester.pumpAndSettle();
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText).first,
    );
    final letters = paragraph
        .getBoxesForSelection(
          const TextSelection(baseOffset: 6, extentOffset: 9),
        )
        .single
        .toRect()
        .shift(paragraph.localToGlobal(Offset.zero));
    final target = tester.getRect(find.byType(DashronymInline));
    expect(target.left, moreOrLessEquals(letters.left));
    expect(target.right, moreOrLessEquals(letters.right));
    await tester.tapAt(letters.center);
    await tester.pumpAndSettle();
    expect(find.text('Kit'), findsOneWidget);
  });

  testWidgets('standalone DashronymText coordinates its tooltips', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      TestWidgetsApp(
        home: TestPage(
          body: DashronymText(
            'Use (SDK) with the (API).',
            registry: DashronymRegistry({
              'SDK': 'Software Development Kit',
              'API': 'Application Programming Interface',
            }),
          ),
        ),
      ),
    );

    tester.semantics.tap(find.semantics.byLabel('SDK'));
    await tester.pumpAndSettle();
    expect(find.text('Software Development Kit'), findsOneWidget);

    tester.semantics.tap(find.semantics.byLabel('API'));
    await tester.pumpAndSettle();
    expect(find.text('Software Development Kit'), findsNothing);
    expect(find.text('Application Programming Interface'), findsOneWidget);

    semantics.dispose();
  });

  testWidgets(
    'DashronymText merges inherited style and honors semanticsLabel',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final registry = DashronymRegistry({'SDK': 'Software Development Kit'});

      await tester.pumpWidget(
        TestWidgetsApp(
          home: MediaQuery(
            data: const MediaQueryData(boldText: true),
            child: DefaultTextStyle(
              style: const TextStyle(fontSize: 12),
              child: TestPage(
                body: DashronymText(
                  'This SDK is powerful.',
                  registry: registry,
                  config: const DashronymConfig(enableBareAcronyms: true),
                  theme: const DashronymTheme(),
                  semanticsLabel: 'SDK definition label',
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();

      final richText = tester.widget<RichText>(find.byType(RichText).first);
      expect(richText.text.style?.fontWeight, FontWeight.bold);

      final semanticsNode = tester.getSemantics(
        find.bySemanticsLabel('SDK definition label'),
      );
      expect(semanticsNode.label, 'SDK definition label');
      final acronymNode = tester.getSemantics(
        find.bySemanticsLabel('SDK').first,
      );
      expect(acronymNode.flagsCollection.isButton, isTrue);

      semantics.dispose();
    },
  );

  testWidgets('DashronymText respects non-inherited style', (tester) async {
    await tester.pumpWidget(
      TestWidgetsApp(
        home: TestPage(
          body: DashronymText(
            'SDK docs',
            registry: DashronymRegistry({'SDK': 'Software Development Kit'}),
            style: const TextStyle(inherit: false, fontSize: 18),
            config: const DashronymConfig(enableBareAcronyms: false),
            theme: const DashronymTheme(),
          ),
        ),
      ),
    );

    final richText = tester.widget<RichText>(find.byType(RichText));
    expect(richText.text.style?.fontSize, 18);
  });

  testWidgets('term text and card each scale once', (
    tester,
  ) async {
    const referenceKey = ValueKey('reference');
    const tooltipReferenceKey = ValueKey('tooltip-reference');
    const tooltipKey = ValueKey('tooltip-probe');
    const style = TextStyle(fontSize: 20, height: 1);

    await tester.pumpWidget(
      TestWidgetsApp(
        home: MediaQuery(
          data: const MediaQueryData(
            textScaler: TextScaler.linear(2),
          ),
          child: TestPage(
            body: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    const Text('SDK', key: referenceKey, style: style),
                    DashronymText(
                      'SDK',
                      registry: DashronymRegistry({
                        'SDK': 'Software Development Kit',
                      }),
                      config: const DashronymConfig(
                        enableBareAcronyms: true,
                      ),
                      style: style,
                      textScaler: const TextScaler.linear(2),
                      tooltipBuilder: (context, details) {
                        return const ColoredBox(
                          color: Color(0xFFFFFFFF),
                          child: Text(
                            'A B',
                            key: tooltipKey,
                            style: style,
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const Text(
                  'A B',
                  key: tooltipReferenceKey,
                  style: style,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final mainRichTextFinder = find.descendant(
      of: find.byType(DashronymText),
      matching: find.byType(RichText),
    );
    final triggerTextFinder = find.descendant(
      of: find.byType(DashronymText),
      matching: find.bySemanticsLabel('SDK'),
    );
    expect(
      tester.getRect(triggerTextFinder).height,
      closeTo(tester.getRect(find.byKey(referenceKey)).height, 0.01),
    );

    final referenceRect = tester.getRect(find.byKey(referenceKey));
    final dashronymRect = tester.getRect(mainRichTextFinder);
    expect(dashronymRect.top, closeTo(referenceRect.top, 0.01));
    expect(dashronymRect.bottom, closeTo(referenceRect.bottom, 0.01));

    await tester.tap(triggerTextFinder);
    await tester.pumpAndSettle();
    expect(
      MediaQuery.textScalerOf(tester.element(find.byKey(tooltipKey))),
      const TextScaler.linear(2),
    );
    expect(
      tester.getSize(find.byKey(tooltipKey)).width,
      allOf(greaterThan(0), lessThanOrEqualTo(360)),
    );
    expect(
      tester.getSize(find.byKey(tooltipKey)).height,
      closeTo(
        tester.getSize(find.byKey(tooltipReferenceKey)).height,
        0.01,
      ),
    );
  });

  testWidgets(
    'Mixed text keeps explicit direction, locale and scaler',
    (tester) async {
      await tester.pumpWidget(
        TestWidgetsApp(
          home: MediaQuery(
            data: const MediaQueryData(
              textScaler: TextScaler.linear(2),
            ),
            child: TestPage(
              body: DashronymText(
                'Our SDK',
                registry: DashronymRegistry({
                  'SDK': 'Software Development Kit',
                }),
                config: const DashronymConfig(enableBareAcronyms: true),
                textScaler: const TextScaler.linear(1.5),
                textDirection: TextDirection.rtl,
                locale: const Locale('ar'),
              ),
            ),
          ),
        ),
      );

      final richText = tester
          .widgetList<RichText>(find.byType(RichText))
          .firstWhere((widget) => widget.text.toPlainText().contains('Our'));
      expect(richText.textScaler, const TextScaler.linear(1.5));
      expect(richText.textDirection, TextDirection.rtl);
      expect(richText.locale, const Locale('ar'));

      final inlineText = find.byType(DashronymInline);
      final inlineContext = tester.element(inlineText);
      final inlineWidget = tester.widget<DashronymInline>(inlineText);
      expect(richText.text.toPlainText(), 'Our SDK');
      expect(inlineWidget.locale, const Locale('ar'));
      expect(
        MediaQuery.textScalerOf(inlineContext),
        const TextScaler.linear(1.5),
      );
      expect(Directionality.of(inlineContext), TextDirection.rtl);
      expect(Localizations.localeOf(inlineContext), const Locale('ar'));
    },
  );

  testWidgets('DashronymText participates in selectable regions', (
    tester,
  ) async {
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    await tester.pumpWidget(
      TestWidgetsApp(
        home: SelectableRegion(
          focusNode: focusNode,
          selectionControls: emptyTextSelectionControls,
          child: DashronymText(
            'Our SDK is selectable.',
            registry: DashronymRegistry({
              'SDK': 'Software Development Kit',
            }),
            config: const DashronymConfig(enableBareAcronyms: true),
          ),
        ),
      ),
    );

    final richText = tester
        .widgetList<RichText>(find.byType(RichText))
        .firstWhere(
          (widget) => widget.text.toPlainText().contains('selectable'),
        );
    expect(richText.selectionRegistrar, isNotNull);
    expect(richText.selectionColor, isNotNull);
  });

  testWidgets(
    'explicit values override scope and app-wide theme fallbacks',
    (tester) async {
      final scopeRegistry = DashronymRegistry({
        'API': 'Scope definition',
      });
      final explicitRegistry = DashronymRegistry({
        'API': 'Explicit definition',
      });
      const appTheme = DashronymTheme(
        acronymStyle: TextStyle(color: Color(0xFFF44336)),
      );
      const scopeTheme = DashronymTheme(
        acronymStyle: TextStyle(color: Color(0xFF4CAF50)),
      );
      const explicitTheme = DashronymTheme(
        acronymStyle: TextStyle(color: Color(0xFF2196F3)),
      );

      await tester.pumpWidget(
        TestWidgetsApp(
          builder: (context, child) =>
              DashronymThemeScope(data: appTheme, child: child!),
          home: TestPage(
            body: Column(
              children: [
                DashronymScope(
                  registry: scopeRegistry,
                  config: const DashronymConfig(
                    enableBareAcronyms: true,
                  ),
                  theme: scopeTheme,
                  tooltipBuilder: (context, details) {
                    return Text(
                      details.description,
                      key: const ValueKey('scope-tooltip'),
                    );
                  },
                  child: Column(
                    children: [
                      const DashronymText(
                        'API',
                        key: ValueKey('scoped-text'),
                      ),
                      DashronymText(
                        'API',
                        key: const ValueKey('explicit-text'),
                        registry: explicitRegistry,
                        config: const DashronymConfig(
                          enableBareAcronyms: true,
                        ),
                        theme: explicitTheme,
                        tooltipBuilder: (context, details) {
                          return Text(
                            details.description,
                            key: const ValueKey('explicit-tooltip'),
                          );
                        },
                      ),
                      const DashronymText(
                        'API',
                        key: ValueKey('explicit-config-text'),
                        config: DashronymConfig(
                          enableBareAcronyms: false,
                        ),
                      ),
                    ],
                  ),
                ),
                DashronymText(
                  'API',
                  key: const ValueKey('app-theme-text'),
                  registry: scopeRegistry,
                  config: const DashronymConfig(
                    enableBareAcronyms: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      DashronymInline inlineFor(Key key) {
        return tester.widget<DashronymInline>(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(DashronymInline),
          ),
        );
      }

      expect(
        inlineFor(const ValueKey('scoped-text')).theme,
        same(scopeTheme),
      );
      expect(
        inlineFor(const ValueKey('scoped-text')).description,
        'Scope definition',
      );
      expect(
        inlineFor(const ValueKey('explicit-text')).theme,
        same(explicitTheme),
      );
      expect(
        inlineFor(const ValueKey('explicit-text')).description,
        'Explicit definition',
      );
      expect(
        inlineFor(const ValueKey('app-theme-text')).theme,
        same(appTheme),
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('explicit-config-text')),
          matching: find.byType(DashronymInline),
        ),
        findsNothing,
      );

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('scoped-text')),
          matching: find.bySemanticsLabel('API'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('scope-tooltip')), findsOneWidget);

      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('explicit-text')),
          matching: find.bySemanticsLabel('API'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('explicit-tooltip')), findsOneWidget);
    },
  );

  testWidgets('missing registry reports a focused FlutterError', (
    tester,
  ) async {
    await tester.pumpWidget(
      const TestWidgetsApp(
        home: TestPage(body: DashronymText('API')),
      ),
    );

    final error = tester.takeException();
    expect(error, isA<FlutterError>());
    expect(
      error.toString(),
      contains('DashronymText requires a DashronymRegistry'),
    );
    expect(error.toString(), contains('DashronymScope'));
  });
}
