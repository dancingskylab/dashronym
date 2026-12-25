// Profile this file against both versions. See ../benchmark/README.md.
import 'dart:ui' show FrameTiming;

import 'package:dashronym/dashronym.dart';
import 'package:flutter/foundation.dart' show kProfileMode;
import 'package:flutter/widgets.dart';

const _style = TextStyle(
  color: Color(0xff172133),
  fontSize: 16,
  height: 1.4,
);
const _term = TextStyle(
  fontWeight: FontWeight.w600,
  decoration: TextDecoration.underline,
  decorationStyle: TextDecorationStyle.dotted,
);

void main() => runApp(
  WidgetsApp(
    color: const Color(0xffffffff),
    textStyle: _style,
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
    ),
    home: const _Launcher(),
  ),
);

class _Launcher extends StatefulWidget {
  const _Launcher();

  @override
  State<_Launcher> createState() => _LauncherState();
}

class _LauncherState extends State<_Launcher> {
  String? _status;

  Future<void> _start() async {
    try {
      await _measure();
    } finally {
      if (mounted) setState(() => _status = null);
    }
  }

  Future<void> _measure() async {
    final navigator = Navigator.of(context);
    final hz = View.of(context).display.refreshRate;
    debugPrint(
      'benchmark,renderer,language,matches,registry,run,hz,phase,'
      'frames,p95_ui_ms,p95_raster_ms,over_budget,over_budget_pct',
    );
    for (final mixed in [false, true]) {
      for (final matches in [0, 10, 100]) {
        for (final entries in [0, 1, 10000]) {
          final article = Article(
            mixed: mixed,
            matches: matches,
            entries: entries,
          );
          for (var run = 0; run <= 3; run++) {
            if (!mounted) return;
            setState(() => _status = '${article.label} · run $run');
            await WidgetsBinding.instance.endOfFrame;
            final samples = await article.play(navigator);
            if (run > 0) {
              for (final MapEntry(:key, :value) in samples.entries) {
                debugPrint(
                  'benchmark,${article.label},$run,$hz,$key,${summary(value, hz)}',
                );
              }
            }
          }
        }
      }
    }
    debugPrint('Benchmark complete');
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xffffffff),
    child: Center(
      child: GestureDetector(
        onTap: kProfileMode && _status == null ? _start : null,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            kProfileMode
                ? _status ?? 'Tap to start benchmark'
                : 'Use flutter run --profile',
          ),
        ),
      ),
    ),
  );
}

String summary(List<FrameTiming> frames, double hz) {
  if (frames.isEmpty || hz <= 0) throw StateError('Missing frame data');
  String p95(Duration Function(FrameTiming) duration) {
    final times = frames.map((f) => duration(f).inMicroseconds).toList()
      ..sort();
    return (times[(times.length * 0.95).ceil() - 1] / 1000).toStringAsFixed(3);
  }

  final budget = Duration.microsecondsPerSecond / hz;
  final missed = frames
      .where(
        (frame) =>
            frame.buildDuration.inMicroseconds > budget ||
            frame.rasterDuration.inMicroseconds > budget,
      )
      .length;
  return '${frames.length},${p95((f) => f.buildDuration)},'
      '${p95((f) => f.rasterDuration)},$missed,'
      '${(100 * missed / frames.length).toStringAsFixed(2)}';
}

/// Timing callbacks can arrive in batches after the phase ends. Never
/// report a partial phase simply because the last callback was delayed.
Future<List<FrameTiming>> phaseTimings(
  List<FrameTiming> frames,
  int from,
  int through,
) async {
  final elapsed = Stopwatch()..start();
  while ((frames.isEmpty || frames.last.frameNumber < through) &&
      elapsed.elapsed < const Duration(seconds: 3)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  final phase = frames
      .where((f) => f.frameNumber > from && f.frameNumber <= through)
      .toList();
  if (phase.isEmpty || phase.last.frameNumber != through) {
    throw StateError('Missing final timing for frame $through');
  }
  return phase;
}

/// Each article has 100 equal-height rows. A zero-sized registry identifies
/// the styled Flutter reference. Other registries contain SDK but never CLI.
class Article {
  Article({required this.mixed, required this.matches, required int entries})
    : registry = entries == 0
          ? null
          : DashronymRegistry({
              'SDK': 'Software Development Kit',
              for (var i = 1; i < entries; i++) 'TERM$i': 'Definition $i',
            });

  final bool mixed;
  final int matches;
  final DashronymRegistry? registry;

  String get label =>
      '${registry == null ? "Text.rich" : "Dashronym"},'
      '${mixed ? "mixed" : "en"},$matches,${registry?.length ?? 0}';

  Widget _row(int index) {
    final hit = matches > 0 && index % (100 ~/ matches) == 0;
    final term = hit ? 'SDK' : 'CLI';
    final before = mixed ? 'استخدم ' : 'Use the ';
    final after = mixed ? ' to sync الآن.' : ' to sync changes.';
    if (registry != null) {
      return DashronymText(
        '$before$term$after',
        registry: registry,
        style: _style,
      );
    }
    return Text.rich(
      TextSpan(
        text: before,
        children: [
          TextSpan(text: term, style: hit ? _term : null),
          TextSpan(text: after),
        ],
      ),
      style: _style,
    );
  }

  Future<Map<String, List<FrameTiming>>> play(NavigatorState navigator) async {
    final scroll = ScrollController();
    final first = FocusNode(skipTraversal: true);
    final route = PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, _, _) => ColoredBox(
        color: const Color(0xffffffff),
        child: SafeArea(
          child: Directionality(
            textDirection: mixed ? TextDirection.rtl : TextDirection.ltr,
            child: ListView.builder(
              controller: scroll,
              itemCount: 100,
              itemExtent: 96,
              itemBuilder: (context, index) => Center(
                child: index == 0
                    ? Focus(focusNode: first, child: _row(index))
                    : _row(index),
              ),
            ),
          ),
        ),
      ),
    );

    final binding = WidgetsBinding.instance;
    final frames = <FrameTiming>[];
    void collect(List<FrameTiming> timings) => frames.addAll(timings);
    binding.addTimingsCallback(collect);
    try {
      final start = binding.platformDispatcher.frameData.frameNumber;
      navigator.push(route);
      await binding.endOfFrame;
      for (final offset in [scroll.position.maxScrollExtent, 0.0]) {
        await scroll.animateTo(
          offset,
          duration: const Duration(milliseconds: 1500),
          curve: Curves.linear,
        );
        // animateTo also completes if a gesture interrupted the scroll.
        if (!scroll.hasClients || (scroll.offset - offset).abs() > 0.5) {
          throw StateError('Scroll interrupted. Discard this benchmark run.');
        }
      }
      await binding.endOfFrame;
      final scrolled = binding.platformDispatcher.frameData.frameNumber;
      // Exercise the stock tooltip outside the comparable scroll window.
      final openCard = registry != null && matches != 0;
      if (openCard) {
        final trigger = first.traversalDescendants.first;
        trigger.requestFocus();
        await Future<void>.delayed(const Duration(milliseconds: 400));
        trigger.unfocus();
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      final end = binding.platformDispatcher.frameData.frameNumber;
      // Widget tests exercise the route without engine timing callbacks.
      if (!kProfileMode) {
        return {'scroll': [], if (openCard) 'card': []};
      }
      return {
        'scroll': await phaseTimings(frames, start, scrolled),
        if (openCard) 'card': await phaseTimings(frames, scrolled, end),
      };
    } finally {
      binding.removeTimingsCallback(collect);
      if (route.isCurrent) navigator.pop();
      await route.completed;
      first.dispose();
      scroll.dispose();
    }
  }
}
