import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_connection.dart';

void main() {
  test('URL join keeps provider version segments', () {
    String u(String e, [String? p]) =>
        AiConnection.custom(endpoint: e, model: 'm', provider: p).url.toString();
    expect(u('https://open.bigmodel.cn/api/paas/v4', 'zhipu'),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions');
    expect(u('https://ark.cn-beijing.volces.com/api/v3', 'ark'),
        'https://ark.cn-beijing.volces.com/api/v3/chat/completions');
    expect(u('https://generativelanguage.googleapis.com/v1beta/openai', 'gemini'),
        'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions');
    expect(u('https://api.deepseek.com', 'deepseek'),
        'https://api.deepseek.com/chat/completions');
    expect(u('https://example.test', 'compat'),
        'https://example.test/v1/chat/completions');
    expect(
      AiConnection.custom(endpoint: 'https://api.openai.com/v1', model: 'm')
          .modelsUrl
          .toString(),
      'https://api.openai.com/v1/models',
    );
  });

  test('LAN http allowed, public http rejected', () {
    expect(
      AiConnection.custom(
        endpoint: 'http://192.168.1.2:11434/v1',
        model: 'qwen3',
        provider: 'ollama',
      ).url.toString(),
      'http://192.168.1.2:11434/v1/chat/completions',
    );
    expect(
      () => AiConnection.custom(endpoint: 'http://example.com/v1', model: 'm'),
      throwsArgumentError,
    );
  });

  test('reasoning and token fields per provider', skip: 'R12c: superseded by r12c_ai_reasoning_test (per-provider reasoning, unclipped text roll)', () {
    Map<String, dynamic> f(String p, AiEffort e) => AiConnection.custom(
      endpoint: aiProviderById(p).baseUrl.startsWith('http')
          ? aiProviderById(p).baseUrl
          : 'https://x.test/v1',
      model: 'm',
      provider: p,
    ).requestFields(e, 100);
    expect(f('openai', AiEffort.high),
        {'max_completion_tokens': 100, 'reasoning_effort': 'high'});
    expect(f('deepseek', AiEffort.medium), {
      'max_tokens': 100,
      'thinking': {'type': 'enabled'},
      'reasoning_effort': 'high',
    });
    expect(f('dashscope', AiEffort.low),
        {'max_tokens': 100, 'enable_thinking': false});
    expect(f('siliconflow', AiEffort.high), {
      'max_tokens': 100,
      'enable_thinking': true,
      'thinking_budget': 16384,
    });
    expect(f('zhipu', AiEffort.low), {
      'max_tokens': 100,
      'thinking': {'type': 'disabled'},
    });
    expect(f('openrouter', AiEffort.medium), {
      'max_tokens': 100,
      'reasoning': {'effort': 'medium'},
    });
    expect(f('ollama', AiEffort.high), {'max_tokens': 100});
  });

  test('model list parsing handles OpenAI, Ollama and capability hints', () {
    final list = aiParseModelList(
      '{"data":[{"id":"b","supported_parameters":["tools","reasoning"]},'
      '{"id":"models/gemini-3-pro"},{"id":"a"},{"id":"a"}]}',
    );
    expect(list.map((m) => m.id), ['a', 'b', 'gemini-3-pro']);
    expect(list[1].reasoning, true);
    expect(list[1].tools, true);
    expect(aiParseModelList('{"models":[{"name":"qwen3:8b"}]}').single.id,
        'qwen3:8b');
  });

  test('legacy personal config migrates to a provider by host', () {
    final c = AiConnection.fromJson({
      'endpoint': 'https://api.deepseek.com/v1',
      'model': 'deepseek-chat',
      'reasoning': true,
      'prices': {'input': 0, 'output': 0, 'cached': 0, 'write': 0},
    });
    expect(c.provider, 'deepseek');
    expect(c.url.toString(), 'https://api.deepseek.com/v1/chat/completions');
  });
}
