# Dashronym benchmarks

## Parser benchmark

On an Apple M4, parsing 100 alternating English and Arabic text runs took
about **19 µs** in the 1.0.0-rc.1 checkout, down from **91 µs** in
[0.3.0](https://github.com/dancingskylab/dashronym/tree/v0.3.0). This measures
parser construction and tokenization. Registry setup, Flutter spans, layout
and painting are outside the timer.

Each range shows the results of two complete comparisons on December 17,
2026, using Dart 3.14.0 on macOS 26.7.3 arm64. Times are microseconds per
batch. Lower is better.

| Batch | 0.3.0 (µs) | 1.0.0-rc.1 (µs) |
| --- | ---: | ---: |
| Plain paragraph | 60.07–60.45 | 6.17–6.70 |
| Unregistered acronyms | 71.76–72.03 | 6.95–8.26 |
| 100 short text runs | 100.48–100.98 | 12.52–13.76 |
| 100 runs alternating `Use the SDK. ` and `تشغيل (API). ` | 90.85–91.12 | 18.65–19.53 |
| 192 matches in one string | 42.76–42.98 | 10.50–11.32 |
| 1,000 distinct matches across 1,000 runs with 10,000 definitions | 634.14–635.87 | 141.94–142.26 |

From the repository root on an idle machine with Git, tar, Python 3.8+
and Dart on your path, run this command. Substitute a branch or commit for
`v0.3.0` to check a different baseline.

```sh
python3 example/benchmark/compare_parser.py v0.3.0
```

The script compiles the same [Dart harness](parser.dart) ahead of time
against both versions. It alternates which binary runs first across three
pairs of processes. Each process warms up with 200 batches, then takes the
median of nine samples of 2,000 batches. The 1,000-run case uses 20 warm-ups
and 200 batches per sample. Each batch creates one parser and parses every
input in the row. The script reports the median of the three process medians
for each version. It checks every output token, including its text or
definition, before comparing times.

CI compares pull requests with their base commit and pushes to `main` with
the previous tip. A manual run compares against `v0.3.0`. A median increase
over 10% warrants review. A workload that takes over 25% longer in **all
three pairs** fails the check. Investigate a failure by rerunning on an
idle machine and checking the output for that workload.

The [widget tests](../../test/src/dashronym_text_test.dart) separately
count rebuilds in a paragraph with 100 terms and 10,000 definitions.
Editing an unused definition should rebuild zero controls. Editing a
definition used twice should rebuild those two controls only.

## Profile an article

Use one physical Android or iOS device. Record its model, OS, refresh rate,
text scale, Flutter version and the candidate commit. Keep orientation and
power settings fixed. Start from the repository root in a POSIX shell.

```sh
checkout="$PWD"
runner=$(mktemp -d)
flutter create --empty --platforms=android,ios --project-name dashronym_bench "$runner"
cp example/lib/benchmark.dart "$runner/lib/main.dart"
cd "$runner"
flutter pub add dashronym:0.3.0
flutter devices
device="replace with device ID"
flutter run --profile -d "$device" | tee baseline.log
```

Tap the start label once. Leave the device untouched for about five minutes.
After `Benchmark complete`, press `q` in the terminal. Repeat in the same
runner with the checkout substituted for the published package.

```sh
printf 'dependency_overrides:\n  dashronym:\n    path: "%s"\n' "$checkout" > pubspec_overrides.yaml
flutter pub get
flutter run --profile -d "$device" | tee candidate.log
```

## Compare runs

Rows prefixed with `benchmark,` contain CSV. Each case has one unreported
warm-up and three measured runs. Compare the median of each metric across
those three runs for matching cases. A full run emits 54 scroll and 24 card
rows. The harness waits up to three seconds for the final timing of
each phase. It rejects missing final frames and scrolls that do not reach
their targets. Discard any run without a final `Benchmark complete` line.

- **Scroll** covers entering the route and scrolling 100 rows down and back.
  English and mixed Arabic/English articles contain 0, 10 or 100 occurrences
  of SDK. Other rows use an unregistered CLI. Compare styled `Text.rich`
  (registry 0) and Dashronym with 1 and 10,000 entries. Registry construction
  happens before measurement.
- **Card** covers focusing and unfocusing the first SDK, including the stock
  card animations, for each Dashronym case with matches. Each route then pops.
- **Frame cost** uses nearest-rank p95 UI and raster milliseconds. The missed
  frame estimate counts a frame once if either duration exceeds 1000 divided
  by the reported Hz. Compare the two package versions on the same device
  and investigate repeatable increases in frame times or missed frames.
  A large change in the styled reference warrants repeating the comparison.

For a separate memory check open DevTools Memory. At the start screen collect
garbage and take a heap snapshot. Repeat after the suite returns to that
screen, then run it again and compare the post-run snapshots. Inspect retaining
paths for surviving Dashronym triggers, focus nodes and overlay entries.
Record retained counts and paths alongside the timing results.

Run `flutter test test/benchmark_test.dart` from `example/` to check the
fixtures, lifecycle and timing arithmetic without a device.
