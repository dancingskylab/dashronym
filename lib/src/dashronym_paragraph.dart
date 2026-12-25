part of 'dashronym_text.dart';

// The spelling and its occurrence stay stable when earlier prose changes.
// Offsets still determine the location and reading order of each term.
typedef _TermId = (String, int);
typedef _TermRange = ({
  _TermId id,
  TextSelection selection,
  DashronymInline trigger,
});

/// Use the paragraph's UTF-16 offsets for both focus and reading order.
({TextSpan source, List<_TermRange> ranges, bool hasWidgets}) _inlineTerms(
  TextSpan paragraph, {
  required bool labeled,
  required bool selectable,
}) {
  final ranges = <_TermRange>[];
  late final occurrences = <String, int>{};
  var hasWidgets = false;
  var offset = 0;
  // Only a paragraph with a term sets its own reading order. Without one,
  // its embedded widgets join the sentence, as in Text.rich. A label replaces
  // the sentence, so they keep their own stops instead of joining its name.
  late final hasTerms = !paragraph.visitChildren(
    (span) => span is! DashronymAcronymSpan,
  );

  InlineSpan visit(InlineSpan span) {
    final start = offset;
    // Parsing already respects authored labels. Still visit their children
    // here so embedded controls get the same traversal order as their peers.
    if (span is TextSpan) {
      offset += span.text?.length ?? 0;
      if (span case DashronymAcronymSpan(:final trigger)) {
        final term = trigger.acronym;
        final occurrence = occurrences[term] = (occurrences[term] ?? 0) + 1;
        ranges.add((
          id: (term, occurrence),
          selection: TextSelection(baseOffset: start, extentOffset: offset),
          trigger: trigger,
        ));
      } else if (span.children case final children?) {
        final updated = _transformChildren(children, visit);
        if (!identical(updated, children)) {
          return _copyTextSpan(span, children: updated);
        }
      }
    } else if (span is WidgetSpan) {
      hasWidgets = true;
      offset++;
      final order = start.toDouble();
      return WidgetSpan(
        alignment: span.alignment,
        baseline: span.baseline,
        style: span.style,
        child: FocusTraversalOrder(
          order: NumericFocusOrder(order),
          child: Semantics(
            container: labeled || hasTerms,
            sortKey: hasTerms ? OrdinalSortKey(order) : null,
            child: FocusTraversalGroup(
              child: selectable ? _selectionAt(start, span.child) : span.child,
            ),
          ),
        ),
      );
    } else {
      offset += span.toPlainText(includeSemanticsLabels: false).length;
    }
    return span;
  }

  // Retain the same wrappers around embedded widgets when a registry
  // gains or loses its last match, preserving their state and focus.
  final source = visit(paragraph) as TextSpan;
  return (
    source: source,
    ranges: ranges,
    hasWidgets: hasWidgets,
  );
}

/// RenderParagraph normally merges all prose into one label. The parent
/// interleaves prose and controls instead, leaving the paragraph responsible
/// for the actual widgets embedded by the author.
class _ParagraphText extends TextSpan {
  _ParagraphText(TextSpan source)
    : super(style: source.style, children: source.children);

  @override
  void computeSemanticsInformation(
    List<InlineSpanSemanticsInformation> collector, {
    Locale? inheritedLocale,
    bool inheritedSpellOut = false,
  }) {
    visitChildren((span) {
      if (span is WidgetSpan) {
        collector.add(InlineSpanSemanticsInformation.placeholder);
      }
      return true;
    });
  }
}

/// Shows the focus color as the background of the term's own letters, so
/// Flutter sizes, wraps and fades it with them. An opaque background in the
/// author's style would cover a color painted behind the paragraph.
class _FocusableParagraph extends StatefulWidget {
  const _FocusableParagraph({
    required this.source,
    required this.ranges,
    required this.layOut,
  });

  final TextSpan source;
  final List<_TermRange> ranges;
  final Widget Function(TextSpan text) layOut;

  @override
  State<_FocusableParagraph> createState() => _FocusableParagraphState();
}

class _FocusableParagraphState extends State<_FocusableParagraph> {
  _TermId? _highlighted;

  // A focus change repaints only the letters. Reuse the same controls, so
  // Flutter skips their subtrees and their custom cards.
  List<_TermRange>? _controlRanges;
  List<Widget> _controls = const [];

  List<Widget> get _termControls {
    if (!identical(_controlRanges, widget.ranges)) {
      _controlRanges = widget.ranges;
      _controls = [
        for (final range in widget.ranges)
          Positioned(
            key: ValueKey(range.id),
            left: 0,
            top: 0,
            child: _TermControl(range, _highlight),
          ),
      ];
    }
    return _controls;
  }

  void _highlight(_TermId id, bool show) {
    if (mounted && (show || _highlighted == id)) {
      setState(() => _highlighted = show ? id : null);
    }
  }

  TextSpan _withHighlight(DashronymInline trigger) {
    final color = DashronymCardPalette.focusHighlight(
      context,
      trigger.theme,
      trigger.triggerStyle(DefaultTextStyle.of(context).style).color,
    );
    InlineSpan visit(InlineSpan span) {
      if (span is! TextSpan) return span;
      if (span is DashronymAcronymSpan) {
        if (!identical(span.trigger, trigger)) return span;
        final style = span.style!;
        final paint = style.background;
        // A gradient has no single color to blend with.
        final own = paint == null
            ? style.backgroundColor
            : (paint.shader == null ? paint.color : null);
        final tint = own == null ? color : Color.alphaBlend(color, own);
        return DashronymAcronymSpan(
          trigger,
          // A new backgroundColor only repaints the text. A new background
          // Paint lays the paragraph out again, as Flutter does for any Paint.
          style: paint == null
              ? style.copyWith(backgroundColor: tint)
              : style.copyWith(background: Paint()..color = tint),
        );
      }
      final children = _transformChildren(span.children, visit);
      return identical(children, span.children)
          ? span
          : _copyTextSpan(span, children: children);
    }

    return visit(widget.source) as TextSpan;
  }

  @override
  Widget build(BuildContext context) {
    var text = widget.source;
    for (final range in widget.ranges) {
      if (range.id == _highlighted) {
        text = _withHighlight(range.trigger);
      }
    }
    return _InteractiveParagraph(
      paragraph: widget.layOut(
        widget.ranges.isEmpty ? text : _ParagraphText(text),
      ),
      source: widget.source,
      ranges: widget.ranges,
      controls: _termControls,
    );
  }
}

/// The same limits, without the shortcut Flutter takes for a fixed size.
///
/// A paragraph with tight constraints lays itself out alone when a font
/// arrives or an embedded widget grows. The controls would stay behind.
class _SharedConstraints extends BoxConstraints {
  _SharedConstraints(BoxConstraints other)
    : super(
        minWidth: other.minWidth,
        maxWidth: other.maxWidth,
        minHeight: other.minHeight,
        maxHeight: other.maxHeight,
      );

  @override
  bool get isTight => false;
}

/// Only the paragraph participates in sizing. Its real, laid-out text boxes
/// locate the controls, including after wrapping, text scaling or ellipsis.
class _InteractiveParagraph extends MultiChildRenderObjectWidget {
  _InteractiveParagraph({
    required Widget paragraph,
    required this.source,
    required this.ranges,
    required List<Widget> controls,
  }) : super(children: [paragraph, ...controls]);

  final TextSpan source;
  final List<_TermRange> ranges;

  @override
  _RenderInteractiveParagraph createRenderObject(BuildContext context) =>
      _RenderInteractiveParagraph(source, ranges);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderInteractiveParagraph renderObject,
  ) {
    // A focus change keeps both. The paragraph itself decides whether its
    // new letters need a new layout, which then also moves the controls.
    if (identical(renderObject.source, source) &&
        identical(renderObject.ranges, ranges)) {
      return;
    }
    renderObject
      ..source = source
      ..ranges = ranges
      ..markNeedsLayout()
      ..markNeedsSemanticsUpdate();
  }
}

// LayoutBuilder still responds to changes in the term's visible bounds.
// An unrelated rebuild of the parent need not rebuild every focus subtree.
class _TermControl extends LayoutBuilder {
  _TermControl(this.range, void Function(_TermId id, bool show) onHighlight)
    : super(
        builder: (context, constraints) => constraints.biggest.isEmpty
            ? const SizedBox.shrink()
            : FocusTraversalOrder(
                order: NumericFocusOrder(range.selection.start.toDouble()),
                child: DashronymInline.forRange(
                  range.trigger,
                  range.selection.start,
                  onHighlight: (show) => onHighlight(range.id, show),
                ),
              ),
      );

  final _TermRange range;

  @override
  bool updateShouldRebuild(_TermControl oldWidget) {
    // Refresh traversal order when earlier prose moves this occurrence.
    final old = oldWidget.range.trigger;
    final next = range.trigger;
    return range.selection.start != oldWidget.range.selection.start ||
        next.description != old.description ||
        next.textStyle != old.textStyle ||
        next.theme != old.theme ||
        // A custom builder can capture changing data behind the same callback.
        next.tooltipBuilder != null ||
        old.tooltipBuilder != null ||
        next.locale != old.locale ||
        next.spellOut != old.spellOut ||
        next.semanticsIdentifier != old.semanticsIdentifier;
  }
}

class _RenderInteractiveParagraph extends RenderStack {
  _RenderInteractiveParagraph(this.source, this.ranges)
    : super(fit: StackFit.passthrough, alignment: Alignment.topLeft);

  // A change to a label alone need not invalidate the painted paragraph.
  TextSpan source;
  List<_TermRange> ranges;

  // Keep ids stable when focus moves or a disclosure opens and closes.
  Map<int, SemanticsNode> _prose = {};

  @override
  void clearSemantics() {
    _prose.clear();
    super.clearSemantics();
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.isSemanticBoundary = ranges.isNotEmpty;
  }

  @override
  void assembleSemanticsNode(
    SemanticsNode node,
    SemanticsConfiguration config,
    Iterable<SemanticsNode> children,
  ) {
    if (ranges.isEmpty) {
      _prose = {};
      super.assembleSemanticsNode(node, config, children);
      return;
    }
    final paragraph = firstChild! as RenderParagraph;
    final runs = combineSemanticsInfo(source.getSemanticsInformation());
    final prose = <int, SemanticsNode>{};
    var end = 0;
    for (final run in runs) {
      final start = end;
      end += run.text.length;
      final label = run.semanticsLabel ?? run.text;
      if (run.isPlaceholder || label.trim().isEmpty) continue;
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: end),
      );
      if (boxes.isEmpty) continue;
      var rect = boxes.first.toRect();
      for (final box in boxes.skip(1)) {
        rect = rect.expandToInclude(box.toRect());
      }
      if (paragraph.overflow != TextOverflow.visible) {
        rect = rect.intersect(Offset.zero & size);
      }
      if (rect.isEmpty) continue;
      final data = SemanticsConfiguration()
        ..sortKey = OrdinalSortKey(start.toDouble())
        ..textDirection = paragraph.textDirection
        ..identifier = run.semanticsIdentifier ?? ''
        ..attributedLabel = AttributedString(
          label,
          attributes: run.stringAttributes,
        );
      if (node.parentPaintClipRect case final clip?) {
        data.isHidden = !clip.overlaps(rect);
      }
      switch (run.recognizer) {
        case TapGestureRecognizer(onTap: final action?) ||
            DoubleTapGestureRecognizer(onDoubleTap: final action?):
          data
            ..onTap = action
            ..isLink = true;
        case LongPressGestureRecognizer(onLongPress: final action?):
          data.onLongPress = action;
      }
      final child =
          _prose[start] ??
          SemanticsNode(
            showOnScreen: () => showOnScreen(rect: _prose[start]?.rect),
          );
      prose[start] = child
        ..rect = rect
        ..updateWith(config: data);
    }
    _prose = prose;
    // Wrapped runs have rectangles that cover whole lines. Keep the controls
    // above the prose, so a finger finds each term. A wrapped term exposes a
    // single line (describeSemanticsClip), so controls never overlap. The
    // sort keys, not this list, set the reading order.
    node.updateWith(
      config: config,
      childrenInInversePaintOrder: [...prose.values, ...children],
    );
  }

  // A wrapped term can cover disjoint pieces of two lines. Its bounding
  // rectangle alone would intercept taps on the surrounding prose.
  final _fragments = <RenderBox, List<Rect>>{};

  // Touch exploration uses one rectangle per node. Above the prose, a wrapped
  // term's bounding rectangle would hide the words and links around it on
  // both lines. Expose the term on the line that holds most of it.
  @override
  Rect? describeSemanticsClip(RenderObject? child) {
    final fragments = _fragments[child];
    if (fragments == null) return null;
    final paragraph = firstChild! as RenderParagraph;
    final visible = paragraph.overflow == TextOverflow.visible
        ? null
        : Offset.zero & size;
    Rect? widest;
    for (final fragment in fragments) {
      var line = fragment;
      for (final other in fragments) {
        if (other.top == fragment.top) line = line.expandToInclude(other);
      }
      if (visible != null) line = line.intersect(visible);
      if (line.isEmpty) continue;
      if (widest == null || line.width > widest.width) widest = line;
    }
    return widest;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_fragments.isEmpty) {
      return super.hitTestChildren(result, position: position);
    }
    for (
      RenderBox? child = lastChild;
      child != null;
      child = childBefore(child)
    ) {
      final fragments = _fragments[child];
      if (fragments != null &&
          !fragments.any((rect) => rect.contains(position))) {
        continue;
      }
      final data = child.parentData! as StackParentData;
      if (result.addWithPaintOffset(
        offset: data.offset,
        position: position,
        hitTest: (result, local) => child!.hitTest(result, position: local),
      )) {
        return true;
      }
    }
    return false;
  }

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => firstChild!.getDryBaseline(constraints, baseline);

  @override
  void performLayout() {
    final paragraph = firstChild! as RenderParagraph;
    paragraph.layout(_SharedConstraints(constraints), parentUsesSize: true);
    size = paragraph.size;
    _fragments.clear();
    RenderBox child = paragraph;
    for (final range in ranges) {
      child = childAfter(child)!;
      final boxes = paragraph.getBoxesForSelection(
        range.selection,
        // An inline widget can stretch the line far beyond the text.
        // In that case anchor and hit-test the term on its own letters.
        boxHeightStyle: paragraph.childCount == 0 ? .max : .tight,
      );
      var bounds = boxes.isEmpty ? Rect.zero : boxes.first.toRect();
      for (final box in boxes.skip(1)) {
        bounds = bounds.expandToInclude(box.toRect());
      }
      if (boxes.length > 1) {
        _fragments[child] = [for (final box in boxes) box.toRect()];
      }
      if (paragraph.overflow != TextOverflow.visible) {
        bounds = bounds.intersect(Offset.zero & size);
      }
      if (bounds.isEmpty) bounds = Rect.zero;
      child.layout(BoxConstraints.tight(bounds.size));
      (child.parentData! as StackParentData).offset = bounds.topLeft;
    }
  }
}
