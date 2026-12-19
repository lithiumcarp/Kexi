import 'package:flutter/widgets.dart';

/// Rebuild a render subtree only when its visual state changes. The source may
/// still update every frame (scroll offsets, drag progress, etc.).
class P2RenderSelector<T> extends StatefulWidget {
  const P2RenderSelector({
    super.key,
    required this.source,
    required this.select,
    required this.builder,
    this.child,
  });
  final Listenable source;
  final T Function() select;
  final Widget Function(BuildContext, T, Widget?) builder;
  final Widget? child;
  @override
  State<P2RenderSelector<T>> createState() => _P2RenderSelectorState<T>();
}

class _P2RenderSelectorState<T> extends State<P2RenderSelector<T>> {
  late T _value;
  @override
  void initState() {
    super.initState();
    _value = widget.select();
    widget.source.addListener(_changed);
  }

  void _changed() {
    final next = widget.select();
    if (next != _value) setState(() => _value = next);
  }

  @override
  void didUpdateWidget(covariant P2RenderSelector<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      oldWidget.source.removeListener(_changed);
      widget.source.addListener(_changed);
    }
    _value = widget.select();
  }

  @override
  void dispose() {
    widget.source.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _value, widget.child);
}
