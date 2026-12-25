/// Tooltip card widget used by Dashronym inline controls.
///
/// The card caps its width using the viewport and theme-provided limits,
/// letting the subtitle wrap naturally across multiple lines while keeping the
/// title constrained to a single line with ellipsis. This maintains a tidy
/// layout without bespoke text measurement logic.
library;

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart'
    show
        Drag,
        GestureBinding,
        PointerDeviceKind,
        PointerScrollEvent,
        PointerSignalEvent,
        VerticalDragGestureRecognizer;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';

import 'dashronym_card_palette.dart';
import 'dashronym_close_button.dart';
import 'dashronym_glyphs.dart';
import 'dashronym_localizations.dart';
import 'dashronym_theme.dart';
import 'dashronym_tooltip_constraints.dart';

/// A compact, accessible tooltip card displaying an acronym and its description.
///
/// The card is built from widgets-layer primitives and needs no design system.
/// Colors and icons that [theme] leaves unset are derived from the host app;
/// see [DashronymTheme.cardColor] and [DashronymTheme.cardIcon].
///
/// ### Sizing rules
/// The card caps its width to the tightest available limit from the viewport or
/// theme. The description wraps with natural word breaks. When
/// [DashronymTheme.tooltipMaxWidth] is set, it overrides the portrait fallback
/// to [DashronymTheme.cardWidth]. The acronym stays a single trimmed line.
///
/// ### Example
/// ```dart
/// DashronymTooltipCard(
///   acronym: 'SDK',
///   description: 'Software Development Kit',
///   theme: theme,
///   onClose: () => Navigator.of(context).maybePop(),
/// )
/// ```
class const DashronymTooltipCard({
  super.key,

  /// The short acronym shown as the title (e.g., `"SDK"`).
  required final String acronym,

  /// The full definition associated with [acronym].
  required final String description,

  /// The effective theme controlling spacing, radii, typography and caps.
  required final DashronymTheme theme,

  /// Invoked when the trailing close button is pressed.
  required final VoidCallback onClose,

  /// Reports focus changes on the stock close control on native macOS.
  final ValueChanged<bool>? onMacCloseFocusChange,

  /// Lets the focused term or close button scroll just the definition.
  final ScrollController? definitionScrollController,

  /// The trigger's resolved text color, used to pick a contrasting surface.
  final Color? textColorHint,
}) extends StatelessWidget {
  /// Creates a [DashronymTooltipCard].
  ///
  /// See the class docs for sizing rules and an example.
  this;

  /// Content widths below this hide the decorative leading glyph, so the
  /// title, description and close button keep their room.
  static const double _minWidthForGlyph = 160;

  /// Room for 48 pixels of text, the gap and the 48-pixel close target.
  static const double _minRowWidth = 112;

  /// Minimum row height, matching a two-line Material 3 list tile.
  static const double _minRowHeight = 72;

  /// Gap between the glyph, the text and the close button.
  static const double _gap = 16;

  /// Builds the tooltip card.
  @override
  Widget build(BuildContext context) {
    final strings = DashronymLocalizations.of(context);
    // AppKit and Linux ATK leave tooltip-only buttons unnamed. iOS and
    // browsers already include the tooltip in the accessible name.
    final nativeMac = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
    final nativeLinux =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;
    final mq = MediaQuery.maybeOf(context);
    final palette = DashronymCardPalette.resolve(
      context,
      theme,
      textColorHint: textColorHint,
    );
    final base = DefaultTextStyle.of(context).style;
    final titleStyle = base
        .merge(
          TextStyle(
            color: palette.foreground,
            fontWeight: .w700,
            decoration: TextDecoration.none,
          ),
        )
        .merge(theme.cardTitleStyle);
    final subtitleStyle = base
        .merge(
          TextStyle(
            color: palette.foreground,
            decoration: TextDecoration.none,
            overflow: .clip,
          ),
        )
        .merge(theme.cardSubtitleStyle);
    final leading = theme.cardIcon == null
        ? DashronymGlyphIcon(DashronymGlyph.info, color: palette.icon)
        : Icon(theme.cardIcon, color: palette.icon, size: 24);

    // Scroll just the text. Centering the close button in a scrollable row
    // puts it far outside the viewport for long definitions or large type.
    final definition = SingleChildScrollView(
      controller: definitionScrollController,
      primary: false,
      // The card already supplies the full accessible title and value.
      // Leave scrolling and the close control outside this boundary.
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .start,
            children: [
              Text(
                acronym,
                style: titleStyle,
                maxLines: 1,
                softWrap: false,
                overflow: .ellipsis,
                textWidthBasis: TextWidthBasis.longestLine,
              ),
              // Keep the host's typography without its line limit.
              DefaultTextStyle(style: subtitleStyle, child: Text(description)),
            ],
          ),
        ),
      ),
    );
    final close = DashronymCloseButton(
      tooltip: strings.closeButtonTooltip(acronym),
      label: nativeMac || nativeLinux
          ? strings.closeButtonLabel(acronym)
          : null,
      onFocusChange: nativeMac ? onMacCloseFocusChange : null,
      onPressed: onClose,
      palette: palette,
      icon: theme.cardCloseIcon,
    );
    Widget content = Padding(
      padding: theme.cardPadding + theme.cardContentPadding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _minRowHeight),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            if (width < _minRowWidth) {
              return Column(
                mainAxisSize: .min,
                children: [
                  Flexible(child: definition),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight,
                    ),
                    child: close,
                  ),
                ],
              );
            }
            final showGlyph =
                width >= _minWidthForGlyph &&
                width >= _minRowWidth + theme.cardMinLeadingWidth + _gap;
            return Row(
              children: [
                if (showGlyph) ...[
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: theme.cardMinLeadingWidth,
                    ),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: leading,
                    ),
                  ),
                  const SizedBox(width: _gap),
                ],
                Expanded(child: definition),
                const SizedBox(width: _gap),
                close,
              ],
            );
          },
        ),
      ),
    );
    if (definitionScrollController case final controller?) {
      content = _ScrollsDefinition(controller: controller, child: content);
    }

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(theme.cardBorderRadius),
    );
    if (palette.border != BorderSide.none) {
      content = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: shape.copyWith(side: palette.border),
        ),
        child: content,
      );
    }
    final card = PhysicalShape(
      clipper: ShapeBorderClipper(
        shape: shape,
        textDirection: Directionality.maybeOf(context),
      ),
      clipBehavior: .antiAlias,
      elevation: theme.cardElevation,
      color: palette.surface,
      shadowColor: palette.shadow,
      child: content,
    );

    Widget result = card;
    if (DashronymTooltipConstraintScope.maybeOf(context) == null) {
      result = LayoutBuilder(
        builder: (context, constraints) {
          final mqForBuilder = MediaQuery.maybeOf(context);
          final tooltipConstraints = DashronymTooltipConstraints.resolve(
            constraints: constraints,
            mediaQuery: mqForBuilder ?? mq,
            theme: theme,
          );
          return DashronymTooltipConstraintScope(
            constraints: tooltipConstraints,
            child: ConstrainedBox(
              constraints: tooltipConstraints,
              child: card,
            ),
          );
        },
      );
    }

    return Semantics(
      container: true,
      // Platforms that support explicit announcements use the single
      // announcement emitted by DashronymInline. Other platforms can discover
      // the newly inserted semantic live region without a disruptive event.
      liveRegion: !MediaQuery.supportsAnnounceOf(context),
      label: strings.tooltipLabel(acronym),
      value: description,
      child: result,
    );
  }
}

/// Sends swipes and wheel steps that begin beside the definition, on the
/// close button, the icon or the padding, to the definition's scroll view.
///
/// Only the definition scrolls, so a tap on the close button still lands
/// while the text moves. A swipe that begins on the text reaches the scroll
/// view itself, which wins the gesture first.
class _ScrollsDefinition extends StatefulWidget {
  const _ScrollsDefinition({required this.controller, required this.child});

  final ScrollController controller;
  final Widget child;

  @override
  State<_ScrollsDefinition> createState() => _ScrollsDefinitionState();
}

class _ScrollsDefinitionState extends State<_ScrollsDefinition> {
  Drag? _drag;
  ScrollHoldController? _hold;

  // Like Scrollable, leave a definition that fits alone.
  ScrollPosition? get _scrollable {
    if (!widget.controller.hasClients) return null;
    final position = widget.controller.position;
    return position.physics.shouldAcceptUserOffset(position) ? position : null;
  }

  void _handleDragDown(DragDownDetails details) {
    _hold = _scrollable?.hold(() => _hold = null);
  }

  void _handleDragStart(DragStartDetails details) {
    _drag = _scrollable?.drag(details, () => _drag = null);
    // A definition that no longer scrolls keeps no hold either.
    _hold?.cancel();
  }

  void _handleDragUpdate(DragUpdateDetails details) => _drag?.update(details);

  void _handleDragEnd(DragEndDetails details) => _drag?.end(details);

  void _handleDragCancel() {
    _hold?.cancel();
    _drag?.cancel();
  }

  // The same axis as Scrollable, including Shift with a mouse wheel.
  double _delta(PointerScrollEvent event) {
    final flip =
        event.kind == PointerDeviceKind.mouse &&
        HardwareKeyboard.instance.logicalKeysPressed.any(
          ScrollConfiguration.of(context).pointerAxisModifiers.contains,
        );
    return flip ? event.scrollDelta.dx : event.scrollDelta.dy;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    final position = _scrollable;
    if (event is! PointerScrollEvent || position == null) return;
    final target = (position.pixels + _delta(event)).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) return;
    // The definition's own scroll view registers first for a wheel over it.
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      if (event is PointerScrollEvent) position.pointerScroll(_delta(event));
    });
  }

  @override
  Widget build(BuildContext context) {
    final configuration = ScrollConfiguration.of(context);
    final physics = configuration.getScrollPhysics(context);
    // Padding has nothing to hit, so take the whole card, as Scrollable does.
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerSignal: _handlePointerSignal,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        gestures: {
          VerticalDragGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<
                VerticalDragGestureRecognizer
              >(
                () => VerticalDragGestureRecognizer(
                  supportedDevices: configuration.dragDevices,
                ),
                (recognizer) => recognizer
                  ..onDown = _handleDragDown
                  ..onStart = _handleDragStart
                  ..onUpdate = _handleDragUpdate
                  ..onEnd = _handleDragEnd
                  ..onCancel = _handleDragCancel
                  ..minFlingDistance = physics.minFlingDistance
                  ..minFlingVelocity = physics.minFlingVelocity
                  ..maxFlingVelocity = physics.maxFlingVelocity
                  ..velocityTrackerBuilder = configuration
                      .velocityTrackerBuilder(context)
                  ..multitouchDragStrategy = configuration
                      .getMultitouchDragStrategy(context)
                  ..gestureSettings = MediaQuery.maybeGestureSettingsOf(
                    context,
                  )
                  ..supportedDevices = configuration.dragDevices,
              ),
        },
        child: widget.child,
      ),
    );
  }
}
