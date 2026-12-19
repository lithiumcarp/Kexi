import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../r12/animated_icons.dart';

import '../p2_liquid_glass.dart';
import '../p2_palette.dart';
import 'ai_controller.dart';
import 'ai_orb_layout.dart';
import 'ai_orb_feedback.dart';
import 'ai_ui_selector.dart';
import '../r11/adaptive_dock.dart';
import '../r11/r11_tokens.dart';

class AiOrb extends StatefulWidget {
  const AiOrb({
    super.key,
    required this.ai,
    required this.onOpen,
    this.onDragStart,
    this.onQuickOpen,
    this.onVoiceStart,
    this.onVoiceMove,
    this.onVoiceEnd,
    this.onVoiceCancel,
    this.dock,
  });

  /// When set, the orb is docked to the R10 A/B dock (A 50dp above-right,
  /// B 44dp on the dock's centre line) and long-press dragging is disabled.
  final ValueListenable<double>? dock;
  final AiController ai;
  final VoidCallback onOpen;
  final VoidCallback? onDragStart;
  final VoidCallback? onQuickOpen;
  final VoidCallback? onVoiceStart, onVoiceEnd, onVoiceCancel;
  final ValueChanged<double>? onVoiceMove;
  @override
  State<AiOrb> createState() => _AiOrbState();
}

class _AiOrbState extends State<AiOrb> {
  Offset? _drag;
  Offset? _dragOrigin;
  bool _pressed = false;
  @override
  Widget build(BuildContext context) => AiUiSelector(
    source: widget.ai,
    select: () => (
      widget.ai.ready,
      widget.ai.enabled,
      widget.ai.right,
      widget.ai.orbFraction,
      widget.ai.orbLongPressAction,
    ),
    builder: (context, _) {
      if (!widget.ai.ready ||
          !widget.ai.enabled ||
          MediaQuery.viewInsetsOf(context).bottom > 0) {
        return const SizedBox();
      }
      final dock = widget.dock;
      if (dock != null) return _docked(context, dock);
      return LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth < 56 || c.maxHeight < 56) return const SizedBox();
          final layout = AiOrbLayout(c.biggest, MediaQuery.paddingOf(context));
          final quick =
              widget.ai.orbLongPressAction == AiOrbLongPressAction.quickAsk;
          final position =
              _drag ?? layout.position(widget.ai.right, widget.ai.orbFraction);
          final reduce = MediaQuery.disableAnimationsOf(context);
          return Stack(
            children: [
              AnimatedPositioned(
                duration: _drag != null || reduce
                    ? Duration.zero
                    : const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                left: position.dx,
                top: position.dy,
                width: 56,
                height: 56,
                child: Semantics(
                  button: true,
                  label: '打开课汐助手',
                  child: Tooltip(
                    message: quick ? '课汐助手 · 长按说话，松手发送' : '课汐助手 · 长按拖动',
                    child: Listener(
                      onPointerCancel: (_) {
                        if (quick) widget.onVoiceCancel?.call();
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onOpen,
                        onTapDown: (_) => setState(() => _pressed = true),
                        onTapCancel: () => setState(() => _pressed = false),
                        onTapUp: (_) => setState(() => _pressed = false),
                        onLongPressStart: (_) {
                          if (quick) {
                            setState(() => _pressed = false);
                            if (widget.onVoiceStart == null) {
                              widget.onDragStart?.call();
                            }
                            (widget.onVoiceStart ??
                                widget.onQuickOpen ??
                                widget.onOpen)();
                            return;
                          }
                          widget.onDragStart?.call();
                          if (widget.ai.busy || widget.ai.configuring) return;
                          setState(() {
                            _dragOrigin = position;
                            _drag = position;
                            _pressed = true;
                          });
                        },
                        onLongPressCancel: () {
                          if (quick) widget.onVoiceCancel?.call();
                          setState(() {
                            _drag = _dragOrigin = null;
                            _pressed = false;
                          });
                        },
                        onLongPressMoveUpdate: (d) {
                          if (quick) {
                            widget.onVoiceMove?.call(d.offsetFromOrigin.dy);
                            return;
                          }
                          if (_dragOrigin == null || quick) return;
                          setState(
                            () => _drag = layout.clamp(
                              _dragOrigin! + d.offsetFromOrigin,
                            ),
                          );
                        },
                        onLongPressEnd: (_) {
                          if (quick) {
                            widget.onVoiceEnd?.call();
                            return;
                          }
                          if (quick || _dragOrigin == null) return;
                          final end = _drag ?? position;
                          setState(() {
                            _pressed = false;
                            _dragOrigin = null;
                          });
                          unawaited(
                            Future<void>(() async {
                              try {
                                await widget.ai.configure(
                                  right: layout.rightOf(end),
                                  orbFraction: layout.fractionOf(end),
                                );
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.maybeOf(context)
                                      ?.showSnackBar(
                                        const SnackBar(
                                          content: Text('位置未保存，请稍后重试。'),
                                        ),
                                      );
                                }
                              } finally {
                                if (mounted) setState(() => _drag = null);
                              }
                            }),
                          );
                        },
                        child: TweenAnimationBuilder<Offset>(
                          tween: Tween(
                            end: _pressed && _drag != null
                                ? Offset(
                                    position.dx + 28 > c.maxWidth / 2
                                        ? -14
                                        : 14,
                                    -28,
                                  )
                                : Offset.zero,
                          ),
                          duration: reduce
                              ? Duration.zero
                              : const Duration(milliseconds: 160),
                          curve: Curves.easeOutCubic,
                          builder: (context, lift, child) =>
                              Transform.translate(
                                key: const Key('ai-orb-visual'),
                                offset: lift,
                                child: child,
                              ),
                          child: AnimatedScale(
                            scale: _pressed && !reduce ? .93 : 1,
                            duration: reduce
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            curve: Curves.easeOutBack,
                            child: Center(
                              child: SizedBox(
                                width: 50,
                                height: 50,
                                child: AiOrbFeedback(
                                  ai: widget.ai,
                                  child: P2LiquidGlass(
                                    radius: 25,
                                    child: Center(
                                      child: R12SparkleIcon(
                                        active: widget.ai.busy,
                                        size: 24,
                                        color: P2Palette.of(context).primary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );

  Widget _docked(BuildContext context, ValueListenable<double> dock) {
    final quick = widget.ai.orbLongPressAction == AiOrbLongPressAction.quickAsk;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final palette = P2Palette.of(context);
    return LayoutBuilder(
      builder: (context, c) => AnimatedBuilder(
        animation: dock,
        builder: (context, _) {
          final g = R11DockGeometry.compute(
            c.biggest,
            MediaQuery.paddingOf(context),
            dock.value,
          );
          final target = g.orb.width < R11Tokens.orbTarget
              ? Rect.fromCenter(
                  center: g.orb.center,
                  width: R11Tokens.orbTarget,
                  height: R11Tokens.orbTarget,
                )
              : g.orb;
          return Stack(
            children: [
              Positioned.fromRect(
                rect: target,
                child: Semantics(
                  button: true,
                  label: '打开课汐助手',
                  child: Listener(
                    onPointerCancel: (_) {
                      if (quick) widget.onVoiceCancel?.call();
                    },
                    child: GestureDetector(
                      key: const Key('ai-orb-docked'),
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onOpen,
                      onTapDown: (_) => setState(() => _pressed = true),
                      onTapCancel: () => setState(() => _pressed = false),
                      onTapUp: (_) => setState(() => _pressed = false),
                      onLongPressStart: quick
                          ? (_) {
                              setState(() => _pressed = false);
                              (widget.onVoiceStart ??
                                  widget.onQuickOpen ??
                                  widget.onOpen)();
                            }
                          : null,
                      onLongPressMoveUpdate: quick
                          ? (d) =>
                                widget.onVoiceMove?.call(d.offsetFromOrigin.dy)
                          : null,
                      onLongPressEnd: quick
                          ? (_) => widget.onVoiceEnd?.call()
                          : null,
                      onLongPressCancel: quick ? widget.onVoiceCancel : null,
                      child: Center(
                        child: AnimatedScale(
                          scale: _pressed && !reduce ? .93 : 1,
                          duration: reduce
                              ? Duration.zero
                              : const Duration(milliseconds: R11Tokens.pressMs),
                          child: SizedBox.fromSize(
                            key: const Key('ai-orb-visual'),
                            size: g.orb.size,
                            child: AiOrbFeedback(
                              ai: widget.ai,
                              child: DecoratedBox(
                                // Double light rim, no glow / radial gem highlight.
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: palette.line,
                                    width: 1,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(1.5),
                                  child: P2LiquidGlass(
                                    radius: g.orb.width / 2,
                                    sigma: 14,
                                    opaqueColor: palette.orbSurface,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: palette.dark ? .10 : .75,
                                          ),
                                          width: 1,
                                        ),
                                      ),
                                      child: Center(
                                        child: R12SparkleIcon(
                                          active: widget.ai.busy,
                                          size: g.orb.width * .44,
                                          color: palette.orbInk,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
