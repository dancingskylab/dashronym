import 'package:dashronym/dashronym.dart';
import 'package:dashronym/src/dashronym_tooltip_card.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';

import 'support/dashronym_test_host.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a single-line host does not truncate the open definition', (
    tester,
  ) async {
    const description =
        'Software Development Kit.\nIncludes tools and libraries.';
    await tester.pumpWidget(
      testHost(
        DefaultTextStyle(
          style: hostTextStyle.copyWith(overflow: TextOverflow.ellipsis),
          maxLines: 1,
          child: DashronymText(
            'Use the (SDK).',
            registry: DashronymRegistry({'SDK': description}),
          ),
        ),
      ),
    );

    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();

    final definition = tester.renderObject<RenderParagraph>(
      find.text(description),
    );
    expect(definition.didExceedMaxLines, isFalse);
    expect(definition.maxLines, isNull);
    expect(definition.overflow, TextOverflow.clip);
  });

  testWidgets('DashronymTooltipCard decorates semantics and styles', (
    tester,
  ) async {
    final onClose = ValueNotifier(false);

    await tester.pumpWidget(
      TestWidgetsApp(
        localizationsDelegates: const [DashronymLocalizations.delegate],
        home: TestPage(
          body: DashronymTooltipCard(
            acronym: 'SDK',
            description: 'Software Development Kit',
            theme: const DashronymTheme(),
            onClose: () => onClose.value = true,
          ),
        ),
      ),
    );

    final semantics = tester.getSemantics(find.byType(DashronymTooltipCard));
    expect(semantics.label, 'Definition for SDK');
    expect(semantics.value, 'Software Development Kit');

    await tester.tap(find.byTooltip('Hide definition for SDK'));
    await tester.pump();
    expect(onClose.value, isTrue);
  });

  testWidgets('DashronymTooltipCard applies width constraints from theme', (
    tester,
  ) async {
    const theme = DashronymTheme(tooltipMinWidth: 180, tooltipMaxWidth: 220);

    await tester.pumpWidget(
      TestWidgetsApp(
        localizationsDelegates: const [DashronymLocalizations.delegate],
        home: TestPage(
          body: DashronymTooltipCard(
            acronym: 'API',
            description: 'Application Programming Interface',
            theme: theme,
            onClose: () {},
          ),
        ),
      ),
    );

    final constrainedBox = tester
        .widgetList<ConstrainedBox>(find.byType(ConstrainedBox))
        .firstWhere((box) => box.constraints.maxWidth.isFinite);
    expect(constrainedBox.constraints.minWidth, greaterThanOrEqualTo(180));
    expect(
      constrainedBox.constraints.maxWidth,
      greaterThanOrEqualTo(constrainedBox.constraints.minWidth),
    );
    expect(constrainedBox.constraints.maxWidth, lessThanOrEqualTo(360));
  });

  testWidgets('a narrow card keeps the definition and close action usable', (
    tester,
  ) async {
    var closed = false;
    await tester.pumpWidget(
      testHost(
        Center(
          child: DashronymTooltipCard(
            acronym: 'SDK',
            description: 'Software Development Kit',
            theme: const DashronymTheme(tooltipMaxWidth: 92),
            onClose: () => closed = true,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.text('Software Development Kit')).width,
      greaterThan(48),
    );
    await tester.tap(find.byTooltip('Hide definition for SDK'));
    expect(closed, isTrue);
  });

  testWidgets('DashronymTooltipCard expands when landscape is wide', (
    tester,
  ) async {
    await tester.pumpWidget(
      TestWidgetsApp(
        localizationsDelegates: const [DashronymLocalizations.delegate],
        home: MediaQuery(
          data: const MediaQueryData(size: Size(640, 360)),
          child: Center(
            child: SizedBox(
              width: 600,
              child: DashronymTooltipCard(
                acronym: 'SDK',
                description: 'Software Development Kit',
                theme: const DashronymTheme(),
                onClose: () {},
              ),
            ),
          ),
        ),
      ),
    );

    final card = tester.getSize(find.byType(DashronymTooltipCard));
    expect(card.width, inInclusiveRange(0, 600));
    expect(card.width, greaterThanOrEqualTo(320));
  });
}
