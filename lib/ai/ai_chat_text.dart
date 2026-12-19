import 'package:flutter/material.dart';

import '../p2_palette.dart';

import 'ai_reply_text.dart';
import 'ai_answer_blocks.dart';
import 'ai_ui_widgets.dart';
import 'ai_ui_protocol.dart';

/// One paragraph, one finite ticker. Each arriving portion keeps its own age.
class AiChatText extends StatefulWidget {
  const AiChatText({
    super.key,
    required this.text,
    required this.style,
    this.user = false,
    this.streaming = false,
    this.animateArrival = false,
    this.onFollowUp,
  });
  final String text;
  final TextStyle style;
  final bool user, streaming;

  /// Opt in for a newly completed reply; leave stored history settled.
  final bool animateArrival;
  final ValueChanged<String>? onFollowUp;

  @override
  State<AiChatText> createState() => _AiChatBodyState();
}

class _AiChatBodyState extends State<AiChatText> {
  final _retainedUi = <int, (String, Widget)>{};
  late List<AiAnswerBlock> _blocks = widget.user
      ? const []
      : aiAnswerBlocks(widget.text, streaming: widget.streaming);
  @override
  void didUpdateWidget(AiChatText old) {
    super.didUpdateWidget(old);
    if (old.onFollowUp != widget.onFollowUp || old.user != widget.user) {
      _retainedUi.clear();
    }
    if (old.text != widget.text ||
        old.user != widget.user ||
        old.streaming != widget.streaming) {
      _blocks = widget.user
          ? const []
          : aiAnswerBlocks(widget.text, streaming: widget.streaming);
    }
  }

  Widget _surface(int index, AiUiNode node) {
    final cached = _retainedUi[index];
    if (cached != null && cached.$1 == node.signature) return cached.$2;
    final surface = AiUiSurface(node: node, onFollowUp: widget.onFollowUp);
    _retainedUi[index] = (node.signature, surface);
    return surface;
  }

  @override
  Widget build(BuildContext context) {
    final AiChatText(:text, :style, :user, :streaming, :animateArrival) =
        widget;
    if (user) return _AiParagraph(text: text, style: style, user: true);
    final blocks = _blocks;
    if (blocks.length == 1 && blocks.first is AiTextBlock) {
      return _AiParagraph(
        text: (blocks.first as AiTextBlock).text,
        style: style,
        streaming: streaming,
        animateArrival: animateArrival,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < blocks.length; i++)
          switch (blocks[i]) {
            AiTextBlock(:final text) => _AiParagraph(
              key: ValueKey('text-$i'),
              text: text,
              style: style,
              streaming: streaming,
              animateArrival: animateArrival,
            ),
            AiTableBlock block => AiAnswerTable(
              key: ValueKey('table-$i'),
              block: block,
              style: style,
            ),
            AiCodeBlock block => AiAnswerCode(
              key: ValueKey('code-$i'),
              block: block,
              style: style,
            ),
            AiUiBlock(:final node) =>
              node == null
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        '正在整理内容…',
                        style: style.copyWith(fontSize: 13),
                      ),
                    )
                  : AiUiArrival(
                      key: ValueKey('ui-$i'),
                      animate: streaming || animateArrival,
                      child: _surface(i, node),
                    ),
          },
      ],
    );
  }
}

class _AiParagraph extends StatefulWidget {
  const _AiParagraph({
    super.key,
    required this.text,
    required this.style,
    this.user = false,
    this.streaming = false,
    this.animateArrival = false,
  });
  final String text;
  final TextStyle style;
  final bool user, streaming, animateArrival;
  @override
  State<_AiParagraph> createState() => _AiChatTextState();
}

class _AiChatTextState extends State<_AiParagraph>
    with SingleTickerProviderStateMixin {
  static const _fadeMs = 240.0;
  late final _clock = AnimationController.unbounded(vsync: this);
  late TextSpan _span = _parse();
  final _arrivals = <_Arrival>[];
  List<_TextPiece> _pieces = const [];
  bool _first = true;
  P2Palette? _palette;

  TextSpan _parse() => widget.user
      ? TextSpan(text: widget.text)
      : aiReplySpan(widget.text, palette: _palette);

  void _settle() {
    _clock.stop();
    _arrivals.clear();
    _pieces = const [];
  }

  void _continueFade() {
    if (_arrivals.isEmpty) return;
    // Extending the finite clock never rewinds older portions.
    _clock.animateTo(
      _clock.value + _fadeMs,
      duration: const Duration(milliseconds: 240),
      curve: Curves.linear,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _palette = P2Palette.of(context);
    _span = _parse();
    if (_arrivals.isNotEmpty) _cachePieces();
    if (MediaQuery.disableAnimationsOf(context) || widget.user) {
      _first = false;
      _settle();
    } else if (_first) {
      _first = false;
      final length = _span.toPlainText().length;
      if (length > 0 && (widget.streaming || widget.animateArrival)) {
        _arrivals.add(_Arrival(0, length, _clock.value));
        _cachePieces();
        _continueFade();
      }
    }
  }

  @override
  void didUpdateWidget(_AiParagraph old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text && old.user == widget.user) return;
    final previous = _span.toPlainText();
    _span = _parse();
    if (widget.user || MediaQuery.disableAnimationsOf(context)) {
      _settle();
      return;
    }
    final next = _span.toPlainText();
    var common = 0;
    while (common < previous.length &&
        common < next.length &&
        previous.codeUnitAt(common) == next.codeUnitAt(common)) {
      common++;
    }
    _arrivals.removeWhere(
      (part) => part.start >= common || _clock.value - part.born >= _fadeMs,
    );
    for (final part in _arrivals) {
      if (part.end > common) part.end = common;
    }
    if (common < next.length && (widget.streaming || widget.animateArrival)) {
      _arrivals.add(_Arrival(common, next.length, _clock.value));
    }
    _cachePieces();
    _continueFade();
  }

  /// Markdown and styled pieces are cached outside animation frames.
  void _cachePieces() {
    final pieces = <_TextPiece>[];
    var offset = 0;
    void visit(TextSpan span, TextStyle inherited) {
      final style = inherited.merge(span.style);
      final text = span.text ?? '';
      var local = 0;
      while (local < text.length) {
        final position = offset + local;
        _Arrival? arrival;
        var end = offset + text.length;
        for (final part in _arrivals) {
          if (position >= part.start && position < part.end) {
            arrival = part;
            end = part.end < end ? part.end : end;
            break;
          }
          if (part.start > position && part.start < end) end = part.start;
        }
        pieces.add(
          _TextPiece(
            TextSpan(text: text.substring(local, end - offset), style: style),
            arrival?.born,
          ),
        );
        local = end - offset;
      }
      offset += text.length;
      for (final child in span.children ?? const <InlineSpan>[]) {
        if (child is TextSpan) visit(child, style);
      }
    }

    visit(_span, const TextStyle());
    _pieces = pieces;
  }

  TextSpan _visible(Color defaultColor) => TextSpan(
    children: [
      for (final piece in _pieces)
        if (piece.born == null || _clock.value - piece.born! >= _fadeMs)
          piece.span
        else
          TextSpan(
            text: piece.span.text,
            style: piece.span.style!.copyWith(
              color: (piece.span.style?.color ?? defaultColor).withValues(
                alpha:
                    (piece.span.style?.color ?? defaultColor).a *
                    (.2 +
                        .8 *
                            Curves.easeOutCubic.transform(
                              ((_clock.value - piece.born!) / _fadeMs).clamp(
                                0.0,
                                1.0,
                              ),
                            )),
              ),
            ),
          ),
    ],
  );

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.style.color ?? Theme.of(context).colorScheme.onSurface;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _clock,
        builder: (_, _) => Text.rich(
          _arrivals.isEmpty || !_clock.isAnimating ? _span : _visible(color),
          style: widget.style,
        ),
      ),
    );
  }
}

class _Arrival {
  _Arrival(this.start, this.end, this.born);
  final int start;
  int end;
  final double born;
}

class _TextPiece {
  const _TextPiece(this.span, this.born);
  final TextSpan span;
  final double? born;
}
