#!/usr/bin/env python3
"""Check the same Flutter consumer against published 0.3.0 and the checkout."""

import difflib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]
API = ROOT / ".github/api"
CONSUMER = ROOT / ".github/consumer"
BASELINE = (API / "0.3.0.txt").read_text(encoding="utf-8")


def add_quick_start_test(app: Path) -> None:
    readme = (ROOT / "README.md").read_text(encoding="utf-8")
    section = readme.partition("## Quick start\n")[2].partition("\n## ")[0]
    snippet = re.search(r"^```dart\n(.*?)^```$", section, re.MULTILINE | re.DOTALL)
    if not snippet:
        raise SystemExit("Missing Dart example in README Quick start")
    (app / "test/quick_start_test.dart").write_text(
        "import 'package:flutter_test/flutter_test.dart';\n" + snippet[1] + """
void main() {
  testWidgets('README quick start opens and closes both definitions', (tester) async {
    await tester.pumpWidget(TestWidgetsApp(home: Center(child: installTip)));
    for (final term in ['SDK', 'C++']) {
      await tester.tap(find.bySemanticsLabel(term));
      await tester.pumpAndSettle();
      final description = find.text(terms[term]!);
      expect(description, findsOneWidget);
      await tester.tap(find.byTooltip('Hide definition for $term'));
      await tester.pumpAndSettle();
      expect(description, findsNothing);
    }
  });
}
""", encoding="utf-8")


def api_diff(app: Path, label: str) -> str:
    current = subprocess.check_output(
        ["dart", "run", "snapshot.dart", app / "pubspec.yaml"], cwd=API, text=True
    )
    return "".join(difflib.unified_diff(
        BASELINE.splitlines(keepends=True), current.splitlines(keepends=True),
        fromfile="0.3.0.txt", tofile=label,
    ))


def override(app: Path, package: Path) -> None:
    (app / "pubspec_overrides.yaml").write_text(
        f"dependency_overrides:\n  dashronym:\n    path: {json.dumps(str(package))}\n",
        encoding="utf-8",
    )


def check(app: Path, label: str) -> None:
    print(f"Checking {label}", flush=True)
    subprocess.run(["flutter", "pub", "get"], cwd=app, check=True)
    if diff := api_diff(app, label):
        raise SystemExit(f"Unexpected change in the public API\n{diff}")
    subprocess.run(["flutter", "analyze", "--no-pub", "--fatal-infos"], cwd=app, check=True)
    subprocess.run(["flutter", "test", "--no-pub"], cwd=app, check=True)


def check_failures(app: Path, copy: Path) -> None:
    # Change a disposable copy of the library, never the consumer or checkout.
    shutil.copytree(ROOT / "lib", copy / "lib")
    shutil.copy(ROOT / "pubspec.yaml", copy)
    override(app, copy)
    subprocess.run(["flutter", "pub", "get", "--offline"], cwd=app, check=True)
    config = copy / "lib/src/dashronym_config.dart"
    source = config.read_text(encoding="utf-8")
    for label, before, after, expected in [
        ("removed argument", "Iterable<String>? acceptMarkers,", "",
         "-    Iterable<String>? acceptMarkers,"),
        ("changed default", "this.minLen = 2,", "this.minLen = 3,",
         "+    int minLen = 3,"),
    ]:
        config.write_text(source.replace(before, after, 1), encoding="utf-8")
        if expected not in api_diff(app, label).splitlines():
            raise SystemExit(f"The API check missed a {label} in DashronymConfig")
        print(f"Detected {label} in DashronymConfig")


def main() -> None:
    subprocess.run(["dart", "pub", "get"], cwd=API, check=True)
    subprocess.run(["dart", "analyze", "--fatal-infos"], cwd=API, check=True)
    with tempfile.TemporaryDirectory() as folder:
        # Ignore local lockfiles, build outputs and developer overrides.
        app = Path(folder) / "consumer"
        shutil.copytree(CONSUMER / "test", app / "test")
        shutil.copy(CONSUMER / "pubspec.yaml", app)
        add_quick_start_test(app)
        # Run the standalone example without the full app's design libraries.
        (app / "lib").mkdir()
        shutil.copy(ROOT / "example/lib/quick_start.dart", app / "lib")
        shutil.copy(ROOT / "example/main.dart", app)
        shutil.copy(ROOT / "example/test/quick_start_test.dart",
                    app / "test/standalone_example_test.dart")
        check(app, "published 0.3.0")
        override(app, ROOT)
        check(app, "checkout")
        check_failures(app, Path(folder) / "negative")


if __name__ == "__main__":
    main()
