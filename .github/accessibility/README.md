# Accessibility checks

Run commands from the repository root. The native fixture displays
**Use the SDK to call the API.** The launcher uses the local checkout,
Flutter's offline cache and a temporary host. It leaves system settings alone.

## Automated checks

```sh
flutter test test/src/dashronym_platform_accessibility_test.dart
(cd example && flutter build web --no-web-resources-cdn)
node .github/scripts/check_web_accessibility.mjs
bash .github/scripts/run_accessibility.sh macos
```

The first command checks Flutter focus, semantics and outgoing announcements
for iOS, macOS, Linux and Android variants. The second and third check the built
example in Chrome with Node 18 or newer. The macOS command requires Xcode
and a terminal with Accessibility access. It advances Flutter focus inside
the fixture and checks that macOS receives each definition, close action
and dismissal announcement in order. It also checks sentence order and
activates both terms and close buttons through AppKit. No system-wide
keystrokes or VoiceOver settings are involved. A listening check is still
needed to verify actual speech and cursor movement.

### Chrome virtual cursor

The Chrome check verifies that each button keeps its accessible name and
description. It checks that activating Close returns focus even when the
browser sends focus and click in the same frame.

To also test continuous reading, run the following after building the web
example. This installs Guidepup Virtual Screen Reader in a temporary folder
and loads its local browser module into the disposable Chrome session.

```sh
reader_dir=$(mktemp -d)
npm install --prefix "$reader_dir" --ignore-scripts --no-audit --no-fund @guidepup/virtual-screen-reader@0.33.0
GUIDEPUP_BROWSER="$reader_dir/node_modules/@guidepup/virtual-screen-reader/lib/esm/index.browser.js" \
  node .github/scripts/check_web_accessibility.mjs
```

The reader should encounter each definition once, then Close. After
dismissal it should continue at “and talks directly to the same” for SDK
and “that powers the” for API. This check uses a simulated reader.

## Listening checks

- **Chrome** — With a screen reader running, enable accessibility in the
  web example. Read through the first sentence and activate SDK, then
  Close. Confirm the reader returns to SDK. With VoiceOver, press
  Control–Option–Right Arrow to hear “and talks directly to the same”.
  Tab skips prose and moves between controls. Repeat with API, listen for
  “that powers the” and check for repeats or a jump to the page title.
- **macOS** — Run `bash .github/scripts/run_accessibility.sh macos listen`.
  With VoiceOver speaking in the test window, Tab to SDK and wait for
  “Software Development Kit”. Tab again and listen for “Close definition
  for SDK” once. Press Return, then Tab to API and repeat. Also try Escape
  and a quick Shift+Tab away from close. Check where the VoiceOver cursor
  lands. Restore VoiceOver to its prior state and quit Flutter with `q`.
- **Android** — Follow the [TalkBack test](TalkBack.md).
- **iOS** — Run `bash .github/scripts/run_accessibility.sh ios prepare`.
  Open the printed workspace and configure signing for a test device. Add
  an iOS UI Testing Bundle targeting Runner and include the generated
  `ios/VoiceOverTests.swift` in that target. Run the test in English with
  Xcode 27 and iOS 27 or later. It uses [XCTest VoiceOver automation](https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice)
  and saves speech in the test report. Check physical gestures separately.
  Remove the temporary host when finished.

Record the OS, Flutter and reader versions, spoken phrases, repeats,
cursor position after dismissal and any steps you could not verify.
