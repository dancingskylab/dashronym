import 'dart:ui' show PointerDeviceKind, SemanticsAction, Tristate;

import 'package:dashronym/dashronym.dart';
import 'package:dashronym/src/dashronym_close_button.dart';
import 'package:dashronym/src/dashronym_inline.dart';
import 'package:dashronym/src/dashronym_tooltip_card.dart';
import 'package:dashronym/src/dashronym_tooltip_constraints.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'support/dashronym_test_host.dart';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _testHarness(Widget child) {
  return TestWidgetsApp(
    localizationsDelegates: const [DashronymLocalizations.delegate],
    home: TestPage(body: Center(child: child)),
  );
}

DashronymTheme _theme() => const DashronymTheme(enableHover: false);

void main() {
  for (final fading in [false, true]) {
    testWidgets('muting a tab removes its ${fading ? 'fading' : 'open'} card', (
      tester,
    ) async {
      final trigger = DashronymText(
        'SDK',
        registry: DashronymRegistry({'SDK': 'Kit'}),
      );
      Widget tabs(bool first) => testHost(
        Stack(
          children: [
            Offstage(
              offstage: !first,
              child: TickerMode(
                enabled: first,
                child: Center(child: trigger),
              ),
            ),
            if (!first) const Center(child: Text('Second tab')),
          ],
        ),
      );
      final card = find.byType(DashronymTooltipCard, skipOffstage: false);
      await tester.pumpWidget(tabs(true));
      await tester.tap(find.bySemanticsLabel('SDK'));
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
      if (fading) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump(const Duration(milliseconds: 20));
        expect(card, findsOneWidget);
      }
      await tester.pumpWidget(tabs(false));
      await tester.pumpAndSettle();
      expect(find.text('Second tab'), findsOneWidget);
      expect(card, findsNothing);
      await tester.pumpWidget(tabs(true));
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      await tester.tap(find.bySemanticsLabel('SDK'));
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
    });
  }

  testWidgets('DashronymInline toggles tooltip via pointer and keyboard', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      _testHarness(
        FocusTraversalGroup(
          child: DashronymInline(
            acronym: 'SDK',
            description: 'Software Development Kit',
            theme: _theme(),
            textStyle: const TextStyle(),
          ),
        ),
      ),
    );

    final trigger = find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          widget.data == 'SDK' &&
          widget.style?.decoration == TextDecoration.underline,
    );
    expect(trigger, findsOneWidget);

    await tester.tap(trigger);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);
    expect(find.byType(ScaleTransition), findsWidgets);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('SDK').first)
          .flagsCollection
          .isExpanded,
      Tristate.isTrue,
    );

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byType(DashronymTooltipCard), findsNothing);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('SDK').first)
          .flagsCollection
          .isExpanded,
      Tristate.isFalse,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byType(DashronymTooltipCard), findsNothing);

    final semanticsFinder = find.bySemanticsLabel('SDK').first;
    final semanticsNode = tester.getSemantics(semanticsFinder);
    expect(semanticsNode.flagsCollection.isButton, isTrue);

    semantics.dispose();
  });

  testWidgets('Tooltip repositions to remain within the viewport', (
    tester,
  ) async {
    // Passing null clears the override; a stored size would leak into later
    // tests that resize the window.
    await tester.binding.setSurfaceSize(const Size(220, 320));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });

    await tester.pumpWidget(
      _testHarness(
        DashronymInline(
          acronym: 'CLI',
          description: 'Command Line Interface',
          theme: _theme(),
          textStyle: const TextStyle(),
        ),
      ),
    );

    await tester.tap(find.text('CLI'));
    await tester.pumpAndSettle();

    final cardFinder = find.byType(DashronymTooltipCard);
    expect(cardFinder, findsOneWidget);

    const screenSize = Size(220, 320);
    final topLeft = tester.getTopLeft(cardFinder);
    final topRight = tester.getTopRight(cardFinder);
    final bottomLeft = tester.getBottomLeft(cardFinder);

    expect(topLeft.dx, greaterThanOrEqualTo(0));
    expect(topRight.dx, lessThanOrEqualTo(screenSize.width));
    expect(topLeft.dy, greaterThanOrEqualTo(0));
    expect(bottomLeft.dy, lessThanOrEqualTo(screenSize.height));
  });

  testWidgets('Elevated tooltip is not clipped to its layout bounds', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testHarness(
        const DashronymInline(
          acronym: 'CLI',
          description: 'Command Line Interface',
          theme: DashronymTheme(
            cardElevation: 24,
            enableHover: false,
          ),
          textStyle: TextStyle(),
        ),
      ),
    );

    await tester.tap(find.text('CLI'));
    await tester.pumpAndSettle();

    final card = find.byType(DashronymTooltipCard);
    expect(card, findsOneWidget);
    expect(
      find.ancestor(of: card, matching: find.byType(ClipRect)),
      findsNothing,
      reason: 'A tight ancestor clip shears Material elevation shadows.',
    );
  });

  testWidgets('Hover shows and hides tooltip when enabled', (tester) async {
    const hoverTheme = DashronymTheme(
      enableHover: true,
      hoverShowDelay: Duration(milliseconds: 50),
      hoverHideDelay: Duration(milliseconds: 50),
    );

    await tester.pumpWidget(
      _testHarness(
        DashronymInline(
          acronym: 'UI',
          description: 'User Interface',
          theme: hoverTheme,
          textStyle: const TextStyle(),
        ),
      ),
    );

    final trigger = find.text('UI');
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer();
    await gesture.moveTo(tester.getCenter(trigger));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await gesture.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);
    await gesture.removePointer();
  });

  testWidgets(
    'hover-open tooltip dismisses with Escape without stealing focus',
    (
      tester,
    ) async {
      final otherFocus = FocusNode(debugLabel: 'other-control');
      addTearDown(otherFocus.dispose);
      const hoverTheme = DashronymTheme(
        enableHover: true,
        hoverShowDelay: Duration(milliseconds: 10),
        hoverHideDelay: Duration(milliseconds: 50),
      );

      await tester.pumpWidget(
        _testHarness(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Focus(
                focusNode: otherFocus,
                child: const SizedBox.square(dimension: 1),
              ),
              const DashronymInline(
                acronym: 'UI',
                description: 'User Interface',
                theme: hoverTheme,
                textStyle: TextStyle(),
              ),
            ],
          ),
        ),
      );
      otherFocus.requestFocus();
      await tester.pump();
      expect(otherFocus.hasFocus, isTrue);

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer();
      await gesture.moveTo(tester.getCenter(find.text('UI')));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pumpAndSettle();
      expect(find.byType(DashronymTooltipCard), findsOneWidget);
      expect(otherFocus.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byType(DashronymTooltipCard), findsNothing);
      expect(otherFocus.hasFocus, isTrue);
      await gesture.removePointer();
    },
  );

  testWidgets('hover can move from trigger into tooltip without dismissing', (
    tester,
  ) async {
    const hoverTheme = DashronymTheme(
      enableHover: true,
      hoverShowDelay: Duration(milliseconds: 10),
      hoverHideDelay: Duration(milliseconds: 80),
    );

    await tester.pumpWidget(
      _testHarness(
        const DashronymInline(
          acronym: 'A11Y',
          description: 'Accessibility',
          theme: hoverTheme,
          textStyle: TextStyle(),
        ),
      ),
    );

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer();
    await gesture.moveTo(tester.getCenter(find.text('A11Y')));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpAndSettle();

    final card = find.byType(DashronymTooltipCard);
    expect(card, findsOneWidget);

    await gesture.moveTo(tester.getCenter(card));
    await tester.pump(const Duration(milliseconds: 120));
    expect(card, findsOneWidget);

    await gesture.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    await gesture.removePointer();
  });

  testWidgets('removing a hovered card permits the next hover to end', (
    tester,
  ) async {
    final registry = DashronymRegistry({'SDK': 'Kit'});
    Future<void> render(bool hover) => tester.pumpWidget(
      _testHarness(
        DashronymText(
          'SDK',
          registry: registry,
          theme: DashronymTheme(enableHover: hover),
        ),
      ),
    );
    await render(true);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    final trigger = tester.getCenter(find.bySemanticsLabel('SDK'));
    final card = find.byType(DashronymTooltipCard);
    Future<void> move(Offset position) async {
      await mouse.moveTo(position);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }

    await move(trigger);
    await move(tester.getCenter(card));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    await move(Offset.zero);
    await move(trigger);
    expect(card, findsOneWidget);
    await move(Offset.zero);
    expect(card, findsNothing);

    // A theme update can disable hover while the next show is pending.
    await mouse.moveTo(trigger);
    await tester.pump(const Duration(milliseconds: 50));
    await render(false);
    await move(Offset.zero);
    expect(card, findsNothing);

    // Disabling hover must not strand a card waiting for its hide timer.
    await render(true);
    await move(trigger);
    expect(card, findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 50));
    await render(false);
    await tester.pumpAndSettle();
    expect(card, findsNothing);
  });

  testWidgets('close button tooltip can open inside the Dashronym overlay', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testHarness(
        const DashronymInline(
          acronym: 'SDK',
          description: 'Software Development Kit',
          theme: DashronymTheme(enableHover: false),
          textStyle: TextStyle(),
        ),
      ),
    );

    await tester.tap(find.text('SDK'));
    await tester.pumpAndSettle();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer();
    await gesture.moveTo(
      tester.getCenter(find.byTooltip('Hide definition for SDK')),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(find.byTooltip('Hide definition for SDK'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await gesture.removePointer();
  });

  testWidgets('pointer-open tooltip dismisses with Escape', (tester) async {
    await tester.pumpWidget(
      _testHarness(
        DashronymInline(
          key: const ValueKey('trigger'),
          acronym: 'API',
          description: 'Application Programming Interface',
          theme: _theme(),
          textStyle: const TextStyle(),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('trigger')));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);
  });

  testWidgets('curves are lazy and replaced curves are disposed', (
    tester,
  ) async {
    final events = <ObjectEvent>[];

    bool isTooltipCurve(Object object) =>
        object is CurvedAnimation &&
        object.parent is AnimationController &&
        (object.parent as AnimationController).debugLabel == 'DashronymTooltip';

    void allocationsListener(ObjectEvent event) {
      if (isTooltipCurve(event.object)) {
        events.add(event);
      }
    }

    FlutterMemoryAllocations.instance.addListener(allocationsListener);
    addTearDown(
      () => FlutterMemoryAllocations.instance.removeListener(
        allocationsListener,
      ),
    );

    var useLinearCurve = false;
    late StateSetter rebuild;
    await tester.pumpWidget(
      _testHarness(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return DashronymInline(
              acronym: 'SDK',
              description: 'Software Development Kit',
              theme: DashronymTheme(
                enableHover: false,
                tooltipFadeInCurve: useLinearCurve
                    ? Curves.linear
                    : Curves.easeOut,
              ),
              textStyle: const TextStyle(),
            );
          },
        ),
      ),
    );

    expect(events, isEmpty);
    await tester.tap(find.text('SDK'));
    await tester.pumpAndSettle();
    expect(events.whereType<ObjectCreated>(), hasLength(2));
    expect(events.whereType<ObjectDisposed>(), isEmpty);

    rebuild(() {
      useLinearCurve = true;
    });
    await tester.pump();

    expect(events.whereType<ObjectCreated>(), hasLength(4));
    expect(events.whereType<ObjectDisposed>(), hasLength(2));

    await tester.pumpWidget(const SizedBox.shrink());

    expect(events.whereType<ObjectDisposed>(), hasLength(4));
  });

  testWidgets('direct DashronymInline honors ambient text scaling', (
    tester,
  ) async {
    const style = TextStyle(fontSize: 20, height: 1);
    await tester.pumpWidget(
      _testHarness(
        const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('SDK', key: ValueKey('scaling-reference'), style: style),
              DashronymInline(
                key: ValueKey('direct-inline'),
                acronym: 'SDK',
                description: 'Software Development Kit',
                theme: DashronymTheme(enableHover: false),
                textStyle: style,
              ),
            ],
          ),
        ),
      ),
    );

    final triggerText = find.descendant(
      of: find.byKey(const ValueKey('direct-inline')),
      matching: find.text('SDK'),
    );
    expect(tester.widget<Text>(triggerText).textScaler, isNull);
    expect(
      tester.getRect(triggerText).height,
      closeTo(
        tester.getRect(find.byKey(const ValueKey('scaling-reference'))).height,
        0.01,
      ),
    );
  });

  testWidgets('keyboard can reach tooltip controls and focus returns', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testHarness(
        FocusTraversalGroup(
          child: DashronymInline(
            acronym: 'SDK',
            description: 'Software Development Kit',
            theme: _theme(),
            textStyle: const TextStyle(),
          ),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    final focusedTrigger = tester.widget<Text>(find.text('SDK').first);
    expect(focusedTrigger.style?.backgroundColor, isNotNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);

    // The close action restores focus to the trigger without reopening it.
    // A subsequent activation deliberately opens it again.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);
  });

  testWidgets('rapid hide and reopen cannot remove the replacement tooltip', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testHarness(
        const DashronymInline(
          acronym: 'SDK',
          description: 'Software Development Kit',
          theme: DashronymTheme(
            enableHover: false,
            tooltipFadeDuration: Duration(milliseconds: 300),
          ),
          textStyle: TextStyle(),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(DashronymTooltipCard), findsOneWidget);
    expect(find.text('Software Development Kit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('announcements use one platform-appropriate semantics path', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testHarness(
        const MediaQuery(
          data: MediaQueryData(supportsAnnounce: true),
          child: DashronymInline(
            acronym: 'API',
            description: 'Application Programming Interface',
            theme: DashronymTheme(enableHover: false),
            textStyle: TextStyle(),
          ),
        ),
      ),
    );

    await tester.tap(find.text('API'));
    await tester.pumpAndSettle();

    expect(tester.takeAnnouncements(), [
      isAccessibilityAnnouncement(
        'Showing definition for API. Application Programming Interface',
        textDirection: TextDirection.ltr,
      ),
    ]);
    final tooltipSemantics = tester.getSemantics(
      find.byType(DashronymTooltipCard),
    );
    expect(tooltipSemantics.flagsCollection.isLiveRegion, isFalse);

    await tester.pumpWidget(
      _testHarness(
        const MediaQuery(
          data: MediaQueryData(supportsAnnounce: false),
          child: DashronymInline(
            key: ValueKey('unsupported-announcements'),
            acronym: 'SDK',
            description: 'Software Development Kit',
            theme: DashronymTheme(enableHover: false),
            textStyle: TextStyle(),
          ),
        ),
      ),
    );
    await tester.tap(find.text('SDK').first);
    await tester.pumpAndSettle();

    expect(tester.takeAnnouncements(), isEmpty);
    final fallbackTooltipSemantics = tester.getSemantics(
      find.byType(DashronymTooltipCard),
    );
    expect(fallbackTooltipSemantics.flagsCollection.isLiveRegion, isTrue);
    expect(
      fallbackTooltipSemantics.value,
      'Software Development Kit',
    );
    expect(
      find.bySemanticsLabel('Hide definition for SDK.'),
      findsNothing,
    );
  });

  testWidgets('tooltip updates content and inherits the trigger theme', (
    tester,
  ) async {
    final color = ValueNotifier(Color(0xFF3F51B5));
    final description = ValueNotifier('First definition');
    addTearDown(color.dispose);
    addTearDown(description.dispose);

    await tester.pumpWidget(
      _testHarness(
        ValueListenableBuilder<Color>(
          valueListenable: color,
          builder: (context, currentColor, _) {
            return ValueListenableBuilder<String>(
              valueListenable: description,
              builder: (context, currentDescription, _) {
                // Any inherited theme around the trigger, here IconTheme,
                // must reach the tooltip content built in the overlay.
                return IconTheme(
                  data: IconThemeData(color: currentColor),
                  child: DashronymInline(
                    acronym: 'API',
                    description: currentDescription,
                    theme: _theme().copyWith(
                      acronymStyle: TextStyle(color: currentColor),
                    ),
                    textStyle: const TextStyle(),
                    tooltipBuilder: (context, details) {
                      return ColoredBox(
                        key: const ValueKey('custom-tooltip'),
                        color: IconTheme.of(context).color!,
                        child: Text(details.description),
                      );
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('API'));
    await tester.pumpAndSettle();
    expect(find.text('First definition'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('API')).style?.color,
      Color(0xFF3F51B5),
    );
    expect(
      tester
          .widget<ColoredBox>(
            find.byKey(const ValueKey('custom-tooltip')),
          )
          .color,
      Color(0xFF3F51B5),
    );

    description.value = 'Updated definition';
    color.value = Color(0xFF009688);
    await tester.pumpAndSettle();

    expect(find.text('First definition'), findsNothing);
    expect(find.text('Updated definition'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('API')).style?.color,
      Color(0xFF009688),
    );
    expect(
      tester
          .widget<ColoredBox>(
            find.byKey(const ValueKey('custom-tooltip')),
          )
          .color,
      Color(0xFF009688),
    );
  });

  testWidgets('long large-scale tooltip avoids safe areas and keyboard', (
    tester,
  ) async {
    // Safe areas and the keyboard come from the window, as in a real app.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(280, 320);
    tester.view.padding = const FakeViewPadding(top: 20, bottom: 20);
    tester.view.viewInsets = const FakeViewPadding(bottom: 100);
    addTearDown(tester.view.reset);
    final description = List.filled(
      20,
      'A long accessibility-aware definition.',
    ).join(' ');

    await tester.pumpWidget(
      _testHarness(
        Builder(
          // The overlay inherits the trigger's text scale.
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(3)),
            child: DashronymInline(
              acronym: 'A11Y',
              description: description,
              theme: _theme(),
              textStyle: const TextStyle(),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('A11Y'));
    await tester.pumpAndSettle();

    final card = find.byType(DashronymTooltipCard);
    expect(card, findsOneWidget);
    final rect = tester.getRect(card);
    expect(rect.top, greaterThanOrEqualTo(20));
    expect(rect.bottom, lessThanOrEqualTo(200));
    expect(rect.height, lessThanOrEqualTo(164));
    final close = find.byTooltip('Hide definition for A11Y');
    expect(close.hitTestable(), findsOneWidget);
    final initialPosition = tester.getRect(close);
    final scroll = find.semantics.byPredicate(
      (node) => node.getSemanticsData().hasAction(SemanticsAction.scrollUp),
    );
    expect(scroll.evaluate(), hasLength(1));
    tester.semantics.performAction(scroll, SemanticsAction.scrollUp);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text(description)).dy, lessThan(rect.top));
    expect(tester.getRect(close), initialPosition);
    expect(tester.getSemantics(card).value, description);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one scope keeps only one tooltip open', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testHarness(
        DashronymScope(
          registry: DashronymRegistry(<String, String>{}),
          child: FocusTraversalGroup(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DashronymInline(
                  acronym: 'SDK',
                  description: 'Software Development Kit',
                  theme: _theme(),
                  textStyle: const TextStyle(),
                ),
                const SizedBox(height: 12),
                DashronymInline(
                  acronym: 'API',
                  description: 'Application Programming Interface',
                  theme: _theme(),
                  textStyle: const TextStyle(),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.text('Software Development Kit'), findsOneWidget);

    // Past SDK's close button to the API trigger.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.text('Software Development Kit'), findsNothing);
    expect(find.text('Application Programming Interface'), findsOneWidget);
  });

  testWidgets(
    'tab visits each trigger and then its open card, wherever the card sits',
    (tester) async {
      await tester.pumpWidget(
        _testHarness(
          DashronymScope(
            registry: DashronymRegistry(<String, String>{}),
            child: FocusTraversalGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DashronymInline(
                    acronym: 'SDK',
                    description: 'Software Development Kit',
                    theme: _theme(),
                    textStyle: const TextStyle(),
                  ),
                  const SizedBox(height: 12),
                  DashronymInline(
                    acronym: 'API',
                    description: 'Application Programming Interface',
                    theme: _theme(),
                    textStyle: const TextStyle(),
                  ),
                  const SizedBox(height: 12),
                  DashronymInline(
                    acronym: 'CLI',
                    description: 'Command Line Interface',
                    theme: _theme(),
                    textStyle: const TextStyle(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      Future<void> tab() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }

      for (final description in [
        'Software Development Kit',
        'Application Programming Interface',
        'Command Line Interface',
      ]) {
        // The trigger opens its card...
        await tab();
        expect(find.text(description), findsOneWidget);
        // ...and the next stop is the card's close button. The following
        // Tab escapes the card's focus scope instead of looping on it.
        await tab();
        expect(find.text(description), findsOneWidget);
        final focused = FocusManager.instance.primaryFocus!.context!;
        expect(
          focused.findAncestorWidgetOfExactType<DashronymCloseButton>(),
          isNotNull,
        );
      }

      // Past the last card, the web hands focus back to the browser; other
      // platforms wrap to the first trigger.
      await tab();
      expect(find.text('Command Line Interface'), findsNothing);
      expect(
        find.text('Software Development Kit'),
        kIsWeb ? findsNothing : findsOneWidget,
      );
    },
  );

  testWidgets('independent scopes do not dismiss each other', (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      _testHarness(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DashronymScope(
              registry: DashronymRegistry(<String, String>{}),
              child: DashronymInline(
                acronym: 'SDK',
                description: 'Software Development Kit',
                theme: _theme(),
                textStyle: const TextStyle(),
              ),
            ),
            const SizedBox(width: 24),
            DashronymScope(
              registry: DashronymRegistry(<String, String>{}),
              child: DashronymInline(
                acronym: 'API',
                description: 'Application Programming Interface',
                theme: _theme(),
                textStyle: const TextStyle(),
              ),
            ),
          ],
        ),
      ),
    );

    tester.semantics.tap(find.semantics.byLabel('SDK'));
    await tester.pumpAndSettle();
    tester.semantics.tap(find.semantics.byLabel('API'));
    await tester.pumpAndSettle();

    expect(find.text('Software Development Kit'), findsOneWidget);
    expect(find.text('Application Programming Interface'), findsOneWidget);

    semantics.dispose();
  });

  testWidgets('a custom card opens in a section with saved expansion state', (
    tester,
  ) async {
    final section = ExpansibleController();
    addTearDown(section.dispose);
    await tester.pumpWidget(
      _testHarness(
        Expansible(
          key: const PageStorageKey('section'),
          controller: section,
          headerBuilder: (_, _) => const Text('Section'),
          bodyBuilder: (_, _) => DashronymText(
            'SDK',
            registry: DashronymRegistry({'SDK': 'Kit'}),
            tooltipBuilder: (_, details) => Text(details.description),
          ),
        ),
      ),
    );
    section.expand();
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Kit'), findsOneWidget);
    expect(section.isExpanded, isTrue);
  });

  testWidgets('a custom card keeps its own scroll offset only while open', (
    tester,
  ) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    final bucket = PageStorageBucket();
    Widget article(String description) => _testHarness(
      PageStorage(
        bucket: bucket,
        child: SingleChildScrollView(
          key: const PageStorageKey('article'),
          controller: page,
          child: Column(
            children: [
              const SizedBox(height: 200),
              DashronymText(
                'SDK',
                registry: DashronymRegistry({'SDK': description}),
                tooltipBuilder: (_, details) => SizedBox(
                  height: 1500,
                  child: Text(details.description),
                ),
              ),
              const SizedBox(height: 1000),
            ],
          ),
        ),
      ),
    );
    ScrollPosition cardPosition(String description) =>
        Scrollable.of(tester.element(find.text(description))).position;

    await tester.pumpWidget(article('Kit'));
    page.jumpTo(100);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    expect(cardPosition('Kit').pixels, 0);

    cardPosition('Kit').jumpTo(250);
    await tester.pumpWidget(article('Updated kit'));
    await tester.pumpAndSettle();
    expect(cardPosition('Updated kit').pixels, 250);
    expect(page.offset, 100);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Updated kit'), findsNothing);
    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    expect(cardPosition('Updated kit').pixels, 0);

    // Remount the article to verify its saved offset was never overwritten.
    await tester.pumpWidget(_testHarness(const SizedBox.shrink()));
    await tester.pumpWidget(article('Kit'));
    await tester.pumpAndSettle();
    expect(page.offset, 100);
  });

  testWidgets('Custom tooltip builder clamps width in landscape', (
    tester,
  ) async {
    const customTooltipKey = ValueKey('custom-tooltip');
    await tester.binding.setSurfaceSize(const Size(640, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _testHarness(
        DashronymInline(
          acronym: 'SDK',
          description: 'Software Development Kit',
          theme: _theme(),
          textStyle: const TextStyle(fontSize: 18),
          tooltipBuilder: (context, details) {
            return DecoratedBox(
              key: customTooltipKey,
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SizedBox(
                width: 900,
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Custom tooltip content that would otherwise overflow horizontally when space is tight.',
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('SDK'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    final renderBox = tester.renderObject<RenderBox>(
      find.byKey(customTooltipKey),
    );
    final width = renderBox.size.width;
    final maxExpectedWidth = 640 - DashronymTooltipConstraints.outerGutter * 2;
    expect(width, lessThanOrEqualTo(maxExpectedWidth));
    expect(width, closeTo(600, 0.1));
  });

  testWidgets('DashronymInline uses custom tooltipBuilder when provided', (
    tester,
  ) async {
    final tooltipKey = GlobalKey();

    await tester.pumpWidget(
      _testHarness(
        DashronymInline(
          acronym: 'API',
          description: 'Application Programming Interface',
          theme: _theme(),
          textStyle: const TextStyle(),
          tooltipBuilder: (context, details) {
            return GestureDetector(
              key: tooltipKey,
              onTap: details.hideTooltip,
              child: PhysicalModel(
                color: const Color(0xFFFFFFFF),
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(details.description),
                ),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('API'));
    await tester.pumpAndSettle();

    expect(find.byKey(tooltipKey), findsOneWidget);

    await tester.tap(find.byKey(tooltipKey));
    await tester.pumpAndSettle();

    expect(find.byKey(tooltipKey), findsNothing);
  });

  testWidgets('reacts to updates, metrics changes, and scrolls', (
    tester,
  ) async {
    final themeNotifier = ValueNotifier(
      const DashronymTheme(
        enableHover: false,
        tooltipFadeDuration: Duration(milliseconds: 120),
        tooltipMinWidth: 140,
        hoverShowDelay: Duration(milliseconds: 10),
        hoverHideDelay: Duration(milliseconds: 20),
      ),
    );

    var useScroll = true;
    late StateSetter toggleLayout;

    await tester.pumpWidget(
      _testHarness(
        StatefulBuilder(
          builder: (context, setState) {
            toggleLayout = setState;
            return ValueListenableBuilder<DashronymTheme>(
              valueListenable: themeNotifier,
              builder: (context, theme, _) {
                final inline = DashronymInline(
                  key: const ValueKey('inline'),
                  acronym: 'SDK',
                  description: 'Software Development Kit',
                  theme: theme,
                  textStyle: const TextStyle(),
                );

                Widget child;
                if (useScroll) {
                  child = SizedBox(
                    height: 200,
                    child: ListView(
                      padding: const EdgeInsets.all(8),
                      children: [
                        const SizedBox(height: 16),
                        inline,
                        const SizedBox(height: 320),
                      ],
                    ),
                  );
                } else {
                  child = inline;
                }

                return FocusTraversalGroup(child: child);
              },
            );
          },
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('inline')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    themeNotifier.value = themeNotifier.value.copyWith(
      tooltipFadeDuration: const Duration(milliseconds: 60),
      hoverHideDelay: const Duration(milliseconds: 30),
    );
    await tester.pump();

    tester.binding.handleMetricsChanged();
    await tester.pump();

    // Start beside the card, which keeps its own drags.
    await tester.dragFrom(
      tester.getTopLeft(find.byType(ListView)) + const Offset(4, 4),
      const Offset(0, -60),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);

    toggleLayout(() {
      useScroll = false;
    });
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('inline')));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    final state = tester.state(find.byKey(const ValueKey('inline')));
    // Intentionally using `dynamic` to access the internal test helper `debugRemoveEntry()`.
    // This bypasses type safety, but is appropriate for test code to verify internal state.
    (state as dynamic).debugRemoveEntry();
    await tester.tap(find.byKey(const ValueKey('inline')));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);

    await tester.tap(find.byKey(const ValueKey('inline')));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    await tester.tap(find.byTooltip('Hide definition for SDK'));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);
  });

  for (final (name, builder) in <(String, DashronymTooltipBuilder?)>[
    ('stock', null),
    (
      'custom',
      (_, details) => SizedBox(height: 80, child: Text(details.description)),
    ),
  ]) {
    testWidgets('a $name card keeps taps, swipes and hover from the page '
        'behind it', (tester) async {
      var deleted = false;
      var taps = 0;
      await tester.pumpWidget(
        testHost(
          Align(
            alignment: Alignment.topLeft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DashronymText(
                  'SDK',
                  registry: DashronymRegistry({'SDK': 'Kit'}),
                  tooltipBuilder: builder,
                ),
                Dismissible(
                  key: const ValueKey('row'),
                  onDismissed: (_) => deleted = true,
                  child: GestureDetector(
                    onTap: () => taps++,
                    child: SizedBox(
                      width: 600,
                      height: 200,
                      // Enough terms to lie under any part of the card.
                      child: DashronymText(
                        'API ' * 200,
                        registry: DashronymRegistry({'API': 'Interface'}),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.bySemanticsLabel('SDK'));
      await tester.pumpAndSettle();
      final definition = find.text('Kit');
      expect(definition, findsOneWidget);

      await tester.tap(definition);
      await tester.pumpAndSettle();
      expect(definition, findsOneWidget);
      expect(taps, 0);

      await tester.drag(definition, const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(deleted, isFalse);
      expect(definition, findsOneWidget);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(definition));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(definition, findsOneWidget);
      expect(find.text('Interface'), findsNothing);
    });
  }

  testWidgets('a finger can rest on the card of selectable text', (
    tester,
  ) async {
    await tester.pumpWidget(
      testHost(
        SelectableRegion(
          selectionControls: emptyTextSelectionControls,
          child: SizedBox.expand(
            child: Align(
              alignment: Alignment.topLeft,
              child: DashronymText(
                'SDK',
                registry: DashronymRegistry({'SDK': 'Kit'}),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    final finger = await tester.startGesture(
      tester.getCenter(find.text('Kit')),
    );
    // Long enough to show the press, and short of a long press.
    for (var frame = 0; frame < 25; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('Kit'), findsOneWidget);
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('Kit'), findsOneWidget);
  });

  testWidgets('a long definition scrolls from anywhere on its card', (
    tester,
  ) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(
      testHost(
        ListView(
          controller: page,
          children: [
            DashronymText(
              'SDK',
              registry: DashronymRegistry({'SDK': 'Long definition. ' * 200}),
            ),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    final definition = find.textContaining('Long definition.');
    final close = find.byTooltip('Hide definition for SDK');
    final closeRect = tester.getRect(close);
    final card = tester.getRect(find.byType(DashronymTooltipCard));
    double top() => tester.getTopLeft(definition).dy;

    for (final (part, point) in [
      ('Close', closeRect.center),
      ('the padding', card.topRight + const Offset(-4, 40)),
      ('the icon', card.centerLeft + const Offset(20, 0)),
      ('the words', card.center),
    ]) {
      var before = top();
      await tester.dragFrom(point, const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(definition, findsOneWidget, reason: 'swipe on $part');
      expect(top(), lessThan(before), reason: 'swipe on $part');

      before = top();
      final wheel = TestPointer(1, PointerDeviceKind.mouse)..hover(point);
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, 60)));
      await tester.pumpAndSettle();
      expect(definition, findsOneWidget, reason: 'wheel on $part');
      expect(top(), lessThan(before), reason: 'wheel on $part');
    }
    expect(page.offset, 0);
    expect(tester.getRect(close), closeRect);
  });

  Future<Finder> openLongCard(WidgetTester tester) async {
    await tester.pumpWidget(
      testHost(
        Align(
          alignment: Alignment.topLeft,
          child: DashronymText(
            'SDK',
            registry: DashronymRegistry({'SDK': 'Long definition. ' * 200}),
          ),
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    return find.textContaining('Long definition.');
  }

  testWidgets('one tap on Close closes a card whose text is still moving', (
    tester,
  ) async {
    final definition = await openLongCard(tester);
    final scrollable = find.ancestor(
      of: definition,
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    await tester.fling(scrollable, const Offset(0, -150), 1500);
    await tester.pump(const Duration(milliseconds: 50));
    expect(position.isScrollingNotifier.value, isTrue);

    await tester.tap(find.byTooltip('Hide definition for SDK'));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsNothing);
  });

  testWidgets(
    'overscroll and scrollbars belong to the definition alone',
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
    (tester) async {
      final definition = await openLongCard(tester);
      final close = find.byTooltip('Hide definition for SDK');
      var decorations = 0;
      for (final decoration in [
        find.byType(GlowingOverscrollIndicator),
        find.byType(RawScrollbar),
      ]) {
        final around = find.ancestor(of: definition, matching: decoration);
        if (around.evaluate().isEmpty) continue;
        decorations++;
        expect(find.ancestor(of: close, matching: decoration), findsNothing);
      }
      expect(decorations, greaterThan(0));
    },
  );

  testWidgets('a scroll action moves the definition by most of what shows', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(150, 300);
    addTearDown(tester.view.reset);
    final definition = await openLongCard(tester);
    final scrollable = find.ancestor(
      of: definition,
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;

    tester.semantics.performAction(
      find.semantics.byAction(SemanticsAction.scrollUp),
      SemanticsAction.scrollUp,
    );
    await tester.pumpAndSettle();
    // Flutter's step for one action, so the next screen overlaps this one.
    expect(position.pixels, moreOrLessEquals(position.viewportDimension * .8));
  });

  testWidgets('DashronymInline hides tooltip on orientation change', (
    tester,
  ) async {
    // Rotate the window itself: a surface-size override leaves the view's
    // metrics alone, so it doesn't count as this view changing.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _testHarness(
        DashronymInline(
          acronym: 'SDK',
          description: 'Software Development Kit',
          theme: _theme(),
          textStyle: const TextStyle(),
        ),
      ),
    );

    await tester.tap(find.text('SDK'));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    tester.view.physicalSize = const Size(640, 360);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(DashronymTooltipCard), findsNothing);
  });

  testWidgets('local orientation changes dismiss an open definition', (
    tester,
  ) async {
    final registry = DashronymRegistry({'SDK': 'Kit'});
    Widget page(Size size) => testHost(
      MediaQuery(
        data: MediaQueryData(size: size),
        child: Center(child: DashronymText('SDK', registry: registry)),
      ),
    );
    final term = find.bySemanticsLabel('SDK');
    final close = find.byTooltip('Hide definition for SDK');
    await tester.pumpWidget(page(const Size(400, 600)));
    await tester.tap(term);
    await tester.pumpAndSettle();
    // Resizing a pane without changing its orientation keeps the card.
    await tester.pumpWidget(page(const Size(440, 600)));
    await tester.pumpAndSettle();
    expect(close, findsOneWidget);
    await tester.pumpWidget(page(const Size(600, 440)));
    await tester.pumpAndSettle();
    expect(close, findsNothing);
    await tester.tap(term);
    await tester.pumpAndSettle();
    expect(close, findsOneWidget);

    // Reopen after layout, before the old portal removal callback runs.
    tester.binding.addPostFrameCallback((_) {
      tester.semantics.tap(find.semantics.byLabel('SDK'));
    });
    await tester.pumpWidget(page(const Size(400, 600)));
    await tester.pumpAndSettle();
    expect(close, findsOneWidget);
  });

  for (final shared in [true, false]) {
    testWidgets('moving a keyed term between panes, shared scope: $shared', (
      tester,
    ) async {
      final registry = DashronymRegistry({'SDK': 'Kit'});
      final term = DashronymText('SDK', key: GlobalKey());
      Widget page(bool right) {
        Widget pane(bool second) {
          final child = Center(
            child: second == right ? term : const SizedBox(),
          );
          return Expanded(
            child: shared
                ? child
                : DashronymScope(registry: registry, child: child),
          );
        }

        return testHost(
          DashronymScope(
            registry: registry,
            child: Row(children: [pane(false), pane(true)]),
          ),
        );
      }

      final close = find.byTooltip('Hide definition for SDK');
      await tester.pumpWidget(page(false));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(close, findsOneWidget);
      await tester.pumpWidget(page(true));
      await tester.pumpAndSettle();
      expect(close, shared ? findsOneWidget : findsNothing);
      if (!shared) {
        await tester.tap(find.bySemanticsLabel('SDK'));
        await tester.pumpAndSettle();
        expect(close, findsOneWidget);
      }
    });
  }

  for (final activation in ['tap', 'Tab', 'Tab to Close']) {
    testWidgets('jump past a kept-alive term after $activation', (
      tester,
    ) async {
      final page = ScrollController();
      addTearDown(page.dispose);
      final registry = DashronymRegistry({'SDK': 'Kit'});
      await tester.pumpWidget(
        testHost(
          ListView.builder(
            controller: page,
            itemExtent: 90,
            itemCount: 120,
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: false,
            addSemanticIndexes: false,
            itemBuilder: (_, index) => index == 0
                ? KeepAlive(
                    keepAlive: true,
                    child: Center(
                      child: DashronymText('SDK', registry: registry),
                    ),
                  )
                : Text('Item $index'),
          ),
        ),
      );
      final term = find.bySemanticsLabel('SDK');
      final original = tester.element(term);
      final close = find.byTooltip('Hide definition for SDK');
      if (activation == 'tap') {
        await tester.tap(term);
      } else {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        if (activation == 'Tab to Close') {
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        }
      }
      await tester.pumpAndSettle();
      expect(close, findsOneWidget);
      if (activation == 'Tab to Close') {
        expect(
          tester.getSemantics(close).flagsCollection.isFocused,
          Tristate.isTrue,
        );
      }
      page.jumpTo(7400);
      await tester.pumpAndSettle();
      expect(close, findsNothing);
      page.jumpTo(0);
      await tester.pumpAndSettle();
      expect(tester.element(term), same(original));
      expect(close, findsNothing);
      await tester.tap(term);
      await tester.pumpAndSettle();
      expect(close, findsOneWidget);
    });
  }

  testWidgets('scrolling an outer viewport dismisses a nested term', (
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
              const SizedBox(height: 200),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DashronymText(
                  'SDK',
                  registry: DashronymRegistry({'SDK': 'Kit'}),
                ),
              ),
              const SizedBox(height: 1000),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('SDK'));
    await tester.pumpAndSettle();
    expect(find.text('Kit'), findsOneWidget);
    page.jumpTo(350);
    await tester.pumpAndSettle();
    expect(find.text('Kit'), findsNothing);
  });

  testWidgets('Scrolling dismisses a visible tooltip', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _testHarness(
        SizedBox(
          height: 200,
          child: SingleChildScrollView(
            controller: controller,
            child: Column(
              children: [
                const SizedBox(height: 16),
                DashronymInline(
                  acronym: 'SDK',
                  description: 'Software Development Kit',
                  theme: _theme(),
                  textStyle: const TextStyle(),
                ),
                const SizedBox(height: 400),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('SDK'));
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    // A queued scroll dismissal belongs only to the original card.
    controller.jumpTo(5);
    final trigger = find.semantics.byLabel('SDK');
    tester.semantics.tap(trigger);
    tester.semantics.tap(trigger);
    await tester.pumpAndSettle();
    expect(find.byType(DashronymTooltipCard), findsOneWidget);

    controller.jumpTo(30);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(DashronymTooltipCard), findsNothing);
  });
}
