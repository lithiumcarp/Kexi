import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_connection.dart';

AiConnection _c(String provider, AiReasoningSetting s, {String model = 'm'}) =>
    AiConnection.custom(
      endpoint: provider == 'compat'
          ? 'https://x.test/v1'
          : aiProviderById(provider).baseUrl,
      model: model,
      provider: provider,
      models: [AiModelEntry(model, stored: s)],
    );

Map<String, dynamic> _f(String provider, AiReasoningSetting s) =>
    _c(provider, s).requestFields(AiEffort.medium, 2048);

const _auto = AiReasoningSetting();
AiReasoningSetting _m(AiReasoningMode m, [int budget = 4096]) =>
    AiReasoningSetting(mode: m, budget: budget);

void main() {
  test('auto sends no reasoning field on any provider', () {
    for (final p in aiProviderPresets) {
      final fields = _f(p.id, _auto);
      expect(
        fields.keys.single,
        anyOf('max_tokens', 'max_completion_tokens'),
        reason: p.id,
      );
    }
  });

  test('verified providers map levels/budgets per their docs', () {
    expect(_f('openai', _m(AiReasoningMode.high)), {
      'max_completion_tokens': 2048,
      'reasoning_effort': 'high',
    });
    expect(_f('gemini', _m(AiReasoningMode.off))['reasoning_effort'], 'none');
    expect(_f('deepseek', _m(AiReasoningMode.off)), {
      'max_tokens': 2048,
      'thinking': {'type': 'disabled'},
    });
    expect(_f('deepseek', _m(AiReasoningMode.medium)), {
      'max_tokens': 2048,
      'thinking': {'type': 'enabled'},
      'reasoning_effort': 'high',
    });
    expect(_f('zhipu', _m(AiReasoningMode.high))['reasoning_effort'], 'max');
    expect(_f('dashscope', _m(AiReasoningMode.budget, 1024)), {
      'max_tokens': 2048,
      'enable_thinking': true,
      'thinking_budget': 1024,
    });
    expect(_f('dashscope', _m(AiReasoningMode.off)), {
      'max_tokens': 2048,
      'enable_thinking': false,
    });
    // budget_tokens must be >= 1024 and below max_tokens.
    expect(_f('anthropic', _m(AiReasoningMode.budget, 10)), {
      'max_tokens': 1024 + 2048,
      'thinking': {'type': 'enabled', 'budget_tokens': 1024},
    });
    // Unsupported mode for the provider, or unverified provider → nothing.
    expect(_f('anthropic', _m(AiReasoningMode.off)), {'max_tokens': 2048});
    expect(_f('kimi', _m(AiReasoningMode.high)), {'max_tokens': 2048});
  });

  test('custom JSON is validated and merged without core keys', () {
    expect(aiCustomJsonError('{"top_p":0.9}'), isNull);
    expect(aiCustomJsonError('{bad'), isNotNull);
    expect(aiCustomJsonError('[1]'), isNotNull);
    expect(aiCustomJsonError('{"model":"x"}'), contains('model'));
    expect(aiCustomJsonError('{"stream":false}'), contains('stream'));
    expect(aiCustomJsonError(jsonEncode({'x': 'a' * 2100})), contains('2 KB'));
    final fields = _f(
      'kimi',
      const AiReasoningSetting(
        customJson: '{"thinking":{"type":"enabled"},"max_tokens":4096}',
      ),
    );
    expect(fields, {
      'max_tokens': 4096,
      'thinking': {'type': 'enabled'},
    });
    // An invalid stored fragment is dropped on load, never sent.
    expect(
      AiReasoningSetting.fromJson({'mode': 'high', 'custom': '{"messages":1}'})
          .customJson,
      '',
    );
  });

  test(
    'legacy single model migrates; list order, default and depth persist',
    () {
      final legacy = AiConnection.fromJson({
        'provider': 'deepseek',
        'endpoint': 'https://api.deepseek.com',
        'model': 'deepseek-flash',
        'reasoning': true,
        'prices': {'input': 0, 'output': 0, 'cached': 0, 'write': 0},
      });
      expect(legacy.models.map((e) => e.id), ['deepseek-flash']);
      expect(legacy.entry.stored, isNull); // controller fills old effort
      expect(
        AiReasoningSetting.migrate('deepseek', 'high').mode,
        AiReasoningMode.high,
      );
      expect(
        AiReasoningSetting.migrate('dashscope', 'low').mode,
        AiReasoningMode.off,
      );

      final list = legacy.withModels([
        const AiModelEntry(
          'deepseek-v4-pro',
          alias: 'Pro',
          stored: AiReasoningSetting(mode: AiReasoningMode.off),
        ),
        AiModelEntry('deepseek-flash', stored: _m(AiReasoningMode.low)),
      ], defaultModel: 'deepseek-v4-pro');
      final back = AiConnection.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(list.toJson())) as Map),
      );
      expect(back.models.map((e) => e.id), [
        'deepseek-v4-pro',
        'deepseek-flash',
      ]);
      expect(back.model, 'deepseek-v4-pro'); // starts on the default
      expect(back.displayName, 'Pro');
      expect(back.requestFields(AiEffort.medium, 2048)['thinking'], {
        'type': 'disabled',
      });
      final flash = back.withModel('deepseek-flash');
      expect(flash.defaultModel, 'deepseek-v4-pro');
      expect(
        flash.requestFields(AiEffort.medium, 2048)['reasoning_effort'],
        'low',
      );
    },
  );
}
