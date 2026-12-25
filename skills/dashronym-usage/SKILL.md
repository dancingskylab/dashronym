---
name: dashronym-usage
description: Add accessible acronym definitions to Flutter text with the dashronym package, theme them to match Material, Cupertino or a custom design system, write custom tooltip content, and test apps that use them. Use when an app depends on dashronym or asks for inline glossary, abbreviation or acronym tooltips.
---

# Using dashronym

Dashronym turns registered acronyms in Flutter text into keyboard- and
screen-reader-accessible buttons that open a definition card. It depends only
on the Flutter SDK, so it works in any Flutter app.

## Pick the version

Check `flutter --version` and `flutter pub outdated`. On Flutter 3.50 or later
with Dart 3.14 or later, use `dashronym: ^0.3.0`. Update older constraints
explicitly because `^0.2.1` excludes `0.3.0`. For apps testing the
`1.0.0-rc.1` checkout, the Dart code compiles unchanged. Label text inside
controls as shown below, and follow MIGRATION.md for the local override.
A `^0.3.0` constraint excludes 1.0.
If the app must stay on Flutter 3.38.1 through 3.49 with Dart 3.10 or later,
use `dashronym: ^0.2.1`.

Import only `package:dashronym/dashronym.dart`. Never import from `src/`.

## Build the registry once

Create a `DashronymRegistry` from a `Map<String, String>` at the UI boundary,
such as a top-level `final`, a provider or a state object. Don't build it
inside `build`.

```dart
final acronyms = DashronymRegistry({
  'API': 'Application Programming Interface',
  'SDK': 'Software Development Kit',
});
```

## Render text

- Existing text: `Text('Install the SDK.').dashronyms(registry: acronyms)`.
  It also works on `Text.rich(...)` and keeps span styles and `WidgetSpan`s.
- New text: `DashronymText('Install the SDK.', registry: acronyms)`.
- Many widgets: wrap them in `DashronymScope(registry: acronyms, child: ...)`
  and omit `registry` below it. A scope also keeps one card open at a time.

Registered uppercase acronyms of 2 to 10 ASCII letters match as bare words by
default. `(SDK)`, `'SDK'` and `"SDK"` match too. To require markers, pass
`config: const DashronymConfig(enableBareAcronyms: false)`.
To keep punctuation in prose such as `Software Development Kit (SDK)`, use
`config: DashronymConfig.withMarkers(acceptMarkers: const [])`. Keep a term
and its markers in one span. In 1.0.0-rc.1, changing style inside a word
doesn't create a word boundary.

Bare terms also match right beside letters of another script, as in
`このSDKを`. In 1.0.0-rc.1 a digit of any script or a subscript next to a bare
term keeps the word whole, as in `SDK２`. Write `(SDK)２` to match it.

In 1.0.0-rc.1 a link made entirely of terms keeps its original text and
action. Use separate spans for a link and a glossary trigger if you want
both. A paragraph semantics label replaces non-interactive prose labels.

In 1.0.0-rc.1 common buttons, list tiles, fields and headings take their
name from the sentence, including the terms. Use `semanticsLabel` for a
custom name. Check reading order in rows that combine several labels.

```dart
ListTile(
  title: DashronymText(
    'Install the SDK',
    registry: acronyms,
    semanticsLabel: 'Open the SDK installation guide',
  ),
  onTap: openGuide,
)
```

Don't put terms in controls that merge their content, such as
`CheckboxListTile`. Activating the row toggles the control, not the term.

## Theme

Install one `DashronymThemeScope` in the app's `builder`, so it covers every
route. Don't put `DashronymTheme` in `ThemeData.extensions`: 0.3.0 doesn't read
it, and it isn't a `ThemeExtension` anymore.

```dart
MaterialApp(
  builder: (context, child) => DashronymThemeScope(
    data: dashronymThemeFromMaterial(Theme.of(context)),
    child: child!,
  ),
  home: const HomePage(),
)
```

- Without a theme, the card picks a light or dark surface that contrasts with
  the surrounding text, and paints its own icons.
- For a Material or Cupertino look, copy `dashronymThemeFromMaterial` or
  `dashronymThemeFromCupertino` from the package README into the app. They are
  recipes, not package APIs.
- The nearest theme wins: a `theme` passed to the widget, then the nearest
  `DashronymScope.theme` or `DashronymThemeScope`, then the defaults.

## Custom tooltip content

Pass `tooltipBuilder: (context, details) => ...` to a widget or scope. The
package still positions the card, keeps it in the viewport, and handles focus
and dismissal. The builder must:

- Show `details.description`, and usually `details.acronym`.
- Give every control a visible label or tooltip, and keep it reachable by
  keyboard.
- Close through `details.hideTooltip`, which returns focus to the acronym.
- Not trap focus or open its own overlays for the definition.

## Test apps that use dashronym

- Open a card with `await tester.tap(find.bySemanticsLabel('SDK'))`, then
  `pumpAndSettle`. The trigger shares the paragraph's text layout, so avoid
  relying on a separate `Text` widget for each term.
- Find the open card: `find.bySemanticsLabel('Definition for SDK')`.
- Find its close button: `find.byTooltip('Hide definition for SDK')`.
- The acronym is one semantics node: a focusable button labeled `SDK` with an
  expanded state, and an expand or collapse action that matches it.
- Find the prose around a term with `find.semantics.byLabel(RegExp('Install'))`.
- For text inside a button, check
  `await expectLater(tester, meetsGuideline(labeledTapTargetGuideline))`.
- Keyboard: Tab focuses an acronym and opens its card, the next Tab reaches the
  close button, and Escape closes the card.
- With a long stock definition in 1.0.0-rc.1, test Page Down from both the
  term and Close. The definition should move while the article stays still.
