// Keyboard interaction between Dashronym tooltips and enclosing routes.
import 'dart:async';
import 'dart:ui' show PointerDeviceKind, Tristate;

import 'package:dashronym/dashronym.dart';
import 'package:dashronym/src/dashronym_inline.dart';
import 'package:dashronym/src/dashronym_tooltip_card.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashronym_test_host.dart';

class _HostArrow extends Intent {
  const _HostArrow();
}

class _HostTraversal extends Action<DirectionalFocusIntent> {
  @override
  bool isEnabled(DirectionalFocusIntent intent) =>
      intent.direction == TraversalDirection.left;

  @override
  bool consumesKey(DirectionalFocusIntent intent) => false;

  @override
  Object invoke(DirectionalFocusIntent intent) => intent.direction;
}

/// A dialog surface, standing in for a design system's dialog.
class _TestDialog extends StatelessWidget {
  const _TestDialog({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ColoredBox(
        color: const Color(0xFFFFFFFF),
        child: Padding(padding: const EdgeInsets.all(24), child: child),
      ),
    );
  }
}

/// Opens a dialog route that Escape dismisses, like a design system's dialog.
Future<void> _showTestDialog(BuildContext context, Widget child) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    pageBuilder: (context, animation, secondaryAnimation) =>
        _TestDialog(child: child),
  );
}

/// Opens a dialog that contains an autofocused text field and a trigger.
Future<void> _pumpDialog(
  WidgetTester tester, {
  required DashronymTheme theme,
  bool includeTextField = true,
}) async {
  final controller = TextEditingController();
  final fieldFocus = FocusNode(debugLabel: 'field');
  addTearDown(controller.dispose);
  addTearDown(fieldFocus.dispose);

  await tester.pumpWidget(
    testHost(
      Builder(
        builder: (context) => GestureDetector(
          onTap: () => _showTestDialog(
            context,
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (includeTextField)
                  SizedBox(
                    width: 200,
                    child: EditableText(
                      controller: controller,
                      focusNode: fieldFocus,
                      autofocus: true,
                      style: hostTextStyle,
                      cursorColor: const Color(0xFF000000),
                      backgroundCursorColor: const Color(0xFF808080),
                    ),
                  ),
                DashronymInline(
                  acronym: 'SDK',
                  description: 'Software Development Kit',
                  theme: theme,
                  textStyle: const TextStyle(),
                ),
              ],
            ),
          ),
          child: const Text('Open dialog'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open dialog'));
  await tester.pumpAndSettle();
  expect(find.byType(_TestDialog), findsOneWidget);
}

/// A custom card control that replaces itself with the full text when
/// activated, like a "Show more" link.
class _ShowMore extends StatefulWidget {
  const _ShowMore(this.text, {required this.focusNode});

  final String text;
  final FocusNode focusNode;

  @override
  State<_ShowMore> createState() => _ShowMoreState();
}

class _ShowMoreState extends State<_ShowMore> {
  bool _expanded = false;

  void _expand() => setState(() => _expanded = true);

  @override
  Widget build(BuildContext context) {
    if (_expanded) return Text('${widget.text}, in full');
    return FocusableActionDetector(
      focusNode: widget.focusNode,
      actions: {
        // Browsers send Enter as ButtonActivateIntent.
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => _expand(),
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) => _expand(),
        ),
      },
      child: const Text('Show more'),
    );
  }
}

/// A term between two focus stops. Its custom card shows the definition,
/// either as plain text or inside one focusable control. [card] builds a
/// different card around the control's node.
Future<({String Function() focused, FocusNode after})> _pumpCustomCard(
  WidgetTester tester, {
  bool withControl = false,
  Widget Function(String description, FocusNode control)? card,
}) async {
  final before = FocusNode(debugLabel: 'before');
  final after = FocusNode(debugLabel: 'after');
  final control = FocusNode(debugLabel: 'control');
  for (final node in [before, after, control]) {
    addTearDown(node.dispose);
  }
  Widget stop(FocusNode node) =>
      Focus(focusNode: node, child: const SizedBox(width: 48, height: 20));
  await tester.pumpWidget(
    testHost(
      Align(
        alignment: Alignment.topLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            stop(before),
            DashronymText(
              'SDK',
              registry: DashronymRegistry({'SDK': 'Software Development Kit'}),
              tooltipBuilder: (_, details) => switch (card) {
                final card? => card(details.description, control),
                _ when withControl => Focus(
                  focusNode: control,
                  child: Text(details.description),
                ),
                _ => Text(details.description),
              },
            ),
            stop(after),
          ],
        ),
      ),
    ),
  );
  before.requestFocus();
  await tester.pumpAndSettle();
  String focused() {
    final node = FocusManager.instance.primaryFocus;
    if (node == before) return 'before';
    if (node == after) return 'after';
    if (node == control) return 'control';
    final term = find.semantics.byLabel('SDK').evaluate().single;
    return term.flagsCollection.isFocused == Tristate.isTrue ? 'SDK' : '$node';
  }

  return (focused: focused, after: after);
}

Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = false,
}) async {
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.pumpAndSettle();
}

ScrollPosition _definitionScroll(WidgetTester tester) {
  final scrollable = find.descendant(
    of: find.byType(DashronymTooltipCard),
    matching: find.byType(Scrollable),
  );
  return tester.state<ScrollableState>(scrollable).position;
}

void main() {
  for (final visitDialog in [false, true]) {
    final destination = visitDialog ? 'dialog' : 'page';
    testWidgets('returning from a $destination keeps a dismissed card closed', (
      tester,
    ) async {
      final after = FocusNode();
      addTearDown(after.dispose);
      final term = DashronymText(
        'SDK',
        registry: DashronymRegistry({'SDK': 'Kit'}),
      );
      final page = Center(
        child: Column(
          mainAxisSize: .min,
          children: [
            if (visitDialog) term else FocusScope(child: term),
            Focus(focusNode: after, child: const Text('Next control')),
          ],
        ),
      );
      // A root dialog can cover a page on a nested navigator.
      await tester.pumpWidget(
        testHost(
          visitDialog
              ? Navigator(
                  onGenerateRoute: (_) =>
                      PageRouteBuilder<void>(pageBuilder: (_, _, _) => page),
                )
              : page,
        ),
      );
      await tester.pumpAndSettle();
      final card = find.byType(DashronymTooltipCard);
      await _press(tester, LogicalKeyboardKey.tab);
      final trigger = FocusManager.instance.primaryFocus;
      expect(card, findsOneWidget);
      if (visitDialog) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await tester.tap(find.byTooltip('Hide definition for SDK'));
      }
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      expect(FocusManager.instance.primaryFocus, same(trigger));

      final context = tester.element(find.byType(DashronymText));
      final navigator = Navigator.of(context, rootNavigator: true);
      const other = Text('Away');
      final visit = visitDialog
          ? _showTestDialog(context, other)
          : navigator.push(
              PageRouteBuilder<void>(pageBuilder: (_, _, _) => other),
            );
      await tester.pumpAndSettle();
      expect(find.text('Away'), findsOneWidget);
      navigator.pop();
      await visit;
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(trigger));
      expect(card, findsNothing);

      // A deliberate return to the term should still open the definition.
      if (visitDialog) {
        await _press(tester, LogicalKeyboardKey.tab);
      } else {
        after.requestFocus();
        await tester.pumpAndSettle();
      }
      expect(after.hasPrimaryFocus, isTrue);
      await _press(tester, LogicalKeyboardKey.tab, shift: true);
      expect(card, findsOneWidget);
    });
  }

  for (final fromClose in [false, true]) {
    testWidgets('Tab during dismissal advances from '
        '${fromClose ? "Close" : "the term"} to the next term', (tester) async {
      await tester.pumpWidget(
        testHost(
          Center(
            child: DashronymText(
              'SDK or API',
              registry: DashronymRegistry({'SDK': 'Kit', 'API': 'Interface'}),
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final first = FocusManager.instance.primaryFocus;
      final close = find.byTooltip('Hide definition for SDK');
      expect(close, findsOneWidget);
      if (fromClose) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus, isNot(same(first)));
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 30));
      expect(close.hitTestable(), findsNothing);
      expect(find.semantics.byLabel('Definition for SDK').evaluate(), isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.text('Interface'), findsOneWidget);
      expect(FocusManager.instance.primaryFocus, isNot(same(first)));
    });
  }

  for (final duration in [Duration.zero, const Duration(milliseconds: 150)]) {
    testWidgets('reopening during a $duration fade keeps Close reachable', (
      tester,
    ) async {
      await tester.pumpWidget(
        testHost(
          Center(
            child: DashronymText(
              'SDK',
              registry: DashronymRegistry({'SDK': 'Kit'}),
              theme: DashronymTheme(tooltipFadeDuration: duration),
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final trigger = FocusManager.instance.primaryFocus;
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 30));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final close = find.byTooltip('Hide definition for SDK');
      expect(close.hitTestable(), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, isNot(same(trigger)));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(trigger));
      expect(close.hitTestable(), findsOneWidget);
    });
  }

  testWidgets('keyboard scrolls a long definition without moving the article', (
    tester,
  ) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(
      testHost(
        SingleChildScrollView(
          controller: page,
          child: Column(
            children: [
              const SizedBox(height: 160),
              DashronymText(
                'SDK',
                registry: DashronymRegistry({'SDK': 'Long definition. ' * 200}),
              ),
              const SizedBox(height: 1000),
            ],
          ),
        ),
      ),
    );

    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.tab);
    final trigger = FocusManager.instance.primaryFocus;
    final close = find.byTooltip('Hide definition for SDK');
    final closeRect = tester.getRect(close);
    final scroll = _definitionScroll(tester);
    expect(scroll.maxScrollExtent, greaterThan(0));
    await press(LogicalKeyboardKey.arrowDown);
    expect(scroll.pixels, greaterThan(0));
    await press(LogicalKeyboardKey.arrowUp);
    expect(scroll.pixels, 0);
    await press(LogicalKeyboardKey.tab);
    expect(FocusManager.instance.primaryFocus, isNot(same(trigger)));
    await press(LogicalKeyboardKey.pageDown);
    expect(scroll.pixels, greaterThan(0));
    await press(LogicalKeyboardKey.pageUp);
    expect(scroll.pixels, 0);
    await press(LogicalKeyboardKey.end);
    await press(LogicalKeyboardKey.pageDown);
    expect(scroll.pixels, scroll.maxScrollExtent);
    expect(tester.getRect(close), closeRect);
    await press(LogicalKeyboardKey.home);
    expect(scroll.pixels, 0);
    expect(page.offset, 0);
    await press(LogicalKeyboardKey.escape);
    expect(close, findsNothing);
    expect(FocusManager.instance.primaryFocus, same(trigger));
  });

  testWidgets('held arrows stop at either end of a long definition', (
    tester,
  ) async {
    final before = FocusNode(debugLabel: 'before');
    final after = FocusNode(debugLabel: 'after');
    addTearDown(before.dispose);
    addTearDown(after.dispose);
    Widget stop(FocusNode node) =>
        Focus(focusNode: node, child: const SizedBox(width: 48, height: 20));
    await tester.pumpWidget(
      testHost(
        Align(
          alignment: Alignment.topLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              stop(before),
              DashronymText(
                'SDK',
                registry: DashronymRegistry({'SDK': 'Long definition. ' * 200}),
              ),
              stop(after),
            ],
          ),
        ),
      ),
    );
    final close = find.byTooltip('Hide definition for SDK');
    for (final (from, key, next) in [
      (LogicalKeyboardKey.home, LogicalKeyboardKey.arrowDown, after),
      (LogicalKeyboardKey.end, LogicalKeyboardKey.arrowUp, before),
    ]) {
      before.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(from);
      expect(close, findsOneWidget);

      // A fresh press moves on only outside a browser.
      await tester.sendKeyDownEvent(key);
      for (var i = 0; i < 100; i++) {
        await tester.sendKeyRepeatEvent(key);
        await tester.pump();
      }
      await tester.sendKeyUpEvent(key);
      await tester.pumpAndSettle();
      expect(close, findsOneWidget, reason: key.debugName);
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(next.hasPrimaryFocus, !kIsWeb, reason: key.debugName);
      expect(close, kIsWeb ? findsOneWidget : findsNothing);
    }
  });

  testWidgets(
    'in a browser Tab and Shift+Tab leave a long card after repeated arrows',
    skip: !kIsWeb,
    (tester) async {
      final before = FocusNode();
      final after = FocusNode();
      final page = ScrollController(initialScrollOffset: 200);
      addTearDown(before.dispose);
      addTearDown(after.dispose);
      addTearDown(page.dispose);
      await tester.pumpWidget(
        testHost(
          SingleChildScrollView(
            controller: page,
            child: Column(
              children: [
                const SizedBox(height: 400),
                Focus(focusNode: before, child: const Text('Before')),
                DashronymText(
                  'SDK',
                  registry: DashronymRegistry({
                    'SDK': 'Long definition. ' * 200,
                  }),
                ),
                Focus(focusNode: after, child: const Text('After')),
                const SizedBox(height: 1000),
              ],
            ),
          ),
        ),
      );
      // Leave room for the page to scroll if either arrow escapes the card.
      final offset = page.offset;
      expect(page.position.extentBefore, greaterThan(0));
      expect(page.position.extentAfter, greaterThan(0));
      final term = find.bySemanticsLabel('SDK');
      final close = find.byTooltip('Hide definition for SDK');
      for (final reverse in [false, true]) {
        before.requestFocus();
        await tester.pumpAndSettle();
        await _press(tester, LogicalKeyboardKey.tab);
        if (reverse) await _press(tester, LogicalKeyboardKey.tab);
        final scroll = _definitionScroll(tester);
        expect(scroll.maxScrollExtent, greaterThan(scroll.minScrollExtent));
        await _press(tester, LogicalKeyboardKey.end);
        if (reverse) await _press(tester, LogicalKeyboardKey.home);
        final edge = reverse ? scroll.minScrollExtent : scroll.maxScrollExtent;
        expect(scroll.pixels, edge);
        final arrow = reverse
            ? LogicalKeyboardKey.arrowUp
            : LogicalKeyboardKey.arrowDown;
        for (final stop in reverse ? [close, term] : [term, close]) {
          for (var i = 0; i < 3; i++) {
            await _press(tester, arrow);
            expect(
              tester.getSemantics(stop).flagsCollection.isFocused,
              Tristate.isTrue,
              reason: arrow.debugName,
            );
            expect(scroll.pixels, edge);
            expect(page.offset, offset);
          }
          await _press(tester, LogicalKeyboardKey.tab, shift: reverse);
        }
        expect((reverse ? before : after).hasPrimaryFocus, isTrue);
        expect(close, findsNothing);
        expect(page.offset, offset);
      }
    },
  );

  testWidgets('Tab to Close leaves nested scroll views where they are', (
    tester,
  ) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(
      testHost(
        Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: page,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 410),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: 1500,
                        child: DashronymText(
                          'Use the SDK',
                          registry: DashronymRegistry({'SDK': 'Kit'}),
                        ),
                      ),
                    ),
                    const SizedBox(height: 1500),
                  ],
                ),
              ),
            ),
            // A bottom bar. The open card covers part of it.
            const SizedBox(height: 144),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final close = find.byTooltip('Hide definition for SDK');
    expect(close, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(close, findsOneWidget);
    expect(
      tester.getSemantics(close).flagsCollection.isFocused,
      Tristate.isTrue,
    );
    expect(page.offset, 0);
  });

  testWidgets('Tab reveals the controls of a long custom card', (
    tester,
  ) async {
    final page = ScrollController();
    final last = FocusNode(debugLabel: 'last');
    addTearDown(page.dispose);
    addTearDown(last.dispose);
    await tester.pumpWidget(
      testHost(
        SingleChildScrollView(
          controller: page,
          child: Column(
            children: [
              DashronymText(
                'SDK',
                registry: DashronymRegistry({'SDK': 'Kit'}),
                tooltipBuilder: (_, _) => Column(
                  children: [
                    const SizedBox(height: 900),
                    // The card scrolls around a second scroll view.
                    SizedBox(
                      height: 120,
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            const SizedBox(height: 400),
                            Focus(
                              focusNode: last,
                              child: const Text('Read more'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 900),
                  ],
                ),
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final link = find.text('Read more');
    expect(link, findsOneWidget);
    expect(link.hitTestable(), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(last.hasPrimaryFocus, isTrue);
    expect(link.hitTestable(), findsOneWidget);
    expect(page.offset, 0);
  });

  for (final withControl in [false, true]) {
    final card = withControl
        ? 'a custom card with a control'
        : 'a custom card with nothing to focus';

    testWidgets('Tab and Shift+Tab move through $card', (tester) async {
      final (:focused, after: _) = await _pumpCustomCard(
        tester,
        withControl: withControl,
      );
      final definition = find.text('Software Development Kit');
      for (final (shift, stop, open) in [
        (false, 'SDK', true),
        if (withControl) (false, 'control', true),
        (false, 'after', false),
        (true, 'SDK', true),
        (true, 'before', false),
      ]) {
        await _press(tester, LogicalKeyboardKey.tab, shift: shift);
        expect(focused(), stop);
        expect(definition, open ? findsOneWidget : findsNothing, reason: stop);
      }

      // The control is in reach again, and Escape closes the card and
      // returns focus to the term.
      await _press(tester, LogicalKeyboardKey.tab);
      expect(focused(), 'SDK');
      if (withControl) {
        await _press(tester, LogicalKeyboardKey.tab);
        expect(focused(), 'control');
      }
      await _press(tester, LogicalKeyboardKey.escape);
      expect(focused(), 'SDK');
      expect(definition, findsNothing);
    });

    testWidgets('Shift+Tab leaves $card that hover opened', (tester) async {
      final (:focused, :after) = await _pumpCustomCard(
        tester,
        withControl: withControl,
      );
      after.requestFocus();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.bySemanticsLabel('SDK')));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Software Development Kit'), findsOneWidget);
      for (final stop in [if (withControl) 'control', 'SDK', 'before']) {
        await _press(tester, LogicalKeyboardKey.tab, shift: true);
        expect(focused(), stop);
      }
    });
  }

  testWidgets('Tab moves on after the only control in a custom card '
      'removes itself', (tester) async {
    final (:focused, after: _) = await _pumpCustomCard(
      tester,
      card: (description, control) =>
          _ShowMore(description, focusNode: control),
    );
    await _press(tester, LogicalKeyboardKey.tab);
    await _press(tester, LogicalKeyboardKey.tab);
    expect(focused(), 'control');
    await _press(tester, LogicalKeyboardKey.enter);

    // Focus returns to the term, and the card stays open.
    final full = find.text('Software Development Kit, in full');
    expect(full, findsOneWidget);
    expect(focused(), 'SDK');
    for (final (shift, stop) in [
      (false, 'after'),
      (true, 'SDK'),
      (true, 'before'),
    ]) {
      await _press(tester, LogicalKeyboardKey.tab, shift: shift);
      expect(focused(), stop);
    }
    expect(full, findsNothing);
  });

  for (final long in [false, true]) {
    testWidgets(
      'host shortcuts get the first arrow press at the ends of a '
      '${long ? 'long' : 'short'} stock definition',
      (tester) async {
        var calls = 0;
        await tester.pumpWidget(
          testHost(
            Actions(
              actions: {
                _HostArrow: CallbackAction<_HostArrow>(
                  onInvoke: (_) => ++calls,
                ),
              },
              child: Shortcuts(
                shortcuts: const {
                  SingleActivator(LogicalKeyboardKey.arrowDown): _HostArrow(),
                  SingleActivator(LogicalKeyboardKey.arrowUp): _HostArrow(),
                },
                child: Column(
                  children: [
                    DashronymText(
                      'SDK',
                      registry: DashronymRegistry({
                        'SDK': long ? 'Long definition. ' * 200 : 'Kit',
                      }),
                    ),
                    const Focus(child: SizedBox(width: 48, height: 20)),
                  ],
                ),
              ),
            ),
          ),
        );
        for (final fromClose in [false, true]) {
          await _press(tester, LogicalKeyboardKey.tab);
          expect(find.byTooltip('Hide definition for SDK'), findsOneWidget);
          final focused = FocusManager.instance.primaryFocus;
          calls = 0;
          if (long) await _press(tester, LogicalKeyboardKey.end);
          await _press(tester, LogicalKeyboardKey.arrowDown);
          // On the web a long card consumes the arrow even at the limit.
          expect(calls, kIsWeb && long ? 0 : 1, reason: 'fromClose=$fromClose');
          if (long) await _press(tester, LogicalKeyboardKey.home);
          await _press(tester, LogicalKeyboardKey.arrowUp);
          expect(calls, kIsWeb && long ? 0 : 2, reason: 'fromClose=$fromClose');
          expect(FocusManager.instance.primaryFocus, same(focused));
        }
      },
    );
  }

  testWidgets('arrow keys move on past a card that covers the next control', (
    tester,
  ) async {
    final before = FocusNode(debugLabel: 'before');
    final after = FocusNode(debugLabel: 'after');
    addTearDown(before.dispose);
    addTearDown(after.dispose);
    Widget stop(FocusNode node) =>
        Focus(focusNode: node, child: const SizedBox(width: 48, height: 20));
    final close = find.byTooltip('Hide definition for SDK');
    for (final definition in ['Long definition. ' * 200, 'Kit']) {
      // The term sits mid-line, so the stop below it is outside its column,
      // under the open card.
      await tester.pumpWidget(
        testHost(
          Align(
            alignment: Alignment.topLeft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                stop(before),
                DashronymText(
                  'Read the SDK note.',
                  registry: DashronymRegistry({'SDK': definition}),
                ),
                stop(after),
              ],
            ),
          ),
        ),
      );
      for (final fromClose in [false, true]) {
        for (final (end, key, next) in [
          (LogicalKeyboardKey.end, LogicalKeyboardKey.arrowDown, after),
          (LogicalKeyboardKey.home, LogicalKeyboardKey.arrowUp, before),
        ]) {
          final reason =
              '${key.debugName} from ${fromClose ? 'Close' : 'the term'} '
              'beside a ${definition.length} character definition';
          before.requestFocus();
          await tester.pumpAndSettle();
          await _press(tester, LogicalKeyboardKey.tab);
          if (fromClose) await _press(tester, LogicalKeyboardKey.tab);
          await _press(tester, end);
          expect(close, findsOneWidget, reason: reason);
          await _press(tester, key);
          // A browser reserves Tab and Shift+Tab for traversal.
          expect(next.hasPrimaryFocus, !kIsWeb, reason: reason);
          expect(close, kIsWeb ? findsOneWidget : findsNothing, reason: reason);
        }
      }
    }
  });

  testWidgets('horizontal traversal keeps the host action and its key policy', (
    tester,
  ) async {
    await tester.pumpWidget(
      testHost(
        Actions(
          actions: {DirectionalFocusIntent: _HostTraversal()},
          child: DashronymText(
            'SDK',
            registry: DashronymRegistry({'SDK': 'Kit'}),
          ),
        ),
      ),
    );
    const left = DirectionalFocusIntent(TraversalDirection.left);
    const right = DirectionalFocusIntent(TraversalDirection.right);
    for (var i = 0; i < 2; i++) {
      await _press(tester, LogicalKeyboardKey.tab);
      expect(find.byTooltip('Hide definition for SDK'), findsOneWidget);
      final context = FocusManager.instance.primaryFocus!.context!;
      final action = Actions.find<DirectionalFocusIntent>(context);
      expect(action.isEnabled(left), isTrue);
      expect(action.isEnabled(right), isFalse);
      expect(action.consumesKey(left), isFalse);
      expect(Actions.maybeInvoke(context, left), TraversalDirection.left);
    }
  });

  testWidgets('Shift+Tab into a hover card above a nested scroller keeps it '
      'by its term', (tester) async {
    final page = ScrollController(initialScrollOffset: 100);
    final after = FocusNode(debugLabel: 'after');
    addTearDown(page.dispose);
    addTearDown(after.dispose);
    await tester.pumpWidget(
      testHost(
        Column(
          children: [
            const SizedBox(height: 460),
            // A short panel scrolled part way. The card opens above it.
            Expanded(
              child: SingleChildScrollView(
                controller: page,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 160),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: 1500,
                        child: DashronymText(
                          'Use the SDK',
                          registry: DashronymRegistry({
                            'SDK': 'Software Development Kit',
                          }),
                        ),
                      ),
                    ),
                    Focus(
                      focusNode: after,
                      child: const SizedBox(width: 48, height: 20),
                    ),
                    const SizedBox(height: 1500),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    after.requestFocus();
    await tester.pumpAndSettle();
    final term = find.bySemanticsLabel('SDK');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(term));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final close = find.byTooltip('Hide definition for SDK');
    expect(close, findsOneWidget);
    final gap = tester.getRect(close).top - tester.getRect(term).top;

    // Revealing Close scrolls the panel. The card follows its term.
    await _press(tester, LogicalKeyboardKey.tab, shift: true);
    expect(close, findsOneWidget);
    expect(
      tester.getSemantics(close).flagsCollection.isFocused,
      Tristate.isTrue,
    );
    expect(tester.getRect(close).top - tester.getRect(term).top, gap);
  });

  testWidgets('Tab reaches grouped controls of a custom card in nested '
      'scroll views', (tester) async {
    final first = FocusNode(debugLabel: 'first');
    final second = FocusNode(debugLabel: 'second');
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await tester.pumpWidget(
      testHost(
        Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 380),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: 1500,
                        child: DashronymText(
                          'Use the SDK',
                          registry: DashronymRegistry({'SDK': 'Kit'}),
                          tooltipBuilder: (_, details) => Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(details.description),
                              const SizedBox(height: 60),
                              // The group brings its own traversal policy.
                              FocusTraversalGroup(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Focus(
                                      focusNode: first,
                                      child: const Text('Copy'),
                                    ),
                                    const SizedBox(width: 16),
                                    Focus(
                                      focusNode: second,
                                      child: const Text('Share'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 1500),
                  ],
                ),
              ),
            ),
            // A bottom bar. The open card covers part of it.
            const SizedBox(height: 144),
          ],
        ),
      ),
    );
    final term = find.bySemanticsLabel('SDK');
    final card = find.text('Kit');
    await _press(tester, LogicalKeyboardKey.tab);
    expect(card, findsOneWidget);
    final gap = tester.getRect(card).top - tester.getRect(term).top;
    for (final control in [first, second]) {
      await _press(tester, LogicalKeyboardKey.tab);
      expect(control.hasPrimaryFocus, isTrue, reason: control.debugLabel);
      expect(card, findsOneWidget, reason: control.debugLabel);
      expect(tester.getRect(card).top - tester.getRect(term).top, gap);
    }
  });

  testWidgets(
    'short cards, custom controls and modified keys use host shortcuts',
    (
      tester,
    ) async {
      var pages = 0;
      Future<void> show({
        String description = 'Short',
        DashronymTooltipBuilder? builder,
      }) async {
        await tester.pumpWidget(
          testHost(
            CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.pageDown): () =>
                    pages++,
                const SingleActivator(
                  LogicalKeyboardKey.pageDown,
                  shift: true,
                ): () =>
                    pages++,
              },
              child: Center(
                child: DashronymText(
                  'SDK',
                  registry: DashronymRegistry({'SDK': description}),
                  tooltipBuilder: builder,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      expect(pages, 1);
      await show(description: 'Long definition. ' * 200);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(pages, 2);
      await show(
        builder: (context, details) => const Focus(child: Text('Link')),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.text('Link'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      expect(pages, 3);
    },
  );

  testWidgets('Escape on a hover-opened card leaves the dialog open', (
    tester,
  ) async {
    await _pumpDialog(
      tester,
      theme: const DashronymTheme(hoverShowDelay: Duration.zero),
    );
    final textFieldFocus = FocusManager.instance.primaryFocus;
    expect(textFieldFocus, isNotNull);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(find.text('SDK')));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);
    expect(find.byType(_TestDialog), findsOneWidget);
    expect(FocusManager.instance.primaryFocus, same(textFieldFocus));

    // With no tooltip left to dismiss, Escape belongs to the dialog again.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(_TestDialog), findsNothing);
  });

  testWidgets('a focused trigger with a closed card lets Escape close the '
      'dialog', (tester) async {
    await _pumpDialog(
      tester,
      theme: const DashronymTheme(enableHover: false),
      includeTextField: false,
    );

    // Focusing the trigger opens its card; the first Escape closes the card.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'DashronymInline');
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);
    expect(find.byType(_TestDialog), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(_TestDialog), findsNothing);
  });
  testWidgets('Escape dismisses a hover-opened card when nothing has focus', (
    tester,
  ) async {
    // A bare overlay host has no route, so nothing requests focus and the
    // focus manager's early key handlers cannot run.
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (_) => const Center(
                  child: DashronymInline(
                    acronym: 'SDK',
                    description: 'Software Development Kit',
                    theme: DashronymTheme(hoverShowDelay: Duration.zero),
                    textStyle: TextStyle(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(FocusManager.instance.primaryFocus, isNull);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(find.text('SDK')));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);
  });

  testWidgets('Enter toggles a focused trigger where Enter maps to '
      'ButtonActivateIntent, as on the web', (tester) async {
    await tester.pumpWidget(
      const TestWidgetsApp(
        localizationsDelegates: [DashronymLocalizations.delegate],
        // Replace the app-level shortcuts with the web mapping, where Enter
        // produces ButtonActivateIntent and nothing maps it to ActivateIntent.
        shortcuts: <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.tab): NextFocusIntent(),
          SingleActivator(LogicalKeyboardKey.tab, shift: true):
              PreviousFocusIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ButtonActivateIntent(),
          SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
        },
        home: TestPage(
          body: Center(
            child: DashronymInline(
              acronym: 'SDK',
              description: 'Software Development Kit',
              theme: DashronymTheme(enableHover: false),
              textStyle: TextStyle(),
            ),
          ),
        ),
      ),
    );

    // Focusing the trigger opens its card; Enter then toggles it.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);
  });

  testWidgets('Escape reaches a newer route while an older card is visible', (
    tester,
  ) async {
    late BuildContext pageContext;
    await tester.pumpWidget(
      TestWidgetsApp(
        localizationsDelegates: const [DashronymLocalizations.delegate],
        home: TestPage(
          body: Builder(
            builder: (context) {
              pageContext = context;
              return const Center(
                child: DashronymInline(
                  acronym: 'SDK',
                  description: 'Software Development Kit',
                  // Keep the hover-opened card visible after a route covers
                  // the trigger.
                  theme: DashronymTheme(
                    hoverShowDelay: Duration.zero,
                    hoverHideDelay: Duration(seconds: 5),
                  ),
                  textStyle: TextStyle(),
                ),
              );
            },
          ),
        ),
      ),
    );
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(find.text('SDK')));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    unawaited(
      _showTestDialog(pageContext, const Text('Newer route')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Newer route'), findsOneWidget);
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Newer route'), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('activating a non-button focusable inside a custom tooltip '
      'leaves the tooltip open', (tester) async {
    await tester.pumpWidget(
      TestWidgetsApp(
        localizationsDelegates: const [DashronymLocalizations.delegate],
        home: TestPage(
          body: Center(
            child: DashronymInline(
              acronym: 'SDK',
              description: 'Software Development Kit',
              theme: const DashronymTheme(enableHover: false),
              textStyle: const TextStyle(),
              tooltipBuilder: (context, details) =>
                  const Focus(child: Text('Read more')),
            ),
          ),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.text('Read more'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final inner = FocusManager.instance.primaryFocus;
    expect(inner?.debugLabel, isNot('DashronymInline'));

    for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(find.text('Read more'), findsOneWidget, reason: '$key');
      expect(FocusManager.instance.primaryFocus, same(inner), reason: '$key');
    }
  });

  testWidgets('DismissIntent from other shortcuts closes a visible card', (
    tester,
  ) async {
    await tester.pumpWidget(
      const TestWidgetsApp(
        localizationsDelegates: [DashronymLocalizations.delegate],
        home: TestPage(
          body: Center(
            child: DashronymInline(
              acronym: 'SDK',
              description: 'Software Development Kit',
              theme: DashronymTheme(enableHover: false),
              textStyle: TextStyle(),
            ),
          ),
        ),
      ),
    );

    // From the focused trigger.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final trigger = FocusManager.instance.primaryFocus!;
    expect(find.byType(DashronymTooltipCard), findsOneWidget);
    Actions.invoke(trigger.context!, const DismissIntent());
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);
    expect(FocusManager.instance.primaryFocus, same(trigger));

    // From a control inside the card, which hands focus back to the trigger.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final inside = FocusManager.instance.primaryFocus!;
    expect(inside, isNot(same(trigger)));
    Actions.invoke(inside.context!, const DismissIntent());
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);
    expect(FocusManager.instance.primaryFocus, same(trigger));
  });
}
