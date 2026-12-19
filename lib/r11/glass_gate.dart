import 'package:flutter/material.dart';

import '../local_preferences.dart';
import '../p2_device_visual.dart';
import '../p2_effects.dart';
import '../p2_top_notice.dart';
import 'glass_mode.dart';

/// Feeds the effective glass mode into the existing [P2EffectsScope] so all
/// legacy glass widgets (P2LiquidGlass, nav optics, top blur) obey one gate.
class P2GlassGate extends StatefulWidget {
  const P2GlassGate({
    super.key,
    required this.controller,
    required this.preferences,
    required this.child,
  });
  final P2GlassController controller;
  final LocalPreferences preferences;
  final Widget child;
  @override
  State<P2GlassGate> createState() => _P2GlassGateState();
}

class _P2GlassGateState extends State<P2GlassGate> with WidgetsBindingObserver {
  VisualPreset? _advice;
  bool _adviceLoaded = false;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    final lifecycle = binding.lifecycleState;
    widget.controller.setForeground(
      lifecycle == null || lifecycle == AppLifecycleState.resumed,
    );
    widget.controller.pauseForMotion(const Duration(seconds: 2));
    readDeviceVisualAdvice().then(
      (result) {
        if (!mounted) return;
        setState(() {
          _advice = result.advice?.profile;
          _adviceLoaded = true;
        });
      },
      onError: (Object _) {
        if (mounted) setState(() => _adviceLoaded = true);
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      widget.controller.setForeground(state == AppLifecycleState.resumed);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _configure() {
    final media = MediaQuery.maybeOf(context);
    final views = WidgetsBinding.instance.platformDispatcher.views;
    final rate = views.isEmpty ? 60.0 : views.first.display.refreshRate;
    widget.controller.configure(
      requested: widget.preferences.glassMode,
      quality: widget.preferences.gaussianQuality,
      reduceTransparency: media?.highContrast ?? false,
      advice: _adviceLoaded ? _advice : null,
      adviceReady: _adviceLoaded,
      refreshRate: rate,
    );
  }

  @override
  Widget build(BuildContext context) {
    // configure() only notifies on real changes; safe to call per build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _configure();
    });
    return P2GlassScope(
      controller: widget.controller,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) => P2EffectsScope(
          frostedGlass: widget.controller.frostedEnabled,
          liquidGlass: widget.controller.liquidEnabled,
          liquidLevel: widget.preferences.liquidLevel,
          glassLevel: widget.preferences.glassLevel,
          gaussianQuality: widget.controller.effectiveQuality,
          child: widget.child,
        ),
      ),
    );
  }
}

class P2GlassScope extends InheritedNotifier<P2GlassController> {
  const P2GlassScope({
    super.key,
    required P2GlassController controller,
    required super.child,
  }) : super(notifier: controller);
  static P2GlassController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<P2GlassScope>()?.notifier;
  static P2GlassController? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<P2GlassScope>()?.notifier;
}

class P2GlassNavigatorObserver extends NavigatorObserver {
  P2GlassNavigatorObserver(this.controller);
  final P2GlassController controller;

  @override
  void didChangeTop(
    Route<dynamic> topRoute,
    Route<dynamic>? previousTopRoute,
  ) => controller.pauseForMotion();

  @override
  void didStartUserGesture(
    Route<dynamic> route,
    Route<dynamic>? previousRoute,
  ) => controller.setBackGesture(true);

  @override
  void didStopUserGesture() => controller.setBackGesture(false);
}

P2Notice p2GlassPerformanceNotice(P2GlassController controller) => P2Notice(
  key: const Key('glass-performance-banner'),
  icon: Icons.speed_rounded,
  title: '画面持续卡顿',
  description: '建议切换到标准毛玻璃。',
  onDismiss: () =>
      controller.resolvePerformanceSuggestion(switchToLower: false),
  actions: [
    (
      label: '保持当前',
      run: () => controller.resolvePerformanceSuggestion(switchToLower: false),
      primary: false,
    ),
    (
      label: '切换',
      run: () => controller.resolvePerformanceSuggestion(switchToLower: true),
      primary: true,
    ),
  ],
);
