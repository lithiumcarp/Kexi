import 'dart:async';

import 'package:flutter/material.dart';

import '../p2_top_notice.dart';
import '../r11/glass_gate.dart';
import '../r11/glass_mode.dart';
import 'ai_controller.dart';

enum _NoticeKind { tip, glass, ai }

/// Owns the single banner slot above the navigator.
class AiCompletionHost extends StatefulWidget {
  const AiCompletionHost({
    super.key,
    required this.ai,
    required this.onOpen,
    required this.child,
    this.glass,
    this.tips,
  });

  final AiController ai;
  final Future<void> Function(AiCompletion) onOpen;
  final Widget child;
  final P2GlassController? glass;
  final ValueNotifier<P2Notice?>? tips;

  @override
  State<AiCompletionHost> createState() => _AiCompletionHostState();
}

class _AiCompletionHostState extends State<AiCompletionHost>
    with WidgetsBindingObserver {
  int _seen = 0, _generation = 0;
  AiCompletion? _activeReply, _pendingReply;
  P2Notice? _shown;
  _NoticeKind? _kind;
  bool _queued = false, _retiring = false;
  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool get _glassOffer => widget.glass?.suggestStandardFrosted == true;

  @override
  void initState() {
    super.initState();
    _seen = widget.ai.completion?.sequence ?? 0;
    widget.ai.addListener(_onAi);
    widget.glass?.addListener(_schedule);
    widget.tips?.addListener(_schedule);
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  @override
  void didUpdateWidget(AiCompletionHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ai != oldWidget.ai) {
      oldWidget.ai.removeListener(_onAi);
      _seen = widget.ai.completion?.sequence ?? 0;
      _pendingReply = null;
      widget.ai.addListener(_onAi);
    }
    if (widget.glass != oldWidget.glass) {
      oldWidget.glass?.removeListener(_schedule);
      widget.glass?.addListener(_schedule);
    }
    if (widget.tips != oldWidget.tips) {
      oldWidget.tips?.removeListener(_schedule);
      widget.tips?.addListener(_schedule);
    }
    _schedule();
  }

  void _onAi() {
    final event = widget.ai.completion;
    if (widget.ai.viewing && _activeReply != null) _schedule();
    if (event == null || event.sequence == _seen || widget.ai.busy) return;
    _seen = event.sequence;
    if (_foreground && widget.ai.viewing) return;
    _pendingReply = event;
    _schedule();
  }

  void _schedule() {
    if (_queued || !_foreground) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (mounted && _foreground) _drain();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _drain() {
    if (widget.ai.viewing) _pendingReply = null;
    final reply = _pendingReply;
    final tip = widget.tips?.value;
    if (_shown != null) {
      final retire = switch (_kind) {
        _NoticeKind.tip =>
          reply != null || _glassOffer || !identical(_shown, tip),
        _NoticeKind.glass => reply != null || !_glassOffer,
        _NoticeKind.ai => widget.ai.viewing,
        null => false,
      };
      if (retire && !_retiring) setState(() => _retiring = true);
    } else if (reply != null) {
      if (tip != null) widget.tips!.value = null;
      _activeReply = reply;
      _pendingReply = null;
      _show(_NoticeKind.ai, _aiNotice(reply));
    } else if (_glassOffer) {
      if (tip != null) widget.tips!.value = null;
      _show(_NoticeKind.glass, p2GlassPerformanceNotice(widget.glass!));
    } else if (tip != null) {
      _show(_NoticeKind.tip, tip);
    }
  }

  void _show(_NoticeKind kind, P2Notice notice) => setState(() {
    _kind = kind;
    _shown = notice;
    _generation++;
  });

  P2Notice _aiNotice(AiCompletion event) => P2Notice(
    key: const Key('ai-completion-banner'),
    icon: switch (event.kind) {
      AiCompletionKind.operation => Icons.task_alt_rounded,
      AiCompletionKind.approval => Icons.fact_check_rounded,
      AiCompletionKind.failure => Icons.error_outline_rounded,
      AiCompletionKind.answer => Icons.auto_awesome_rounded,
    },
    title: event.title,
    description: event.summary,
    error: event.kind == AiCompletionKind.failure,
    lifetime: const Duration(seconds: 8),
    onOpen: () => unawaited(widget.onOpen(event)),
  );

  void _closed() {
    if (_kind == _NoticeKind.tip && identical(widget.tips?.value, _shown)) {
      widget.tips!.value = null;
    }
    setState(() {
      _shown = null;
      _kind = null;
      _activeReply = null;
      _retiring = false;
    });
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _schedule();
    } else if (_shown != null) {
      _pendingReply ??= _activeReply;
      _closed();
    }
  }

  @override
  void dispose() {
    widget.ai.removeListener(_onAi);
    widget.glass?.removeListener(_schedule);
    widget.tips?.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notice = _shown;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (notice != null)
          P2TopBanner(
            key: ValueKey(_generation),
            notice: notice,
            onClosed: _closed,
            retiring: _retiring,
          ),
      ],
    );
  }
}
