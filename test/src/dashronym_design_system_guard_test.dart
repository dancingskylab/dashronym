// Dashronym is design-system agnostic: lib/ builds on the widgets layer only,
// so it works the same in Material, Cupertino and custom-design apps.
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Check the whole directive, including conditional URIs on following lines.
final _designSystemDirective = RegExp(
  r'''^[ \t]*(?:import|export)\b[^;]*?['"]package:'''
  r'''(?:flutter/(?:material|cupertino)\.dart['"]|(?:material|cupertino)_ui/)''',
  multiLine: true,
);

void main() {
  test('guard checks direct and conditional design-system URIs', () {
    for (final directive in [
      "import 'package:flutter/material.dart';",
      'export\n  "package:flutter/cupertino.dart";',
      "import 'stub.dart'\n  if (dart.library.ui) 'package:material_ui/ui.dart';",
      "export 'package:cupertino_ui/cupertino_ui.dart' show CupertinoApp;",
    ]) {
      expect(directive, matches(_designSystemDirective));
    }
    expect(
      "import 'package:flutter/widgets.dart';\n"
      "// import 'package:flutter/material.dart';",
      isNot(matches(_designSystemDirective)),
    );
  });

  for (final root in ['lib', 'test']) {
    test('$root/ imports and exports no design system', () {
      final offenders = <String>[];
      final sources = Directory(root)
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'));
      for (final file in sources) {
        final source = file.readAsStringSync();
        for (final directive in _designSystemDirective.allMatches(source)) {
          final line = source.substring(0, directive.start).split('\n').length;
          offenders.add('${file.path}:$line');
        }
      }
      expect(
        offenders,
        isEmpty,
        reason: 'Use design systems in example/ only.',
      );
    });
  }

  test('the package depends on no design system', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final dependencies =
        RegExp(
          r'^dependencies:\r?\n((?:[ \t]+.*\r?\n|\r?\n)*)',
          multiLine: true,
        ).firstMatch(pubspec)?.group(1) ??
        '';

    expect(dependencies, isNotEmpty);
    expect(dependencies, isNot(contains('material_ui')));
    expect(dependencies, isNot(contains('cupertino_ui')));
  });
}
