#!/usr/bin/env bash
# Use a disposable Flutter host so the package stays platform independent.
set -euo pipefail

case "${1:-}:${2:-}" in
  macos:|macos:listen|android:?*|ios:prepare) ;;
  *)
    echo 'Usage: bash .github/scripts/run_accessibility.sh {macos [listen]|android DEVICE_ID|ios prepare}' >&2
    exit 2
    ;;
esac

root=$(cd "$(dirname "$0")/../.." && pwd)
fixture="$root/.github/accessibility"
host=$(mktemp -d "${TMPDIR:-/tmp}/dashronym-accessibility.XXXXXXXX")
trap 'rm -rf "$host"' EXIT
cd "$host"
flutter create --platforms="$1" --empty --no-pub --offline \
  --project-name dashronym_accessibility .
cp "$fixture/main.dart" lib/main.dart
cat > pubspec.yaml <<'YAML'
name: dashronym_accessibility
publish_to: none
environment:
  sdk: ^3.14.0
dependencies:
  flutter:
    sdk: flutter
  dashronym:
YAML
# JSON strings are also valid YAML, including paths with spaces and quotes.
python3 -c 'import json, sys; print("    path:", json.dumps(sys.argv[1]))' "$root" >> pubspec.yaml
flutter pub get --offline

case "$1" in
  macos)
    if [[ ${2:-} == listen ]]; then
      flutter run -d macos --no-pub
    else
      flutter build macos --debug --no-pub --dart-define=CHECK_MAC_FOCUS=true
      app=build/macos/Build/Products/Debug/dashronym_accessibility.app
      swift "$fixture/MacAccessibility.swift" "$PWD/$app/Contents/MacOS/dashronym_accessibility"
    fi
    ;;
  android)
    flutter run --no-pub -d "$2"
    ;;
  ios)
    # Keep this host so the tester can configure signing and an Xcode UI test target.
    cp "$fixture/VoiceOverTests.swift" ios/
    trap - EXIT
    echo "Open $host/ios/Runner.xcworkspace and follow .github/accessibility/README.md."
    ;;
esac
