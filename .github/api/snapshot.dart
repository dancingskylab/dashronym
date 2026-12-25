// Resolve the public library, including re-exports and show/hide clauses.
// The analyzer version is pinned because its signature printer can change.
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';

String signature(Element element) {
  final declaration = element.displayString(
    multiline: true,
    preferTypeAlias: true,
    includePositionalParameterNames: true,
  );
  return [
    if (element is ConstructorElement) ...[
      if (element.isConst) 'const',
      if (element.isFactory) 'factory',
    ] else if (element is ExecutableElement) ...[
      if (element.isStatic) 'static',
      if (element.isAbstract) 'abstract',
    ] else if (element is FieldElement) ...[
      if (element.isStatic) 'static',
      if (element.isAbstract) 'abstract',
      if (element.isCovariant) 'covariant',
      if (element.isLate) 'late',
      if (element.isConst) 'const',
      if (element.isFinal) 'final',
    ],
    declaration,
    if (element is FieldElement && element.isConst)
      '= ${element.constantInitializer?.toSource()}',
  ].join(' ');
}

Future<void> main(List<String> args) async {
  // Use the caller's package_config.json, so the same tool can inspect an
  // installed dependency or a checkout without changing either package.
  final path = File(args.single).resolveSymbolicLinksSync();
  final contexts = AnalysisContextCollection(includedPaths: [path]);
  try {
    final session = contexts.contextFor(path).currentSession;
    final result = await session.getLibraryByUri(
      'package:dashronym/dashronym.dart',
    );
    if (result is! LibraryElementResult) {
      throw StateError('Could not resolve dashronym from $path');
    }
    final exports = result.element.exportNamespace.definedNames2;
    for (final name in exports.keys.toList()..sort()) {
      final element = exports[name]!;
      stdout.writeln(signature(element));
      if (element is! InstanceElement) continue;
      final members = [
        if (element is InterfaceElement) ...element.constructors,
        // Include fields declared by primary constructor parameters.
        ...element.fields.where((e) => !e.isOriginGetterSetter),
        ...element.getters.where((e) => e.isOriginDeclaration),
        ...element.setters.where((e) => e.isOriginDeclaration),
        ...element.methods,
      ].where((e) => e.isPublic).map(signature).toList()..sort();
      for (final member in members) {
        stdout.writeln('  ${member.replaceAll('\n', '\n  ')}');
      }
    }
  } finally {
    await contexts.dispose();
  }
}
