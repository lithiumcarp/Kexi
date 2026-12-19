import 'package:flutter/material.dart';

import '../p2_palette.dart';
import '../p2_slider.dart';
import 'ai_reasoning.dart';

/// Depth control for one model on one provider. Shows what the provider
/// actually supports: a segmented level picker, a token-budget slider with
/// quick stops, or nothing (unverified provider). The "自定义 JSON" entry is
/// always available. [onChanged] commits; the widget keeps a local copy so it
/// works both live (popup) and as a draft (model editor sheet).
class AiReasoningControl extends StatefulWidget {
  const AiReasoningControl({
    super.key,
    required this.provider,
    required this.setting,
    required this.onChanged,
    this.enabled = true,
    this.showNote = true,
  });
  final String provider;
  final AiReasoningSetting setting;
  final Future<void> Function(AiReasoningSetting) onChanged;
  final bool enabled, showNote;

  @override
  State<AiReasoningControl> createState() => _AiReasoningControlState();
}

class _AiReasoningControlState extends State<AiReasoningControl> {
  late AiReasoningSetting _value = widget.setting;
  late double _budget = _value.budget.toDouble();
  late final _json = TextEditingController(text: widget.setting.customJson);
  bool _saving = false;
  String? _error, _jsonError;

  AiReasoningSpec get _spec => aiReasoningSpecFor(widget.provider);

  @override
  void didUpdateWidget(AiReasoningControl old) {
    super.didUpdateWidget(old);
    if (old.setting != widget.setting && !_saving) {
      _value = widget.setting;
      _budget = _value.budget.toDouble();
      if (_json.text != _value.customJson) _json.text = _value.customJson;
    }
  }

  @override
  void dispose() {
    _json.dispose();
    super.dispose();
  }

  Future<void> _commit(AiReasoningSetting next) async {
    final previous = _value;
    setState(() {
      _value = next;
      _budget = next.budget.toDouble();
      _saving = true;
      _error = null;
    });
    try {
      await widget.onChanged(next);
    } catch (e) {
      if (mounted) {
        setState(() {
          _value = previous;
          _budget = previous.budget.toDouble();
          _error = e is ArgumentError ? '${e.message}' : '设置未保存，请稍后重试。';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  int _clampBudget(num v) =>
      v.round().clamp(_spec.budgetMin, _spec.budgetMax).toInt();

  Widget _segments(List<AiReasoningMode> modes) {
    final mode = _value.effectiveMode(widget.provider);
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<AiReasoningMode>(
        key: const Key('ai-reasoning-segments'),
        showSelectedIcon: false,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        segments: [
          for (final m in [AiReasoningMode.auto, ...modes])
            ButtonSegment(
              value: m,
              label: Text(m.label, maxLines: 1),
              tooltip: m == AiReasoningMode.auto ? '不发送推理字段，用模型默认' : null,
            ),
        ],
        selected: {mode},
        onSelectionChanged: widget.enabled && !_saving
            ? (s) => _commit(_value.copyWith(mode: s.first))
            : null,
      ),
    );
  }

  Widget _budgetControl(P2Palette p) {
    final spec = _spec;
    final on = _value.effectiveMode(widget.provider) == AiReasoningMode.budget;
    final active = widget.enabled && !_saving && on;
    final step = spec.budgetMax - spec.budgetMin > 8192 ? 256 : 128;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: on ? 1 : .45,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 10),
          Text(
            '思考预算 ${_budget.round()} tokens',
            key: const Key('ai-reasoning-budget-label'),
            style: TextStyle(fontSize: 13, color: p.ink, height: 1.5),
          ),
          P2Slider(
            sliderKey: const Key('ai-reasoning-budget'),
            semanticLabel: '思考预算',
            min: spec.budgetMin.toDouble(),
            max: spec.budgetMax.toDouble(),
            divisions: (spec.budgetMax - spec.budgetMin) ~/ step,
            value: _budget.clamp(
              spec.budgetMin.toDouble(),
              spec.budgetMax.toDouble(),
            ),
            semanticFormatterCallback: (v) => '${_clampBudget(v)} tokens',
            onChanged: active ? (v) => setState(() => _budget = v) : null,
            onChangeEnd: active
                ? (v) => _commit(_value.copyWith(budget: _clampBudget(v)))
                : null,
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final b in spec.budgetPresets)
                ChoiceChip(
                  key: Key('ai-reasoning-budget-$b'),
                  label: Text(b >= 1000 ? '${(b / 1024).round()}K' : '$b'),
                  selected: on && _value.budget == b,
                  onSelected: widget.enabled && !_saving
                      ? (_) => _commit(
                          _value.copyWith(
                            mode: AiReasoningMode.budget,
                            budget: b,
                          ),
                        )
                      : null,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _custom(P2Palette p) => Theme(
    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
    child: ExpansionTile(
      key: const Key('ai-reasoning-custom'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 4),
      initiallyExpanded: _value.customJson.isNotEmpty || !_spec.adjustable,
      title: const Text('自定义', style: TextStyle(fontSize: 14)),
      subtitle: Text(
        _value.customJson.isEmpty ? '手写 JSON 片段，合并进请求体' : '已启用自定义参数',
        style: TextStyle(fontSize: 12, color: p.muted),
      ),
      children: [
        TextField(
          key: const Key('ai-reasoning-json'),
          controller: _json,
          enabled: widget.enabled && !_saving,
          minLines: 2,
          maxLines: 6,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
          decoration: InputDecoration(
            hintText: '{"top_p": 0.9}',
            helperText: '≤ 2 KB；不能包含 model、messages、stream',
            errorText: _jsonError,
            errorMaxLines: 2,
          ),
          onChanged: (v) => setState(() => _jsonError = aiCustomJsonError(v)),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (_value.customJson.isNotEmpty)
              TextButton(
                onPressed: widget.enabled && !_saving
                    ? () {
                        _json.clear();
                        _jsonError = null;
                        _commit(_value.copyWith(customJson: ''));
                      }
                    : null,
                child: const Text('清除'),
              ),
            TextButton(
              key: const Key('ai-reasoning-json-apply'),
              onPressed:
                  widget.enabled &&
                      !_saving &&
                      aiCustomJsonError(_json.text) == null &&
                      _json.text.trim() != _value.customJson
                  ? () =>
                        _commit(_value.copyWith(customJson: _json.text.trim()))
                  : null,
              child: const Text('应用'),
            ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final spec = _spec;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        switch (spec.kind) {
          AiReasoningKind.level => _segments(spec.modes),
          AiReasoningKind.budget => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [_segments(spec.modes), _budgetControl(p)],
          ),
          AiReasoningKind.unknown => const SizedBox.shrink(),
        },
        if (widget.showNote && spec.note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              spec.fields.isEmpty ? spec.note : '${spec.fields} · ${spec.note}',
              style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.45),
            ),
          ),
        _custom(p),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
      ],
    );
  }
}
