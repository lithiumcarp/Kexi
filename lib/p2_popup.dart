import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'p2_liquid_glass.dart';
import 'p2_motion.dart';
import 'p2_palette.dart';
import 'p2_popup_scrim.dart';
import 'p2_popup_motion.dart';
import 'p2_scroll.dart';

/// A shared, viewport-bounded popup with an anchor-relative material arrival.
Future<T?> showP2AnchoredPopup<T>({
  required BuildContext context,
  required Rect anchor,
  required String label,
  required WidgetBuilder builder,
  double width = 320,
  double maxHeight = 410,
  bool preferAbove = false,
  bool fillHeight = false,
  Key? surfaceKey,
}) async {
  final reduced = MediaQuery.disableAnimationsOf(context);
  final route = P2PopupRoute<T>(
    reducedMotion: reduced,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionBuilder: (context, animation, secondary, child) => child,
    pageBuilder: (context, animation, _) => LayoutBuilder(
      builder: (context, constraints) {
        final view = MediaQuery.of(context);
        final safeLeft = view.padding.left + 16;
        final safeTop = view.padding.top + 12;
        final safeRight = constraints.maxWidth - view.padding.right - 16;
        final safeBottom = math.max(
          safeTop + 1,
          constraints.maxHeight -
              math.max(view.padding.bottom, view.viewInsets.bottom) -
              12,
        );
        final panelWidth = math.max(1.0, math.min(width, safeRight - safeLeft));
        final left = (anchor.center.dx - panelWidth / 2)
            .clamp(safeLeft, math.max(safeLeft, safeRight - panelWidth))
            .toDouble();
        final aboveEnd = (anchor.top - 8).clamp(safeTop, safeBottom).toDouble();
        final belowStart = (anchor.bottom + 8)
            .clamp(safeTop, safeBottom)
            .toDouble();
        final above = aboveEnd - safeTop;
        final below = safeBottom - belowStart;
        final useAbove = preferAbove
            ? above >= 160
            : above > below && below < math.min(maxHeight, 260);
        final anchored = useAbove || below >= 160;
        final height = math.min(
          maxHeight,
          anchored ? (useAbove ? above : below) : safeBottom - safeTop,
        );
        final top = useAbove ? null : (anchored ? belowStart : safeTop);
        return P2PopupScrim(
          animation: animation,
          color: Colors.black.withValues(
            alpha: Theme.of(context).brightness == Brightness.dark ? .20 : .10,
          ),
          builder: (context, panelKey) => Stack(
            children: [
              Positioned(
                left: left,
                top: top,
                bottom: useAbove ? constraints.maxHeight - aboveEnd : null,
                width: panelWidth,
                height: fillHeight ? height : null,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: math.max(1.0, height)),
                  child: P2PopupMotion(
                    animation: animation,
                    alignment: Alignment(
                      ((anchor.center.dx - left) / panelWidth * 2 - 1).clamp(
                        -1.0,
                        1.0,
                      ),
                      useAbove ? 1 : -1,
                    ),
                    offset: Offset(0, useAbove ? 12 : -12),
                    child: SizedBox(
                      key: panelKey,
                      child: Semantics(
                        explicitChildNodes: true,
                        namesRoute: true,
                        scopesRoute: true,
                        label: label,
                        child: AnimatedBuilder(
                          animation: animation,
                          child: Material(
                            color: P2Palette.of(context).surface.withValues(
                              alpha:
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? .54
                                  : .64,
                            ),
                            child: RepaintBoundary(
                              child: ScrollConfiguration(
                                behavior: const P2ScrollBehavior(),
                                child: builder(context),
                              ),
                            ),
                          ),
                          builder: (context, child) {
                            final progress = reduced
                                ? 1.0
                                : P2Motion.arrival.transform(animation.value);
                            return P2LiquidGlass(
                              key: surfaceKey,
                              radius: 26,
                              sigma: 22,
                              liquidBlurSigma: 18,
                              interactive: false,
                              backdropProgress: progress,
                              constantBlurDuringReveal: true,
                              child: Opacity(opacity: progress, child: child),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
  final result = await Navigator.of(context).push<T>(route);
  await route.completed;
  return result;
}

/// Select fields share the same material, route, close behavior and scroll bounds.
class P2DropdownField<T> extends StatefulWidget {
  const P2DropdownField({
    super.key,
    required this.items,
    required this.onChanged,
    this.initialValue,
    this.decoration = const InputDecoration(),
    this.isExpanded = true,
  });
  final T? initialValue;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final bool isExpanded;
  @override
  State<P2DropdownField<T>> createState() => _P2DropdownFieldState<T>();
}

class _P2DropdownFieldState<T> extends State<P2DropdownField<T>> {
  late T? _value = widget.initialValue;
  bool _open = false;
  @override
  void didUpdateWidget(covariant P2DropdownField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue) {
      _value = widget.initialValue;
    }
  }

  Future<void> _pick() async {
    if (_open || widget.onChanged == null || widget.items.isEmpty) return;
    final box = context.findRenderObject()! as RenderBox;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _open = true);
    try {
      final value = await showP2AnchoredPopup<T>(
        context: context,
        anchor: anchor,
        label: widget.decoration.labelText ?? '选择选项',
        width: math.max(320.0, anchor.width),
        maxHeight: 520,
        builder: (context) => _P2DropdownChoices<T>(
          items: widget.items,
          value: _value,
          label: widget.decoration.labelText ?? '选择选项',
        ),
      );
      if (mounted && value != null) {
        setState(() => _value = value);
        widget.onChanged?.call(value);
      }
    } finally {
      if (mounted) setState(() => _open = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = widget.items.where((item) => item.value == _value);
    return Semantics(
      button: true,
      expanded: _open,
      child: InkWell(
        onTap: widget.onChanged == null ? null : _pick,
        borderRadius: BorderRadius.circular(14),
        child: InputDecorator(
          isEmpty: matches.isEmpty,
          isFocused: _open,
          decoration: widget.decoration.copyWith(
            enabled: widget.onChanged != null,
          ),
          child: Row(
            children: [
              Expanded(
                child: matches.isEmpty
                    ? const SizedBox(height: 24)
                    : matches.first.child,
              ),
              const SizedBox(width: 8),
              const Icon(Icons.unfold_more_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class _P2DropdownChoices<T> extends StatefulWidget {
  const _P2DropdownChoices({
    required this.items,
    required this.value,
    required this.label,
  });
  final List<DropdownMenuItem<T>> items;
  final T? value;
  final String label;
  @override
  State<_P2DropdownChoices<T>> createState() => _P2DropdownChoicesState<T>();
}

class _P2DropdownChoicesState<T> extends State<_P2DropdownChoices<T>> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.items.length > 8) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final selected = _selectedKey.currentContext;
        if (mounted && selected != null) {
          Scrollable.ensureVisible(selected, alignment: 0);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.label,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: '关闭选项',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        for (final item in widget.items)
          Semantics(
            selected: item.value == widget.value,
            child: ListTile(
              key: item.value == widget.value ? _selectedKey : null,
              enabled: item.enabled,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              selected: item.value == widget.value,
              selectedTileColor: Theme.of(context).colorScheme.primary
                  .withValues(alpha: .12),
              title: item.child is Text
                  ? Text(
                      (item.child as Text).data ?? '',
                      style: (item.child as Text).style,
                    )
                  : item.child,
              trailing: item.value == widget.value
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: item.enabled
                  ? () => Navigator.pop(context, item.value)
                  : null,
            ),
          ),
      ],
    ),
  );
}
