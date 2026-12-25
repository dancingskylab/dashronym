// From the package root, run:
// dart compile exe example/benchmark/parser.dart -o /tmp/dashronym-parser
// /tmp/dashronym-parser
//
// Times parser construction and tokenization per batch of text runs.
// Excludes registry setup, Flutter span construction and layout.
import 'dart:convert';
import 'dart:io';

import 'package:dashronym/src/dashronym_config.dart';
import 'package:dashronym/src/dashronym_parser_core.dart';
import 'package:dashronym/src/dashronym_registry.dart';
import 'package:dashronym/src/dashronym_token.dart';

void main(List<String> args) {
  final small = DashronymRegistry({
    'SDK': 'Software Development Kit',
    'API': 'Application Programming Interface',
    'C++': 'C Plus Plus',
  });

  final results = <String, Object>{};
  final json = args.contains('--json');

  void measure(
    String name,
    List<String> inputs, {
    DashronymRegistry? registry,
    int repetitions = 2000,
  }) {
    final terms = registry ?? small;
    // Check complete output across versions outside the timed loop.
    final check = DashronymParserCore(
      config: const DashronymConfig(),
      registry: terms,
    );
    final output = [
      for (final input in inputs)
        [
          for (final token in check.parse(input))
            switch (token) {
              DashronymTextToken(:final text) => [text],
              DashronymMatchToken(:final acronym, :final description) => [
                acronym,
                description,
              ],
            },
        ],
    ];
    final expected = output.fold<int>(0, (sum, run) => sum + run.length);

    int run(int repetitions) {
      var tokens = 0;
      for (var i = 0; i < repetitions; i++) {
        final parser = DashronymParserCore(
          config: const DashronymConfig(),
          registry: terms,
        );
        for (final input in inputs) {
          tokens += parser.parse(input).length;
        }
      }
      return tokens;
    }

    run(repetitions ~/ 10);
    final samples = <double>[];
    for (var i = 0; i < 9; i++) {
      final timer = Stopwatch()..start();
      final count = run(repetitions);
      timer.stop();
      if (count != expected * repetitions) {
        throw StateError('Inconsistent token count for $name');
      }
      samples.add(timer.elapsedMicroseconds / repetitions);
    }
    samples.sort();
    final median = samples[samples.length ~/ 2];
    if (json) {
      results[name] = {'us': median, 'tokens': output};
    } else {
      stdout.writeln(
        '$name: ${median.toStringAsFixed(3)} us/batch, $expected tokens/batch',
      );
    }
  }

  measure('Plain paragraph', [
    'This paragraph contains ordinary words with no glossary terms. ' * 16,
  ]);
  measure('Unknown acronyms', ['Neither FOO nor BAR is registered. ' * 30]);
  measure('100 short runs', List.filled(100, 'Ordinary text. '));
  measure(
    '100 mixed runs',
    List.generate(100, (i) => i.isEven ? 'Use the SDK. ' : 'تشغيل (API). '),
  );
  measure('Dense terms', ['SDK (C++) "API" ' * 64]);
  measure(
    '1000 runs, 10000 definitions',
    List.generate(1000, (i) => 'See (T${i * 10}). '),
    registry: DashronymRegistry({
      for (var i = 0; i < 10000; i++) 'T$i': 'Definition $i',
    }),
    repetitions: 200,
  );
  if (json) stdout.writeln(jsonEncode(results));
}
