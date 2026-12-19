// Reasoning ("思考深度") control per provider preset (R12c).
//
// Each preset is mapped to the control its OFFICIAL docs describe for the
// OpenAI-compatible Chat Completions endpoint the app uses. Only six vendors
// were verified against their docs on 2026-11-08; every other preset is
// [AiReasoningKind.unknown]: no depth control is shown and no field is sent,
// only the user's own custom JSON. "自动" never sends a reasoning field.
//
//  openai    reasoning_effort none|minimal|low|medium|high|xhigh|max (per model)
//            https://platform.openai.com/docs/guides/reasoning
//  deepseek  thinking:{type:enabled|disabled} + reasoning_effort low|high|max
//            https://api-docs.deepseek.com/guides/thinking_mode
//  anthropic OpenAI-compat layer: thinking:{type:enabled,budget_tokens:N},
//            N >= 1024 and < max_tokens; reasoning_effort is ignored
//            https://docs.anthropic.com/en/api/openai-sdk
//  gemini    reasoning_effort minimal|low|medium|high ("none" only on 2.5)
//            https://ai.google.dev/gemini-api/docs/openai
//  dashscope enable_thinking:bool + thinking_budget:int
//            https://help.aliyun.com/zh/model-studio/deep-thinking
//  zhipu     thinking:{type:enabled|disabled} + reasoning_effort max|high|low
//            https://docs.bigmodel.cn/cn/guide/capabilities/thinking

import 'dart:convert';

enum AiReasoningKind {
  /// Discrete levels (分段选择).
  level,

  /// Token budget (滑杆).
  budget,

  /// Not verified: no control, custom JSON only.
  unknown,
}

/// `auto` sends nothing. `budget` is used by budget-kind providers.
enum AiReasoningMode { auto, off, low, medium, high, budget }

extension AiReasoningModeLabel on AiReasoningMode {
  String get label => switch (this) {
    AiReasoningMode.auto => '自动',
    AiReasoningMode.off => '关',
    AiReasoningMode.low => '低',
    AiReasoningMode.medium => '中',
    AiReasoningMode.high => '高',
    AiReasoningMode.budget => '预算',
  };
}

class AiReasoningSpec {
  const AiReasoningSpec({
    required this.kind,
    this.modes = const [],
    this.budgetMin = 1024,
    this.budgetMax = 32768,
    this.budgetPresets = const [],
    this.source = '',
    this.note = '',
    this.fields = '',
  });
  final AiReasoningKind kind;

  /// Selectable modes besides [AiReasoningMode.auto], in display order.
  final List<AiReasoningMode> modes;
  final int budgetMin, budgetMax;
  final List<int> budgetPresets;
  final String source, note, fields;
  bool get adjustable => kind != AiReasoningKind.unknown;
}

const _unknown = AiReasoningSpec(
  kind: AiReasoningKind.unknown,
  note: '未核实该服务的推理参数，只发送你写的自定义 JSON。',
);

const aiReasoningSpecs = <String, AiReasoningSpec>{
  'openai': AiReasoningSpec(
    kind: AiReasoningKind.level,
    modes: [
      AiReasoningMode.off,
      AiReasoningMode.low,
      AiReasoningMode.medium,
      AiReasoningMode.high,
    ],
    fields: 'reasoning_effort',
    note: '“关”发送 none，部分模型（如 GPT-6.1 Sol）不支持。',
    source: 'https://platform.openai.com/docs/guides/reasoning',
  ),
  'deepseek': AiReasoningSpec(
    kind: AiReasoningKind.level,
    modes: [
      AiReasoningMode.off,
      AiReasoningMode.low,
      AiReasoningMode.medium,
      AiReasoningMode.high,
    ],
    fields: 'thinking.type + reasoning_effort',
    note: '低/中/高 对应 low/high/max；“关”即 thinking.type=disabled，无需换模型。',
    source: 'https://api-docs.deepseek.com/guides/thinking_mode',
  ),
  'anthropic': AiReasoningSpec(
    kind: AiReasoningKind.budget,
    modes: [AiReasoningMode.budget],
    budgetMin: 1024,
    budgetMax: 32000,
    budgetPresets: [1024, 4096, 16000],
    fields: 'thinking.budget_tokens',
    note: '兼容层忽略 reasoning_effort；预算须 ≥1024，输出上限会随之放宽。Claude 5 默认已思考。',
    source: 'https://docs.anthropic.com/en/api/openai-sdk',
  ),
  'gemini': AiReasoningSpec(
    kind: AiReasoningKind.level,
    modes: [
      AiReasoningMode.off,
      AiReasoningMode.low,
      AiReasoningMode.medium,
      AiReasoningMode.high,
    ],
    fields: 'reasoning_effort',
    note: '“关”仅 Gemini 2.5 Flash 系列支持；2.5 Pro 与 3 系列不能关闭。',
    source: 'https://ai.google.dev/gemini-api/docs/openai',
  ),
  'dashscope': AiReasoningSpec(
    kind: AiReasoningKind.budget,
    modes: [AiReasoningMode.off, AiReasoningMode.budget],
    budgetMin: 256,
    budgetMax: 32768,
    budgetPresets: [1024, 4096, 16384],
    fields: 'enable_thinking + thinking_budget',
    note: '“关”只对混合思考模型有效；仅思考模型无法关闭。',
    source: 'https://help.aliyun.com/zh/model-studio/deep-thinking',
  ),
  'zhipu': AiReasoningSpec(
    kind: AiReasoningKind.level,
    modes: [
      AiReasoningMode.off,
      AiReasoningMode.low,
      AiReasoningMode.medium,
      AiReasoningMode.high,
    ],
    fields: 'thinking.type + reasoning_effort',
    note: '低/中/高 对应 low/high/max；GLM-5.3 不能关闭思考。',
    source: 'https://docs.bigmodel.cn/cn/guide/capabilities/thinking',
  ),
};

AiReasoningSpec aiReasoningSpecFor(String provider) =>
    aiReasoningSpecs[provider] ?? _unknown;

/// Per-model reasoning choice plus the user's raw JSON fragment.
class AiReasoningSetting {
  const AiReasoningSetting({
    this.mode = AiReasoningMode.auto,
    this.budget = 4096,
    this.customJson = '',
  });
  final AiReasoningMode mode;
  final int budget;
  final String customJson;

  AiReasoningSetting copyWith({
    AiReasoningMode? mode,
    int? budget,
    String? customJson,
  }) => AiReasoningSetting(
    mode: mode ?? this.mode,
    budget: budget ?? this.budget,
    customJson: customJson ?? this.customJson,
  );

  /// Mode clamped to what the provider supports (unknown → auto).
  AiReasoningMode effectiveMode(String provider) {
    final spec = aiReasoningSpecFor(provider);
    return spec.modes.contains(mode) ? mode : AiReasoningMode.auto;
  }

  String labelFor(String provider) {
    final m = effectiveMode(provider);
    final base = m == AiReasoningMode.budget ? '预算 $budget' : m.label;
    return customJson.trim().isEmpty ? base : '$base · 自定义';
  }

  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'budget': budget,
    if (customJson.isNotEmpty) 'custom': customJson,
  };

  factory AiReasoningSetting.fromJson(Object? raw) {
    if (raw is! Map) return const AiReasoningSetting();
    final custom = raw['custom'];
    final budget = raw['budget'];
    return AiReasoningSetting(
      mode:
          AiReasoningMode.values
              .where((m) => m.name == raw['mode'])
              .firstOrNull ??
          AiReasoningMode.auto,
      budget: budget is num ? budget.toInt().clamp(1, 1 << 20) : 4096,
      customJson: custom is String && aiCustomJsonError(custom) == null
          ? custom
          : '',
    );
  }

  /// R12 stored one effort name per model; map it onto the new modes so an
  /// upgrade keeps sending what the user had picked.
  factory AiReasoningSetting.migrate(String provider, String? effort) {
    final spec = aiReasoningSpecFor(provider);
    if (effort == null || !spec.adjustable) return const AiReasoningSetting();
    if (spec.kind == AiReasoningKind.budget) {
      return switch (effort) {
        'low' when spec.modes.contains(AiReasoningMode.off) =>
          const AiReasoningSetting(mode: AiReasoningMode.off),
        'high' => const AiReasoningSetting(
          mode: AiReasoningMode.budget,
          budget: 16384,
        ),
        _ => const AiReasoningSetting(mode: AiReasoningMode.budget),
      };
    }
    final mode = AiReasoningMode.values
        .where((m) => m.name == effort)
        .firstOrNull;
    return AiReasoningSetting(mode: mode ?? AiReasoningMode.auto);
  }

  @override
  bool operator ==(Object other) =>
      other is AiReasoningSetting &&
      other.mode == mode &&
      other.budget == budget &&
      other.customJson == customJson;
  @override
  int get hashCode => Object.hash(mode, budget, customJson);
}

const aiCustomJsonMaxBytes = 2048;
const aiCustomJsonReserved = {'model', 'messages', 'stream'};

/// Null when [text] is empty or a valid, allowed JSON object fragment.
String? aiCustomJsonError(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  if (utf8.encode(t).length > aiCustomJsonMaxBytes) {
    return '自定义 JSON 不能超过 2 KB。';
  }
  Object? value;
  try {
    value = jsonDecode(t);
  } on FormatException {
    return 'JSON 格式不正确。';
  }
  if (value is! Map) return '需要一个 JSON 对象，例如 {"top_p": 0.9}。';
  final bad = value.keys.where(aiCustomJsonReserved.contains).toList();
  if (bad.isNotEmpty) return '不能覆盖 ${bad.join('、')}。';
  return null;
}

Map<String, dynamic> aiParseCustomJson(String text) {
  if (aiCustomJsonError(text) != null || text.trim().isEmpty) return const {};
  final map = Map<String, dynamic>.from(jsonDecode(text.trim()) as Map);
  map.removeWhere((k, _) => aiCustomJsonReserved.contains(k));
  return map;
}

/// Reasoning + output-limit fields for a custom connection. [tokenField] is
/// `max_tokens` or `max_completion_tokens`. The custom JSON is merged last.
Map<String, dynamic> aiReasoningFields({
  required String provider,
  required AiReasoningSetting setting,
  required String tokenField,
  required int maxOutput,
  bool adjustable = true,
}) {
  final out = <String, dynamic>{tokenField: maxOutput};
  final mode = adjustable
      ? setting.effectiveMode(provider)
      : AiReasoningMode.auto;
  String effort(String low, String medium, String high) => switch (mode) {
    AiReasoningMode.low => low,
    AiReasoningMode.medium => medium,
    _ => high,
  };
  switch ((provider, mode)) {
    case (_, AiReasoningMode.auto):
      break;
    case ('openai' || 'gemini', AiReasoningMode.off):
      out['reasoning_effort'] = 'none';
    case ('openai' || 'gemini', _):
      out['reasoning_effort'] = mode.name;
    case ('deepseek' || 'zhipu', AiReasoningMode.off):
      out['thinking'] = {'type': 'disabled'};
    case ('deepseek' || 'zhipu', _):
      out['thinking'] = {'type': 'enabled'};
      out['reasoning_effort'] = effort('low', 'high', 'max');
    case ('dashscope', AiReasoningMode.off):
      out['enable_thinking'] = false;
    case ('dashscope', _):
      out['enable_thinking'] = true;
      out['thinking_budget'] = setting.budget;
    case ('anthropic', _):
      final spec = aiReasoningSpecFor(provider);
      final budget = setting.budget.clamp(spec.budgetMin, spec.budgetMax);
      // budget_tokens must stay below max_tokens: keep the answer allowance
      // on top of the thinking budget.
      out[tokenField] = budget + maxOutput;
      out['thinking'] = {'type': 'enabled', 'budget_tokens': budget};
  }
  return {...out, ...aiParseCustomJson(setting.customJson)};
}
