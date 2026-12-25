# ![Dashronym — Inline definitions for Flutter. SDK opens a card that reads Software Development Kit.](assets/dashronym.png)

[![CI](https://github.com/dancingskylab/dashronym/actions/workflows/ci.yml/badge.svg?branch=main&event=push)](https://github.com/dancingskylab/dashronym/actions/workflows/ci.yml)
[![pub package](https://img.shields.io/pub/v/dashronym.svg)](https://pub.dev/packages/dashronym)
[![coverage gate](https://img.shields.io/badge/coverage-%E2%89%A595%25%20lines%20%7C%20%E2%89%A585%25%20branches-brightgreen)](https://github.com/dancingskylab/dashronym/actions/workflows/ci.yml)
[![license](https://img.shields.io/github/license/dancingskylab/dashronym)](LICENSE)

Dashronym adds inline definitions to Flutter text. Define **SDK** once,
then let readers look it up without leaving the sentence.

- **Keep your text.** Add `.dashronyms()` to an existing `Text` or
  [`Text.rich`](#rich-text). [Mark terms](#matching) like `(C++)` when
  punctuation is part of the name.
- **Share a glossary.** Use [one registry](#share-a-registry) across a
  page or your whole app.
- **Support different ways to read.** Readers can use [touch, hover,
  a keyboard or a screen reader](#accessibility-and-interaction).
- **Match your app.** Use the built-in card, [theme it](#theme) or
  [build your own](#custom-tooltip-content). Flutter is the only runtime
  dependency.

[Watch the demo](screenshots/0_dashronym.gif) ·
[Runnable example](example/lib/quick_start.dart) ·
[API reference](https://pub.dev/documentation/dashronym/latest/) ·
[Upgrading](#upgrading-an-existing-app) · [Feedback](#feedback)

## Quick start

With Flutter 3.50 and Dart 3.14 or later, run this in your app to install
the latest compatible stable release.

```sh
flutter pub add dashronym
```

Add these imports and definitions above your page's widget class.

```dart
import 'package:dashronym/dashronym.dart';
import 'package:flutter/widgets.dart';

final terms = DashronymRegistry({
  'SDK': 'Software Development Kit',
  'C++': 'A programming language used to build native apps.',
});

final installTip = const Text('Install the (C++) SDK.').dashronyms(
  registry: terms,
);
```

Put `Center(child: installTip)` on the page. Readers see
“Install the **C++** **SDK**.” with both terms underlined.

- Tap **SDK** to read **Software Development Kit**.
- Tab to **C++** to open its definition. The parentheses mark the whole
  term, including both plus signs. Press Escape to close the card.

For an existing `Text`, add `.dashronyms(registry: terms)`. You can also
write `DashronymText('Install the SDK.', registry: terms)`.

To try **1.0.0-rc.1** locally or pin the candidate once published, follow the
[migration guide](MIGRATION.md).

### Run the example

The [small example](example/lib/quick_start.dart) runs with Flutter and Dashronym
alone. To try it from a [checkout](https://github.com/dancingskylab/dashronym),
run these commands.

```sh
cd example
flutter pub get
flutter run -d chrome -t main.dart
```

For the [full example app](example/lib/main.dart), run
`flutter run -d chrome -t lib/main.dart` from the same directory.
Select a sentence across an acronym, try a custom card or switch your
system between light and dark mode.

## Share a registry

Wrap a page or section in `DashronymScope` to reuse its definitions.

```dart
DashronymScope(
  registry: terms,
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const DashronymText('Install the SDK.'),
      const Text('Try the (C++) sample.').dashronyms(),
    ],
  ),
)
```

Explicit widget arguments override the nearest scope. Each scope keeps
one definition open at a time, independently of other scopes.

## Matching

Only registered terms become interactive. By default, bare words match
when they contain 2–10 uppercase ASCII letters, also right beside letters of
another script, as in `このSDKを`. A digit or subscript next to the word, as
in `SDK2` or `CO₂`, keeps it whole. Use markers for mixed case, punctuation,
terms beside digits and terms in other scripts. The examples assume all
terms except `XYZ` are in your registry.

| In your text | What readers see | How it works |
| --- | --- | --- |
| `Install the SDK.` | Install the **SDK**. | The whole word opens a definition. |
| `Try (OAuth) or (C++).` | Try **OAuth** or **C++**. | Markers disappear around each match. |
| `Read (צהל).` | Read **צהל**. | The term keeps its original spelling. |
| `A missing (XYZ).` | A missing (XYZ). | An unknown term stays as written. |

Parentheses and straight single and double quotes are markers by default.
If the parentheses belong in your sentence, disable markers and keep bare
matching. This preserves both parentheses in `Software Development Kit (SDK)`.

```dart
DashronymText(
  'Software Development Kit (SDK)',
  registry: terms,
  config: DashronymConfig.withMarkers(acceptMarkers: const []),
)
```

To require markers instead, use
`const DashronymConfig(enableBareAcronyms: false)`. To choose different
delimiters, use `DashronymConfig.withMarkers(acceptMarkers: const ['«»'])`.
Set `minLen` and `maxLen` to change the length limits.

In a [compiled Dart benchmark](https://github.com/dancingskylab/dashronym/blob/main/example/benchmark/README.md#parser-benchmark)
on an Apple M4, parsing 100 short English and Arabic text runs took
**about 79% less time** in 1.0.0-rc.1 than in 0.3.0. This measures the
parser alone. Flutter layout and painting are outside the timer.

## Rich text

Use `Text.rich` to keep the surrounding styles.

```dart
const Text.rich(
  TextSpan(
    text: 'Install the ',
    children: [
      TextSpan(text: 'SDK', style: TextStyle(fontWeight: FontWeight.bold)),
      TextSpan(text: '.'),
    ],
  ),
).dashronyms(registry: terms)
```

Keep each term and its markers within one `TextSpan`. In **1.0.0-rc.1**,
a style change inside a word no longer creates a word boundary. If only
the last letter of `CAFÉ` is bold, `CAF` still won't match. Dashronym
skips matching inside spans with an explicit
`semanticsLabel`. Embedded widgets keep their state when the glossary
loads or changes.

In **1.0.0-rc.1**, a link whose text consists entirely of terms, such as
`SDK` or `(SDK)`, keeps its original text and action. In a link labeled
`Read the (SDK)`, the words “Read the” still follow the link and **SDK**
opens its definition. Use separate spans to choose the two targets explicitly.

`DashronymText` takes the same layout arguments as `Text`, including `hyphens`,
and applies the text-spacing overrides that platforms such as the web publish
for accessibility.

In **1.0.0-rc.1**, selecting and copying across terms in text spans preserves
sentence order, including in mixed-direction text. For example,
`Install the (C++) SDK.` copies as `Install the C++ SDK.` without added
direction marks. Text around an embedded widget copies in source order,
even across line breaks. Flutter handles selection inside the widget.
Selecting the whole page leaves out open definitions. To let readers
copy a custom definition independently, give it its own `SelectableRegion`.

## Works with any design system

Flutter is the only runtime dependency. The default card works in
`MaterialApp`, `CupertinoApp`, `WidgetsApp` and custom designs. Its surface
contrasts with the surrounding text. It uses readable colors from the
ambient `DefaultTextStyle` and `IconTheme` and paints its own icons.

## Theme

Pass a `DashronymTheme` to one widget or a `DashronymScope`, or provide it to
the whole app with `DashronymThemeScope`. Set your app's `builder` to
apply a theme to every route.

```dart
// In MaterialApp, CupertinoApp or WidgetsApp
builder: (context, child) => DashronymThemeScope(
  data: const DashronymTheme(
    acronymStyle: TextStyle(color: Color(0xFF3F51B5)),
    tooltipMaxWidth: 360,
  ),
  child: child!,
),
```

An explicit widget theme takes precedence, followed by the nearest
`DashronymScope` theme or `DashronymThemeScope`, then the defaults.
Set `cardColor`, `cardShadowColor`, `cardBorderSide`, `cardIconColor`
or `acronymFocusColor` to choose colors and borders. Use `cardIcon` and
`cardCloseIcon` for custom icons.

### Material

To match your app's Material colors, typography and icons, copy
[`dashronymThemeFromMaterial`](example/lib/material_theme.dart) and use
it in `MaterialApp.builder`. The example uses `material_ui`. Apps on
`package:flutter/material.dart` can use their existing import.

```dart
builder: (context, child) => DashronymThemeScope(
  data: dashronymThemeFromMaterial(Theme.of(context)),
  child: child!,
),
```

### Cupertino

Copy [`dashronymThemeFromCupertino`](example/lib/cupertino_theme.dart)
to use system colors, typography and Cupertino icons. Install it in
`CupertinoApp.builder`.

```dart
builder: (context, child) => DashronymThemeScope(
  data: dashronymThemeFromCupertino(context),
  child: child!,
),
```

## Custom tooltip content

Use `tooltipBuilder` to supply your own controls. Dashronym handles
positioning, available space, focus and dismissal. This example uses
Material widgets. The builder can return widgets from any design system.

```dart
DashronymText(
  'Install the SDK.',
  registry: terms,
  tooltipBuilder: (context, details) => Card(
    child: ListTile(
      title: Text(details.acronym),
      subtitle: Text(details.description),
      trailing: IconButton(
        tooltip: 'Close definition for ${details.acronym}',
        onPressed: details.hideTooltip,
        icon: const Icon(Icons.close),
      ),
    ),
  ),
)
```

## Accessibility and interaction

Matched terms are keyboard-focusable disclosure buttons.

- Tap, click or press Enter or Space to toggle a definition.
- Tab to a term to open its card. Tab again to reach the close button,
  then again to move to the next control.
- Escape closes the card without closing an enclosing dialog. If the close
  button's tooltip is visible, Escape dismisses it first. When keyboard
  focus is inside the card, closing it returns focus to the acronym.
  Hovering over a term leaves keyboard focus where it was.
- Tap outside, scroll the surrounding page or resize the window to dismiss
  the card. In **1.0.0-rc.1**, switching to another tab that mutes the
  current tab's animations also closes the card.
- Cards stay clear of the keyboard and system bars. In the release
  candidate, focus the term or Close and use ↑, ↓, Page Up, Page Down,
  Home or End to scroll a long definition. Close stays in reach and the
  surrounding page stays still. Outside a browser, ↑ and ↓ move on past the
  card unless the app maps them to its own shortcuts. This happens on the
  first press for a short definition or a new press at either end of a long
  one. In a browser, the arrows stop at the ends of a long definition.
  Use Tab or Shift+Tab to move focus. Custom cards handle their own scroll keys.
- Each term exposes one button with an expanded state, expand and collapse
  actions, and a hint. The definition follows the term in reading order.
  In a browser, the hint stays the same when the card opens. Activating
  Close returns focus to the term so you can continue with the next words.
  On macOS in 1.0.0-rc.1, tabbing to the close button requests a localized
  announcement such as “Close definition for SDK”. Speech depends on the
  screen reader.
- With Reduce Motion on, cards fade in without scaling. With high contrast on,
  cards get an outline and focus indicators get stronger.

Custom builders should keep their controls keyboard-reachable, label them
clearly and call `details.hideTooltip` to close. Test with a screen reader
on your target platforms. In **1.0.0-rc.1**, showing or hiding the
on-screen keyboard by itself keeps a custom card open.

### Text inside other controls

In **1.0.0-rc.1**, common buttons, list tiles, field labels and headings
take their name from the sentence, including the terms. Each term stays
a separate button. Use `semanticsLabel` for a different name or when a
custom control needs an explicit label.

```dart
ListTile(
  title: DashronymText(
    'Install the SDK',
    registry: terms,
    semanticsLabel: 'Open the SDK installation guide',
  ),
  onTap: openGuide,
)
```

Check the reading order in custom rows that combine several labels.
Keep terms out of controls that merge all actions, such as
`CheckboxListTile`. Activating the row toggles the checkbox and the
term loses its separate action.

## Localization

English labels and hints work without setup. If your app registers
localization delegates, you can add `DashronymLocalizations.delegate`
to the existing list. Keep your app's `supportedLocales`. The built-in
delegate provides English only.

## Upgrading an existing app

Dashronym `0.3.x` and `1.0.0-rc.1` require Dart `^3.14.0` and Flutter `>=3.50.0`.
Run `flutter pub outdated` to compare the installed version with the latest
version your app can resolve. A constraint such as `^0.2.1` stops below
`0.3.0`, even after you upgrade Flutter. Change it to `^0.3.0`, run
`flutter pub get` and follow the [theme migration guide](MIGRATION.md).
If your constraint already allows the newer version, run
`flutter pub upgrade dashronym` to update the lockfile.

Apps that need to stay on Flutter 3.38.1 through 3.49 with Dart 3.10 or
later can use `^0.2.1`.

### API stability in 1.0

Dashronym has worked independently of Flutter's Material and Cupertino
libraries since 0.3.0. The 1.0 release candidate keeps that public API
intact. Existing widgets, scopes, themes and custom builders compile unchanged.
The [migration guide](MIGRATION.md) covers labels for text inside other
controls and test finders that relied on the old widget tree.

For 1.x, we'll prioritize reliable text rendering and accessibility,
keep configuration small and document a replacement before deprecating
an API. Breaking changes belong in a new major release.

## Feedback

What worked well in your app? Where did you need a workaround?
[Tell us on GitHub](https://github.com/dancingskylab/dashronym/issues).
Even a short example helps us improve the defaults and keep the API simple.

## Resources

- [Example application](example/lib/main.dart) and [host tests](example/test)
  for Material, Cupertino and widgets-only apps
- [Agent skill](skills/dashronym-usage/SKILL.md) that teaches AI coding
  assistants to use Dashronym, for example with
  `npx skills add dancingskylab/dashronym --skill dashronym-usage`
- [Migration guide](MIGRATION.md)
- [Contributing guide](CONTRIBUTING.md)
- [Security policy](SECURITY.md)

Dashronym is available under the [BSD 3-Clause License](LICENSE).
