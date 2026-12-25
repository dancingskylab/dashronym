# Read a Dashronym sentence with TalkBack

This [manual check](https://developer.android.com/guide/topics/ui/accessibility/testing)
covers the stock card in [main.dart](main.dart). Use a
dedicated [Android test device or emulator](https://docs.flutter.dev/platform-integration/android/setup)
with TalkBack already speaking. A listener checks the speech and the
TalkBack cursor. Android’s [UiAutomation](https://developer.android.com/reference/android/app/UiAutomation#FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES)
can suppress accessibility services by default.

## Launch the fixture

From the repository root, run `flutter devices`. Substitute the intended
Android device ID for `DEVICE_ID`. The launcher installs a test app.

```sh
bash .github/scripts/run_accessibility.sh android DEVICE_ID
```

Confirm the screen shows **Use the SDK to call the API.** Keep gestures
inside the app. Stop if another window takes focus. The steps use
[default TalkBack gestures](https://support.google.com/accessibility/android/answer/6151827?hl=en).

## Check reading and activation

1. Drag one finger over “Use the” and lift. Swipe right one item at a time.
   Expect “Use the” → **SDK** → “to call the” → **API**, with one button
   stop per term. Punctuation and acronym pronunciation can vary.
2. Swipe left to **SDK**. Double-tap, then pause for speech. Record what
   TalkBack says automatically. Swipe right through the card and verify
   that the full **Software Development Kit** definition and **Hide
   definition for SDK** control are reachable before “to call the”.
3. With the close button focused, double-tap. Check that the card disappears.
   Expect focus on **SDK** or the following prose. From **SDK**, a single
   right swipe should reach “to call the”. Continue to **API**.
4. Double-tap **API**. Repeat the speech and dismissal checks for
   **Application Programming Interface** and **Hide definition for API**.
   Confirm you can navigate back through **API** to “to call the” without
   landing on any closed card content.
5. Return to “Use the”. Note the current [reading control](https://support.google.com/accessibility/android/answer/6006598?hl=en).
   Swipe up then down in one motion until TalkBack says “Words”. Swipe
   down through “Use”, “the”, “SDK”, “to”, “call”, “the”. Stop at “API”.
   Record any skipped words or extra stops. Restore the original reading
   control. If Words is unavailable, mark this step untested.

## Record the result

Note the build, device model, Android and TalkBack versions, speech language
and verbosity. For each step, record pass, fail or untested, the actual
speech and where focus landed. Distinguish an automatic announcement from
speech requested by a swipe. Flag repeated automatic speech, missing words,
unreachable controls or a jump to the start. Quit the runner with `q`.
