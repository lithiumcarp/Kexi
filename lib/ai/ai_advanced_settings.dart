import 'package:flutter/material.dart';

import '../p2_visual.dart';
import '../p2_motion.dart';
import 'ai_controller.dart';
import 'ai_client.dart';
import 'ai_budget.dart';
import 'ai_model_catalog.dart';
import 'ai_model_manager.dart';
import '../p2_palette.dart';

class AiAdvancedSettingsPage extends StatefulWidget {
  const AiAdvancedSettingsPage({super.key, required this.ai});
  final AiController ai;
  @override
  State<AiAdvancedSettingsPage> createState() => _AiAdvancedSettingsPageState();
}

class _AiAdvancedSettingsPageState extends State<AiAdvancedSettingsPage> {
  final _endpoint = TextEditingController(),
      _model = TextEditingController(),
      _key = TextEditingController();
  final _input = TextEditingController(),
      _output = TextEditingController(),
      _cached = TextEditingController();
  bool _enabled = false, _reasoning = true, _saving = false, _showKey = false;
  String? _error;
  String _provider = 'deepseek';
  List<AiRemoteModel> _models = const [];
  bool _fetching = false, _testing = false;
  String? _status;
  bool _statusOk = false;
  String _filter = '';

  void _setStatus(String text, bool ok) {
    _status = text;
    _statusOk = ok;
  }

  AiProviderPreset get _preset => aiProviderById(_provider);

  void _pickProvider(AiProviderPreset p) {
    setState(() {
      _provider = p.id;
      _endpoint.text = p.baseUrl;
      _models = const [];
      _status = null;
      _reasoning = p.reasoning != AiReasoningStyle.none;
      if (p.suggestedModels.isNotEmpty) _model.text = p.suggestedModels.first;
    });
  }

  AiConnection _draft() => AiConnection.custom(
    endpoint: _endpoint.text,
    model: _model.text.trim().isEmpty ? 'placeholder' : _model.text,
    reasoning: _reasoning,
    provider: _provider,
  );

  Future<void> _fetch() async {
    setState(() {
      _fetching = true;
      _status = null;
    });
    try {
      final draft = _draft();
      final list = await aiFetchModels(
        draft,
        widget.ai.keyFor(draft, _key.text),
      );
      if (!mounted) return;
      setState(() {
        _models = list;
        _status = list.isEmpty ? '服务没有返回模型，可手动填写。' : '找到 ${list.length} 个模型';
        _statusOk = list.isNotEmpty;
      });
    } on AiCatalogFailure catch (e) {
      if (mounted) setState(() => _setStatus(e.message, false));
    } on ArgumentError catch (e) {
      if (mounted) setState(() => _setStatus('${e.message}', false));
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _status = null;
    });
    try {
      final draft = _draft();
      final error = await aiTestConnection(
        draft,
        widget.ai.keyFor(draft, _key.text),
      );
      if (mounted) {
        setState(
          () => _setStatus(error ?? '连接正常，模型已回应', error == null),
        );
      }
    } on ArgumentError catch (e) {
      if (mounted) setState(() => _setStatus('${e.message}', false));
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final config = widget.ai.personalConnection;
    _provider = config?.provider ?? 'deepseek';
    _endpoint.text = config?.endpoint ?? _preset.baseUrl;
    _model.text = config?.model ?? '';
    _enabled = widget.ai.usePersonal || widget.ai.byoOnly;
    _reasoning = config?.reasoning ?? true;
    final rates = config?.prices ?? const AiPrices();
    _input.text = '${rates.input / 1000}';
    _output.text = '${rates.output / 1000}';
    _cached.text = '${rates.cached / 1000}';
  }

  @override
  void dispose() {
    for (final c in [_endpoint, _model, _key, _input, _output, _cached]) {
      c.clear();
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      num price(TextEditingController c) {
        final n = num.tryParse(c.text.trim());
        if (n == null) throw ArgumentError('请填写有效的单价。');
        return n;
      }

      final existing = widget.ai.personalConnection;
      final endpoint = _endpoint.text.trim().replaceFirst(RegExp(r'/+$'), '');
      // Same service: keep "我的模型" (order, aliases, per-model depth); the
      // typed model joins the list if new. Another service starts fresh.
      final keep =
          existing != null &&
          existing.provider == _provider &&
          existing.endpoint == endpoint;
      final config = AiConnection.custom(
        endpoint: _endpoint.text,
        model: _model.text,
        reasoning: keep ? true : _reasoning,
        provider: _provider,
        models: keep ? existing.models : null,
        defaultModel: keep ? existing.defaultModel : null,
        prices: AiPrices.fromDollars(
          input: price(_input),
          output: price(_output),
          cached: price(_cached),
        ),
      );
      await widget.ai.configurePersonal(
        config: config,
        key: _key.text,
        enabled: _enabled,
      );
      _key.clear();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('模型服务已保存')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ArgumentError ? '${e.message}' : '配置未保存，请稍后重试。',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    String? hint,
    bool number = false,
    Key? key,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextField(
      key: key,
      controller: controller,
      enabled: !_saving,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.url,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        helperMaxLines: 3,
      ),
    ),
  );
  Widget _providerChip(AiProviderPreset p) {
    final pal = P2Palette.of(context);
    final on = p.id == _provider;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: on ? pal.primary : pal.inset,
        borderRadius: BorderRadius.circular(14),
      ),
      child: InkWell(
        key: Key('ai-provider-${p.id}'),
        borderRadius: BorderRadius.circular(14),
        onTap: _saving ? null : () => _pickProvider(p),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                p.local ? Icons.lan_outlined : Icons.cloud_outlined,
                size: 15,
                color: on ? Theme.of(context).colorScheme.onPrimary : pal.muted,
              ),
              const SizedBox(width: 6),
              Text(
                p.name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: on ? Theme.of(context).colorScheme.onPrimary : pal.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// What depth control this provider gets, and where to set it per model.
  Widget _reasoningInfo() {
    final pal = P2Palette.of(context);
    final spec = aiReasoningSpecFor(_provider);
    final existing = widget.ai.personalConnection;
    return ListTile(
      key: const Key('ai-reasoning-info'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        spec.adjustable ? Icons.psychology_alt_outlined : Icons.help_outline,
      ),
      title: Text(
        switch (spec.kind) {
          AiReasoningKind.level => '思考深度：档位制',
          AiReasoningKind.budget => '思考深度：预算制',
          AiReasoningKind.unknown => '思考深度：未知',
        },
      ),
      subtitle: Text(
        spec.adjustable
            ? '${spec.fields}。在对话里或“我的模型”中按模型设置。'
            : '未核实该服务的推理参数，只保留“自定义”JSON。',
        style: TextStyle(fontSize: 12, color: pal.muted),
      ),
      trailing: existing != null && existing.provider == _provider
          ? TextButton(
              key: const Key('ai-open-my-models'),
              onPressed: _saving
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => AiModelManagerPage(ai: widget.ai),
                      ),
                    ),
              child: const Text('我的模型'),
            )
          : null,
    );
  }

  Widget _modelList() {
    final pal = P2Palette.of(context);
    final shown = _models
        .where((m) => m.id.toLowerCase().contains(_filter.toLowerCase()))
        .take(60)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_models.length > 8)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              key: const Key('ai-model-filter'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: '筛选模型',
                isDense: true,
              ),
              onChanged: (v) => setState(() => _filter = v),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in shown)
              ChoiceChip(
                key: Key('ai-model-${m.id}'),
                selected: _model.text == m.id,
                avatar: Icon(
                  (m.reasoning ?? aiGuessReasoning(m.id))
                      ? Icons.psychology_alt_outlined
                      : Icons.bolt_rounded,
                  size: 16,
                  color: pal.muted,
                ),
                label: Text(m.id, style: const TextStyle(fontSize: 12.5)),
                onSelected: (_) => setState(() {
                  _model.text = m.id;
                  _reasoning =
                      _preset.reasoning != AiReasoningStyle.none &&
                      (m.reasoning ?? aiGuessReasoning(m.id));
                }),
              ),
          ],
        ),
        if (_models.length > shown.length)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '还有 ${_models.length - shown.length} 个，输入关键字筛选',
              style: TextStyle(fontSize: 12, color: pal.muted),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '模型服务',
    onBack: () => Navigator.pop(context),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(18, 90, 18, 32),
      children: [
        const P2PageIntro(
          eyebrow: 'AI助手设置',
          title: '连接我的模型服务',
          description: '课汐不提供内置模型。选一家服务商，填入你自己的密钥；密钥只加密保存在本机，请求直接发往服务商。',
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final p in aiProviderPresets) _providerChip(p)],
        ),
        if (_preset.hint.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _preset.hint,
              style: TextStyle(
                fontSize: 12.5,
                color: P2Palette.of(context).muted,
              ),
            ),
          ),
        const SizedBox(height: 18),
        _field(
          _preset.local ? '局域网地址' : '接口地址',
          _endpoint,
          key: const Key('ai-own-endpoint'),
          hint: _preset.local
              ? '例如 http://192.168.1.2:11434/v1'
              : '一般保持默认；代理或中转服务可改成自己的地址',
        ),
        TextField(
          key: const Key('ai-own-key'),
          controller: _key,
          enabled: !_saving,
          obscureText: !_showKey,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          decoration: InputDecoration(
            labelText: _preset.keyOptional ? 'API 密钥（可选）' : 'API 密钥',
            helperText: widget.ai.personalConnection == null
                ? '只填密钥，不加 Bearer'
                : '已加密保存；同一地址留空可保持原密钥',
            helperMaxLines: 2,
            suffixIcon: IconButton(
              tooltip: _showKey ? '隐藏密钥' : '显示密钥',
              onPressed: () => setState(() => _showKey = !_showKey),
              icon: Icon(
                _showKey
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _field(
          '模型',
          _model,
          key: const Key('ai-own-model'),
          hint: '从列表选择，或直接填写模型 ID',
        ),
        Row(
          children: [
            OutlinedButton.icon(
              key: const Key('ai-fetch-models'),
              onPressed: _saving || _fetching ? null : _fetch,
              icon: _fetching
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded, size: 18),
              label: const Text('获取模型列表'),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              key: const Key('ai-test-connection'),
              onPressed: _saving || _testing || _model.text.trim().isEmpty
                  ? null
                  : _test,
              icon: _testing
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.network_check_rounded, size: 18),
              label: const Text('测试连接'),
            ),
          ],
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: _status == null
              ? const SizedBox(height: 8)
              : Padding(
                  key: ValueKey(_status),
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _statusOk
                            ? Icons.check_circle_rounded
                            : Icons.error_outline_rounded,
                        size: 18,
                        color: _statusOk
                            ? P2Palette.of(context).primary
                            : Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(width: 6),
                      Expanded(child: Text(_status!)),
                    ],
                  ),
                ),
        ),
        if (_models.isNotEmpty) ...[
          const SizedBox(height: 12),
          _modelList(),
        ],
        const SizedBox(height: 16),
        _reasoningInfo(),
        if (!widget.ai.byoOnly)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('使用个人 API'),
            subtitle: const Text('关闭时使用课汐内置连接'),
            value: _enabled,
            onChanged: _saving ? null : (v) => setState(() => _enabled = v),
          ),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('用量估算单价（可选）'),
            subtitle: const Text('美元 / 百万 tokens，只用于本机估算花费'),
            children: [
              _field('输入单价', _input, number: true),
              _field('输出单价（含计费思考）', _output, number: true),
              _field('缓存读取单价', _cached, number: true),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '正在保存…' : '保存并使用'),
        ),
        if (widget.ai.personalConnection != null)
          TextButton(
            onPressed: _saving
                ? null
                : () async {
                    final yes = await showP2Dialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('移除模型服务？'),
                        content: const Text('密钥和连接配置将从本机移除，聊天和已用额度保留。'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c, false),
                            child: const Text('取消'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('移除'),
                          ),
                        ],
                      ),
                    );
                    if (yes != true || !mounted) return;
                    setState(() => _saving = true);
                    try {
                      await widget.ai.clearPersonal();
                      if (context.mounted) Navigator.pop(context);
                    } catch (_) {
                      if (mounted) setState(() => _error = '配置未移除，请稍后重试。');
                    } finally {
                      if (mounted) setState(() => _saving = false);
                    }
                  },
            child: const Text('移除模型服务'),
          ),
      ],
    ),
  );
}
