import 'dart:ui' as ui;

import 'package:dashronym/dashronym.dart';
import 'package:dashronym/src/dashronym_inline.dart';
import 'package:dashronym/src/dashronym_parser.dart' show DashronymAcronymSpan;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashronym_test_host.dart';

final _terms = DashronymRegistry({
  'SDK': 'Software Development Kit',
  'API': 'Application Programming Interface',
  'ABC DEF': 'Two parts',
});

const _style = TextStyle(
  color: Color(0xFF000000),
  fontSize: 14,
  height: 1,
  letterSpacing: 0,
);

Widget _host(Widget child, {TextStyle style = _style}) => TestWidgetsApp(
  textStyle: style,
  home: Center(child: child),
);

RenderParagraph _paragraph(WidgetTester tester, [Finder? within]) =>
    tester.renderObject<RenderParagraph>(
      find
          .descendant(
            of: within ?? find.byType(DashronymText),
            matching: find.byType(RichText),
          )
          .first,
    );

List<Rect> _lettersOf(WidgetTester tester, String word) {
  final paragraph = _paragraph(tester);
  final start = paragraph.text
      .toPlainText(includeSemanticsLabels: false)
      .indexOf(word);
  final origin = paragraph.localToGlobal(Offset.zero);
  return [
    for (final box in paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + word.length),
    ))
      box.toRect().shift(origin),
  ];
}

/// The background behind [acronym]'s letters as 32-bit ARGB, or null when
/// it has none. A [Paint] keeps its color in single precision.
int? _termBackground(WidgetTester tester, String acronym) {
  Color? background;
  _paragraph(tester).text.visitChildren((span) {
    if (span is DashronymAcronymSpan && span.trigger.acronym == acronym) {
      background = span.style?.background?.color ?? span.style?.backgroundColor;
      return false;
    }
    return true;
  });
  return background?.toARGB32();
}

/// Counts layouts of the render object around the text.
class _LayoutCounter extends SingleChildRenderObjectWidget {
  const _LayoutCounter({required this.onLayout, super.child});

  final VoidCallback onLayout;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLayoutCounter(onLayout);
}

class _RenderLayoutCounter extends RenderProxyBox {
  _RenderLayoutCounter(this.onLayout);

  final VoidCallback onLayout;

  @override
  void performLayout() {
    onLayout();
    super.performLayout();
  }
}

List<SemanticsNode> _stops(WidgetTester tester) =>
    tester.semantics.simulatedAccessibilityTraversal().toList();

List<String> _labels(WidgetTester tester) => [
  for (final node in _stops(tester)) node.label.trim(),
];

Future<TestGesture> _mouseOver(WidgetTester tester, Offset at) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  await mouse.moveTo(at);
  await tester.pump();
  return mouse;
}

Future<void> _tab(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pumpAndSettle();
}

MouseCursor? get _cursor =>
    RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);

void main() {
  group('reading', () {
    testWidgets('prose keeps its direction', (tester) async {
      await tester.pumpWidget(
        _host(
          DashronymText(
            'استخدم SDK الآن',
            registry: _terms,
            textDirection: TextDirection.rtl,
          ),
        ),
      );
      expect(
        [for (final node in _stops(tester)) node.textDirection],
        List.filled(3, TextDirection.rtl),
      );
    });

    testWidgets('prose keeps its language and spell-out', (tester) async {
      await tester.pumpWidget(
        _host(
          DashronymText.rich(
            const TextSpan(
              children: [
                TextSpan(text: 'SDK '),
                TextSpan(text: 'bonjour ', locale: Locale('fr')),
                TextSpan(text: 'XYZ', spellOut: true),
              ],
            ),
            registry: _terms,
          ),
        ),
      );
      final attributes = [
        for (final node in _stops(tester).skip(1))
          ...node.attributedLabel.attributes,
      ];
      expect(
        [
          for (final a in attributes.whereType<LocaleStringAttribute>())
            a.locale,
        ],
        contains(const Locale('fr')),
      );
      expect(attributes.whereType<SpellOutStringAttribute>(), hasLength(1));
    });

    testWidgets('a screen reader can be switched off and on', (tester) async {
      await tester.pumpWidget(
        _host(DashronymText('Use SDK now', registry: _terms)),
      );
      for (var i = 0; i < 2; i++) {
        final semantics = tester.ensureSemantics();
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(_labels(tester), ['Use', 'SDK', 'now']);
        semantics.dispose();
        await tester.pump();
      }
    }, semanticsEnabled: false);

    testWidgets('adjacent terms have no blank stop between them', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(DashronymText('SDK API (SDK)', registry: _terms)),
      );
      expect(_labels(tester), ['SDK', 'API', 'SDK']);
    });

    testWidgets('prose cut off by maxLines is not read', (tester) async {
      await tester.pumpWidget(
        _host(
          DashronymText(
            'SDK\nand then the API needs more words',
            registry: _terms,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(_labels(tester), ['SDK']);
    });

    testWidgets('a prose stop covers every line and stays in bounds', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 200,
            child: DashronymText(
              'SDK lets you build many kinds of apps for phones and desktops',
              registry: _terms,
            ),
          ),
        ),
      );
      final size = tester.getSize(find.byType(DashronymText));
      expect(size.height, greaterThan(28));
      expect(_stops(tester).last.rect.height, size.height);

      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 100,
            child: DashronymText(
              'SDK is a long story then API and more',
              registry: _terms,
              softWrap: false,
              overflow: TextOverflow.clip,
            ),
          ),
        ),
      );
      expect(_labels(tester), ['SDK', 'is a long story then']);
      expect(_stops(tester).last.rect.width, lessThanOrEqualTo(58));
    });

    testWidgets('off-screen prose is hidden and scrolls into view', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          SizedBox(
            height: 100,
            child: ListView(
              controller: controller,
              children: [
                const SizedBox(height: 130),
                DashronymText('Read the SDK guide', registry: _terms),
                const SizedBox(height: 300),
              ],
            ),
          ),
        ),
      );
      final node = find.semantics.byLabel(RegExp('Read the')).evaluate().single;
      expect(node.flagsCollection.isHidden, isTrue);
      node.owner!.performAction(node.id, SemanticsAction.showOnScreen);
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(0));
    });

    testWidgets('links beside a term keep their role and actions', (
      tester,
    ) async {
      final tap = TapGestureRecognizer()..onTap = () {};
      final twice = DoubleTapGestureRecognizer()..onDoubleTap = () {};
      final hold = LongPressGestureRecognizer()..onLongPress = () {};
      for (final recognizer in [tap, twice, hold]) {
        addTearDown(recognizer.dispose);
      }
      await tester.pumpWidget(
        _host(
          DashronymText.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'SDK '),
                TextSpan(text: 'tap', recognizer: tap),
                const TextSpan(text: ' '),
                TextSpan(text: 'double', recognizer: twice),
                const TextSpan(text: ' '),
                TextSpan(text: 'hold', recognizer: hold),
              ],
            ),
            registry: _terms,
          ),
        ),
      );
      SemanticsData data(String label) =>
          find.semantics.byLabel(label).evaluate().single.getSemanticsData();
      for (final label in ['tap', 'double']) {
        expect(data(label).flagsCollection.isLink, isTrue, reason: label);
        expect(data(label).hasAction(SemanticsAction.tap), isTrue);
      }
      expect(data('hold').hasAction(SemanticsAction.longPress), isTrue);
    });
  });

  group('geometry', () {
    testWidgets('a tall inline widget does not stretch the term hit area', (
      tester,
    ) async {
      for (final alignment in [
        PlaceholderAlignment.bottom,
        PlaceholderAlignment.top,
      ]) {
        await tester.pumpWidget(
          _host(
            DashronymText.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'SDK'),
                  WidgetSpan(
                    alignment: alignment,
                    child: const SizedBox(width: 10, height: 120),
                  ),
                ],
              ),
              registry: _terms,
              textScaler: const TextScaler.linear(2),
            ),
          ),
        );
        final letters = _lettersOf(tester, 'SDK').single;
        final blank = alignment == PlaceholderAlignment.bottom
            ? letters.topCenter - const Offset(0, 40)
            : letters.bottomCenter + const Offset(0, 40);
        expect(
          tester.getRect(find.byType(DashronymText)).contains(blank),
          isTrue,
        );
        await tester.tapAt(blank);
        await tester.pumpAndSettle();
        expect(find.text(_terms['SDK']!), findsNothing);
        await tester.tapAt(letters.center);
        await tester.pumpAndSettle();
        expect(find.text(_terms['SDK']!), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    });

    for (final (name, lead) in [
      ('emoji', const TextSpan(text: '📖📖📖📖')),
      (
        'embedded widgets',
        TextSpan(
          children: List.filled(
            4,
            const WidgetSpan(child: SizedBox.square(dimension: 14)),
          ),
        ),
      ),
    ]) {
      testWidgets('a control sits on its letters after $name', (tester) async {
        await tester.pumpWidget(
          _host(
            DashronymText.rich(
              TextSpan(
                children: [
                  lead,
                  const TextSpan(text: ' SDK now'),
                ],
              ),
              registry: _terms,
            ),
          ),
        );
        final letters = _lettersOf(tester, 'SDK').single;
        final control = tester.getRect(find.byType(DashronymInline));
        expect(control.left, moreOrLessEquals(letters.left));
        expect(control.right, moreOrLessEquals(letters.right));
      });
    }

    testWidgets('a baseline-aligned embedded widget lays out', (tester) async {
      await tester.pumpWidget(
        _host(
          DashronymText.rich(
            const TextSpan(
              children: [
                TextSpan(text: 'SDK '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: Text('beta'),
                ),
              ],
            ),
            registry: _terms,
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('beta'), findsOneWidget);
    });

    testWidgets('a term that is cut off has no control', (tester) async {
      await tester.pumpWidget(
        _host(
          DashronymText(
            'SDK\nAPI',
            registry: _terms,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
      expect(find.byType(DashronymInline), findsOneWidget);

      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 100,
            child: DashronymText(
              'Some long words then SDK',
              registry: _terms,
              softWrap: false,
              overflow: TextOverflow.clip,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(DashronymInline), findsNothing);
    });

    testWidgets('a term works in a baseline-aligned row', (tester) async {
      await tester.pumpWidget(
        _host(
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Text('Big', style: TextStyle(fontSize: 40)),
              DashronymText('SDK', registry: _terms),
            ],
          ),
        ),
      );
      final row = tester.renderObject<RenderBox>(find.byType(Row));
      expect(row.getDryLayout(row.constraints), row.size);
    });

    testWidgets('a wrapped term stays tappable after the window widens', (
      tester,
    ) async {
      for (final width in [112.0, 400.0]) {
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: width,
              child: DashronymText('See (ABC DEF) now', registry: _terms),
            ),
          ),
        );
      }
      final letters = _lettersOf(tester, 'ABC DEF').single;
      await tester.tapAt(letters.centerRight - const Offset(4, 0));
      await tester.pumpAndSettle();
      expect(find.text('Two parts'), findsOneWidget);
    });

    testWidgets('the focus highlight sits behind the term and only there', (
      tester,
    ) async {
      const yellow = Color(0xFFFFFF00);
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 112,
            child: RepaintBoundary(
              child: ColoredBox(
                color: const Color(0xFFFFFFFF),
                child: DashronymText(
                  'Se (ABC DEF) now',
                  registry: _terms,
                  style: const TextStyle(height: 2),
                  theme: const DashronymTheme(acronymFocusColor: yellow),
                  tooltipBuilder: (_, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      );
      await _tab(tester);
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find
            .ancestor(
              of: find.byType(DashronymText),
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      final image = (await tester.runAsync(boundary.toImage))!;
      addTearDown(image.dispose);
      final bytes = (await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
      ))!;
      Color at(Offset global) {
        final p = boundary.globalToLocal(global);
        final i = (p.dy.floor() * image.width + p.dx.floor()) * 4;
        return Color.fromARGB(
          bytes.getUint8(i + 3),
          bytes.getUint8(i),
          bytes.getUint8(i + 1),
          bytes.getUint8(i + 2),
        );
      }

      final term = _lettersOf(tester, 'ABC').single;
      final prose = _lettersOf(tester, 'Se').single;
      expect(at(term.center), const Color(0xFF000000), reason: 'letters');
      expect(at(term.topCenter - const Offset(0, 4)), yellow);
      expect(
        at(prose.topCenter - const Offset(0, 4)),
        const Color(0xFFFFFFFF),
        reason: 'prose beside the term',
      );
    });

    testWidgets("the focus highlight tints the term's own background", (
      tester,
    ) async {
      const marker = Color(0xFFFFEB3B);
      const tint = Color(0x40000000);
      for (final style in [
        const TextStyle(backgroundColor: marker),
        TextStyle(background: Paint()..color = marker),
      ]) {
        await tester.pumpWidget(
          _host(
            DashronymText.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Use '),
                  TextSpan(text: 'SDK', style: style),
                ],
              ),
              registry: _terms,
              theme: const DashronymTheme(acronymFocusColor: tint),
              tooltipBuilder: (_, _) => const SizedBox.shrink(),
            ),
          ),
        );
        expect(_termBackground(tester, 'SDK'), marker.toARGB32());
        await _tab(tester);
        expect(
          _termBackground(tester, 'SDK'),
          Color.alphaBlend(tint, marker).toARGB32(),
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        expect(_termBackground(tester, 'SDK'), marker.toARGB32());
      }
    });
  });

  group('updates', () {
    testWidgets('the focus highlight follows a moved term until removal', (
      tester,
    ) async {
      const yellow = Color(0xFFFFFF00);
      Future<void> show(String text, List<String> acronyms) async {
        await tester.pumpWidget(
          _host(
            DashronymText(
              text,
              registry: DashronymRegistry({
                for (final acronym in acronyms) acronym: 'Definition',
              }),
              theme: const DashronymTheme(acronymFocusColor: yellow),
              tooltipBuilder: (_, _) => const SizedBox.shrink(),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show('Use SDK and API', ['SDK', 'API']);
      await _tab(tester);
      final focus = FocusManager.instance.primaryFocus;
      expect(_termBackground(tester, 'SDK'), yellow.toARGB32());

      await show('Use the SDK and API', ['SDK', 'API']);
      expect(FocusManager.instance.primaryFocus, same(focus));
      expect(_termBackground(tester, 'SDK'), yellow.toARGB32());
      expect(_termBackground(tester, 'API'), isNull);

      await show('Use the SDK and API', ['API']);
      await show('Use SDK and API', ['SDK', 'API']);
      expect(_termBackground(tester, 'SDK'), isNull);
    });

    testWidgets('an earlier edit keeps the second occurrence open', (
      tester,
    ) async {
      Future<void> show(int files) async {
        await tester.pumpWidget(
          _host(
            DashronymText('SDK and $files files use the SDK', registry: _terms),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(9);
      final second = find.byType(DashronymInline).last;
      await tester.tap(second);
      await tester.pumpAndSettle();
      final state = tester.state(second);
      expect(find.text(_terms['SDK']!), findsOneWidget);
      await show(10);
      expect(find.text(_terms['SDK']!), findsOneWidget);
      expect(tester.state(second), same(state));
      final order = FocusTraversalOrder.of(tester.element(second));
      expect(
        (order as NumericFocusOrder).order,
        'SDK and 10 files use the '.length,
      );
    });

    testWidgets('moving focus between terms lays out nothing around them', (
      tester,
    ) async {
      var layouts = 0;
      final rebuilt = <String>{};
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget case DashronymInline(:final acronym)) {
          rebuilt.add(acronym);
        }
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      for (final background in [null, const Color(0xFFFFFFFF)]) {
        await tester.pumpWidget(
          _host(
            _LayoutCounter(
              onLayout: () => layouts++,
              child: DashronymText(
                'Install the SDK before you call the API.',
                registry: _terms,
                style: TextStyle(backgroundColor: background),
                tooltipBuilder: (_, details) => Text(details.description),
              ),
            ),
          ),
        );
        final paragraph = _paragraph(tester);
        for (final (key, terms) in [
          (LogicalKeyboardKey.tab, {'SDK'}),
          (LogicalKeyboardKey.escape, {'SDK'}),
          (LogicalKeyboardKey.tab, {'SDK', 'API'}),
          (LogicalKeyboardKey.escape, {'API'}),
        ]) {
          final reason = '${key.debugName} to $terms on $background';
          final constraints = paragraph.constraints;
          layouts = 0;
          rebuilt.clear();
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
          expect(layouts, 0, reason: reason);
          expect(paragraph.constraints, same(constraints), reason: reason);
          // Only the terms that gain or lose focus build again.
          expect(rebuilt.difference(terms), isEmpty, reason: reason);
        }
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('the card follows a change of text color', (tester) async {
      Future<double> surface(Color text) async {
        await tester.pumpWidget(
          _host(
            DashronymText(
              'Use SDK',
              registry: _terms,
              style: TextStyle(color: text),
            ),
          ),
        );
        await tester.tap(find.bySemanticsLabel('SDK'));
        await tester.pumpAndSettle();
        final card = tester.widget<PhysicalShape>(
          find.descendant(
            of: find.bySemanticsLabel('Definition for SDK'),
            matching: find.byType(PhysicalShape),
          ),
        );
        await tester.tap(find.byTooltip('Hide definition for SDK'));
        await tester.pumpAndSettle();
        return card.color.computeLuminance();
      }

      expect(await surface(const Color(0xFF000000)), greaterThan(0.5));
      expect(await surface(const Color(0xFFFFFFFF)), lessThan(0.5));
    });

    testWidgets('removing a custom builder restores the stock card', (
      tester,
    ) async {
      for (final builder in <DashronymTooltipBuilder?>[
        (_, _) => const Text('custom'),
        null,
      ]) {
        await tester.pumpWidget(
          _host(
            DashronymText('Use SDK', registry: _terms, tooltipBuilder: builder),
          ),
        );
      }
      await tester.tap(find.bySemanticsLabel('SDK'));
      await tester.pumpAndSettle();
      expect(find.text('custom'), findsNothing);
      expect(find.bySemanticsLabel('Definition for SDK'), findsOneWidget);
    });

    testWidgets('hover follows the theme', (tester) async {
      Future<void> pump(DashronymTheme theme) => tester.pumpWidget(
        _host(DashronymText('Use SDK', registry: _terms, theme: theme)),
      );
      const soon = Duration(milliseconds: 10);

      await pump(const DashronymTheme(hoverShowDelay: Duration(minutes: 1)));
      await pump(
        const DashronymTheme(enableHover: false, hoverShowDelay: soon),
      );
      final mouse = await _mouseOver(
        tester,
        _lettersOf(tester, 'SDK').single.center,
      );
      expect(_cursor, SystemMouseCursors.click);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.text('Software Development Kit'), findsNothing);

      await mouse.moveTo(Offset.zero);
      await pump(const DashronymTheme(hoverShowDelay: soon));
      await mouse.moveTo(_lettersOf(tester, 'SDK').single.center);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Software Development Kit'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the card title does not inherit an underline', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          DashronymText('Use SDK', registry: _terms),
          style: _style.copyWith(decoration: TextDecoration.underline),
        ),
      );
      await tester.tap(find.bySemanticsLabel('SDK'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.text('SDK')).style?.decoration,
        TextDecoration.none,
      );
    });

    testWidgets('a tall custom card scrolls', (tester) async {
      await tester.pumpWidget(
        _host(
          DashronymText(
            'Use SDK',
            registry: _terms,
            tooltipBuilder: (_, _) => const SizedBox(width: 200, height: 2000),
          ),
        ),
      );
      await tester.tap(find.bySemanticsLabel('SDK'));
      await tester.pumpAndSettle();
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position
            .maxScrollExtent,
        greaterThan(0),
      );
    });
  });

  group('authored options', () {
    testWidgets('layout options match Text', (tester) async {
      const behavior = TextHeightBehavior(applyHeightToFirstAscent: false);
      const style = TextStyle(overflow: TextOverflow.fade);
      const plain = ValueKey('Text'), styled = ValueKey('DashronymText');
      await tester.pumpWidget(
        _host(
          Column(
            children: [
              const Text(
                'Use SDK',
                key: plain,
                softWrap: false,
                textAlign: TextAlign.end,
                textWidthBasis: TextWidthBasis.longestLine,
                textHeightBehavior: behavior,
                style: style,
              ),
              DashronymText(
                'Use SDK',
                key: styled,
                registry: _terms,
                softWrap: false,
                textAlign: TextAlign.end,
                textWidthBasis: TextWidthBasis.longestLine,
                textHeightBehavior: behavior,
                style: style,
              ),
            ],
          ),
        ),
      );
      List<Object?> options(Key key) {
        final p = _paragraph(tester, find.byKey(key));
        return [
          p.softWrap,
          p.textAlign,
          p.textWidthBasis,
          p.textHeightBehavior,
          p.overflow,
        ];
      }

      expect(options(styled), options(plain));
    });

    for (final (name, span) in [
      (
        'shares its text with a term',
        (PointerEnterEventListener enter, PointerExitEventListener exit) =>
            TextSpan(
              text: 'Docs (SDK)',
              semanticsIdentifier: 'docs',
              locale: const Locale('fr'),
              spellOut: true,
              mouseCursor: SystemMouseCursors.help,
              onEnter: enter,
              onExit: exit,
            ),
      ),
      (
        'has a child with a term',
        (PointerEnterEventListener enter, PointerExitEventListener exit) =>
            TextSpan(
              text: 'Docs ',
              semanticsIdentifier: 'docs',
              locale: const Locale('fr'),
              spellOut: true,
              mouseCursor: SystemMouseCursors.help,
              onEnter: enter,
              onExit: exit,
              children: const [TextSpan(text: '(SDK)')],
            ),
      ),
    ]) {
      testWidgets('a span that $name keeps its metadata', (tester) async {
        var entered = 0, exited = 0;
        await tester.pumpWidget(
          _host(
            DashronymText.rich(
              span((_) => entered++, (_) => exited++),
              registry: _terms,
            ),
          ),
        );
        final stops = _stops(tester);
        expect(_labels(tester), ['Docs', 'SDK']);
        expect(stops.first.identifier, 'docs');
        expect(stops.last.identifier, isEmpty);
        final List<StringAttribute> attributes =
            stops.first.attributedLabel.attributes;
        expect(attributes.whereType<LocaleStringAttribute>(), hasLength(1));
        expect(attributes.whereType<SpellOutStringAttribute>(), hasLength(1));

        final mouse = await _mouseOver(
          tester,
          _lettersOf(tester, 'Docs').single.center,
        );
        expect(_cursor, SystemMouseCursors.help);
        expect((entered, exited), (1, 0));
        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect((entered, exited), (1, 1));
      });
    }

    testWidgets('children of a matched parent keep its language', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          DashronymText.rich(
            const TextSpan(
              text: 'SDK',
              locale: Locale('fr'),
              spellOut: true,
              children: [TextSpan(text: ' bonjour')],
            ),
            registry: _terms,
          ),
        ),
      );
      final attributes = _stops(tester).last.attributedLabel.attributes;
      expect(attributes.whereType<LocaleStringAttribute>(), hasLength(1));
      expect(attributes.whereType<SpellOutStringAttribute>(), hasLength(1));
    });

    testWidgets('term letters use the authored language', (tester) async {
      await tester.pumpWidget(
        _host(
          DashronymText.rich(
            const TextSpan(
              text: 'x ',
              children: [TextSpan(text: '(SDK)', locale: Locale('ja'))],
            ),
            registry: _terms,
          ),
        ),
      );
      Locale? locale;
      _paragraph(tester).text.visitChildren((span) {
        if (span is TextSpan && span.text == 'SDK') locale = span.locale;
        return true;
      });
      expect(locale, const Locale('ja'));
    });

    testWidgets('maxLen applies inside markers', (tester) async {
      await tester.pumpWidget(
        _host(
          DashronymText(
            '(ABCDEFGHIJ) (ABCDEFGHIJK)',
            registry: DashronymRegistry({
              'ABCDEFGHIJ': 'ten',
              'ABCDEFGHIJK': 'eleven',
            }),
          ),
        ),
      );
      expect(_paragraph(tester).text.toPlainText(), 'ABCDEFGHIJ (ABCDEFGHIJK)');
    });
  });

  group('interaction', () {
    final registry = DashronymRegistry({'SDK': 'Kit'});
    final card = find.text('Kit');
    Widget host({DashronymTheme? theme}) => testHost(
      Center(
        child: DashronymText('Use SDK now', registry: registry, theme: theme),
      ),
    );

    testWidgets('resizing the window closes the card', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(800, 600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host());
      await tester.tap(find.bySemanticsLabel('SDK'));
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
      tester.view.physicalSize = const Size(700, 600);
      await tester.pumpAndSettle();
      expect(card, findsNothing);
    });

    testWidgets('hover opens and closes the card', (tester) async {
      await tester.pumpWidget(host());
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      for (final (at, matcher) in [
        (tester.getCenter(find.bySemanticsLabel('SDK')), findsOneWidget),
        (Offset.zero, findsNothing),
      ]) {
        await mouse.moveTo(at);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(card, matcher);
      }
    });

    testWidgets('Enter, Space and Escape work on a focused term', (
      tester,
    ) async {
      await tester.pumpWidget(host());
      for (final (key, matcher) in [
        (LogicalKeyboardKey.tab, findsOneWidget),
        (LogicalKeyboardKey.escape, findsNothing),
        (LogicalKeyboardKey.enter, findsOneWidget),
        (LogicalKeyboardKey.enter, findsNothing),
        (LogicalKeyboardKey.space, findsOneWidget),
        (LogicalKeyboardKey.escape, findsNothing),
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        expect(card, matcher, reason: key.debugName);
      }
    });

    testWidgets('a card removed under the pointer lets the next hover end', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(800, 600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host());
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      Future<void> move(Offset to) async {
        await mouse.moveTo(to);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }

      await move(tester.getCenter(find.bySemanticsLabel('SDK')));
      await move(tester.getCenter(card));
      tester.view.physicalSize = const Size(780, 600);
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      await move(Offset.zero);
      await move(tester.getCenter(find.bySemanticsLabel('SDK')));
      expect(card, findsOneWidget);
      await move(Offset.zero);
      expect(card, findsNothing);
    });

    testWidgets('moving on during the fade keeps focus and the announcement', (
      tester,
    ) async {
      final next = FocusNode(debugLabel: 'next');
      addTearDown(next.dispose);
      await tester.pumpWidget(
        testHost(
          MediaQuery(
            data: const MediaQueryData(supportsAnnounce: true),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DashronymText('Use SDK now', registry: registry),
                  Focus(focusNode: next, child: const Text('Next')),
                ],
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      await tester.pump(const Duration(seconds: 1));
      tester.takeAnnouncements();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 30));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(next.hasPrimaryFocus, isTrue);
      expect(tester.takeAnnouncements().map((event) => event.message), [
        'Closed definition for SDK.',
      ]);
    });
  });
}
