import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../p2_popup.dart';
import '../p2_palette.dart';
import '../p2_slider.dart';
import 'ai_mode_text.dart';
import 'ai_budget.dart';
import 'ai_client.dart';
import 'ai_reasoning_panel.dart';

/// A vector dial: left is quick, right is deep. No idle ticker.
class AiEffortGlyph extends StatelessWidget {
  const AiEffortGlyph({
    super.key,
    required this.effort,
    this.size = 27,
    this.preset,
  });
  final AiEffort effort;
  final AiPreset? preset;
  final double size;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(
      end: preset != null
          ? .18 + .64 * preset!.index / 4
          : switch (effort) {
              AiEffort.low => .18,
              AiEffort.medium => .5,
              AiEffort.high => .82,
            },
    ),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 320),
    curve: Curves.easeOutCubic,
    builder: (context, position, _) => CustomPaint(
      size: Size.square(size),
      painter: _DialPainter(
        position,
        P2Palette.of(context).primary,
        P2Palette.of(context).muted,
        P2Palette.of(context).ink,
      ),
    ),
  );
}

class _DialPainter extends CustomPainter {
  const _DialPainter(this.position, this.active, this.track, this.needle);
  final double position;
  final Color active, track, needle;
  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide * .41;
    final rect = Rect.fromCircle(center: centre, radius: radius);
    const start = math.pi * .75, sweep = math.pi * 1.5;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.shortestSide * .085
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      stroke..color = track.withValues(alpha: .20),
    );
    canvas.drawArc(
      rect,
      start,
      sweep * position,
      false,
      stroke..color = active,
    );
    final angle = start + sweep * position;
    final end =
        centre + Offset(math.cos(angle), math.sin(angle)) * radius * .68;
    canvas.drawLine(
      centre,
      end,
      Paint()
        ..color = needle
        ..strokeWidth = size.shortestSide * .10
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      centre,
      size.shortestSide * .11,
      Paint()
        ..color = needle
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.shortestSide * .07,
    );
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      position != old.position ||
      active != old.active ||
      track != old.track ||
      needle != old.needle;
}

class AiQuotaButton extends StatelessWidget {
  const AiQuotaButton({
    super.key,
    required this.remaining,
    this.personal = false,
    required this.onPressed,
  });
  final int remaining;
  final bool personal;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final fraction = (remaining / aiBudgetNanos).clamp(0.0, 1.0);
    final p = P2Palette.of(context);
    return Tooltip(
      message: personal ? '查看个人 API 用量' : '查看今日额度',
      child: Semantics(
        label: personal ? '个人 API 用量' : '今日剩余额度',
        value: personal ? '不受共享额度限制' : '${(fraction * 100).round()}%',
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            width: 48,
            height: 48,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: personal ? 1.0 : fraction),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => CustomPaint(
                painter: _QuotaPainter(value, p.primary, p.muted),
                child: Center(
                  child: Text(
                    personal ? '∞' : '${(value * 100).round()}',
                    key: const Key('ai-quota-number'),
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuotaPainter extends CustomPainter {
  const _QuotaPainter(this.value, this.active, this.track);
  final double value;
  final Color active, track;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: 16.5,
    );
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.7
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      pen..color = track.withValues(alpha: .18),
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      pen..color = active,
    );
  }

  @override
  bool shouldRepaint(_QuotaPainter old) =>
      value != old.value || active != old.active || track != old.track;
}

Future<T?> showAiControlPanel<T>({
  required BuildContext context,
  required Rect anchor,
  required String title,
  required WidgetBuilder builder,
}) => showP2AnchoredPopup<T>(
  context: context,
  anchor: anchor,
  label: title,
  width: 352,
  maxHeight: 520,
  preferAbove: true,
  builder: (context) => SingleChildScrollView(
    padding: const EdgeInsets.all(12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: '关闭小窗',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded, size: 19),
            ),
          ],
        ),
        builder(context),
      ],
    ),
  ),
);
Future<AiEffort?> showAiEffortPicker({
  required BuildContext context,
  required Rect anchor,
  required AiEffort selected,
  AiConnection connection = const AiConnection.builtIn(),
  Future<void> Function(AiPreset)? onPresetChanged,
  Future<void> Function(AiBuiltInModel)? onModelChanged,
  Future<void> Function(AiEffort)? onEffortChanged,
  Future<void> Function(AiReasoningSetting)? onReasoningChanged,
}) => showAiControlPanel<AiEffort>(
  context: context,
  anchor: anchor,
  title: connection.custom ? '思考深度' : '模型选择器',
  builder: (c) => connection.custom
      ? _AiPersonalDepth(
          connection: connection,
          onReasoningChanged: onReasoningChanged,
        )
      : _AiModelSelector(
          selected: selected,
          connection: connection,
          onPresetChanged: onPresetChanged,
          onModelChanged: onModelChanged,
          onEffortChanged: onEffortChanged,
        ),
);

/// Personal-API depth card: the provider's real control (levels, budget or
/// none) for the active model, under a rolling label of the current choice.
class _AiPersonalDepth extends StatefulWidget {
  const _AiPersonalDepth({required this.connection, this.onReasoningChanged});
  final AiConnection connection;
  final Future<void> Function(AiReasoningSetting)? onReasoningChanged;
  @override
  State<_AiPersonalDepth> createState() => _AiPersonalDepthState();
}

class _AiPersonalDepthState extends State<_AiPersonalDepth> {
  late AiReasoningSetting _setting = widget.connection.reasoningSetting;

  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final c = widget.connection;
    final spec = c.reasoningSpec;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AiModeText(
          spec.adjustable ? _setting.labelFor(c.provider) : '模型默认',
          key: const Key('ai-strength-label'),
          perCharacter: true,
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w700,
            color: p.primary,
          ),
        ),
        AiModeText(
          '${c.preset.name} · ${c.displayName}',
          key: const Key('ai-model-name'),
          style: TextStyle(fontSize: 13, color: p.muted),
        ),
        const SizedBox(height: 12),
        AiReasoningControl(
          provider: c.provider,
          setting: _setting,
          enabled: widget.onReasoningChanged != null,
          onChanged: (next) async {
            await widget.onReasoningChanged?.call(next);
            if (mounted) setState(() => _setting = next);
          },
        ),
      ],
    );
  }
}

class _AiModelSelector extends StatefulWidget {
  const _AiModelSelector({
    required this.selected,
    required this.connection,
    this.onPresetChanged,
    this.onModelChanged,
    this.onEffortChanged,
  });
  final AiEffort selected;
  final AiConnection connection;
  final Future<void> Function(AiPreset)? onPresetChanged;
  final Future<void> Function(AiBuiltInModel)? onModelChanged;
  final Future<void> Function(AiEffort)? onEffortChanged;
  @override
  State<_AiModelSelector> createState() => _AiModelSelectorState();
}

class _AiModelSelectorState extends State<_AiModelSelector> {
  late int _index = widget.connection.custom
      ? widget.selected.index
      : AiPreset.resolve(
          widget.connection.builtInModel!,
          widget.selected,
        ).index;
  late int _committed = widget.connection.custom
      ? widget.selected.index
      : AiPreset.resolve(
          widget.connection.builtInModel!,
          widget.selected,
        ).index;
  bool _switching = false;
  String? _error;
  bool get _personal => widget.connection.custom;
  List<String> get _labels => _personal
      ? AiEffort.values.map((e) => e.label).toList()
      : AiPreset.values.map((e) => e.label).toList();
  AiPreset get _preset => AiPreset.values[_index];
  String get _label => widget.connection.reasoning ? _labels[_index] : '默认参数';
  String get _model => _personal
      ? widget.connection.displayName
      : _preset.model == AiBuiltInModel.deepseek
      ? 'DeepSeek V4'
      : 'GPT 6.1 Sol';
  String get _english {
    if (!widget.connection.reasoning) return 'Default';
    if (!_personal) return _preset.english;
    final value = widget.connection.effortFor(AiEffort.values[_index]);
    return '${value[0].toUpperCase()}${value.substring(1)}';
  }

  void _preview(double value) {
    final index = value.round();
    setState(() {
      _index = index;
    });
  }

  Future<void> _commit(double value) async {
    if (_switching) return;
    final next = value.round();
    if (next == _committed) return;
    setState(() {
      _index = next;
      _switching = true;
      _error = null;
    });
    try {
      if (_personal) {
        await widget.onEffortChanged?.call(AiEffort.values[next]);
      } else {
        final preset = AiPreset.values[next];
        if (widget.onPresetChanged != null) {
          await widget.onPresetChanged!(preset);
        } else {
          await widget.onModelChanged?.call(preset.model);
          await widget.onEffortChanged?.call(preset.effort);
        }
      }
      _committed = next;
    } catch (_) {
      if (mounted) {
        setState(() {
          _index = _committed;
          _error = '选择未保存，请稍后重试。';
        });
      }
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: '快速',
              icon: const Icon(Icons.bolt_rounded),
              onPressed: widget.connection.reasoning && !_switching
                  ? () => _commit(0)
                  : null,
            ),
            Expanded(
              child: AiModeText(
                _label,
                key: const Key('ai-strength-label'),
                perCharacter: true,
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                  color: p.primary,
                ),
              ),
            ),
            IconButton(
              tooltip: '恢复默认选择',
              icon: const Icon(Icons.restart_alt_rounded),
              onPressed: widget.connection.reasoning && !_switching
                  ? () => _commit(1)
                  : null,
            ),
          ],
        ),
        AiModeText(
          _english,
          key: const Key('ai-strength-english'),
          style: TextStyle(fontSize: 13, color: p.muted),
        ),
        const SizedBox(height: 4),
        AiModeText(
          _model,
          key: const Key('ai-model-name'),
          style: TextStyle(fontSize: 13, color: p.muted),
        ),
        const SizedBox(height: 12),
        P2Slider(
          large: true,
          sliderKey: const Key('ai-strength-slider'),
          semanticLabel: _personal ? '思考强度' : '模型及思考强度',
          min: 0,
          max: _personal ? 2 : 4,
          divisions: _personal ? 2 : 4,
          stopLabels: _labels,
          value: _index.toDouble(),
          semanticFormatterCallback: (v) {
            final i = v.round();
            if (_personal) return AiEffort.values[i].label;
            final preset = AiPreset.values[i];
            return '${preset.label} · ${preset.connection.displayName} · ${preset.english}';
          },
          onChanged: widget.connection.reasoning && !_switching
              ? _preview
              : null,
          onChangeEnd: widget.connection.reasoning && !_switching
              ? _commit
              : null,
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }
}
