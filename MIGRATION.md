# Migration guide

## From 0.3.x to 1.0

**For the current stable release, use `dashronym: ^0.3.0`.** The release
candidate (`1.0.0-rc.1`) keeps the 0.3.0 public API and the same Flutter 3.50
and Dart 3.14 minimums. Your Dart code compiles unchanged. If text with a term
sits in a button, list tile, field or heading,
[check the control's name](#label-text-inside-other-controls).

To try a local checkout, add a temporary override in `pubspec_overrides.yaml`
beside your app's `pubspec.yaml`. Replace the path with your checkout.

```yaml
dependency_overrides:
  dashronym:
    path: ../dashronym
```

Run `flutter pub get`, `flutter analyze` and `flutter test`. Remove the
override and run `flutter pub get` again to return to stable. Once 1.0.0
is published, change the dependency to `^1.0.0` and run `flutter pub get`.
The `^0.3.0` constraint stops below 0.4.0.

Once the candidate is on pub.dev, remove any local override and pin
`dashronym: 1.0.0-rc.1` under `dependencies` to test that exact build.
Run `flutter pub get` and check the resolved version in `pubspec.lock`.

### Label text inside other controls

Common buttons, list tiles, field labels and headings now include the
terms in their accessible names. For example, the tile below is named
“Install the SDK”. A screen reader can still activate **SDK** separately.

```dart
ListTile(
  title: DashronymText(
    'Install the SDK',
    registry: terms,
  ),
  onTap: openGuide,
)
```

In 0.3.0 the tile was named “Install the”, and a `semanticsLabel` took
the name away. The candidate uses an explicit label when you supply one.

- Check the reading order in custom rows with several labels. Set
  `semanticsLabel` if the control needs an explicit name.
- Test buttons with
  `await expectLater(tester, meetsGuideline(labeledTapTargetGuideline))`.
  It finds controls without any name. Check headings, fields and tiles with a
  subtitle by hand.
- In a control that merges its content, such as `CheckboxListTile`,
  activating the row toggles the control, not the term, and the row reports
  the term's collapsed state. Both versions behave this way. Put the sentence
  beside the control instead.

### Widget tests for inline terms

The candidate lays out each acronym as part of its sentence.
`find.text('SDK')` assumes a separate `Text` widget. These finders work
with the default English labels in both 0.3.0 and the candidate.

```dart
await tester.tap(find.bySemanticsLabel('SDK'));
await tester.pumpAndSettle();
expect(find.bySemanticsLabel('Definition for SDK'), findsOneWidget);
await tester.tap(find.byTooltip('Hide definition for SDK'));
await tester.pumpAndSettle();
expect(find.bySemanticsLabel('Definition for SDK'), findsNothing);
```

If the same term appears in several paragraphs, scope the finder to one
paragraph. Prefer the term label to the English hint. Native hints describe
the action without assuming that the reader uses a touchscreen.

In the candidate, a marked term with a space, such as `(Web API)`, can wrap
onto two lines. `tester.tap` then aims between the lines and misses. Tap such
a term with `tester.semantics.tap(find.semantics.byLabel('Web API'))`, which
works in both versions.

Two more finders relied on the old widget tree. Their replacements also work
in both versions.

| 0.3.0 | Both versions |
| --- | --- |
| `find.bySemanticsLabel(RegExp('Install'))` | `find.semantics.byLabel(RegExp('Install'))` |
| `find.widgetWithText(ListTile, 'SDK')` | `find.ancestor(of: find.bySemanticsLabel('SDK'), matching: find.byType(ListTile))` |

The first replacement returns a semantics finder for expectations. To tap a
tile, find the tile widget, for example with `find.byType(ListTile)`.

A `semanticsLabel` now joins the other text in its tile or card, as on `Text`.
A finder for the exact label finds nothing there. Match the joined label or
use a `RegExp`.

Golden images of text with a term change slightly, because the term now shares
the layout of its sentence. Review the differences, then update the images.

### Text and localization

Review wrapping and copied text in mixed-direction paragraphs. Dashronym
no longer inserts direction marks. Text around embedded widgets copies in
source order. Open cards no longer take part in page selection. Give a
custom card its own `SelectableRegion` to make its contents selectable.

A bare acronym inside a longer word, such as `CAF` in `CAFÉ`, no longer
matches even across a style change. Keep the term itself and its markers
in one span. A bare term also won't match next to a digit
of any script or a subscript, such as `SDK２` or `CO₂`. ASCII digits already
blocked a match. Mark the term, as in `(SDK)２`, to match it there. Next to
letters of another script, as in `このSDKを`, terms match as before. On
native macOS the stock close button now uses `closeButtonLabel` for
VoiceOver. If you translate `closeButtonTooltip`, translate
`closeButtonLabel` too.

Check any `TextSpan` with a recognizer. If matching would leave only
whitespace for the link, the candidate keeps the full text, including any
markers, and the original action. To give a term its own definition instead,
move it into a separate span without the recognizer. A link with surrounding
prose still works on that prose.

A paragraph `semanticsLabel` replaces all non-interactive prose, including
individual prose labels. Links and terms keep their own spoken names, and
widgets in the text stay separate stops. A split span's `semanticsIdentifier`
follows its first spoken run. An identifier on prose entirely replaced
by the label is omitted. Use the paragraph's identifier for the whole text.

### Focus

Each paragraph now keeps its own Tab order. A `FocusTraversalOrder` on a widget
inside the text no longer orders it against the rest of the page. Put it around
the `DashronymText` instead.

Editing the words before a term preserves its focus and open definition.
Repeated terms are tracked by spelling and occurrence in the paragraph.
Inserting or removing an earlier occurrence of the same term can change
which one keeps focus.

In a browser, moving a screen reader to a term no longer opens its card. The
first press does. Tab still opens it. If you customize
`DashronymLocalizations`, the web button uses `tooltipLabel` for its hint
in both states so readers can keep their place. Check the button's
expanded state to tell whether the card is open. Native buttons still use
`semanticsHintShow` and `semanticsHintHide`.

## Upgrading older apps

You can upgrade directly to 0.3.x. Check the
[SDK and dependency constraints](#update-your-sdk-constraints) for every
older release, then apply the changes for the APIs you use.

| Current version | What to check |
| --- | --- |
| 0.2.x | Move themes in `ThemeData.extensions` to [DashronymThemeScope](#move-themes-out-of-themedataextensions). |
| 0.1.x | Check the [registry and imports](#01x-to-020), [matching options](#bare-acronyms-match-by-default) and [app-wide themes](#move-themes-out-of-themedataextensions). |
| 0.0.x | [Rename the registry](#older-releases) and check [custom markers and bare terms](#bare-acronyms-match-by-default). |

## 0.2.x to 0.3.0

Dashronym 0.3.0 uses Flutter's widgets library for Material, Cupertino and
custom designs. Apps using the default appearance need no theme setup.

### Update your SDK constraints

These are the minimum SDK versions for 0.3.0 and the 1.0 candidate.

```yaml
environment:
  sdk: ^3.14.0
  flutter: '>=3.50.0'

dependencies:
  dashronym: ^0.3.0
```

Run `flutter --version` to check the installed SDKs. Constraints such as
`^0.0.10`, `^0.1.0` and `^0.2.1` all exclude 0.3.0. After editing the
constraint, run `flutter pub get`. If your constraint already allows 0.3.0,
run `flutter pub upgrade dashronym` to update the lockfile. Use
`flutter pub outdated` to compare the installed and resolvable versions.

If you need Flutter 3.38.1 through 3.49 and have Dart 3.10 or later,
you can keep `dashronym: ^0.2.1`.

### Move themes out of `ThemeData.extensions`

`DashronymTheme` is no longer a `ThemeExtension`. If you already use
`DashronymThemeScope`, keep it. Otherwise, move each app-wide theme out of
`ThemeData.extensions` and into the app builder.

```dart
// Before
MaterialApp(
  theme: ThemeData(extensions: const [DashronymTheme(cardElevation: 2)]),
  home: const Article(),
);

// After
MaterialApp(
  builder: (context, child) => DashronymThemeScope(
    data: const DashronymTheme(cardElevation: 2),
    child: child!,
  ),
  home: const Article(),
);
```

Replace `Theme.of(context).extension<DashronymTheme>()` with
`DashronymThemeScope.maybeOf(context)`. Use `DashronymThemeScope.of(context)`
if you want the package defaults when there is no scope.
`DashronymTheme.type` is gone. `copyWith`, `merge` and `lerp` keep working.

### Keep the Material look

The stock card now uses ambient text and icon styles and a contrasting
surface. To keep the 0.2 look, copy the [Material recipe](README.md#material)
and install it in `MaterialApp.builder`.

```dart
MaterialApp(
  theme: lightTheme,
  darkTheme: darkTheme,
  builder: (context, child) => DashronymThemeScope(
    data: dashronymThemeFromMaterial(Theme.of(context)),
    child: child!,
  ),
  home: const Article(),
);
```

The recipe works with `package:flutter/material.dart` and `material_ui`.
Only its import differs. Cupertino apps can use the
[Cupertino recipe](README.md#cupertino) the same way.

You can also drop `uses-material-design: true` from your pubspec if you only
added it for Dashronym.

### Icons

Code that reads `cardIcon` or `cardCloseIcon` must handle `null`, the new
default. Dashronym paints built-in glyphs that need no icon font. The
Material recipe passes the old defaults, `Icons.info_outline` and `Icons.close`.

### The close button

Replace `find.byType(IconButton)` or `find.byIcon(Icons.close)` with
`find.byTooltip('Hide definition for SDK')`. The new button has a 48 by 48
target, hover and press tint and a focus ring. If its tooltip is visible,
press Escape once to dismiss the tooltip and again to close the card.

### Nested scopes

The nearest `DashronymScope` theme or `DashronymThemeScope` wins.

- A `DashronymScope` without a `theme` inherits the theme of an enclosing
  scope. In 0.2.x it fell back to the app-wide theme instead.
- A `DashronymThemeScope` inside a `DashronymScope` overrides the scope's
  theme. In 0.2.x the scope's theme won.

### Widget tests

- Each acronym is now a single button with its label, hint, expanded state
  and focus. In 0.2.x a second focusable node repeated the label.
- Tab moves from an acronym into its open card's close button before moving
  on, so tests that tabbed from one acronym straight to the next need one more
  Tab.
- The stock card no longer contains `Material`, `Card`, `ListTile` or
  `IconButton` widgets. Find it by its semantics label, such as
  `find.bySemanticsLabel('Definition for SDK')`.

## 0.2.0 to 0.2.1

0.2.1 has no breaking changes. It adds
[DashronymThemeScope](#move-themes-out-of-themedataextensions) so you can
move an app-wide theme before upgrading Flutter. Themes passed directly to
widgets or to `DashronymScope` keep working.

## 0.1.x to 0.2.0

### Use the main package import

Replace imports of the removed `package:dashronym/dashronym_core.dart`
with the main library for both registry and Flutter UI APIs.

```dart
import 'package:dashronym/dashronym.dart';
```

### Build registries from strings

If you already use a string map or `DashronymRegistry.fromMapEntries`, keep
it. Remove `duplicatePolicy` arguments. The later value wins when two keys
normalize to the same term. If you used `DashronymDuplicatePolicy.reject`
or `keepFirst`, enforce that rule in your app before creating the map.

If you used `DashronymRegistry.fromEntries` or `DashronymGlossary`, keep your
data model and JSON handling in the app. Add each alias as a separate key
with the same description.

```dart
const description = 'Application Programming Interface';
final registry = DashronymRegistry({
  'API': description,
  'Web API': description,
});
```

Use `(Web API)` in the text to match the full alias. While still on 0.1.x,
you can export `registry.lookupTerms` to preserve every alias and the full
display descriptions. The old `entries` map omitted aliases. In the new
registry, `entries` and `length` include every distinct key.

Custom tooltip builders can read `details.acronym` and `details.description`.
Look up any extra metadata in your own model. `DashronymEntry`, `entryOf`,
`richEntries`, `lookupTerms`, `lookupTermCount` and `details.entry` are gone.

### Bare acronyms match by default

Since 0.2.0, registered uppercase terms such as `API` and `SDK` match by
default. You can remove `enableBareAcronyms: true`. For the 0.0.x and 0.1.x
default of marker-only matching, use this configuration.

```dart
const DashronymConfig(enableBareAcronyms: false)
```

Replace `DashronymConfig(acceptMarkers: ...)` or
`DashronymConfig.immutable(acceptMarkers: ...)` with
`DashronymConfig.withMarkers`. This factory copies up to 16 marker pairs.
Remove `const` from the call and any enclosing const widget.

```dart
final config = DashronymConfig.withMarkers(
  enableBareAcronyms: false,
  acceptMarkers: const ['()', '«»'],
);
```

Use the const constructor for the default markers. Setting `minLen: 1`
now matches registered one-character terms.

### Tooltip and rebuild behavior

Use `DashronymScope.of(context)` or `maybeOf(context)` to read shared
defaults. The scope is now a `StatefulWidget`, so direct calls to
`dependOnInheritedWidgetOfExactType<DashronymScope>()` no longer compile.
Each scope coordinates one open tooltip independently.

`DashronymRegistry`, `DashronymConfig`, and `DashronymTheme` now use value
equality. Applications that construct equivalent values during `build` no
longer cause unnecessary scope updates or tooltip relayouts.

## Older releases

For 0.0.x, import `package:dashronym/dashronym.dart` and rename
`AcronymRegistry` to `DashronymRegistry`. The original sentence works with the
same map and `.dashronyms()` call.

```dart
final terms = DashronymRegistry({
  'SDK': 'Software Development Kit',
  'API': 'Application Programming Interface',
});

final sentence = const Text('This (SDK) exposes a stable (API).').dashronyms(
  registry: terms,
  config: const DashronymConfig(enableBareAcronyms: false),
);
```

| If you used | Use now |
| --- | --- |
| `AcronymTooltipDetails` | `DashronymTooltipDetails` |
| `DashronymsTextX` by name | `DashronymTextExtension` |
| `textScaleFactor: factor` | `textScaler: TextScaler.linear(factor)` |
| `DashronymParser` or `AcronymInline` | `DashronymText` or `Text.dashronyms()` |
| `DashronymTooltipCard` | The stock card or your own `tooltipBuilder` |
| `Lru` | An app-owned cache if needed |

`DashronymText.registry`, `config` and `theme` are nullable because a scope
can supply them. Check any code that reads those fields. See the
[historical 0.1.0 guide](https://github.com/dancingskylab/dashronym/blob/v0.1.0/MIGRATION.md)
for details of that release, including the preview names.

## Reporting migration problems

Open an issue with the old and new Dashronym versions, Flutter version, target
platform, and the smallest reproducing example. Follow [SECURITY.md](SECURITY.md)
for private security reports.
