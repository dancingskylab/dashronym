/// Dashronym inline trigger widgets and tooltip surface integration.
///
/// This file defines:
///
/// * [DashronymInline] — an inline, accessible trigger that shows a tooltip for a term.
/// * [DashronymTooltipDetails] — the metadata passed to a custom [DashronymTooltipBuilder].
/// * [DashronymTooltipBuilder] — a typedef for building a custom tooltip widget.
///
/// ### Sizing behavior at a glance
/// The overlay resolves one set of width and height constraints from the
/// trigger's viewport, safe areas, keyboard insets, and theme. The stock card
/// scrolls oversized content; custom tooltips receive the same bounded,
/// scrollable host.
///
/// ### Example
/// ```dart
/// Wrap(
///   crossAxisAlignment: WrapCrossAlignment.center,
///   spacing: 4,
///   children: [
///     const Text('Install the'),
///     DashronymInline(
///       acronym: 'SDK',
///       description: 'Software Development Kit',
///       theme: myDashronymTheme,
///       textStyle: DefaultTextStyle.of(context).style,
///     ),
///     const Text('before continuing.'),
///   ],
/// );
/// ```
library;

import 'dart:async';
import 'dart:ui' show DisplayFeature;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, internal, kIsWeb, listEquals;
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/widgets.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import 'dashronym_card_palette.dart';
import 'dashronym_localizations.dart';
import 'dashronym_theme.dart';
import 'dashronym_tooltip_card.dart';
import 'dashronym_tooltip_controller.dart';
import 'dashronym_tooltip_interaction.dart';
import 'dashronym_tooltip_overlay.dart';

/// Signature used to build custom tooltip content for `DashronymText`.
///
/// The function receives the current [BuildContext] and a [DashronymTooltipDetails]
/// object describing the selected term. Return any widget you want to display as the
/// tooltip body, typically built from your app's design system.
///
/// ### Example
/// Using the standalone `material_ui` package (any design system works):
/// ```dart
/// DashronymText(
///   'The (CI) build passed.',
///   registry: DashronymRegistry({
///     'CI': 'Continuous Integration',
///   }),
///   tooltipBuilder: (context, details) {
///     return Material(
///       elevation: details.theme.cardElevation,
///       borderRadius: BorderRadius.circular(
///         details.theme.cardBorderRadius,
///       ),
///       child: ListTile(
///         title: Text(details.acronym),
///         subtitle: Text(details.description),
///         trailing: IconButton(
///           tooltip: DashronymLocalizations.of(
///             context,
///           ).closeButtonTooltip(details.acronym),
///           onPressed: details.hideTooltip,
///           icon: const Icon(Icons.close),
///         ),
///       ),
///     );
///   },
/// );
/// ```
typedef DashronymTooltipBuilder = Widget Function(
  BuildContext context,
  DashronymTooltipDetails details,
);

/// Data surfaced to [DashronymTooltipBuilder] implementations.
class const DashronymTooltipDetails({
  /// The acronym shown by the inline trigger.
  required final String acronym,

  /// The long-form description associated with [acronym].
  required final String description,

  /// The effective theme driving tooltip styling.
  required final DashronymTheme theme,

  /// Callback that hides the tooltip overlay.
  required final VoidCallback hideTooltip,
}) {
  /// Creates tooltip metadata provided to custom tooltip builders.
  this;
}

/// An inline, tappable acronym that shows an accessible tooltip card.
///
/// When activated (tap/Enter/Space) or focused/hovered (if enabled), this
/// widget opens an overlay positioned near the inline text. The overlay
/// renders a small card (see [DashronymTooltipCard]) with the acronym and its
/// full [description]. It supports keyboard, screen reader, and pointer
/// interactions:
///
/// * Tap/click or activate (Enter/Space) to toggle the tooltip.
/// * Press Escape to dismiss.
/// * Hover show/hide is supported when [DashronymTheme.enableHover] is `true`.
/// * Screen readers receive a live-region update or a supported platform
///   announcement, without both paths firing for the same state change.
///
/// The trigger text inherits [textStyle] and can be customized by
/// [DashronymTheme] (e.g., underline, thickness, fade durations, offsets).
///
/// In a paragraph, Flutter paints the letters and the control covers their
/// laid-out bounds. A standalone control paints its own label.
///
/// Semantics:
/// This widget exposes a button role, expanded/collapsed state, and a dynamic
/// show/hide hint. Platforms that support explicit announcements receive a
/// polite view-scoped event; other platforms discover the inserted tooltip as
/// a live region.
///
/// Layout/overlay:
/// Uses [OverlayPortal.overlayChildLayoutBuilder] to position the tooltip from
/// the trigger's layout transform. The portal preserves trigger-local inherited
/// widgets, supports nested overlays, and owns the tooltip lifecycle so the
/// surface cannot outlive its inline trigger.
class DashronymInline extends StatefulWidget {
  /// Creates an inline acronym control that shows a tooltip when activated.
  const DashronymInline({
    super.key,
    required this.acronym,
    required this.description,
    required this.theme,
    required this.textStyle,
    this.tooltipBuilder,
    this.locale,
    this.spellOut,
    this.semanticsIdentifier,
  }) : _rangeStart = null,
       onHighlight = null;

  /// The same disclosure control over text painted by the parent paragraph.
  @internal
  DashronymInline.forRange(
    DashronymInline trigger,
    int start, {
    super.key,
    required this.onHighlight,
  }) : _rangeStart = start,
       acronym = trigger.acronym,
       description = trigger.description,
       theme = trigger.theme,
       textStyle = trigger.textStyle,
       tooltipBuilder = trigger.tooltipBuilder,
       locale = trigger.locale,
       spellOut = trigger.spellOut,
       semanticsIdentifier = trigger.semanticsIdentifier;

  final int? _rangeStart;

  /// Asks the parent paragraph to show or hide the focus color.
  @internal
  final ValueChanged<bool>? onHighlight;

  /// Style shared by standalone triggers and terms painted in a paragraph.
  @internal
  TextStyle triggerStyle([TextStyle fallback = const TextStyle()]) {
    final base = textStyle ?? fallback;
    var style = base.copyWith(
      decoration: theme.underline
          ? TextDecoration.underline
          : TextDecoration.none,
      decorationStyle: theme.decorationStyle,
      decorationThickness: theme.decorationThickness,
      fontWeight: base.fontWeight ?? FontWeight.w600,
    );
    if (theme.acronymStyle case final acronymStyle?) {
      style = style.merge(acronymStyle);
    }
    return style;
  }

  /// The acronym text shown inline (e.g., `"SDK"`).
  final String acronym;

  /// The descriptive text rendered inside the tooltip card.
  final String description;

  /// Visual and interaction parameters for the trigger and tooltip.
  ///
  /// See [DashronymTheme] for underline, decoration, timing, and offset options.
  final DashronymTheme theme;

  /// Base text style inherited from the surrounding span.
  ///
  /// The trigger style is derived from this plus any overrides in [theme].
  final TextStyle? textStyle;

  /// Allows callers to provide a custom tooltip instead of [DashronymTooltipCard].
  final DashronymTooltipBuilder? tooltipBuilder;

  /// Locale inherited from the authored source span, when present.
  @internal
  final Locale? locale;

  /// Whether assistive technology should spell the acronym character by
  /// character.
  @internal
  final bool? spellOut;

  /// Stable semantics identifier inherited from the authored source span.
  @internal
  final String? semanticsIdentifier;

  /// Creates the backing state object.
  ///
  /// You typically do not need to call this.
  @override
  State<DashronymInline> createState() => _DashronymInlineState();
}

typedef _ViewMetrics = ({
  Size size,
  double ratio,
  EdgeInsets viewPadding,
  EdgeInsets viewInsets,
  EdgeInsets padding,
  List<DisplayFeature> features,
});

class _DashronymInlineState extends State<DashronymInline>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final OverlayPortalController _portalController = OverlayPortalController(
    debugLabel: 'DashronymTooltip',
  );

  bool _tooltipVisible = false;
  bool _showFocusHighlight = false;
  Timer? _announceDebounce;
  Set<ScrollPosition> _scrollPositions = const {};
  ScrollController? _definitionScroll;
  DashronymTooltipController? _tooltipController;
  late final DashronymTooltipInteraction _interaction;
  AnimationController? _fadeController;
  late CurvedAnimation _opacity;
  late CurvedAnimation _scaleCurve;
  late Animation<double> _scale;
  late final Map<Type, Action<Intent>> _activateActions = {
    ActivateIntent: _TriggerActivateAction<ActivateIntent>(this),
    // The web maps Enter to ButtonActivateIntent rather than ActivateIntent,
    // so handle both, as Flutter's own buttons do.
    ButtonActivateIntent: _TriggerActivateAction<ButtonActivateIntent>(this),
  };
  late final OnKeyEventCallback _earlyEscapeHandler = _handleEarlyEscape;
  late final KeyEventCallback _unfocusedEscapeHandler = _handleUnfocusedEscape;
  bool _listening = false;
  bool _isDisposing = false;
  int _visibilityGeneration = 0;
  Orientation? _lastOrientation;
  _ViewMetrics? _viewMetrics;
  bool _triggerHasPrimaryFocus = false;
  bool _deferWebFocus = false;
  late final FocusTraversalPolicy _traversalPolicy = OrderedTraversalPolicy(
    requestFocusCallback: _requestFocus,
  );

  @override
  void initState() {
    super.initState();
    _interaction = DashronymTooltipInteraction(
      showTooltip: _show,
      hideTooltip: _hide,
      isAlive: () => mounted && !_isDisposing,
      hoverShowDelay: widget.theme.hoverShowDelay,
      hoverHideDelay:
          widget.theme.hoverHideDelay ?? widget.theme.hoverShowDelay,
    );
    _interaction.triggerFocusNode
      ..onKeyEvent = _handleDefinitionScroll
      ..addListener(_handleTriggerFocusNodeChange);
  }

  @override
  void dispose() {
    _isDisposing = true;
    if (widget.onHighlight case final highlight? when _showFocusHighlight) {
      // The paragraph cannot rebuild while it removes this control.
      WidgetsBinding.instance.addPostFrameCallback((_) => highlight(false));
    }
    _visibilityGeneration++;
    _announceDebounce?.cancel();
    _hide(immediate: true, announce: false);
    _tooltipController?.release(this);
    _tooltipController = null;
    _interaction.triggerFocusNode.removeListener(
      _handleTriggerFocusNodeChange,
    );
    _interaction.dispose();
    _definitionScroll?.dispose();
    if (_fadeController case final controller?) {
      _disposeAnimations();
      controller.dispose();
    }
    super.dispose();
  }

  @visibleForTesting
  void debugRemoveEntry() {
    _visibilityGeneration++;
    _stopListening();
    _portalController.hide();
    _tooltipVisible = false;
    _tooltipController?.release(this);
  }

  @override
  void didUpdateWidget(covariant DashronymInline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.theme.enableHover && !widget.theme.enableHover) {
      _interaction.disableHover();
    }
    _interaction.updateHoverDelays(
      showDelay: widget.theme.hoverShowDelay,
      hideDelay: widget.theme.hoverHideDelay ?? widget.theme.hoverShowDelay,
    );
    final controller = _fadeController;
    if (controller == null) return;
    if (oldWidget.theme.tooltipFadeDuration !=
        widget.theme.tooltipFadeDuration) {
      controller.duration = widget.theme.tooltipFadeDuration;
    }
    if (_animationSettingsChanged(oldWidget.theme, widget.theme)) {
      _disposeAnimations();
      _configureAnimations(controller, widget.theme);
    }
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    // A resize or a new safe area can move the trigger away from its card.
    // Every view notifies every observer, so compare only this trigger's view.
    final metrics = _currentViewMetrics();
    final previous = _viewMetrics;
    if (metrics == null ||
        previous == null ||
        metrics.size != previous.size ||
        metrics.ratio != previous.ratio ||
        metrics.viewPadding != previous.viewPadding ||
        !listEquals(metrics.features, previous.features)) {
      _hide(immediate: true);
      return;
    }
    // Refresh the portal's root overlay insets even when a scaffold removes
    // the keyboard inset from the trigger's own MediaQuery.
    if (metrics.viewInsets != previous.viewInsets ||
        metrics.padding != previous.padding) {
      setState(() => _viewMetrics = metrics);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextTooltipController = DashronymTooltipScope.maybeControllerOf(
      context,
    );
    if (!identical(_tooltipController, nextTooltipController)) {
      if (_tooltipVisible || _portalController.isShowing) {
        _hide(immediate: true, announce: false);
      }
      _tooltipController?.release(this);
      _tooltipController = nextTooltipController;
    }
    // A muted tab cannot finish a fade. Remove its portal after the build,
    // even if the reader had already started closing it.
    if (_portalController.isShowing && !TickerMode.valuesOf(context).enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _portalController.isShowing &&
            !TickerMode.valuesOf(context).enabled) {
          _hide(immediate: true, announce: false);
        }
      });
      return;
    }
    if (!_tooltipVisible) return;
    if (_lastOrientation != MediaQuery.maybeOrientationOf(context)) {
      _hide(immediate: true);
      return;
    }
    _attachScrollListeners();
  }

  _ViewMetrics? _currentViewMetrics() {
    final view = View.maybeOf(context);
    if (view == null) return null;
    final ratio = view.devicePixelRatio;
    return (
      size: view.physicalSize,
      ratio: ratio,
      viewPadding: EdgeInsets.fromViewPadding(view.viewPadding, ratio),
      viewInsets: EdgeInsets.fromViewPadding(view.viewInsets, ratio),
      padding: EdgeInsets.fromViewPadding(view.padding, ratio),
      features: view.displayFeatures,
    );
  }

  void _attachScrollListeners() {
    if (_isDisposing) return;
    // An outer page can move a term even when its own horizontal scroller
    // stays still. Walk up from the trigger to exclude the card's scroll view.
    final positions = <ScrollPosition>{};
    var scrollable = Scrollable.maybeOf(context);
    while (scrollable != null) {
      positions.add(scrollable.position);
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
    for (final old in _scrollPositions.difference(positions)) {
      old.removeListener(_handleScrollDismiss);
    }
    for (final added in positions.difference(_scrollPositions)) {
      added.addListener(_handleScrollDismiss);
    }
    _scrollPositions = positions;
  }

  void _handleScrollDismiss() {
    if (!_tooltipVisible || _isDisposing) return;
    final generation = _visibilityGeneration;
    final focusMoves = _focusMoves;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isDisposing || generation != _visibilityGeneration) {
        return;
      }
      // Any traversal policy scrolls the page to reveal the control it
      // focuses, even one in the card above the page. Only a page that moves
      // on its own takes the card away from its term.
      if (focusMoves != _focusMoves && _focusOnTermOrCard) return;
      _hide();
    });
  }

  // Focus changes while the card is open, applied after any scrolling that
  // revealed the newly focused control.
  int _focusMoves = 0;

  void _handleFocusMove() => _focusMoves++;

  bool get _focusOnTermOrCard {
    final focus = FocusManager.instance.primaryFocus;
    final card = _interaction.tooltipFocusScope;
    return focus != null &&
        (focus == _interaction.triggerFocusNode ||
            focus == card ||
            focus.ancestors.contains(card));
  }

  // Most terms in a long article are never opened. Give a term its ticker
  // and curves on first use, then reuse them across opens and reversals.
  AnimationController _createAnimations() {
    final controller = AnimationController(
      vsync: this,
      duration: widget.theme.tooltipFadeDuration,
      value: 0,
      debugLabel: 'DashronymTooltip',
    );
    _configureAnimations(controller, widget.theme);
    return controller;
  }

  void _configureAnimations(
    AnimationController controller,
    DashronymTheme theme,
  ) {
    _opacity = CurvedAnimation(
      parent: controller,
      curve: theme.tooltipFadeInCurve,
      reverseCurve: theme.tooltipFadeOutCurve,
    );
    _scaleCurve = CurvedAnimation(
      parent: controller,
      curve: theme.tooltipScaleInCurve,
      reverseCurve: theme.tooltipScaleOutCurve,
    );
    _scale = Tween<double>(
      begin: theme.tooltipScaleBegin,
      end: theme.tooltipScaleEnd,
    ).animate(_scaleCurve);
  }

  void _disposeAnimations() {
    _opacity.dispose();
    _scaleCurve.dispose();
  }

  bool _animationSettingsChanged(
    DashronymTheme previous,
    DashronymTheme next,
  ) {
    return previous.tooltipFadeInCurve != next.tooltipFadeInCurve ||
        previous.tooltipFadeOutCurve != next.tooltipFadeOutCurve ||
        previous.tooltipScaleInCurve != next.tooltipScaleInCurve ||
        previous.tooltipScaleOutCurve != next.tooltipScaleOutCurve ||
        previous.tooltipScaleBegin != next.tooltipScaleBegin ||
        previous.tooltipScaleEnd != next.tooltipScaleEnd;
  }

  // The stock close button is a sibling of the scroll view. Its keys bubble
  // through the same focus tree as the trigger, even in a root overlay.
  KeyEventResult _handleDefinitionScroll(FocusNode node, KeyEvent event) {
    final controller = _definitionScroll;
    if (!_tooltipVisible ||
        widget.tooltipBuilder != null ||
        controller == null ||
        !controller.hasClients ||
        event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final position = controller.position;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed ||
        keyboard.isShiftPressed ||
        !position.hasContentDimensions) {
      return KeyEventResult.ignored;
    }
    // Let Shortcuts resolve a new arrow press at the edge. A held key
    // should stop scrolling there without moving focus out of the card.
    final verticalArrow =
        !kIsWeb &&
        (event.logicalKey == LogicalKeyboardKey.arrowDown ||
            event.logicalKey == LogicalKeyboardKey.arrowUp);
    if (position.maxScrollExtent <= position.minScrollExtent) {
      return verticalArrow && event is KeyRepeatEvent
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    // Match Flutter's default line and page increments. Keep most keys even
    // at an edge so they cannot scroll the article and dismiss the card.
    final offset = position.pixels;
    final page = position.viewportDimension * 0.8;
    final target = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => offset + 50,
      LogicalKeyboardKey.arrowUp => offset - 50,
      LogicalKeyboardKey.pageDown => offset + page,
      LogicalKeyboardKey.pageUp => offset - page,
      LogicalKeyboardKey.end => position.maxScrollExtent,
      LogicalKeyboardKey.home => position.minScrollExtent,
      _ => null,
    };
    if (target == null) return KeyEventResult.ignored;
    final next = target.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (next != offset) {
      position.jumpTo(next);
    } else if (verticalArrow && event is KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // Flutter scrolls every view around a control to reveal it. The card floats
  // above the page, so stop at its own scroll views. Moving the page would
  // dismiss the card.
  void _requestFocus(
    FocusNode node, {
    ScrollPositionAlignmentPolicy? alignmentPolicy,
    double? alignment,
    Duration? duration,
    Curve? curve,
  }) {
    if (!node.ancestors.contains(_interaction.tooltipFocusScope)) {
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
        node,
        alignmentPolicy: alignmentPolicy,
        alignment: alignment,
        duration: duration,
        curve: curve,
      );
      return;
    }
    node.requestFocus();
    var context = node.context!;
    final target = context.findRenderObject();
    var scrollable = Scrollable.maybeOf(context);
    while (scrollable != null &&
        !_scrollPositions.contains(scrollable.position)) {
      scrollable.position.ensureVisible(
        context.findRenderObject()!,
        targetRenderObject: target,
        alignment: alignment ?? 1,
        alignmentPolicy:
            alignmentPolicy ?? ScrollPositionAlignmentPolicy.explicit,
        duration: duration ?? Duration.zero,
        curve: curve ?? Curves.ease,
      );
      context = scrollable.context;
      scrollable = Scrollable.maybeOf(context);
    }
  }

  bool _dismissesOnEscape(KeyEvent event) {
    return (event is KeyDownEvent || event is KeyRepeatEvent) &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _tooltipVisible &&
        mounted &&
        // Leave Escape to a newer route, such as a dialog or menu, that now
        // covers the trigger while its tooltip is still on its way out.
        (ModalRoute.isCurrentOf(context) ?? true);
  }

  /// Dismisses a visible tooltip before the focus tree sees Escape.
  ///
  /// Early handlers run ahead of [Shortcuts], so handling the key here keeps
  /// the same press from also dismissing an enclosing dialog or route.
  KeyEventResult _handleEarlyEscape(KeyEvent event) {
    if (!_dismissesOnEscape(event)) return KeyEventResult.ignored;
    // Close the topmost layer first: a tooltip shown for a control inside the
    // card, such as the close button's label, goes before the card itself.
    if (RawTooltip.dismissAllToolTips()) return KeyEventResult.handled;
    _hide(restoreFocus: _interaction.tooltipFocusScope.hasFocus);
    return KeyEventResult.handled;
  }

  /// Dismisses a visible tooltip when nothing has keyboard focus.
  ///
  /// The focus manager ignores key events without a primary focus, so its
  /// early handlers never run in that state.
  bool _handleUnfocusedEscape(KeyEvent event) {
    if (FocusManager.instance.primaryFocus != null ||
        !_dismissesOnEscape(event)) {
      return false;
    }
    _hide();
    return true;
  }

  void _startListening() {
    if (_listening) return;
    _viewMetrics = _currentViewMetrics();
    _lastOrientation = MediaQuery.maybeOrientationOf(context);
    WidgetsBinding.instance.addObserver(this);
    _attachScrollListeners();
    FocusManager.instance
      ..addEarlyKeyEventHandler(_earlyEscapeHandler)
      ..addListener(_handleFocusMove);
    HardwareKeyboard.instance.addHandler(_unfocusedEscapeHandler);
    _listening = true;
  }

  void _stopListening() {
    if (!_listening) return;
    WidgetsBinding.instance.removeObserver(this);
    for (final position in _scrollPositions) {
      position.removeListener(_handleScrollDismiss);
    }
    _scrollPositions = const {};
    _viewMetrics = null;
    FocusManager.instance
      ..removeEarlyKeyEventHandler(_earlyEscapeHandler)
      ..removeListener(_handleFocusMove);
    HardwareKeyboard.instance.removeHandler(_unfocusedEscapeHandler);
    _listening = false;
  }

  // Resolve strings and the current definition at delivery. Both may change
  // while the announcement is waiting for rapid navigation to settle.
  void _announce(String Function(DashronymLocalizations) message) {
    if (_isDisposing || !MediaQuery.supportsAnnounceOf(context)) return;
    _announceDebounce?.cancel();
    _announceDebounce = Timer(const Duration(milliseconds: 200), () {
      if (!mounted || _isDisposing || !MediaQuery.supportsAnnounceOf(context)) {
        return;
      }
      final view = View.of(context);
      unawaited(
        SemanticsService.sendAnnouncement(
          view,
          message(DashronymLocalizations.of(context)),
          Directionality.of(context),
        ).catchError((Object error, StackTrace stackTrace) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stackTrace,
              library: 'dashronym',
              context: ErrorDescription(
                'while announcing an acronym tooltip',
              ),
            ),
          );
        }),
      );
    });
  }

  // The trigger's semantics node reports focus itself (see build), so track
  // primary focus the way Focus does.
  void _handleTriggerFocusNodeChange() {
    final hasPrimaryFocus = _interaction.triggerFocusNode.hasPrimaryFocus;
    if (hasPrimaryFocus == _triggerHasPrimaryFocus) return;
    setState(() {
      _triggerHasPrimaryFocus = hasPrimaryFocus;
    });
  }

  // A dialog on the root navigator can take focus from a nested page even
  // while that page remains the current route on its own navigator.
  bool _routeLostFocus() {
    final page = ModalRoute.of(context)?.subtreeContext;
    return page != null &&
        !FocusScope.of(page, createDependency: false).hasFocus;
  }

  void _toggle() {
    if (_tooltipVisible) {
      _hide();
    } else {
      _show();
    }
  }

  void _show() {
    if (_tooltipVisible ||
        _isDisposing ||
        !TickerMode.valuesOf(context).enabled) {
      return;
    }
    _interaction.cancelPending();

    _tooltipController?.activate(
      this,
      () => _hide(immediate: true, announce: false),
    );
    _visibilityGeneration++;
    setState(() {
      _tooltipVisible = true;
    });
    _startListening();
    _portalController.show();
    (_fadeController ??= _createAnimations()).forward();

    _announce(
      (strings) => strings.announceTooltipContent(
        widget.acronym,
        widget.description,
      ),
    );
  }

  void _hide({
    bool immediate = false,
    bool announce = true,
    bool restoreFocus = false,
  }) {
    // Losing focus while the overlay fades must not restart dismissal or
    // claim focus back from a user who has already moved on.
    if (!_tooltipVisible && !immediate) return;
    _interaction.cancelPending();
    _announceDebounce?.cancel();
    _stopListening();
    if (!_tooltipVisible && !_portalController.isShowing) {
      return;
    }

    final generation = ++_visibilityGeneration;
    final wasVisible = _tooltipVisible;

    void completeRemoval() {
      if (generation != _visibilityGeneration || _tooltipVisible) {
        return;
      }
      if (_portalController.isShowing) {
        _portalController.hide();
      }
      _interaction.handleTooltipRemoved();
      _tooltipController?.release(this);
      if (!mounted || _isDisposing) {
        return;
      }
      // Remove the web traversal anchor after the card finishes fading.
      if (kIsWeb) setState(() {});
      if (announce && wasVisible) {
        _announce((strings) => strings.announceTooltipHidden(widget.acronym));
      }
    }

    if (mounted && !_isDisposing && wasVisible) {
      setState(() {
        _tooltipVisible = false;
        _deferWebFocus =
            kIsWeb &&
            restoreFocus &&
            SemanticsBinding.instance.semanticsEnabled;
      });
      // A browser can focus and activate Close between semantics frames.
      // Publish the focus loss once so the web engine sees the return to
      // the trigger. Report live focus next frame in case the user moved on.
      if (_deferWebFocus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_isDisposing) setState(() => _deferWebFocus = false);
        });
      }
      if (restoreFocus) _interaction.restoreTriggerFocus();
    } else {
      _tooltipVisible = false;
    }
    if (immediate) {
      _fadeController!.value = 0;
      // A new scope or local orientation can dismiss a card during build.
      // Stop painting now, but only detach the portal outside that frame.
      // completeRemoval checks that this is still the same dismissal.
      final binding = WidgetsBinding.instance;
      if (!_isDisposing &&
          binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        binding.addPostFrameCallback((_) => completeRemoval());
      } else {
        completeRemoval();
      }
      return;
    }

    _fadeController!.reverse().whenComplete(completeRemoval);
  }

  // Flutter 3.50 on macOS updates the focus flag on Tab without posting
  // a native focus-change notification. Share the existing announcement
  // timer so rapid traversal never queues two competing messages.
  void _handleMacCloseFocusChange(bool focused) {
    if (!_tooltipVisible || _isDisposing) return;
    if (!focused) {
      _announceDebounce?.cancel();
    } else if (SemanticsBinding.instance.semanticsEnabled) {
      _announce(
        (strings) => strings.closeButtonLabel(widget.acronym),
      );
    }
  }

  Widget _buildTooltip(BuildContext context) {
    final tooltipDetails = DashronymTooltipDetails(
      acronym: widget.acronym,
      description: widget.description,
      theme: widget.theme,
      hideTooltip: () => _hide(restoreFocus: true),
    );
    return widget.tooltipBuilder?.call(context, tooltipDetails) ??
        DashronymTooltipCard(
          acronym: widget.acronym,
          description: widget.description,
          theme: widget.theme,
          onClose: () => _hide(restoreFocus: true),
          definitionScrollController: _definitionScroll ??= ScrollController(
            keepScrollOffset: false,
          ),
          onMacCloseFocusChange: _handleMacCloseFocusChange,
          textColorHint: widget.textStyle?.color,
        );
  }

  Widget _buildTrigger(BuildContext context) {
    // The parent paragraph shows the letters and their highlight.
    if (widget._rangeStart != null) return const SizedBox.expand();
    var style = widget.triggerStyle(DefaultTextStyle.of(context).style);
    final highlight = _showFocusHighlight
        ? DashronymCardPalette.focusHighlight(
            context,
            widget.theme,
            style.color,
          )
        : null;
    if (highlight != null) style = style.copyWith(backgroundColor: highlight);
    return Text(
      widget.acronym,
      style: style,
      locale: widget.locale,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textWidget = _buildTrigger(context);

    // The Semantics below speaks for the whole trigger: it carries the label
    // and the tap action, so the text and the gesture detector stay silent.
    // Otherwise the duplicate tap action splits the trigger into two nodes and
    // screen readers stop on the acronym twice.
    Widget result = GestureDetector(
      onTap: () => _interaction.handleTriggerTap(wasVisible: _tooltipVisible),
      behavior: .opaque,
      excludeFromSemantics: true,
      child: MouseRegion(
        onEnter: widget.theme.enableHover
            ? (_) => _interaction.handleTriggerEnter()
            : null,
        onExit: widget.theme.enableHover
            ? (_) => _interaction.handleTriggerExit()
            : null,
        cursor: SystemMouseCursors.click,
        child: ExcludeSemantics(child: textWidget),
      ),
    );

    Widget portal(Widget child) => DashronymTooltipOverlay(
      controller: _portalController,
      interactive: _tooltipVisible,
      theme: widget.theme,
      opacity: _fadeController == null ? kAlwaysDismissedAnimation : _opacity,
      scale: _fadeController == null ? kAlwaysDismissedAnimation : _scale,
      tooltipFocusScope: _interaction.tooltipFocusScope,
      tooltipBuilder: _buildTooltip,
      makeScrollable: widget.tooltipBuilder != null,
      onDismiss: () => _hide(restoreFocus: true),
      onOutsideDismiss: () {
        _hide();
        _interaction.triggerFocusNode.unfocus();
      },
      onTooltipEnter: _interaction.handleTooltipEnter,
      onTooltipExit: _interaction.handleTooltipExit,
      onTooltipFocusChange: _interaction.handleTooltipFocusChange,
      child: child,
    );

    if (kIsWeb) {
      // Flutter uses aria-owns for an OverlayPortal. A temporary sibling
      // keeps the card out of the button's name and drops the ownership
      // reference on dismissal without replacing the focused button.
      result = Stack(
        fit: StackFit.passthrough,
        children: [
          _buttonSemantics(context, result, const OrdinalSortKey(0)),
          if (_portalController.isShowing)
            Positioned.fill(
              child: Semantics(
                container: true,
                sortKey: const OrdinalSortKey(1),
                child: portal(
                  // It must not cover the button for touch exploration.
                  Semantics(
                    hitTestBehavior: .transparent,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
        ],
      );
    } else {
      result = portal(result);
    }

    result = FocusableActionDetector(
      focusNode: _interaction.triggerFocusNode,
      includeFocusSemantics: false,
      onFocusChange: (focused) => _interaction.handleTriggerFocusChange(
        focused,
        closedWhenCovered: !focused && !_tooltipVisible && _routeLostFocus(),
      ),
      onShowFocusHighlight: (show) {
        if (show == _showFocusHighlight || !mounted) return;
        setState(() {
          _showFocusHighlight = show;
        });
        widget.onHighlight?.call(show);
      },
      actions: <Type, Action<Intent>>{
        ..._activateActions,
        // This action covers both the trigger and its overlay. Only the
        // default traversal intent should move focus past the stock card.
        if (!kIsWeb && _tooltipVisible && widget.tooltipBuilder == null)
          DirectionalFocusIntent: _CardTraversalAction(context, _interaction),
        // Escape itself is handled by the early key handler while a tooltip
        // is visible; this action serves DismissIntent from other shortcuts.
        // Claim it only while there is a tooltip to dismiss, so the intent
        // otherwise reaches enclosing routes, such as a dialog.
        if (_tooltipVisible)
          DismissIntent: CallbackAction<Intent>(
            onInvoke: (_) {
              _hide(restoreFocus: true);
              return null;
            },
          ),
      },
      child: result,
    );

    // Tab moves from the trigger into its open card, wherever the card sits,
    // then on to whatever follows the trigger.
    result = FocusTraversalGroup(
      policy: _traversalPolicy,
      child: FocusTraversalOrder(
        order: const NumericFocusOrder(0),
        child: result,
      ),
    );

    final sortKey = widget._rangeStart == null
        ? null
        : OrdinalSortKey(widget._rangeStart!.toDouble());
    return kIsWeb
        ? Semantics(container: true, sortKey: sortKey, child: result)
        : _buttonSemantics(context, result, sortKey);
  }

  Widget _buttonSemantics(
    BuildContext context,
    Widget child,
    OrdinalSortKey? sortKey,
  ) {
    final strings = DashronymLocalizations.of(context);
    final attributeRange = TextRange(
      start: 0,
      end: widget.acronym.length,
    );
    final labelAttributes = <StringAttribute>[
      if (widget.spellOut ?? false)
        SpellOutStringAttribute(range: attributeRange),
      if (widget.locale case final locale?)
        LocaleStringAttribute(locale: locale, range: attributeRange),
    ];
    final attributedLabel = labelAttributes.isEmpty
        ? null
        : AttributedString(widget.acronym, attributes: labelAttributes);

    // Since Flutter 3.41, a node that sets its own locale no longer absorbs
    // children without that locale. Set it only when it differs from the
    // ambient one, so the overlay's traversal anchor merges into this node and
    // screen readers read the card right after the acronym.
    final subtreeLocale = widget.locale == Localizations.maybeLocaleOf(context)
        ? null
        : widget.locale;

    return Semantics(
      // Like a button, the trigger is always its own node, so it never merges
      // with neighboring text.
      container: true,
      sortKey: sortKey,
      button: true,
      expanded: _tooltipVisible,
      // FocusableActionDetector leaves focus out of the tree; this node
      // reports it instead, as Focus would, so a trigger with its own locale
      // still exposes one focusable node.
      focusable: true,
      focused: _triggerHasPrimaryFocus && !_deferWebFocus,
      // Focus leaves this off on iOS (flutter/flutter#150030). A browser
      // focuses the button as a press begins, and the tap then toggles the
      // card. Opening it here would make the first press close it again.
      onFocus: defaultTargetPlatform == TargetPlatform.iOS
          ? null
          : kIsWeb
          ? _interaction.restoreTriggerFocus
          : _interaction.triggerFocusNode.requestFocus,
      label: attributedLabel == null ? widget.acronym : null,
      attributedLabel: attributedLabel,
      identifier: widget.semanticsIdentifier,
      localeForSubtree: subtreeLocale,
      // Keep the browser's accessible description stable so virtual cursors
      // can find this same button after activation. Expanded conveys state.
      hint: kIsWeb
          ? strings.tooltipLabel(widget.acronym)
          : _tooltipVisible
          ? strings.semanticsHintHide(widget.acronym)
          : strings.semanticsHintShow(widget.acronym),
      onTap: _toggle,
      onExpand: _tooltipVisible ? null : _show,
      onCollapse: _tooltipVisible ? _hide : null,
      child: child,
    );
  }
}

/// Search from the term for vertical traversal. For horizontal movement,
/// preserve the action above the trigger, including its key handling policy.
class _CardTraversalAction extends Action<DirectionalFocusIntent> {
  _CardTraversalAction(this._context, this._interaction);

  final BuildContext _context;
  final DashronymTooltipInteraction _interaction;

  static bool _vertical(DirectionalFocusIntent intent) =>
      intent.direction == TraversalDirection.up ||
      intent.direction == TraversalDirection.down;

  Action<DirectionalFocusIntent>? get _parent =>
      Actions.maybeFind<DirectionalFocusIntent>(_context);

  @override
  bool isEnabled(DirectionalFocusIntent intent) =>
      _vertical(intent) || (_parent?.isEnabled(intent) ?? false);

  @override
  bool consumesKey(DirectionalFocusIntent intent) =>
      _vertical(intent) || (_parent?.consumesKey(intent) ?? false);

  @override
  Object? invoke(DirectionalFocusIntent intent) {
    if (!_vertical(intent)) return Actions.maybeInvoke(_context, intent);
    _interaction.moveOnFromTrigger(intent.direction);
    return null;
  }
}

/// Toggles a trigger's tooltip from an activation intent, but only while the
/// trigger itself has primary focus.
///
/// Tooltip content is built in the trigger's context and inherits its actions.
/// Without this guard, an activation intent from a focusable inside a custom
/// tooltip would bubble up and close the tooltip under the user's focus.
class _TriggerActivateAction<T extends Intent> extends Action<T> {
  _TriggerActivateAction(this._state);

  final _DashronymInlineState _state;

  @override
  bool isEnabled(T intent) =>
      _state._interaction.triggerFocusNode.hasPrimaryFocus;

  @override
  Object? invoke(T intent) {
    _state._toggle();
    return null;
  }
}
