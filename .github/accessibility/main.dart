// A small, repeatable reading task for the platform accessibility runners.
import 'dart:convert';
import 'dart:io';

import 'package:dashronym/dashronym.dart';
import 'package:flutter/widgets.dart';

void main() {
  final terms = DashronymRegistry({
    'SDK': 'Software Development Kit',
    'API': 'Application Programming Interface',
  });
  runApp(
    WidgetsApp(
      color: const Color(0xFFFFFFFF),
      title: 'Dashronym accessibility',
      debugShowCheckedModeBanner: false,
      textStyle: const TextStyle(
        color: Color(0xFF111539),
        fontSize: 22,
        height: 1.5,
      ),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
      home: ColoredBox(
        color: const Color(0xFFFFFFFF),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: DashronymText(
              'Use the SDK to call the API.',
              registry: terms,
              theme: const DashronymTheme(enableHover: false),
            ),
          ),
        ),
      ),
    ),
  );
  // The Mac test advances Flutter's traversal policy over a private pipe.
  // No keystroke is sent to the desktop, even if another app has focus.
  if (const bool.fromEnvironment('CHECK_MAC_FOCUS')) {
    stdin.transform(utf8.decoder).transform(const LineSplitter()).listen((
      line,
    ) {
      if (line == 'next') FocusManager.instance.primaryFocus?.nextFocus();
    });
  }
}
