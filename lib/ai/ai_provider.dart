// Bring-your-own model service presets (R12).
//
// Every preset speaks the OpenAI Chat Completions wire format; what differs is
// the base path, the output-token field and how "thinking depth" is expressed.
// Sources: /workspace/work/ai_byo_research.md §2 (provider parameter table).
// Values marked "verify" there were taken from search excerpts and should be
// re-checked against the provider page before relying on them.

import 'dart:convert';
import 'dart:io';

/// How a provider expects reasoning depth to be requested.
enum AiReasoningStyle {
  /// `reasoning_effort: low|medium|high` (OpenAI, Kimi, Gemini compat, generic).
  effort,

  /// DeepSeek: `thinking: {type: enabled}` + `reasoning_effort` low/high/max.
  deepSeek,

  /// `enable_thinking: bool` + `thinking_budget: n` (百炼, 硅基流动).
  budget,

  /// `thinking: {type: enabled|disabled}` (智谱, 火山方舟).
  toggle,

  /// OpenRouter: `reasoning: {effort: ...}`.
  openRouter,

  /// No reasoning field is sent.
  none,
}

enum AiTokenField { maxTokens, maxCompletionTokens }

class AiProviderPreset {
  const AiProviderPreset({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.reasoning,
    this.tokenField = AiTokenField.maxTokens,
    this.local = false,
    this.keyOptional = false,
    this.hint = '',
    this.suggestedModels = const [],
  });
  final String id, name, baseUrl, hint;
  final AiReasoningStyle reasoning;
  final AiTokenField tokenField;
  final bool local, keyOptional;
  final List<String> suggestedModels;
}

const aiProviderPresets = <AiProviderPreset>[
  AiProviderPreset(
    id: 'deepseek',
    name: 'DeepSeek',
    baseUrl: 'https://api.deepseek.com',
    reasoning: AiReasoningStyle.deepSeek,
    hint: 'platform.deepseek.com 创建密钥',
  ),
  AiProviderPreset(
    id: 'dashscope',
    name: '阿里云百炼',
    baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    reasoning: AiReasoningStyle.budget,
    hint: '百炼控制台 · API-KEY',
  ),
  AiProviderPreset(
    id: 'kimi',
    name: 'Kimi',
    baseUrl: 'https://api.moonshot.cn/v1',
    reasoning: AiReasoningStyle.effort,
    hint: 'platform.moonshot.cn',
  ),
  AiProviderPreset(
    id: 'zhipu',
    name: '智谱 GLM',
    baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
    reasoning: AiReasoningStyle.toggle,
    hint: 'open.bigmodel.cn',
  ),
  AiProviderPreset(
    id: 'ark',
    name: '火山方舟',
    baseUrl: 'https://ark.cn-beijing.volces.com/api/v3',
    reasoning: AiReasoningStyle.toggle,
    hint: '模型名可填推理接入点 ID',
  ),
  AiProviderPreset(
    id: 'siliconflow',
    name: '硅基流动',
    baseUrl: 'https://api.siliconflow.cn/v1',
    reasoning: AiReasoningStyle.budget,
    hint: 'cloud.siliconflow.cn',
  ),
  AiProviderPreset(
    id: 'openai',
    name: 'OpenAI',
    baseUrl: 'https://api.openai.com/v1',
    reasoning: AiReasoningStyle.effort,
    tokenField: AiTokenField.maxCompletionTokens,
  ),
  AiProviderPreset(
    id: 'gemini',
    name: 'Gemini',
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
    reasoning: AiReasoningStyle.effort,
    hint: 'Google AI Studio 密钥',
  ),
  AiProviderPreset(
    id: 'anthropic',
    name: 'Claude',
    baseUrl: 'https://api.anthropic.com/v1',
    reasoning: AiReasoningStyle.none,
    hint: '经 Anthropic 的 OpenAI 兼容层，思考深度暂不可调',
  ),
  AiProviderPreset(
    id: 'openrouter',
    name: 'OpenRouter',
    baseUrl: 'https://openrouter.ai/api/v1',
    reasoning: AiReasoningStyle.openRouter,
  ),
  AiProviderPreset(
    id: 'ollama',
    name: 'Ollama',
    baseUrl: 'http://192.168.1.2:11434/v1',
    reasoning: AiReasoningStyle.none,
    local: true,
    keyOptional: true,
    hint: '电脑与手机同一局域网；Ollama 需监听 0.0.0.0',
  ),
  AiProviderPreset(
    id: 'lmstudio',
    name: 'LM Studio',
    baseUrl: 'http://192.168.1.2:1234/v1',
    reasoning: AiReasoningStyle.none,
    local: true,
    keyOptional: true,
    hint: '开启 Serve on Local Network',
  ),
  AiProviderPreset(
    id: 'compat',
    name: '其他兼容接口',
    baseUrl: 'https://',
    reasoning: AiReasoningStyle.effort,
    hint: '任何 OpenAI Chat Completions 兼容地址',
  ),
];

AiProviderPreset aiProviderById(String? id) =>
    aiProviderPresets.where((p) => p.id == id).firstOrNull ??
    aiProviderPresets.last;

/// Guess the preset from a stored endpoint (migration of R11 personal API).
String aiProviderIdForEndpoint(String endpoint) {
  final host = Uri.tryParse(endpoint)?.host ?? '';
  for (final p in aiProviderPresets) {
    if (p.local || p.id == 'compat') continue;
    final h = Uri.parse(p.baseUrl).host;
    if (host == h) return p.id;
  }
  return 'compat';
}

/// Private/LAN hosts may use plain http (local model servers only).
bool aiIsPrivateHost(String host) {
  if (host == 'localhost' || host.endsWith('.local')) return true;
  final ip = InternetAddress.tryParse(host);
  if (ip == null || ip.type != InternetAddressType.IPv4) {
    return ip?.isLoopback ?? false;
  }
  final b = ip.rawAddress;
  return b[0] == 127 ||
      b[0] == 10 ||
      (b[0] == 192 && b[1] == 168) ||
      (b[0] == 172 && b[1] >= 16 && b[1] <= 31);
}

/// Join a base URL and an API path without forcing `/v1` onto bases that
/// carry their own version segment (`/api/paas/v4`, `/api/v3`, `/v1beta/openai`).
Uri aiJoin(String endpoint, String suffix, {bool bareRootGetsV1 = true}) {
  final base = Uri.parse(endpoint);
  var path = base.path.replaceFirst(RegExp(r'/+$'), '');
  if (path.endsWith('/chat/completions')) {
    path = path.substring(0, path.length - '/chat/completions'.length);
  }
  if (path.isEmpty && bareRootGetsV1) path = '/v1';
  return base.replace(path: '$path/$suffix');
}

/// A model entry from a provider's `/models` list.
class AiRemoteModel {
  const AiRemoteModel(this.id, {this.reasoning, this.tools, this.owner = ''});
  final String id, owner;
  final bool? reasoning, tools;
}

/// Parses OpenAI-style `{data:[{id,...}]}`, Ollama `{models:[{name}]}` and
/// bare arrays. Unknown capability fields stay null (UI marks them inferred).
List<AiRemoteModel> aiParseModelList(String body) {
  final value = jsonDecode(body);
  final raw = value is List
      ? value
      : value is Map
      ? (value['data'] ?? value['models'] ?? const [])
      : const [];
  final out = <AiRemoteModel>[];
  final seen = <String>{};
  for (final m in raw as List) {
    String? id;
    bool? reasoning, tools;
    var owner = '';
    if (m is String) {
      id = m;
    } else if (m is Map) {
      id = (m['id'] ?? m['name'] ?? m['model']) as String?;
      owner = (m['owned_by'] ?? '') as String;
      final params = m['supported_parameters'];
      if (params is List) {
        reasoning = params.contains('reasoning') ||
            params.contains('include_reasoning');
        tools = params.contains('tools');
      }
      final caps = m['capabilities'];
      if (caps is List) {
        reasoning ??= caps.contains('thinking') || caps.contains('reasoning');
        tools ??= caps.contains('tools') || caps.contains('function_call');
      } else if (caps is Map) {
        reasoning ??= caps['thinking'] == true || caps['reasoning'] == true;
        tools ??= caps['tools'] == true || caps['function_calling'] == true;
      }
    }
    if (id == null || id.isEmpty || id.length > 160 || !seen.add(id)) continue;
    // Gemini compat prefixes ids with "models/".
    if (id.startsWith('models/')) id = id.substring(7);
    out.add(AiRemoteModel(id, reasoning: reasoning, tools: tools, owner: owner));
  }
  out.sort((a, b) => a.id.compareTo(b.id));
  return out;
}

/// Heuristic for models whose list entry says nothing about thinking.
bool aiGuessReasoning(String model) {
  final m = model.toLowerCase();
  return RegExp(
    r'reason|think|r1\b|-r1|o1|o3|o4|gpt-5|gpt-6|qwq|qwen3|deepseek-v[34]|glm-4\.[5-9]|glm-[5-9]|kimi-k[2-9]|gemini-(2\.5|[3-9])|claude|grok',
  ).hasMatch(m);
}
