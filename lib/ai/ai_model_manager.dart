import '../p2_live_bottom_sheet.dart';
import 'package:flutter/material.dart';

import '../p2_palette.dart';
import 'ai_controller.dart';
import 'ai_controls.dart';
import 'ai_connection.dart';
import 'ai_model_catalog.dart';
import 'ai_reasoning_panel.dart';

/// Model ids named in each verified provider's own docs (2026-11-08), offered
/// as one-tap presets. Other providers get none; use the list or type an id.
const aiSuggestedModels = <String, List<String>>{
  'deepseek': ['deepseek-flash', 'deepseek-v4-pro'],
  'dashscope': ['qwen3.8-max', 'qwen3.8-flash', 'qwen3.7-plus'],
  'zhipu': ['glm-5.3', 'glm-5.2'],
  'gemini': ['gemini-3.8-flash'],
  'anthropic': ['claude-opus-5-5', 'claude-sonnet-4-6'],
  'openai': ['gpt-5.5'],
};

String _sourceLabel(AiModelSource s) => switch (s) {
  AiModelSource.remote => '接口',
  AiModelSource.preset => '预设',
  AiModelSource.manual => '手动',
};

/// "我的模型": several models on the current provider, each with its own
/// alias, depth and custom JSON; drag to reorder, star one as default.
class AiModelManagerPage extends StatefulWidget {
  const AiModelManagerPage({super.key, required this.ai});
  final AiController ai;
  @override
  State<AiModelManagerPage> createState() => _AiModelManagerPageState();
}

class _AiModelManagerPageState extends State<AiModelManagerPage> {
  late final List<AiModelEntry> _list = [
    ...?widget.ai.personalConnection?.models,
  ];
  late String _default = widget.ai.personalConnection?.defaultModel ?? '';
  bool _saving = false, _fetching = false, _dirty = false;
  String? _error;

  AiConnection? get _connection => widget.ai.personalConnection;

  void _mutate(VoidCallback change) => setState(() {
    change();
    _dirty = true;
    _error = null;
  });

  void _add(Iterable<String> ids, AiModelSource source) {
    final have = _list.map((e) => e.id).toSet();
    final fresh = [
      for (final id in ids.map((e) => e.trim()))
        if (id.isNotEmpty && id.length <= 160 && have.add(id))
          AiModelEntry(id, source: source, stored: const AiReasoningSetting()),
    ];
    if (fresh.isEmpty) return;
    if (_list.length + fresh.length > aiMaxModelEntries) {
      setState(() => _error = '最多保留 $aiMaxModelEntries 个模型。');
      return;
    }
    _mutate(() => _list.addAll(fresh));
  }

  Future<void> _save() async {
    if (_list.isEmpty) {
      setState(() => _error = '至少保留一个模型。');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.ai.saveModels(_list, defaultModel: _default);
      if (!mounted) return;
      setState(() => _dirty = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('我的模型已保存')));
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ArgumentError ? '${e.message}' : '未保存，请稍后重试。',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _fetch() async {
    final c = _connection;
    if (c == null) return;
    setState(() {
      _fetching = true;
      _error = null;
    });
    try {
      final list = await aiFetchModels(c, widget.ai.keyFor(c, ''));
      if (!mounted) return;
      final picked = await showP2LiveBottomSheet<Set<String>>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _RemotePicker(
          models: list,
          existing: _list.map((e) => e.id).toSet(),
        ),
      );
      if (picked != null) _add(picked, AiModelSource.remote);
    } on AiCatalogFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  Future<void> _manual() async {
    final field = TextEditingController();
    final id = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('手动添加模型'),
        content: TextField(
          key: const Key('ai-model-manual-id'),
          controller: field,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          maxLength: 160,
          decoration: const InputDecoration(
            labelText: '模型 ID',
            helperText: '与服务商文档或控制台里的名字完全一致',
          ),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, field.text),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    field.dispose();
    if (id != null) _add([id], AiModelSource.manual);
  }

  Future<void> _edit(int index) async {
    final c = _connection;
    if (c == null) return;
    final next = await showP2LiveBottomSheet<AiModelEntry>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EntryEditor(entry: _list[index], provider: c.provider),
    );
    if (next != null) _mutate(() => _list[index] = next);
  }

  Widget _tile(BuildContext context, int i) {
    final p = P2Palette.of(context);
    final e = _list[i];
    final c = _connection!;
    final isDefault = e.id == _default;
    return Material(
      key: ValueKey(e.id),
      color: Colors.transparent,
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 4, right: 0),
        leading: ReorderableDragStartListener(
          index: i,
          child: const Padding(
            padding: EdgeInsets.all(8),
            child: Icon(Icons.drag_indicator_rounded),
          ),
        ),
        title: Text(e.label, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            if (e.alias.trim().isNotEmpty) e.id,
            _sourceLabel(e.source),
            if (c.reasoningSpec.adjustable || e.reasoning.customJson.isNotEmpty)
              e.reasoning.labelFor(c.provider),
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: p.muted),
        ),
        onTap: _saving ? null : () => _edit(i),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: Key('ai-model-default-${e.id}'),
              tooltip: isDefault ? '默认模型' : '设为默认',
              onPressed: _saving ? null : () => _mutate(() => _default = e.id),
              icon: Icon(
                isDefault ? Icons.star_rounded : Icons.star_outline_rounded,
                color: isDefault ? p.primary : p.muted,
              ),
            ),
            IconButton(
              tooltip: '移除',
              onPressed: _saving || _list.length <= 1
                  ? null
                  : () => _mutate(() {
                      _list.removeAt(i);
                      if (_default == e.id) _default = _list.first.id;
                    }),
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final c = _connection;
    if (c == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('我的模型')),
        body: const Center(child: Text('请先连接模型服务。')),
      );
    }
    final suggestions = [
      for (final id in aiSuggestedModels[c.provider] ?? const <String>[])
        if (!_list.any((e) => e.id == id)) id,
    ];
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            title: const Text('放弃未保存的更改？'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('继续编辑'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('放弃'),
              ),
            ],
          ),
        );
        if (leave == true && context.mounted) {
          setState(() => _dirty = false);
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('我的模型'),
          actions: [
            TextButton(
              key: const Key('ai-models-save'),
              onPressed: _saving || !_dirty ? null : _save,
              child: Text(_saving ? '保存中…' : '保存'),
            ),
          ],
        ),
        body: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              sliver: SliverToBoxAdapter(
                child: Text(
                  '${c.preset.name} · 拖动排序，星标为默认模型，点按可设置别名、思考深度和自定义 JSON。',
                  style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.5),
                ),
              ),
            ),
            SliverReorderableList(
              itemCount: _list.length,
              itemBuilder: _tile,
              // newIndex already accounts for the removed item.
              onReorderItem: (from, to) =>
                  _mutate(() => _list.insert(to, _list.removeAt(from))),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              sliver: SliverList.list(
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  Text('添加模型', style: TextStyle(fontSize: 13, color: p.muted)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        key: const Key('ai-models-fetch'),
                        onPressed: _saving || _fetching ? null : _fetch,
                        icon: _fetching
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.cloud_download_outlined),
                        label: const Text('从接口拉取'),
                      ),
                      FilledButton.tonalIcon(
                        key: const Key('ai-models-manual'),
                        onPressed: _saving ? null : _manual,
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('手动输入'),
                      ),
                    ],
                  ),
                  if (suggestions.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text('预设', style: TextStyle(fontSize: 13, color: p.muted)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final id in suggestions)
                          ActionChip(
                            key: Key('ai-models-preset-$id'),
                            avatar: const Icon(Icons.add_rounded, size: 16),
                            label: Text(id),
                            onPressed: _saving
                                ? null
                                : () => _add([id], AiModelSource.preset),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemotePicker extends StatefulWidget {
  const _RemotePicker({required this.models, required this.existing});
  final List<AiRemoteModel> models;
  final Set<String> existing;
  @override
  State<_RemotePicker> createState() => _RemotePickerState();
}

class _RemotePickerState extends State<_RemotePicker> {
  final _picked = <String>{};
  String _filter = '';
  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final shown = widget.models
        .where((m) => m.id.toLowerCase().contains(_filter.toLowerCase()))
        .take(200)
        .toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .72,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: '筛选模型',
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _filter = v),
              ),
            ),
            Expanded(
              child: widget.models.isEmpty
                  ? Center(
                      child: Text(
                        '服务没有返回模型，可手动输入。',
                        style: TextStyle(color: p.muted),
                      ),
                    )
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (_, i) {
                        final m = shown[i];
                        final have = widget.existing.contains(m.id);
                        return CheckboxListTile(
                          key: Key('ai-remote-${m.id}'),
                          value: have || _picked.contains(m.id),
                          onChanged: have
                              ? null
                              : (v) => setState(
                                  () => v == true
                                      ? _picked.add(m.id)
                                      : _picked.remove(m.id),
                                ),
                          title: Text(
                            m.id,
                            style: const TextStyle(fontSize: 14),
                          ),
                          subtitle: have ? const Text('已在我的模型中') : null,
                          secondary: Icon(
                            (m.reasoning ?? aiGuessReasoning(m.id))
                                ? Icons.psychology_alt_outlined
                                : Icons.bolt_rounded,
                            size: 18,
                            color: p.muted,
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('ai-remote-add'),
                  onPressed: _picked.isEmpty
                      ? null
                      : () => Navigator.pop(context, _picked),
                  child: Text(
                    _picked.isEmpty ? '勾选要加入的模型' : '加入 ${_picked.length} 个模型',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryEditor extends StatefulWidget {
  const _EntryEditor({required this.entry, required this.provider});
  final AiModelEntry entry;
  final String provider;
  @override
  State<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<_EntryEditor> {
  late final _alias = TextEditingController(text: widget.entry.alias);
  late AiReasoningSetting _reasoning = widget.entry.reasoning;

  @override
  void dispose() {
    _alias.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.entry.id,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('ai-model-alias'),
                controller: _alias,
                maxLength: 40,
                decoration: const InputDecoration(
                  labelText: '别名（可选）',
                  helperText: '在聊天芯片和列表中代替模型 ID 显示',
                ),
              ),
              const SizedBox(height: 8),
              Text('思考深度', style: TextStyle(fontSize: 13, color: p.muted)),
              const SizedBox(height: 6),
              AiReasoningControl(
                provider: widget.provider,
                setting: _reasoning,
                onChanged: (next) async => setState(() => _reasoning = next),
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('ai-model-edit-done'),
                onPressed: () => Navigator.pop(
                  context,
                  widget.entry.copyWith(
                    alias: _alias.text.trim(),
                    reasoning: _reasoning,
                  ),
                ),
                child: const Text('完成'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Quick model switcher for the chat chip: "我的模型" with the active one
/// checked, the default starred, and shortcuts to manage the list or the
/// service. Returns after a switch or when dismissed.
Future<void> showAiModelSwitcher({
  required BuildContext context,
  required Rect anchor,
  required AiController ai,
  required VoidCallback onOpenService,
}) => showAiControlPanel<void>(
  context: context,
  anchor: anchor,
  title: '切换模型',
  builder: (c) => _ModelSwitcher(ai: ai, onOpenService: onOpenService),
);

class _ModelSwitcher extends StatefulWidget {
  const _ModelSwitcher({required this.ai, required this.onOpenService});
  final AiController ai;
  final VoidCallback onOpenService;
  @override
  State<_ModelSwitcher> createState() => _ModelSwitcherState();
}

class _ModelSwitcherState extends State<_ModelSwitcher> {
  String? _switching, _error;

  Future<void> _pick(String id) async {
    setState(() {
      _switching = id;
      _error = null;
    });
    try {
      await widget.ai.selectModel(id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _error = '暂时无法切换，请等待当前回答结束。');
    } finally {
      if (mounted) setState(() => _switching = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final c = widget.ai.personalConnection;
    if (c == null) return const SizedBox.shrink();
    final busy = widget.ai.busy || widget.ai.configuring || _switching != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(c.preset.name, style: TextStyle(fontSize: 12, color: p.muted)),
        const SizedBox(height: 4),
        for (final e in c.models)
          ListTile(
            key: Key('ai-switch-${e.id}'),
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            selected: e.id == c.model,
            leading: _switching == e.id
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    e.id == c.model
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    size: 20,
                  ),
            title: Text(e.label, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              [
                if (e.alias.trim().isNotEmpty) e.id,
                if (c.reasoningSpec.adjustable ||
                    e.reasoning.customJson.isNotEmpty)
                  e.reasoning.labelFor(c.provider),
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: e.id == c.defaultModel
                ? Icon(Icons.star_rounded, size: 18, color: p.primary)
                : null,
            onTap: busy || e.id == c.model ? null : () => _pick(e.id),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              _error!,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        const Divider(height: 16),
        Row(
          children: [
            TextButton.icon(
              key: const Key('ai-switch-manage'),
              onPressed: busy
                  ? null
                  : () {
                      final nav = Navigator.of(context);
                      nav.pop();
                      nav.push(
                        MaterialPageRoute<void>(
                          builder: (_) => AiModelManagerPage(ai: widget.ai),
                        ),
                      );
                    },
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('管理我的模型'),
            ),
            const Spacer(),
            TextButton(
              onPressed: busy
                  ? null
                  : () {
                      Navigator.pop(context);
                      widget.onOpenService();
                    },
              child: const Text('服务设置'),
            ),
          ],
        ),
      ],
    );
  }
}
