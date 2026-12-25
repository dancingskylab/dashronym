@TestOn('vm')
library;

import 'dart:ui' show Tristate;

import 'package:dashronym/dashronym.dart';
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashronym_test_host.dart';

const _boundary = ValueKey('paragraph');
const _white = Color(0xFFFFFFFF);
const _black = Color(0xFF000000);
const _red = Color(0xFFFF0000);
const _yellow = Color(0xFFFFFF00);

Future<ByteData> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundary),
  );
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData();
    image.dispose();
    return bytes;
  });
  return bytes!;
}

void main() {
  testWidgets('an inherited background still looks like styled Flutter text', (
    tester,
  ) async {
    const style = TextStyle(
      color: _black,
      backgroundColor: _white,
      fontSize: 14,
      height: 1.5,
      letterSpacing: 0,
    );
    const term = TextStyle(
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
    );
    Future<ByteData> render(Widget child) async {
      await tester.pumpWidget(
        testHost(
          Center(
            child: SizedBox(
              width: 112,
              child: RepaintBoundary(key: _boundary, child: child),
            ),
          ),
        ),
      );
      return await _pixels(tester);
    }

    final reference = await render(
      const Text.rich(
        TextSpan(
          text: 'See ',
          children: [
            TextSpan(text: 'AB CD', style: term),
            TextSpan(text: ' now'),
          ],
        ),
        style: style,
      ),
    );
    final actual = await render(
      DashronymText(
        'See (AB CD) now',
        registry: DashronymRegistry({'AB CD': 'Two parts'}),
        style: style,
      ),
    );
    expect(actual.buffer.asUint8List(), reference.buffer.asUint8List());
  });

  for (final (name, background, beside) in [
    (
      'a tall icon',
      const TextStyle(backgroundColor: _yellow),
      const WidgetSpan(child: SizedBox(width: 10, height: 48)),
    ),
    (
      'a larger word',
      const TextStyle(backgroundColor: _yellow),
      const TextSpan(text: 'Big', style: TextStyle(fontSize: 40)),
    ),
    (
      'a gradient',
      TextStyle(
        background: Paint()
          ..shader = const LinearGradient(
            colors: [_yellow, _red],
          ).createShader(const Rect.fromLTWH(0, 0, 200, 60)),
      ),
      const TextSpan(text: 'Big', style: TextStyle(fontSize: 40)),
    ),
    (
      'text that fades out',
      const TextStyle(backgroundColor: _yellow),
      const TextSpan(text: ' and a long line that does not fit in the box'),
    ),
  ]) {
    testWidgets('a term background matches Flutter text beside $name', (
      tester,
    ) async {
      const weight = TextStyle(fontWeight: FontWeight.w600);
      TextSpan sample(String term) => TextSpan(
        children: [
          const TextSpan(text: 'Use the '),
          TextSpan(text: term, style: weight.merge(background)),
          beside,
        ],
      );
      Future<ByteData> render(Widget text) async {
        await tester.pumpWidget(
          testHost(
            Center(
              child: SizedBox(
                width: 200,
                child: RepaintBoundary(key: _boundary, child: text),
              ),
            ),
          ),
        );
        return await _pixels(tester);
      }

      final softWrap = name != 'text that fades out';
      final reference = await render(
        Text.rich(
          sample('SDK'),
          softWrap: softWrap,
          overflow: TextOverflow.fade,
        ),
      );
      final actual = await render(
        DashronymText.rich(
          // Keep the two styles adjacent even when the next word is Latin.
          sample('(SDK)'),
          softWrap: softWrap,
          overflow: TextOverflow.fade,
          registry: DashronymRegistry({'SDK': 'Kit'}),
          theme: const DashronymTheme(underline: false),
        ),
      );
      expect(find.bySemanticsLabel('SDK'), findsOneWidget);
      expect(actual.buffer.asUint8List(), reference.buffer.asUint8List());
    });
  }

  for (final (name, style, direction, scale, highContrast) in [
    ('transparent', const TextStyle(), TextDirection.ltr, 1.0, false),
    (
      'opaque',
      const TextStyle(backgroundColor: _white),
      TextDirection.ltr,
      1.0,
      false,
    ),
    (
      'painted',
      TextStyle(background: Paint()..color = _white),
      TextDirection.rtl,
      2.0,
      true,
    ),
  ]) {
    testWidgets('focus stays behind the wrapped term on $name spans', (
      tester,
    ) async {
      final focus = FocusNode(skipTraversal: true);
      addTearDown(focus.dispose);
      String? copied;
      await tester.pumpWidget(
        testHost(
          Center(
            child: MediaQuery(
              data: MediaQueryData(highContrast: highContrast),
              child: SizedBox(
                width: 112 * scale,
                child: SelectableRegion(
                  focusNode: focus,
                  selectionControls: emptyTextSelectionControls,
                  onSelectionChanged: (value) => copied = value?.plainText,
                  child: RepaintBoundary(
                    key: _boundary,
                    child: DashronymText.rich(
                      TextSpan(text: 'See (AB CD) now', style: style),
                      registry: DashronymRegistry({'AB CD': 'Two parts'}),
                      textDirection: direction,
                      textScaler: TextScaler.linear(scale),
                      style: const TextStyle(
                        color: _black,
                        fontSize: 14,
                        height: 1.5,
                        letterSpacing: 0,
                      ),
                      theme: DashronymTheme(
                        acronymFocusColor: highContrast ? null : _red,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byType(RichText).first,
      );
      final size = paragraph.size;
      final before = await _pixels(tester);
      for (final key in [LogicalKeyboardKey.tab, LogicalKeyboardKey.escape]) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('AB CD'))
            .flagsCollection
            .isFocused,
        Tristate.isTrue,
      );
      expect(paragraph.size, size);
      final after = await _pixels(tester);
      final fragments = paragraph
          .getBoxesForSelection(
            const TextSelection(baseOffset: 4, extentOffset: 9),
            boxHeightStyle: .max,
          )
          .map((box) => box.toRect())
          .toList();
      // Flutter may return a separate box for the unpainted space at the
      // line break. Require focus behind both words on their own lines.
      final words = [
        for (final (start, end) in [(4, 6), (7, 9)])
          paragraph
              .getBoxesForSelection(
                TextSelection(baseOffset: start, extentOffset: end),
                boxHeightStyle: .max,
              )
              .single
              .toRect(),
      ];
      expect(words.last.top, greaterThan(words.first.top));

      // Changed pixels must belong to a term fragment. The black ink
      // remains intact even with an opaque red focus color.
      final highlighted = <Rect>{};
      for (var i = 0; i < after.lengthInBytes; i += 4) {
        if (after.getUint32(i) == before.getUint32(i)) continue;
        final pixel = i ~/ 4;
        final point = Offset(
          pixel % size.width.ceil() + 0.5,
          pixel ~/ size.width.ceil() + 0.5,
        );
        final fragment = fragments.where((rect) => rect.contains(point));
        expect(fragment, isNotEmpty, reason: 'Changed pixel at $point');
        expect(before.getUint32(i), isNot(0x000000FF));
        if (highContrast || after.getUint32(i) == 0xFF0000FF) {
          highlighted.addAll(words.where((rect) => rect.contains(point)));
        }
      }
      expect(highlighted, containsAll(words));
      tester
          .state<SelectableRegionState>(find.byType(SelectableRegion))
          .selectAll(SelectionChangedCause.keyboard);
      await tester.pump();
      expect(copied, 'See AB CD now');
    });
  }
}
