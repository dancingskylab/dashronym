import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Signature used by the tooltip interaction coordinator to hide a surface.
@internal
typedef DashronymTooltipHideCallback = void Function({
  bool immediate,
  bool announce,
  bool restoreFocus,
});

/// Owns the focus and hover interaction lifecycle for one inline trigger.
@internal
class DashronymTooltipInteraction {
  /// Creates an interaction coordinator.
  DashronymTooltipInteraction({
    required this._showTooltip,
    required this._hideTooltip,
    required this._isAlive,
    required this._hoverShowDelay,
    required this._hoverHideDelay,
  }) {
    tooltipFocusScope.addListener(_handleCardFocus);
  }

  final VoidCallback _showTooltip;
  final DashronymTooltipHideCallback _hideTooltip;
  final bool Function() _isAlive;

  /// Focus node for the inline acronym trigger.
  final FocusNode triggerFocusNode = FocusNode(
    debugLabel: 'DashronymInline',
  );

  /// Focus scope shared by controls inside the tooltip.
  ///
  /// [TraversalEdgeBehavior.parentScope] lets Tab/Shift+Tab and the arrow
  /// keys escape to the page once traversal runs out of tooltip controls,
  /// instead of looping forever inside a scope that may hold only one
  /// focusable control (the close button). A card without controls is no
  /// stop at all.
  final FocusScopeNode tooltipFocusScope = _CardFocusScope(
    debugLabel: 'DashronymTooltip',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
    directionalTraversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );

  // A control that removes itself leaves focus on the card's own scope,
  // where Tab and Shift+Tab find nothing. Give it back to the term, which
  // keeps the card open and moves on from there.
  void _handleCardFocus() {
    if (tooltipFocusScope.hasPrimaryFocus &&
        tooltipFocusScope.traversalDescendants.isEmpty) {
      restoreTriggerFocus();
    }
  }

  Duration _hoverShowDelay;
  Duration _hoverHideDelay;
  Timer? _hoverShowTimer;
  Timer? _hoverHideTimer;
  bool _hoveringTrigger = false;
  bool _hoveringTooltip = false;
  bool _tooltipHadFocus = false;
  bool _suppressFocusShow = false;
  bool _closedWhenCovered = false;
  bool _disposed = false;

  /// Updates hover timing after a theme change.
  void updateHoverDelays({
    required Duration showDelay,
    required Duration hideDelay,
  }) {
    _hoverShowDelay = showDelay;
    _hoverHideDelay = hideDelay;
  }

  /// Cancels pending hover transitions.
  void cancelPending() {
    _hoverShowTimer?.cancel();
    _hoverHideTimer?.cancel();
  }

  /// Stops waiting for pointer exits when the theme disables hover.
  void disableHover() {
    final dismiss =
        _hoveringTrigger ||
        _hoveringTooltip ||
        (_hoverHideTimer?.isActive ?? false);
    cancelPending();
    _hoveringTrigger = false;
    _hoveringTooltip = false;
    if (dismiss) _handleFocusLoss();
  }

  /// Removed controls may receive neither a pointer exit nor a focus change.
  void handleTooltipRemoved() {
    _hoveringTooltip = false;
    _tooltipHadFocus = false;
  }

  /// Handles a pointer entering the trigger.
  void handleTriggerEnter() {
    if (_disposed) return;
    _hoveringTrigger = true;
    cancelPending();
    _hoverShowTimer = Timer(_hoverShowDelay, () {
      if (_isAlive() && _hoveringTrigger) {
        _showTooltip();
      }
    });
  }

  /// Handles a pointer leaving the trigger.
  void handleTriggerExit() {
    if (_disposed) return;
    _hoveringTrigger = false;
    _hoverShowTimer?.cancel();
    _scheduleHoverHide();
  }

  /// Handles a pointer entering the tooltip surface.
  void handleTooltipEnter() {
    if (_disposed) return;
    _hoveringTooltip = true;
    _hoverHideTimer?.cancel();
  }

  /// Handles a pointer leaving the tooltip surface.
  void handleTooltipExit() {
    if (_disposed) return;
    _hoveringTooltip = false;
    _scheduleHoverHide();
  }

  /// Handles pointer activation on the inline trigger.
  void handleTriggerTap({required bool wasVisible}) {
    if (!triggerFocusNode.hasFocus) {
      triggerFocusNode.requestFocus();
    }
    if (wasVisible) {
      _hideTooltip();
    } else {
      _showTooltip();
    }
  }

  /// Handles focus changes on the inline trigger.
  void handleTriggerFocusChange(
    bool focused, {
    required bool closedWhenCovered,
  }) {
    if (focused) {
      _hoverHideTimer?.cancel();
      final restored = _closedWhenCovered;
      _closedWhenCovered = false;
      if (!_suppressFocusShow && !restored) {
        _showTooltip();
      }
    } else {
      // A route can restore focus to an already dismissed term. A deliberate
      // return from another focus scope on the same page should still open it.
      _closedWhenCovered = closedWhenCovered;
      _handleFocusLoss();
    }
  }

  /// Handles focus changes within the tooltip surface.
  void handleTooltipFocusChange(bool focused) {
    // Re-enabling traversal on a reused scope can report false even though
    // it never took focus. A screen reader can open a card without moving
    // keyboard focus, so dismiss only on an actual focus transition.
    if (_disposed || focused == _tooltipHadFocus) return;
    _tooltipHadFocus = focused;
    if (focused) {
      _hoverHideTimer?.cancel();
    } else {
      _handleFocusLoss();
    }
  }

  /// Moves focus on from the trigger in [direction], past its card.
  ///
  /// The card sits beside its term and covers what comes next. Searching
  /// from the term or the close button would stop at the card. Focus stays
  /// where it was if nothing lies in that direction.
  void moveOnFromTrigger(TraversalDirection direction) {
    final card = tooltipFocusScope as _CardFocusScope;
    final focused = FocusManager.instance.primaryFocus;
    card._passedOver = true;
    try {
      triggerFocusNode.requestFocus();
      if (triggerFocusNode.focusInDirection(direction)) return;
    } finally {
      card._passedOver = false;
    }
    focused?.requestFocus();
  }

  /// Restores focus to the trigger without reopening the tooltip.
  void restoreTriggerFocus() {
    if (!_isAlive() || !triggerFocusNode.canRequestFocus) return;
    _suppressFocusShow = true;
    triggerFocusNode.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) {
        _suppressFocusShow = false;
      }
    });
  }

  void _scheduleHoverHide() {
    _hoverHideTimer?.cancel();
    _hoverHideTimer = Timer(_hoverHideDelay, () {
      if (!_isAlive() ||
          _hoveringTrigger ||
          _hoveringTooltip ||
          triggerFocusNode.hasFocus ||
          tooltipFocusScope.hasFocus) {
        return;
      }
      _hideTooltip();
    });
  }

  void _handleFocusLoss() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isAlive() ||
          triggerFocusNode.hasFocus ||
          tooltipFocusScope.hasFocus ||
          _hoveringTrigger ||
          _hoveringTooltip) {
        return;
      }
      _hideTooltip();
    });
  }

  /// Releases focus nodes and pending timers.
  void dispose() {
    _disposed = true;
    cancelPending();
    _hoveringTrigger = false;
    _hoveringTooltip = false;
    triggerFocusNode.dispose();
    tooltipFocusScope.dispose();
  }
}

/// Flutter would move focus into an empty scope and keep it there, so a
/// card without controls must not be a stop for Tab or Shift+Tab.
class _CardFocusScope extends FocusScopeNode {
  _CardFocusScope({
    super.debugLabel,
    super.traversalEdgeBehavior,
    super.directionalTraversalEdgeBehavior,
  });

  // Set while focus moves on from the term, so the search skips the card.
  bool _passedOver = false;

  @override
  bool get descendantsAreTraversable =>
      !_passedOver && super.descendantsAreTraversable;

  @override
  bool get skipTraversal => super.skipTraversal || traversalDescendants.isEmpty;
}
