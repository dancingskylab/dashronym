// From example/ run `flutter run -d chrome -t lib/quick_start.dart`.
// Tap an underlined term or Tab to it. Press Escape to close the card.
// See the full app with themes and a custom card at
// https://github.com/dancingskylab/dashronym/blob/main/example/lib/main.dart
import 'package:dashronym/dashronym.dart';
import 'package:flutter/widgets.dart';

void main() {
  final terms = DashronymRegistry({
    'SDK': 'Software Development Kit',
    'C++': 'A programming language used to build native apps.',
  });

  // Parentheses mark the whole term, including the plus signs.
  final installTip = const Text('Install the (C++) SDK.').dashronyms(
    registry: terms,
  );

  runApp(
    WidgetsApp(
      color: const Color(0xFFFFFFFF),
      debugShowCheckedModeBanner: false,
      textStyle: const TextStyle(color: Color(0xFF172133), fontSize: 20),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
      home: ColoredBox(
        color: const Color(0xFFFFFFFF),
        child: Center(child: installTip),
      ),
    ),
  );
}
