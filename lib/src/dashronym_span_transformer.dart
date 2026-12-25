part of 'dashronym_text.dart';

class _DashronymSpanTransformer {
  const _DashronymSpanTransformer(this.parser);

  final DashronymParser parser;

  InlineSpan transform(
    InlineSpan span, {
    required TextStyle? inheritedStyle,
    required Locale? inheritedLocale,
    required bool inheritedSpellOut,
  }) {
    // A style change does not end a word. Check boundaries in the original
    // paragraph, before removing any markers or substituting spoken labels.
    final paragraph =
        parser.config.enableBareAcronyms &&
            span is TextSpan &&
            span.children != null &&
            span.semanticsLabel == null
        ? span.toPlainText(includeSemanticsLabels: false)
        : null;
    var offset = 0;

    InlineSpan visit(
      InlineSpan current,
      TextStyle? style,
      Locale? locale,
      bool spellOut,
    ) {
      // Explicitly labeled spans belong to the author. They and embedded
      // widgets still contribute their visible text or placeholder.
      if (current is! TextSpan || current.semanticsLabel != null) {
        if (paragraph != null) {
          offset += current.toPlainText(includeSemanticsLabels: false).length;
        }
        return current;
      }

      final effectiveStyle = _mergeTextStyle(style, current.style);
      final effectiveLocale = current.locale ?? locale;
      final effectiveSpellOut = current.spellOut ?? spellOut;
      final text = current.text;
      final parsed = text == null || text.isEmpty
          ? const <TextSpan>[]
          : parser.parseToSpans(
              text,
              source: current,
              paragraph: paragraph,
              offset: offset,
              textStyle: effectiveStyle,
              locale: effectiveLocale,
              spellOut: effectiveSpellOut,
              semanticsIdentifier: current.semanticsIdentifier,
            );
      offset += text?.length ?? 0;
      final children = _transformChildren(
        current.children,
        (child) =>
            visit(child, effectiveStyle, effectiveLocale, effectiveSpellOut),
      );
      if (parsed.isEmpty || identical(parsed.first, current)) {
        return identical(children, current.children)
            ? current
            : _copyTextSpan(current, children: children);
      }

      return TextSpan(
        style: current.style,
        children: <InlineSpan>[...parsed, ...?children],
        locale: current.locale,
        spellOut: current.spellOut,
      );
    }

    return visit(span, inheritedStyle, inheritedLocale, inheritedSpellOut);
  }
}

// Retain unmodified branches and copy the child list only on the first edit.
List<InlineSpan>? _transformChildren(
  List<InlineSpan>? children,
  InlineSpan Function(InlineSpan) transform,
) {
  if (children == null) return null;
  List<InlineSpan>? updated;
  for (var i = 0; i < children.length; i++) {
    final child = transform(children[i]);
    if (!identical(child, children[i])) {
      updated ??= List<InlineSpan>.of(children, growable: false);
      updated[i] = child;
    }
  }
  return updated ?? children;
}

TextStyle? _mergeTextStyle(TextStyle? inherited, TextStyle? own) {
  if (own == null) return inherited;
  if (inherited == null || !own.inherit) return own;
  return inherited.merge(own);
}

TextSpan _copyTextSpan(
  TextSpan span, {
  List<InlineSpan>? children,
  TextStyle? style,
  String? semanticsLabel,
  bool clearIdentifier = false,
}) {
  return TextSpan(
    text: span.text,
    children: children ?? span.children,
    style: style ?? span.style,
    recognizer: span.recognizer,
    mouseCursor: span.mouseCursor,
    onEnter: span.onEnter,
    onExit: span.onExit,
    semanticsLabel: semanticsLabel ?? span.semanticsLabel,
    semanticsIdentifier: clearIdentifier ? null : span.semanticsIdentifier,
    locale: span.locale,
    spellOut: span.spellOut,
  );
}

InlineSpan _withoutPlainTextSemantics(InlineSpan span) {
  if (span is TextSpan && span is! DashronymAcronymSpan) {
    final isProse = span.text != null && span.recognizer == null;
    return _copyTextSpan(
      span,
      children: span.children
          ?.map(_withoutPlainTextSemantics)
          .toList(growable: false),
      semanticsLabel: isProse ? '' : span.semanticsLabel,
      // An identifier forces a separate node even when the prose is silent.
      clearIdentifier: isProse,
    );
  }
  return span;
}
