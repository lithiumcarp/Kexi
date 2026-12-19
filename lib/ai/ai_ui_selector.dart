import 'package:flutter/widgets.dart';

/// Select immutable values/records, never a mutable collection identity.
/// Frequent stream notifications don't rebuild unrelated controls or messages.
class AiUiSelector<T> extends StatefulWidget {
  const AiUiSelector({
    super.key,
    required this.source,
    required this.select,
    required this.builder,
  });
  final Listenable source;
  final T Function() select;
  final Widget Function(BuildContext, T) builder;
  @override
  State<AiUiSelector<T>> createState() => _AiUiSelectorState<T>();
}

class _AiUiSelectorState<T> extends State<AiUiSelector<T>> {
  late T _value = widget.select();
  void _changed() {
    final next = widget.select();
    if (next != _value) setState(() => _value = next);
  }

  @override
  void initState() {
    super.initState();
    widget.source.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant AiUiSelector<T> oldWidget) {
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
  Widget build(BuildContext context) => widget.builder(context, _value);
}
