import 'ai_budget.dart';
import 'ai_model_entry.dart';
import 'ai_provider.dart';
import 'ai_reasoning.dart';
export 'ai_model_entry.dart';
export 'ai_provider.dart';
export 'ai_reasoning.dart';

const aiModel = 'gpt-6.1-sol';
const aiEndpoint = 'https://ai-pixel.online';

enum AiBuiltInModel { sol, deepseek }

enum AiEffort { low, medium, high }

enum AiPreset {
  quick(AiBuiltInModel.deepseek, AiEffort.low, '快速'),
  light(AiBuiltInModel.deepseek, AiEffort.medium, '轻量思考'),
  deep(AiBuiltInModel.deepseek, AiEffort.high, '深度思考'),
  research(AiBuiltInModel.sol, AiEffort.medium, '研究'),
  deepResearch(AiBuiltInModel.sol, AiEffort.high, '深度研究');

  const AiPreset(this.model, this.effort, this.label);
  final AiBuiltInModel model;
  final AiEffort effort;
  final String label;
  AiConnection get connection => AiConnection.builtIn(model);
  String get english {
    final value = connection.effortFor(effort);
    return '${value[0].toUpperCase()}${value.substring(1)}';
  }

  static AiPreset resolve(AiBuiltInModel model, AiEffort effort) =>
      values.where((p) => p.model == model && p.effort == effort).firstOrNull ??
      research;
}

String get aiPresetSharedLabel => '${AiPreset.values.length} 个档位';

extension AiEffortLabel on AiEffort {
  String get label => switch (this) {
    AiEffort.low => '快速',
    AiEffort.medium => '思考',
    AiEffort.high => '深度',
  };
}

class AiConnection {
  const AiConnection.builtIn([this.builtInModel = AiBuiltInModel.deepseek])
    : endpoint = builtInModel == AiBuiltInModel.deepseek
          ? 'https://discovery-api.intern-ai.org.cn/v1'
          : aiEndpoint,
      model = builtInModel == AiBuiltInModel.deepseek
          ? 'deepseek-v4-flash-0731'
          : aiModel,
      custom = false,
      provider = builtInModel == AiBuiltInModel.deepseek
          ? 'deepseek'
          : 'openai',
      reasoning = true,
      models = const [],
      defaultModel = '',
      prices = builtInModel == AiBuiltInModel.deepseek
          ? aiDeepSeekPrices
          : aiSolPrices;
  AiConnection.custom({
    required String endpoint,
    required String model,
    this.reasoning = true,
    this.prices = const AiPrices(),
    String? provider,
    List<AiModelEntry>? models,
    String? defaultModel,
  }) : builtInModel = null,
       endpoint = endpoint.trim().replaceFirst(RegExp(r'/+$'), ''),
       model = model.trim(),
       models = aiNormalizeModels(models, model.trim()),
       defaultModel = defaultModel?.trim() ?? model.trim(),
       provider = provider ?? aiProviderIdForEndpoint(endpoint.trim()),
       custom = true {
    final u = Uri.tryParse(this.endpoint);
    // Plain http only for a local model server on this device or the LAN.
    final secure =
        u != null &&
        (u.scheme == 'https' ||
            (u.scheme == 'http' && aiIsPrivateHost(u.host)));
    if (u == null ||
        !secure ||
        u.host.isEmpty ||
        u.userInfo.isNotEmpty ||
        u.hasQuery ||
        u.hasFragment ||
        this.model.isEmpty ||
        this.model.length > 160) {
      throw ArgumentError(
        '请填写有效的 HTTPS 地址和模型名（局域网本地服务可用 http）；地址里不能含密钥、查询参数或片段。',
      );
    }
  }
  final String endpoint, model;

  /// "我的模型": every model the user keeps on this provider, in their order.
  /// [model] is the active one; [defaultModel] is used on app start.
  final List<AiModelEntry> models;
  final String defaultModel;
  AiModelEntry get entry =>
      models.where((m) => m.id == model).firstOrNull ?? AiModelEntry(model);
  AiReasoningSetting get reasoningSetting => entry.reasoning;
  AiReasoningSpec get reasoningSpec => aiReasoningSpecFor(provider);

  /// Provider preset id (see [aiProviderPresets]).
  final String provider;
  final bool custom, reasoning;
  AiProviderPreset get preset => aiProviderById(provider);
  final AiBuiltInModel? builtInModel;
  bool get isDeepSeek => builtInModel == AiBuiltInModel.deepseek;
  String get displayName => custom
      ? entry.label
      : isDeepSeek
      ? 'DeepSeek V4 Flash'
      : 'GPT 6.1 Sol';
  AiConnection withModel(String next) => AiConnection.custom(
    endpoint: endpoint,
    model: next,
    reasoning: reasoning,
    prices: prices,
    provider: provider,
    models: models,
    defaultModel: defaultModel,
  );

  /// Replace the list (order, aliases, depth); the active model survives when
  /// it is still listed, otherwise the default (or first) takes over.
  AiConnection withModels(List<AiModelEntry> next, {String? defaultModel}) {
    if (next.isEmpty) throw ArgumentError('至少保留一个模型。');
    final ids = next.map((e) => e.id).toSet();
    final def = ids.contains(defaultModel ?? this.defaultModel)
        ? (defaultModel ?? this.defaultModel)
        : next.first.id;
    return AiConnection.custom(
      endpoint: endpoint,
      model: ids.contains(model) ? model : def,
      // Per-model settings now carry "自动"; the old global switch retires
      // once the list has been written (legacy "off" migrated to auto).
      reasoning: true,
      prices: prices,
      provider: provider,
      models: next,
      defaultModel: def,
    );
  }

  /// Update one entry in place.
  AiConnection withEntry(AiModelEntry e) =>
      withModels([for (final m in models) m.id == e.id ? e : m]);
  String effortFor(AiEffort effort) => isDeepSeek
      ? switch (effort) {
          AiEffort.low => 'low',
          AiEffort.medium => 'high',
          AiEffort.high => 'max',
        }
      : effort.name;
  final AiPrices prices;
  Uri get url => custom
      ? aiJoin(
          endpoint,
          'chat/completions',
          bareRootGetsV1: provider != 'deepseek',
        )
      : aiJoin(endpoint, 'chat/completions');
  Uri get modelsUrl =>
      aiJoin(endpoint, 'models', bareRootGetsV1: provider != 'deepseek');

  /// Provider-specific request fields for depth and output limit. Custom
  /// connections use the active model's [AiReasoningSetting] ("自动" sends no
  /// reasoning field) plus its validated custom JSON; [effort] only drives the
  /// built-in services.
  Map<String, dynamic> requestFields(
    AiEffort effort,
    int maxOutput, {
    AiReasoningSetting? reasoningOverride,
  }) {
    if (!custom) {
      return {
        if (reasoning) 'reasoning_effort': effortFor(effort),
        if (isDeepSeek) 'thinking': {'type': 'enabled'},
        if (isDeepSeek)
          'max_tokens': maxOutput
        else
          'max_completion_tokens': maxOutput,
      };
    }
    final tokens = preset.tokenField == AiTokenField.maxCompletionTokens
        ? 'max_completion_tokens'
        : 'max_tokens';
    return aiReasoningFields(
      provider: provider,
      setting: reasoningOverride ?? reasoningSetting,
      tokenField: tokens,
      maxOutput: maxOutput,
      adjustable: reasoning,
    );
  }

  String get host => Uri.parse(endpoint).host;
  Map<String, dynamic> toJson() => {
    'provider': provider,
    'endpoint': endpoint,
    'model': model,
    'reasoning': reasoning,
    'prices': prices.toJson(),
    'models': [for (final e in models) e.toJson()],
    'defaultModel': defaultModel,
  };

  /// Reads both the R12c list and the legacy single-model config (which
  /// becomes a one-entry list). The app starts on the default model.
  factory AiConnection.fromJson(Map<String, dynamic> m) {
    final stored = m['models'];
    final list = stored is List
        ? stored.map(AiModelEntry.fromJson).whereType<AiModelEntry>().toList()
        : null;
    final legacy = m['model'] as String;
    final def = m['defaultModel'];
    final active = def is String && (list?.any((e) => e.id == def) ?? false)
        ? def
        : legacy;
    return AiConnection.custom(
      endpoint: m['endpoint'] as String,
      model: active,
      reasoning: m['reasoning'] != false,
      provider: m['provider'] as String?,
      prices: AiPrices.fromJson(Map<String, dynamic>.from(m['prices'] as Map)),
      models: list,
      defaultModel: def is String ? def : active,
    );
  }
}

/// Coarse effort for display (dial glyph, phase text) of a custom connection.
AiEffort aiEffortForSetting(AiConnection c) {
  if (!c.custom) return AiEffort.medium;
  final s = c.reasoningSetting;
  return switch (s.effectiveMode(c.provider)) {
    AiReasoningMode.off || AiReasoningMode.low => AiEffort.low,
    AiReasoningMode.high => AiEffort.high,
    AiReasoningMode.budget =>
      s.budget <= 2048
          ? AiEffort.low
          : s.budget <= 8192
          ? AiEffort.medium
          : AiEffort.high,
    _ => AiEffort.medium,
  };
}
