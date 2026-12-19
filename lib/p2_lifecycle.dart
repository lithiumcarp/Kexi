import 'package:flutter/widgets.dart';

/// Pause presentation tickers while inactive; system reminders stay independent.
class P2LifecycleGate extends StatefulWidget {
  const P2LifecycleGate({super.key, required this.child});
  final Widget child;
  @override
  State<P2LifecycleGate> createState() => _P2LifecycleGateState();
}

class _P2LifecycleGateState extends State<P2LifecycleGate>
    with WidgetsBindingObserver {
  bool _active =
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (active != _active) setState(() => _active = active);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      TickerMode(enabled: _active, child: widget.child);
}
