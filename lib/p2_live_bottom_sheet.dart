import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'p2_effects.dart';

Future<T?> showP2LiveBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool? showDragHandle,
  bool useSafeArea = false,
}) {
  final navigator = Navigator.of(context);
  return navigator.push(
    _LiveBottomSheetRoute<T>(
      builder: builder,
      isScrollControlled: isScrollControlled,
      showDragHandle: showDragHandle,
      useSafeArea: useSafeArea,
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      blur: P2EffectsScope.enabledOf(context),
    ),
  );
}

class _LiveBottomSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _LiveBottomSheetRoute({
    required super.builder,
    required super.isScrollControlled,
    super.showDragHandle,
    super.useSafeArea,
    super.capturedThemes,
    super.barrierLabel,
    required this.blur,
  });
  final bool blur;
  @override
  Widget buildModalBarrier() {
    final barrier = super.buildModalBarrier();
    if (!blur) return barrier;
    return AnimatedBuilder(
      animation: animation!,
      child: barrier,
      builder: (context, child) => ClipRect(
        child: BackdropFilter(
          enabled: animation!.value > .001,
          filter: ui.ImageFilter.blur(
            sigmaX: 10 * animation!.value.clamp(0.0, 1.0),
            sigmaY: 10 * animation!.value.clamp(0.0, 1.0),
          ),
          child: child,
        ),
      ),
    );
  }
}
