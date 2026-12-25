#!/usr/bin/env python3
"""Compare the working tree with a Git revision using the same Dart harness."""

import argparse
import json
import os
from pathlib import Path
from statistics import median
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]
HARNESS = ROOT / "example/benchmark/parser.dart"


def compile_parser(directory, source, name):
    # The parser is pure Dart. Only the dashronym package location changes.
    config = directory / "packages.json"
    config.write_text(json.dumps({
        "configVersion": 2,
        "packages": [{
            "name": "dashronym",
            "rootUri": source.as_uri() + "/",
            "packageUri": "lib/",
        }],
    }), encoding="utf-8")
    binary = directory / name
    subprocess.run(["dart", "compile", "exe", f"--packages={config}", HARNESS,
                    "-o", binary], check=True, cwd=directory)
    return binary


def measure(baseline, candidate):
    runs = {baseline: [], candidate: []}
    expected = None
    for pair in range(3):
        order = (baseline, candidate) if pair % 2 == 0 else (candidate, baseline)
        for binary in order:
            data = json.loads(subprocess.check_output([binary, "--json"]))
            output = {name: row["tokens"] for name, row in data.items()}
            if expected is None:
                expected = output
            if not output or output != expected:
                raise SystemExit("Parser outputs differ. Check fixtures before comparing speed.")
            runs[binary].append({name: row["us"] for name, row in data.items()})
    return runs[baseline], runs[candidate]


def report(revision, baseline, candidate):
    rows = [
        f"### Parser time per batch compared with `{revision[:12]}`",
        "",
        "| Input | Base (µs) | Checkout (µs) | Change |",
        "| --- | ---: | ---: | ---: |",
    ]
    failures = []
    for name in baseline[0]:
        before = [run[name] for run in baseline]
        after = [run[name] for run in candidate]
        old, new = median(before), median(after)
        change = new / old - 1
        rows.append(f"| {name} | {old:.3f} | {new:.3f} | {change:+.1%} |")
        if all(new_us > old_us * 1.25 for old_us, new_us in zip(before, after)):
            failures.append(name)
        elif new > old * 1.10:
            print(f"::warning::Review parser time for {name} ({change:+.1%})")
    table = "\n".join(rows)
    print(table)
    if path := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(path, "a", encoding="utf-8") as summary:
            print(table, file=summary)
    if failures:
        raise SystemExit("Over 25% slower in all three pairs for " + ", ".join(failures))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base", nargs="?", default="v0.3.0", help="Git revision")
    args = parser.parse_args()
    revision = subprocess.check_output(
        ["git", "rev-parse", "--verify", "--end-of-options", args.base + "^{commit}"],
        cwd=ROOT, text=True,
    ).strip()
    with tempfile.TemporaryDirectory() as tmp:
        directory = Path(tmp)
        archive = subprocess.check_output(["git", "archive", revision, "lib"], cwd=ROOT)
        subprocess.run(["tar", "-xf", "-"], input=archive, cwd=directory, check=True)
        baseline = compile_parser(directory, directory, "baseline")
        candidate = compile_parser(directory, ROOT, "candidate")
        report(revision, *measure(baseline, candidate))


if __name__ == "__main__":
    main()
