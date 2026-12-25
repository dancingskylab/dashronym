// This app's source runs unchanged against the release and the checkout.
import 'package:dashronym/dashronym.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

final _registry = DashronymRegistry({
  'SDK': 'Software Development Kit',
  'API': 'Application Programming Interface',
});

class _Strings extends DashronymLocalizations {
  _Strings(super.locale);

  @override
  String closeButtonTooltip(String acronym) => 'Dismiss $acronym';
}

class _Delegate extends LocalizationsDelegate<DashronymLocalizations> {
  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<DashronymLocalizations> load(Locale locale) =>
      SynchronousFuture(_Strings(locale));

  @override
  bool shouldReload(_Delegate old) => false;
}

Future<void> _open(WidgetTester tester, String term) async {
  await tester.tap(find.bySemanticsLabel(term));
  await tester.pumpAndSettle();
}

void main() {
  test('registries normalize keys and the last definition wins', () {
    const entries = {'SDK': 'Old', 'sdk': 'New'};
    final registry = DashronymRegistry.fromMapEntries(entries.entries);
    expect(registry, DashronymRegistry(entries));
    expect(registry['Sdk'], 'New');
    expect(registry.length, 1);
  });

  testWidgets('the first README example keeps all three cards reachable', (
    tester,
  ) async {
    final registry = DashronymRegistry({
      ..._registry.entries,
      'CLI': 'Command Line Interface',
    });
    final sentence = const Text(
      'Our (SDK) exposes a lightweight (API) for CLI tooling.',
    ).dashronyms(registry: registry);
    await tester.pumpWidget(TestWidgetsApp(home: Center(child: sentence)));

    // In 0.0.1, the last card's close button could land outside the window.
    for (final term in ['SDK', 'API', 'CLI']) {
      await _open(tester, term);
      final card = find.bySemanticsLabel('Definition for $term');
      expect(card, findsOneWidget);
      expect(find.text(registry[term]!), findsOneWidget);
      await tester.tap(find.byTooltip('Hide definition for $term'));
      await tester.pumpAndSettle();
      expect(card, findsNothing);
    }
  });

  testWidgets('the finders in the migration guide work in both versions', (
    tester,
  ) async {
    await tester.pumpWidget(
      TestWidgetsApp(
        home: Center(
          child: Row(
            children: [DashronymText('Install the SDK', registry: _registry)],
          ),
        ),
      ),
    );
    expect(find.semantics.byLabel(RegExp('Install')), findsOne);
    expect(
      find.ancestor(
        of: find.bySemanticsLabel('SDK'),
        matching: find.byType(Row),
      ),
      findsOneWidget,
    );
  });

  testWidgets('bare and marked terms share a scope and English fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      TestWidgetsApp(
        home: DashronymScope(
          registry: _registry,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const DashronymText('Use SDK'),
                const Text(' and (API)').dashronyms(),
              ],
            ),
          ),
        ),
      ),
    );
    await _open(tester, 'SDK');
    expect(find.byTooltip('Hide definition for SDK'), findsOneWidget);
    // A pointer tap outside the first card dismisses it. Activate the second
    // term through accessibility to exercise coordination between widgets.
    tester.semantics.tap(find.semantics.byLabel('API'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Hide definition for SDK'), findsNothing);
    expect(find.byTooltip('Hide definition for API'), findsOneWidget);
  });

  testWidgets('rich text keeps app interactions, options and translations', (
    tester,
  ) async {
    var taps = 0;
    final link = TapGestureRecognizer()..onTap = () => taps++;
    addTearDown(link.dispose);
    final span = TextSpan(text: 'Read the (SDK)', recognizer: link);
    final source = Text.rich(
      span,
      maxLines: 2,
      textScaler: const TextScaler.linear(1.5),
      hyphens: Hyphens.hidden,
    );
    final rich = source.dashronyms(registry: _registry) as DashronymText;
    expect(rich.inlineSpan, same(span));
    expect(rich.textScaler, source.textScaler);
    expect(rich.maxLines, 2);
    expect(rich.hyphens, Hyphens.hidden);
    for (final widget in [
      rich,
      DashronymText.rich(span, registry: _registry),
    ]) {
      await tester.pumpWidget(
        TestWidgetsApp(
          localizationsDelegates: [_Delegate()],
          home: Center(child: widget),
        ),
      );
      final start = tester.getTopLeft(find.byType(DashronymText));
      await tester.tapAt(start + const Offset(4, 6));
      await _open(tester, 'SDK');
      await tester.tap(find.byTooltip('Dismiss SDK'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Dismiss SDK'), findsNothing);
    }
    expect(taps, 2);
  });

  testWidgets('custom cards receive the nearest or explicit theme and close', (
    tester,
  ) async {
    const inherited = DashronymTheme(
      cardWidth: 240,
      hoverHideDelay: Duration.zero,
      cardColor: Color(0xFF003366),
    );
    final explicit = inherited.copyWith(
      cardWidth: 200,
      clearCardColor: true,
      hoverHideDelay: null,
    );
    expect(explicit, const DashronymTheme(cardWidth: 200));
    Widget card(BuildContext context, DashronymTooltipDetails details) {
      return GestureDetector(
        onTap: details.hideTooltip,
        child: Text(
          '${details.acronym} ${details.description} ${details.theme.cardWidth}',
        ),
      );
    }

    await tester.pumpWidget(
      TestWidgetsApp(
        home: DashronymScope(
          registry: _registry,
          config: const DashronymConfig(enableBareAcronyms: false),
          theme: const DashronymTheme(cardWidth: 300),
          tooltipBuilder: card,
          child: DashronymThemeScope(
            data: inherited,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const DashronymText('SDK and (API)'),
                  const Text('SDK').dashronyms(
                    config: const DashronymConfig(),
                    theme: explicit,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    for (final (term, width) in [('API', 240.0), ('SDK', 200.0)]) {
      await _open(tester, term);
      final content = find.text('$term ${_registry[term]} $width');
      await tester.tap(content);
      await tester.pumpAndSettle();
      expect(content, findsNothing);
    }
  });
}
