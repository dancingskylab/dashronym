import 'package:flutter/widgets.dart';

import 'dashronym_inline.dart';
import 'dashronym_parser_core.dart';
import 'dashronym_token.dart';
import 'dashronym_config.dart';
import 'dashronym_theme.dart';
import 'dashronym_registry.dart';

/// Converts tokens to text runs, retaining the disclosure for each term.
class DashronymParser({
  /// Dictionary of acronyms and their descriptions used for matching.
  required final DashronymRegistry registry,

  /// Parsing options such as marker pairs, minimum/maximum lengths,
  /// and whether to consider bare ALL-CAPS words.
  required final DashronymConfig config,

  /// Visual and interaction parameters for produced [DashronymInline] widgets.
  required final DashronymTheme theme,

  /// Base [TextStyle] applied to text runs and passed to inline widgets.
  required final TextStyle? baseStyle,

  /// Optional builder for a custom tooltip widget.
  final DashronymTooltipBuilder? tooltipBuilder,

  /// Whether a paragraph label replaces non-interactive prose in speech.
  final bool suppressProse = false,
}) {
  /// Creates a parser that converts matched acronyms into text spans.
  this;

  late final DashronymParserCore _core = DashronymParserCore(
    registry: registry,
    config: config,
  );

  /// Converts [input] into a sequence of [InlineSpan]s with glossary terms.
  ///
  /// * Delegates tokenization to [DashronymParserCore].
  /// * Renders [DashronymTextToken]s as [TextSpan]s.
  /// * Renders [DashronymMatchToken]s as [DashronymAcronymSpan]s.
  ///
  /// Keep [source] intact if there is no match or if splitting it would
  /// leave its recognizer without a spoken or tappable label. Otherwise
  /// preserve its gestures on the remaining prose.
  List<TextSpan> parseToSpans(
    String input, {
    TextSpan? source,
    String? paragraph,
    int offset = 0,
    TextStyle? textStyle,
    Locale? locale,
    bool? spellOut,
    String? semanticsIdentifier,
  }) {
    final tokens = _core.parse(input, paragraph: paragraph, offset: offset);
    final hasRecognizer = source?.recognizer != null;
    if (source != null &&
        ((tokens.length == 1 && tokens.first is DashronymTextToken) ||
            (hasRecognizer && !tokens.any(_hasProse)))) {
      return [source];
    }
    final spans = <TextSpan>[];
    var remainingSemanticsIdentifier = semanticsIdentifier;

    for (final token in tokens) {
      // The paragraph skips whitespace and any prose replaced by its label.
      // Spend the source span's identifier only on its first spoken run.
      String? tokenSemanticsIdentifier;
      if (remainingSemanticsIdentifier != null &&
          (token is DashronymMatchToken ||
              ((hasRecognizer || !suppressProse) && _hasProse(token)))) {
        tokenSemanticsIdentifier = remainingSemanticsIdentifier;
        remainingSemanticsIdentifier = null;
      }
      spans.add(
        switch (token) {
          DashronymTextToken(:final text) => TextSpan(
            text: text,
            recognizer: source?.recognizer,
            mouseCursor: source?.mouseCursor,
            onEnter: source?.onEnter,
            onExit: source?.onExit,
            locale: locale,
            spellOut: spellOut,
            semanticsIdentifier: tokenSemanticsIdentifier,
          ),
          DashronymMatchToken(:final acronym, :final description) =>
            DashronymAcronymSpan(
              DashronymInline(
                acronym: acronym,
                description: description,
                theme: theme,
                textStyle: textStyle ?? baseStyle,
                tooltipBuilder: tooltipBuilder,
                locale: locale,
                spellOut: spellOut,
                semanticsIdentifier: tokenSemanticsIdentifier,
              ),
            ),
        },
      );
    }

    return List<TextSpan>.unmodifiableOf(spans);
  }

  static bool _hasProse(DashronymToken token) =>
      token is DashronymTextToken && token.text.trim().isNotEmpty;
}

/// Real characters participate in shaping, line breaking and selection.
/// The range control handles focus, dismissal and the spoken button label.
class DashronymAcronymSpan extends TextSpan {
  /// Captures the style and control for a registry match.
  DashronymAcronymSpan(this.trigger, {TextStyle? style})
    : super(
        text: trigger.acronym,
        style: style ?? trigger.triggerStyle(),
        locale: trigger.locale,
        spellOut: trigger.spellOut,
      );

  /// The interactive control for this match.
  final DashronymInline trigger;

  @override
  void computeSemanticsInformation(
    List<InlineSpanSemanticsInformation> collector, {
    Locale? inheritedLocale,
    bool inheritedSpellOut = false,
  }) {
    // Keep prose on either side separate when Flutter combines text runs.
    // The control already owns the term's label and any authored identifier.
    collector.add(
      InlineSpanSemanticsInformation(
        text!,
        semanticsLabel: '',
        semanticsIdentifier: '',
      ),
    );
  }
}
