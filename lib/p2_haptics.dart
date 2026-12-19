import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class P2HapticScope extends InheritedWidget {
  const P2HapticScope({
    super.key,
    required this.enabled,
    required this.feedback,
    required super.child,
  });
  final bool enabled;
  final P2Haptics feedback;
  /// R12c: a firmer tick for completions (a step done, a save landed).
  static void confirmed(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<P2HapticScope>();
    scope?.feedback.confirmed(enabled: scope.enabled);
  }

  static void selection(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<P2HapticScope>();
    scope?.feedback.selection(enabled: scope.enabled);
  }

  @override
  bool updateShouldNotify(P2HapticScope oldWidget) =>
      oldWidget.enabled != enabled || oldWidget.feedback != feedback;
}

/// Small action feedback through Flutter's system-respecting platform API.
/// Selection requests are throttled, never queued across route transitions.
class P2Haptics {
  P2Haptics({Duration Function()? elapsed}) : _elapsedOverride = elapsed;

  final Duration Function()? _elapsedOverride;
  final Stopwatch _clock = Stopwatch()..start();
  Duration? _lastSelection;
  bool _disposed = false;

  bool _allowed(bool enabled) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return enabled &&
        !_disposed &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
  }

  void selection({required bool enabled}) {
    if (!_allowed(enabled)) return;
    final now = _elapsedOverride?.call() ?? _clock.elapsed;
    if (_lastSelection != null &&
        now - _lastSelection! < const Duration(milliseconds: 150)) {
      return;
    }
    _lastSelection = now;
    unawaited(_send(HapticFeedback.selectionClick));
  }

  /// Call only after a successful commit. Light impact also supports API 24–29,
  /// where Flutter's successNotification has no Android implementation.
  void confirmed({required bool enabled}) {
    if (!_allowed(enabled)) return;
    unawaited(_send(HapticFeedback.lightImpact));
  }

  Future<void> _send(Future<void> Function() action) async {
    try {
      await action();
    } on PlatformException {
      // Optional tactile feedback must never turn a successful save into failure.
    } on MissingPluginException {
      // Unsupported platforms can keep the rest of the interaction usable.
    }
  }

  void dispose() {
    _disposed = true;
    _clock.stop();
  }
}
