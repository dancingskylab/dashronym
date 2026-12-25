// Platform variants exercise Flutter's semantics tree and outgoing events.
// VoiceOver and TalkBack speech and cursor movement need device checks.
import 'dart:ui' show SemanticsAction, SemanticsHitTestBehavior, Tristate;

import 'package:dashronym/dashronym.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashronym_test_host.dart';

const _platforms = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.macOS,
  TargetPlatform.linux,
  TargetPlatform.android,
});

Widget _paragraph({required bool supportsAnnounce}) => testHost(
  MediaQuery(
    data: MediaQueryData(
      accessibleNavigation: true,
      supportsAnnounce: supportsAnnounce,
    ),
    child: Center(
      child: DashronymText(
        'استخدم SDK ثم API الآن',
        textDirection: TextDirection.rtl,
        registry: DashronymRegistry({
          'SDK': 'Software Development Kit',
          'API': 'Application Programming Interface',
        }),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'semantic activation reopens a card after keyboard focus moves on',
    variant: _platforms,
    (tester) async {
      await tester.pumpWidget(_paragraph(supportsAnnounce: true));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      tester.semantics.tap(
        find.semantics.byPredicate(
          (node) => node.tooltip == 'Hide definition for SDK',
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hide definition for API'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      tester.semantics.tap(find.semantics.byLabel('SDK'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hide definition for SDK'), findsOneWidget);
      expect(
        find.semantics.byLabel('Definition for SDK').evaluate().single.value,
        'Software Development Kit',
      );
    },
  );

  testWidgets('pending speech uses the updated definition', (tester) async {
    Future<void> render(String definition) => tester.pumpWidget(
      testHost(
        MediaQuery(
          data: const MediaQueryData(supportsAnnounce: true),
          child: Center(
            child: DashronymText(
              'SDK',
              registry: DashronymRegistry({'SDK': definition}),
            ),
          ),
        ),
      ),
    );
    await render('Old');
    tester.semantics.tap(find.semantics.byLabel('SDK'));
    await tester.pump(const Duration(milliseconds: 50));
    await render('New');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('New'), findsOneWidget);
    expect(tester.takeAnnouncements().map((event) => event.message), [
      'Showing definition for SDK. New',
    ]);
  });

  testWidgets(
    'Tab to close exposes one focused button and announces its action on macOS',
    variant: _platforms,
    (tester) async {
      await tester.pumpWidget(_paragraph(supportsAnnounce: true));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeAnnouncements(), hasLength(1));

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 250));
      final close = tester.getSemantics(
        find.byTooltip('Hide definition for SDK'),
      );
      expect(close.flagsCollection.isFocused, Tristate.isTrue);
      expect(close.flagsCollection.isButton, isTrue);
      expect(close.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(tester.takeAnnouncements(), [
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS)
          isAccessibilityAnnouncement(
            'Close definition for SDK',
            textDirection: TextDirection.rtl,
          ),
      ]);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hide definition for SDK'), findsNothing);
    },
  );

  testWidgets(
    'leaving close before speech cancels the pending announcement',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await tester.pumpWidget(_paragraph(supportsAnnounce: true));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 250));
      tester.takeAnnouncements();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeAnnouncements(), isEmpty);
    },
  );

  testWidgets(
    'semantic dismissal restores focus and preserves the next prose node',
    variant: _platforms,
    (tester) async {
      await tester.pumpWidget(_paragraph(supportsAnnounce: false));
      final trigger = find.semantics.byLabel('SDK');
      final prose = find.semantics.byPredicate(
        (node) => node.label.trim() == 'ثم',
      );
      final triggerId = trigger.evaluate().single.id;
      final proseId = prose.evaluate().single.id;

      // Flutter omits the focus action on iOS. A browser sends it before the
      // press that opens the card.
      if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS) {
        tester.semantics.tap(trigger);
      } else {
        tester.semantics.performAction(trigger, SemanticsAction.focus);
      }
      await tester.pumpAndSettle();
      final card = find.semantics.byLabel('Definition for SDK');
      expect(card.evaluate().single.flagsCollection.isLiveRegion, isTrue);
      expect(card.evaluate().single.value, 'Software Development Kit');
      // The card already speaks its title and value. The painted text
      // must not add two more stops on the way to the close button.
      expect(trigger.evaluate(), hasLength(1));
      expect(
        find.semantics.byLabel('Software Development Kit').evaluate(),
        isEmpty,
      );

      final close = find.semantics.byPredicate(
        (node) => node.tooltip == 'Hide definition for SDK',
      );
      // AppKit and Linux ATK need an explicit name. iOS and browsers
      // already include the tooltip in the name.
      final needsName =
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.linux);
      expect(
        close.evaluate().single.label,
        needsName ? 'Close definition for SDK' : '',
      );
      tester.semantics.tap(close);
      await tester.pumpAndSettle();
      expect(card.evaluate(), isEmpty);
      final restored = trigger.evaluate().single;
      expect(restored.id, triggerId);
      expect(restored.flagsCollection.isFocused, Tristate.isTrue);
      expect(prose.evaluate().single.id, proseId);
      expect(tester.takeAnnouncements(), isEmpty);
    },
  );

  // A browser focuses the button before it sends the click.
  testWidgets('each press in a browser toggles the card', skip: !kIsWeb, (
    tester,
  ) async {
    await tester.pumpWidget(_paragraph(supportsAnnounce: false));
    final term = find.semantics.byLabel('SDK');
    final card = find.text('Software Development Kit');
    // A screen reader that only moves to the term leaves the card closed.
    tester.semantics.performAction(term, SemanticsAction.focus);
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    for (final matcher in [findsOneWidget, findsNothing, findsOneWidget]) {
      tester.semantics.performAction(term, SemanticsAction.focus);
      await tester.pump();
      tester.semantics.tap(term);
      await tester.pumpAndSettle();
      expect(card, matcher);
      expect(
        term.evaluate().single.flagsCollection.isFocused,
        Tristate.isTrue,
      );
    }
  });

  // A browser finds what lies under a finger from the semantics tree. While
  // the card is open, its anchor sits over the button.
  testWidgets(
    'an open card leaves its term to touch in a browser',
    skip: !kIsWeb,
    (
      tester,
    ) async {
      await tester.pumpWidget(_paragraph(supportsAnnounce: false));
      final term = find.semantics.byLabel('SDK');
      final anchor = find.semantics.byPredicate(
        (node) => node.hitTestBehavior == SemanticsHitTestBehavior.transparent,
      );
      expect(anchor, findsNothing);
      for (final open in [true, false]) {
        tester.semantics.performAction(term, SemanticsAction.focus);
        await tester.pump();
        tester.semantics.tap(term);
        await tester.pumpAndSettle();
        expect(
          find.text('Software Development Kit'),
          open ? findsOneWidget : findsNothing,
        );
        if (open) {
          expect(anchor, findsOne);
          expect(
            anchor.evaluate().single.rect.size,
            term.evaluate().single.rect.size,
          );
        } else {
          expect(anchor, findsNothing);
        }
      }
    },
  );

  testWidgets(
    'rapid semantic taps announce only the active definition in RTL',
    variant: _platforms,
    (tester) async {
      await tester.pumpWidget(_paragraph(supportsAnnounce: true));
      tester.semantics.tap(find.semantics.byLabel('SDK'));
      await tester.pump(const Duration(milliseconds: 50));
      tester.semantics.tap(find.semantics.byLabel('API'));
      // Announcement timers can outlast the animation.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(tester.takeAnnouncements(), [
        isAccessibilityAnnouncement(
          'Showing definition for API. Application Programming Interface',
          textDirection: TextDirection.rtl,
        ),
      ]);
    },
  );
}
