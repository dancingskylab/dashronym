import 'package:flutter/gestures.dart'
    show
        TapGestureRecognizer,
        DoubleTapGestureRecognizer,
        LongPressGestureRecognizer;
import 'package:flutter/semantics.dart';
import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        RenderParagraph,
        RenderStack,
        Selectable,
        SelectionRegistrar,
        StackParentData;
import 'package:flutter/widgets.dart';

import 'dashronym_card_palette.dart';
import 'dashronym_config.dart';
import 'dashronym_parser.dart';
import 'dashronym_inline.dart';
import 'dashronym_scope.dart';
import 'dashronym_registry.dart';
import 'dashronym_theme.dart';
import 'dashronym_theme_scope.dart';
import 'dashronym_tooltip_controller.dart';

part 'dashronym_span_transformer.dart';
part 'dashronym_paragraph.dart';

/// Renders text with inline, accessible glossary tooltips for matched acronyms.
///
/// This widget scans [text] using the provided [DashronymRegistry] and makes
/// each match an interactive disclosure button. The letters stay in the
/// [RichText] paragraph so Flutter handles wrapping, ordering and selection.
/// Typography and layout follow the surrounding [DefaultTextStyle] and the
/// provided constructor parameters.
///
/// Example:
/// ```dart
/// final registry = DashronymRegistry({
///   'SDK': 'Software Development Kit',
///   'API': 'Application Programming Interface',
/// });
///
/// const theme = DashronymTheme(underline: true);
///
/// const text = 'Install the SDK to use the API.';
///
/// DashronymText(
///   text,
///   registry: registry,
///   theme: theme,
///   style: TextStyle(fontSize: 14),
/// )
/// ```
class DashronymText extends StatelessWidget {
  /// Creates a text widget that decorates matched acronyms with glossary tooltips.
  const DashronymText(
    this.text, {
    super.key,
    this.registry,
    this.config,
    this.theme,
    this.tooltipBuilder,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.semanticsIdentifier,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.hyphens,
    this.selectionColor,
  }) : inlineSpan = null;

  /// Creates a glossary-aware widget from an existing inline-span tree.
  ///
  /// Text inside nested [TextSpan]s is processed recursively while existing
  /// [WidgetSpan]s retain their state across glossary changes. A span with
  /// an explicit [TextSpan.semanticsLabel] is excluded from matching.
  /// A [TextSpan.recognizer] keeps the original text and action when all its
  /// non-whitespace text matches terms. In mixed text, its action stays on
  /// the remaining prose and each matched term opens its own definition.
  ///
  /// For compatibility, [text] remains a non-null [String] and is `''` for
  /// instances created by this constructor. The original tree is available
  /// through [inlineSpan].
  const DashronymText.rich(
    InlineSpan textSpan, {
    super.key,
    this.registry,
    this.config,
    this.theme,
    this.tooltipBuilder,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.semanticsIdentifier,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.hyphens,
    this.selectionColor,
  }) : text = '',
       inlineSpan = textSpan;

  /// The plain text to render and scan for acronyms.
  ///
  /// This is `''` for [DashronymText.rich]; use [inlineSpan] to inspect that
  /// constructor's source tree.
  final String text;

  /// The rich source tree, when created with [DashronymText.rich].
  final InlineSpan? inlineSpan;

  /// Acronym definitions used to resolve matches.
  ///
  /// When omitted, the nearest [DashronymScope] supplies the registry.
  final DashronymRegistry? registry;

  /// Parser options such as markers, min/max lengths, and bare acronym support.
  ///
  /// Resolution order is this value, [DashronymScope.config], then package
  /// defaults.
  final DashronymConfig? config;

  /// Visual customization for the inline trigger and the tooltip card.
  ///
  /// Resolution order is this value, the nearest [DashronymThemeScope]
  /// (including the one each [DashronymScope] provides), then package
  /// defaults.
  final DashronymTheme? theme;

  /// Optional builder for a custom tooltip widget.
  ///
  /// When provided, this is passed down to the underlying inline controls so
  /// you can replace the stock tooltip card while retaining Dashronym's
  /// trigger, overlay, dismissal, and viewport constraints. The builder owns
  /// its content semantics, labels, reading order, and controls.
  final DashronymTooltipBuilder? tooltipBuilder;

  /// Base text style for the output spans.
  ///
  /// If `null` or if [TextStyle.inherit] is `true`, this is merged with
  /// [DefaultTextStyle.of] to produce the effective style.
  final TextStyle? style;

  /// Strut configuration forwarded to the underlying [RichText].
  final StrutStyle? strutStyle;

  /// Horizontal alignment for the rendered text.
  final TextAlign? textAlign;

  /// Explicit text direction override (otherwise inherited).
  final TextDirection? textDirection;

  /// Locale used to select fonts.
  final Locale? locale;

  /// Whether the text should soft-wrap at line breaks.
  final bool? softWrap;

  /// Overflow behavior at the layout boundary.
  final TextOverflow? overflow;

  /// Modern text scaling configuration.
  final TextScaler? textScaler;

  /// Maximum number of lines to display.
  final int? maxLines;

  /// Optional semantics label read by accessibility services.
  ///
  /// When provided, this replaces the non-interactive prose exposed by the
  /// [RichText], including individual prose labels. Matched acronyms and
  /// authored links retain their own labels and actions, and widgets in the
  /// text stay separate.
  ///
  /// A button, list tile, field or heading that merges this text into its
  /// name normally gets the displayed sentence automatically. Use this
  /// property to supply a different name or to label a custom control.
  final String? semanticsLabel;

  /// Optional stable identifier exposed on the outer semantics node.
  final String? semanticsIdentifier;

  /// Basis for computing text width.
  final TextWidthBasis? textWidthBasis;

  /// Text height behavior override.
  final TextHeightBehavior? textHeightBehavior;

  /// How to hyphenate words that break across lines.
  ///
  /// If null, [Hyphens.manual] is used, as with [Text].
  final Hyphens? hyphens;

  /// Selection highlight color.
  final Color? selectionColor;

  @override
  Widget build(BuildContext context) {
    final scope = DashronymScope.maybeOf(context);
    final effectiveRegistry = registry ?? scope?.registry;
    if (effectiveRegistry == null) {
      throw FlutterError.fromParts([
        ErrorSummary('DashronymText requires a DashronymRegistry.'),
        ErrorDescription(
          'No registry was passed to DashronymText and no DashronymScope '
          'was found above it.',
        ),
        ErrorHint(
          'Pass registry: DashronymRegistry({...}) or wrap this subtree in a '
          'DashronymScope.',
        ),
      ]);
    }
    final effectiveConfig = config ?? scope?.config ?? const DashronymConfig();
    final effectiveTheme = theme ?? DashronymThemeScope.of(context);
    final effectiveTooltipBuilder = tooltipBuilder ?? scope?.tooltipBuilder;

    final defaultTextStyle = DefaultTextStyle.of(context);
    final providedStyle = style;

    // Derive effective style by merging with the inherited default.
    TextStyle resolvedStyle;
    if (providedStyle == null || providedStyle.inherit) {
      resolvedStyle = defaultTextStyle.style.merge(providedStyle);
    } else {
      resolvedStyle = providedStyle;
    }
    if (MediaQuery.boldTextOf(context)) {
      resolvedStyle = resolvedStyle.merge(
        const TextStyle(fontWeight: FontWeight.bold),
      );
    }

    // Resolve layout defaults from the ambient DefaultTextStyle.
    final effectiveTextAlign =
        textAlign ?? defaultTextStyle.textAlign ?? TextAlign.start;
    final effectiveSoftWrap = softWrap ?? defaultTextStyle.softWrap;
    final effectiveMaxLines = maxLines ?? defaultTextStyle.maxLines;
    final effectiveOverflow =
        overflow ?? resolvedStyle.overflow ?? defaultTextStyle.overflow;
    final effectiveTextWidthBasis =
        textWidthBasis ?? defaultTextStyle.textWidthBasis;
    final effectiveTextHeightBehavior =
        textHeightBehavior ??
        defaultTextStyle.textHeightBehavior ??
        DefaultTextHeightBehavior.maybeOf(context);
    final ambientMediaQuery = MediaQuery.maybeOf(context);
    final effectiveTextScaler =
        textScaler ?? ambientMediaQuery?.textScaler ?? TextScaler.noScaling;
    final effectiveTextDirection =
        textDirection ?? Directionality.maybeOf(context) ?? TextDirection.ltr;
    final effectiveLocale = locale ?? Localizations.maybeLocaleOf(context);
    final selectionRegistrar = SelectionContainer.maybeOf(context);
    final effectiveSelectionColor =
        selectionColor ??
        DefaultSelectionStyle.of(context).selectionColor ??
        DefaultSelectionStyle.defaultColor;

    // Keep authored spans alongside the registered terms.
    final sourceSpan = inlineSpan;
    final labelHost = _namesHost(context);
    final parser = DashronymParser(
      registry: effectiveRegistry,
      config: effectiveConfig,
      theme: effectiveTheme,
      baseStyle: resolvedStyle,
      tooltipBuilder: effectiveTooltipBuilder,
      suppressProse: semanticsLabel != null || labelHost,
    );
    final spans = sourceSpan == null
        ? parser.parseToSpans(text, locale: effectiveLocale)
        : <InlineSpan>[
            _DashronymSpanTransformer(parser).transform(
              sourceSpan,
              inheritedStyle: resolvedStyle,
              inheritedLocale: effectiveLocale,
              inheritedSpellOut: false,
            ),
          ];

    final textSpan = TextSpan(
      style: resolvedStyle,
      children: spans,
    );

    // Honor the text-spacing overrides that web accessibility settings
    // publish through MediaQuery, as Text does.
    final spacingOverride = _textSpacingOverride(context);

    final (:source, :ranges, :hasWidgets) = _inlineTerms(
      spacingOverride == null
          ? textSpan
          : _withTextSpacing(textSpan, spacingOverride),
      labeled: semanticsLabel != null,
      selectable: selectionRegistrar != null,
    );
    final label =
        semanticsLabel ??
        (labelHost && ranges.isNotEmpty
            ? source.toPlainText(includePlaceholders: false)
            : null);
    final paragraph = label == null
        ? source
        : _withoutPlainTextSemantics(source) as TextSpan;
    Widget render(TextSpan text, SelectionRegistrar? registrar) => RichText(
      textAlign: effectiveTextAlign,
      textDirection: effectiveTextDirection,
      locale: effectiveLocale,
      softWrap: effectiveSoftWrap,
      overflow: effectiveOverflow,
      textScaler: effectiveTextScaler,
      maxLines: effectiveMaxLines,
      strutStyle: strutStyle?.merge(
        StrutStyle(height: spacingOverride?.height),
      ),
      textWidthBasis: effectiveTextWidthBasis,
      textHeightBehavior: effectiveTextHeightBehavior,
      hyphens: hyphens ?? Hyphens.manual,
      selectionRegistrar: registrar,
      selectionColor: effectiveSelectionColor,
      text: text,
    );
    Widget layOut(TextSpan text) => hasWidgets && selectionRegistrar != null
        ? _SelectableParagraph(text: text, render: render)
        : render(text, selectionRegistrar);
    Widget result = hasWidgets || ranges.isNotEmpty
        ? FocusTraversalGroup(
            policy: OrderedTraversalPolicy(
              secondary: WidgetOrderTraversalPolicy(),
            ),
            child: _FocusableParagraph(
              source: paragraph,
              ranges: ranges,
              layOut: layOut,
            ),
          )
        : layOut(paragraph);

    // Tooltip content uses the same text scaling as the paragraph.
    final mediaQuery =
        ambientMediaQuery ?? MediaQueryData.fromView(View.of(context));
    result = MediaQuery(
      data: mediaQuery.copyWith(textScaler: effectiveTextScaler),
      child: Directionality(
        textDirection: effectiveTextDirection,
        child: result,
      ),
    );
    if (locale != null) {
      result = Localizations.override(
        context: context,
        locale: effectiveLocale,
        child: result,
      );
    }
    // An identifier forces a separate node. Put the host's name outside
    // that boundary so a button can still absorb it.
    final separateId = labelHost && semanticsIdentifier != null;
    if (separateId) {
      result = Semantics(identifier: semanticsIdentifier, child: result);
    }
    if (labelHost || semanticsLabel != null || semanticsIdentifier != null) {
      // Keep this wrapper when the last term disappears. Embedded widgets
      // retain their state and the plain paragraph supplies its own label.
      result = Semantics(
        label: label,
        identifier: separateId ? null : semanticsIdentifier,
        textDirection: effectiveTextDirection,
        child: result,
      );
    }

    if (DashronymTooltipScope.maybeControllerOf(context) == null) {
      result = DashronymTooltipScope(child: result);
    }

    return result;
  }
}

// A host that merges text needs the sentence on its own node. Standalone
// paragraphs instead interleave the surrounding prose with the term buttons.
bool _namesHost(BuildContext context) {
  var merge = false;
  var child = context.widget;
  var hasFollowingSibling = false;
  context.visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is Scrollable) return false;
    // A subtitle merges into its container ahead of any child nodes.
    // A body after a title is already in the right order.
    if (widget is Flex && widget.children.last != child) {
      hasFollowingSibling = true;
    }
    child = widget;
    if (widget is IndexedSemantics) {
      merge = hasFollowingSibling;
      return false;
    }
    if (widget is GestureDetector && !widget.excludeFromSemantics) {
      merge = widget.onTap != null || widget.onLongPress != null;
    }
    if (widget is Semantics) {
      final properties = widget.properties;
      if (widget.explicitChildNodes || properties.scopesRoute == true) {
        return false;
      }
      merge =
          properties.button == true ||
          properties.header == true ||
          (properties.headingLevel ?? 0) > 0 ||
          properties.link == true ||
          properties.textField == true ||
          properties.onTap != null ||
          properties.onLongPress != null;
      // A plain container with a title and subtitle needs their combined
      // label. A lone paragraph keeps its own stops, even inside a card.
      if (widget.container) {
        merge = merge || hasFollowingSibling;
        return false;
      }
    }
    return !merge;
  });
  return merge;
}

// A paragraph with embedded widgets registers more than one selectable.
// Group them so the page cannot interleave text from another paragraph.
class _SelectableParagraph extends StatefulWidget {
  const _SelectableParagraph({required this.text, required this.render});

  final TextSpan text;
  final Widget Function(TextSpan, SelectionRegistrar) render;

  @override
  State<_SelectableParagraph> createState() => _SelectableParagraphState();
}

class _SelectableParagraphState extends State<_SelectableParagraph> {
  final _selection = _ParagraphSelection();

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _selection.plain = widget.text.toPlainText(includeSemanticsLabels: false);
    return SelectionContainer(
      delegate: _selection,
      child: widget.render(widget.text, _selection),
    );
  }
}

// Screen coordinates cannot tell which run comes first across a line break
// or a change of direction. Use the same UTF-16 offsets as the paragraph.
class _ParagraphSelection extends StaticSelectionContainerDelegate {
  late String plain;
  final _offsets = <Selectable, int>{};
  int _next = 0;

  @override
  void add(Selectable selectable) {
    // RenderParagraph registers its nonempty runs in source order, omitting
    // each object replacement character. Widgets register separately below.
    while (_next < plain.length &&
        plain.codeUnitAt(_next) == PlaceholderSpan.placeholderCodeUnit) {
      _next++;
    }
    _addAt(selectable, _next);
    _next += selectable.contentLength;
  }

  void _addAt(Selectable selectable, int offset) {
    _offsets[selectable] = offset;
    super.add(selectable);
  }

  @override
  void remove(Selectable selectable) {
    _next = 0;
    _removeAt(selectable);
  }

  void _removeAt(Selectable selectable) {
    _offsets.remove(selectable);
    super.remove(selectable);
  }

  @override
  Comparator<Selectable> get compareOrder => (a, b) {
    final byOffset = _offsets[a]!.compareTo(_offsets[b]!);
    // Keep Flutter's normal ordering within a single embedded widget.
    return byOffset != 0 ? byOffset : super.compareOrder(a, b);
  };
}

Widget _selectionAt(int offset, Widget child) => Builder(
  builder: (context) {
    final selection = SelectionContainer.maybeOf(context);
    if (selection is! _ParagraphSelection) return child;
    return SelectionRegistrarScope(
      registrar: _WidgetSelection(selection, offset),
      child: child,
    );
  },
);

class _WidgetSelection implements SelectionRegistrar {
  const _WidgetSelection(this.delegate, this.offset);

  final _ParagraphSelection delegate;
  final int offset;

  @override
  void add(Selectable selectable) => delegate._addAt(selectable, offset);

  @override
  void remove(Selectable selectable) => delegate._removeAt(selectable);

  // A rebuild at the same offset need not re-register the widget's text.
  @override
  bool operator ==(Object other) =>
      other is _WidgetSelection &&
      other.delegate == delegate &&
      other.offset == offset;

  @override
  int get hashCode => Object.hash(delegate, offset);
}

/// The text-spacing overrides from [MediaQuery] as a style, or null when none
/// are set.
TextStyle? _textSpacingOverride(BuildContext context) {
  final height = MediaQuery.maybeLineHeightScaleFactorOverrideOf(context);
  final letterSpacing = MediaQuery.maybeLetterSpacingOverrideOf(context);
  final wordSpacing = MediaQuery.maybeWordSpacingOverrideOf(context);
  if (height == null && letterSpacing == null && wordSpacing == null) {
    return null;
  }
  return TextStyle(
    height: height,
    letterSpacing: letterSpacing,
    wordSpacing: wordSpacing,
  );
}

/// Merges [override] into [span] and its plain text descendants, as [Text]
/// does. Widget spans keep their own styling.
TextSpan _withTextSpacing(TextSpan span, TextStyle override) {
  return _copyTextSpan(
    span,
    children: span.children?.map((child) {
      if (child is DashronymAcronymSpan) {
        return DashronymAcronymSpan(
          child.trigger,
          style: child.style!.merge(override),
        );
      }
      if (child is TextSpan && child.runtimeType == TextSpan) {
        return _withTextSpacing(child, override);
      }
      return child;
    }).toList(),
    style: span.style?.merge(override) ?? override,
  );
}
