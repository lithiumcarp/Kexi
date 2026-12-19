import '../p2_motion.dart';

import 'package:flutter/material.dart';

import '../p2_palette.dart';
import '../p2_visual.dart';
import 'ai_advanced_settings.dart';
import 'ai_budget.dart';
import 'ai_controller.dart';
import 'ai_controls.dart';
import 'ai_model_manager.dart';
import 'ai_agent_settings.dart';
import '../p2_popup.dart';
import 'ai_orb_position_page.dart';

class AiSettingsPage extends StatelessWidget {
  const AiSettingsPage({super.key, required this.ai});
  final AiController ai;

  bool get _editable => ai.ready && !ai.busy && !ai.configuring;

  Future<void> _save(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('设置未保存，请稍后重试。')));
      }
    }
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String description,
    required String action,
  }) async =>
      await showP2Dialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(description),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Widget _section(BuildContext context, String title, List<Widget> children) =>
      P2FormSection(
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: P2Palette.of(context).ink,
                ),
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      );

  Widget _divider(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Divider(height: 1, color: P2Palette.of(context).line),
  );

  Widget _description(BuildContext context, String text) => Text(
    text,
    style: TextStyle(
      fontSize: 13,
      height: 1.6,
      color: P2Palette.of(context).muted,
    ),
  );

  Widget _quota(BuildContext context) {
    final p = P2Palette.of(context);
    final clock = AiQuotaClock(ai.quotaNow, effectiveDay: ai.budgetDay);
    Widget quota(
      String label,
      String percent,
      String reset,
      Key key, {
      bool prominent = true,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(
          percent,
          key: key,
          style: TextStyle(
            fontSize: prominent ? 28 : 20,
            fontWeight: FontWeight.w700,
            color: p.primary,
          ),
        ),
        const SizedBox(height: 4),
        _description(context, '恢复计时 · $reset'),
      ],
    );
    if (ai.usePersonal) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '个人 API · 不受共享额度限制',
            style: TextStyle(
              color: p.primary,
              fontWeight: FontWeight.w600,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          _description(context, '用量按当前个人 API 单独记录，费用与可用额度以你的平台为准。'),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        quota(
          '今日剩余额度',
          aiPercent(ai.remaining, aiBudgetNanos),
          clock.dailyText,
          const Key('ai-settings-daily-percent'),
        ),
        const SizedBox(height: 18),
        quota(
          '本周剩余额度',
          aiPercent(ai.weekRemaining, aiWeeklyBudgetNanos),
          clock.weeklyText,
          const Key('ai-settings-weekly-percent'),
          prominent: false,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: ai,
    builder: (context, _) => P2BrandedScaffold(
      title: 'AI助手设置',
      onBack: () => Navigator.pop(context),
      body: P2PageList(
        padding: const EdgeInsets.fromLTRB(18, 90, 18, 32),
        children: [
          const P2PageIntro(eyebrow: '可选的联网助手', title: 'AI助手设置'),
          const SizedBox(height: 18),
          if (!ai.ready || ai.credentialError) ...[
            _section(context, '设置状态', [
              if (!ai.ready) _description(context, ai.loadError ?? '正在读取助手设置…'),
              if (ai.credentialError)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('重新读取个人配置'),
                  subtitle: const Text('重试本机加密存储，保留现有凭证。'),
                  trailing: const Icon(Icons.refresh_rounded),
                  onTap: ai.busy || ai.configuring
                      ? null
                      : () => _save(context, ai.load),
                ),
              if (ai.credentialError)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('移除无法读取的个人凭证'),
                  subtitle: const Text('恢复默认连接，保留课表、聊天与已用额度。'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: ai.busy || ai.configuring
                      ? null
                      : () async {
                          final yes = await _confirm(
                            context,
                            title: '移除个人连接凭证？',
                            description: '只清除加密的端点和密钥，需重新填写；课表、聊天和额度不会删除。',
                            action: '移除',
                          );
                          if (yes &&
                              context.mounted &&
                              !ai.busy &&
                              !ai.configuring) {
                            await _save(context, ai.recoverCredentials);
                          }
                        },
                ),
            ]),
            const SizedBox(height: 18),
          ],
          _section(context, '入口与语音', [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('显示悬浮入口'),
              value: ai.enabled,
              onChanged: _editable
                  ? (v) => _save(context, () => ai.configure(enabled: v))
                  : null,
            ),
            _divider(context),
            P2DropdownField<AiOrbLongPressAction>(
              key: const Key('ai-long-press-action'),
              initialValue: ai.orbLongPressAction,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '长按悬浮球'),
              items: [
                for (final action in AiOrbLongPressAction.values)
                  DropdownMenuItem(value: action, child: Text(action.label)),
              ],
              onChanged: _editable
                  ? (value) {
                      if (value != null) {
                        _save(
                          context,
                          () => ai.configure(orbLongPressAction: value),
                        );
                      }
                    }
                  : null,
            ),
            const SizedBox(height: 8),
            _description(
              context,
              ai.orbLongPressAction == AiOrbLongPressAction.move
                  ? '长按后拖动悬浮球；单击打开完整助手。'
                  : ai.byoOnly && ai.dashScopeKey.isEmpty
                  ? '长按后按住说话，松手发送，上滑取消；单次最多30秒。未连接百炼时使用手机自带的语音识别，位置可在下方预览中调整。'
                  : '长按后按住说话，松手发送，上滑取消；单次最多30秒。语音通过阿里云百炼识别，位置可在下方预览中调整。',
            ),
            if (ai.voiceConsent)
              TextButton.icon(
                onPressed: _editable
                    ? () => _save(context, () => ai.setVoiceConsent(false))
                    : null,
                icon: const Icon(Icons.mic_off_outlined, size: 18),
                label: const Text('撤销语音识别授权'),
              ),
            ListTile(
              key: const Key('ai-position-entry'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.open_with_rounded),
              title: const Text('助手位置调节'),
              subtitle: Text('靠${ai.right ? '右' : '左'}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _editable
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => AiOrbPositionPage(ai: ai),
                      ),
                    )
                  : null,
            ),
          ]),
          const SizedBox(height: 18),
          if (ai.byoOnly) ...[
            _section(context, '模型服务', [
              ListTile(
                key: const Key('ai-provider-entry'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  ai.needsProvider
                      ? Icons.add_link_rounded
                      : Icons.cloud_done_outlined,
                ),
                title: Text(
                  ai.needsProvider ? '连接我的模型服务' : ai.connection.preset.name,
                ),
                subtitle: Text(
                  ai.needsProvider
                      ? '支持 DeepSeek、百炼、Kimi、智谱、OpenAI、Gemini 等'
                      : '${ai.connection.model} · ${ai.connection.host}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: !_editable
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => AiAdvancedSettingsPage(ai: ai),
                        ),
                      ),
              ),
              if (!ai.needsProvider) ...[
                _divider(context),
                ListTile(
                  key: const Key('ai-my-models-entry'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('我的模型'),
                  subtitle: Text(
                    (ai.personalConnection?.models.length ?? 1) <= 1
                        ? '添加多个模型，分别设置别名与思考深度'
                        : '${ai.personalConnection!.models.length} 个 · 默认 '
                              '${ai.personalConnection!.models.where((e) => e.id == ai.personalConnection!.defaultModel).firstOrNull?.label ?? ''}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: !_editable
                      ? null
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => AiModelManagerPage(ai: ai),
                          ),
                        ),
                ),
                _divider(context),
                Builder(
                  builder: (tileContext) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('思考深度'),
                    subtitle: Text(
                      '${ai.connection.reasoningSpec.adjustable ? ai.reasoning.labelFor(ai.connection.provider) : '模型默认（未核实参数，可用自定义）'} · 只对当前模型生效',
                    ),
                    trailing: AiEffortGlyph(effort: ai.effort),
                    onTap: !_editable
                        ? null
                        : () async {
                            final box =
                                tileContext.findRenderObject()! as RenderBox;
                            await showAiEffortPicker(
                              context: context,
                              anchor: box.localToGlobal(Offset.zero) & box.size,
                              selected: ai.effort,
                              connection: ai.connection,
                              onPresetChanged: ai.selectPreset,
                              onEffortChanged: (value) =>
                                  ai.configure(effort: value),
                              onReasoningChanged: ai.setReasoning,
                            );
                          },
                  ),
                ),
              ],
              if (!ai.needsProvider) ...[
                _divider(context),
                _description(
                  context,
                  '今日 ${ai.requestCount} 次请求 · ${ai.reportedTokens} tokens。费用由你的服务商账户结算。',
                ),
              ],
            ]),
            const SizedBox(height: 18),
          ] else ...[
            _section(context, '模型与额度', [
              Builder(
                builder: (tileContext) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('模型选择器'),
                  subtitle: Text(
                    '当前：${ai.connection.displayName} · ${ai.selectionLabel}',
                  ),
                  trailing: AiEffortGlyph(
                    effort: ai.effort,
                    preset: ai.usePersonal ? null : ai.preset,
                  ),
                  onTap: !_editable
                      ? null
                      : () async {
                          final box =
                              tileContext.findRenderObject()! as RenderBox;
                          await showAiEffortPicker(
                            context: context,
                            anchor: box.localToGlobal(Offset.zero) & box.size,
                            selected: ai.effort,
                            connection: ai.connection,
                            onPresetChanged: ai.selectPreset,
                            onEffortChanged: (value) =>
                                ai.configure(effort: value),
                            onReasoningChanged: ai.setReasoning,
                          );
                        },
                ),
              ),
              _divider(context),
              _quota(context),
              _divider(context),
              const Text('今日用量', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _description(
                context,
                '请求 ${ai.requestCount} 次 · 已报告 ${ai.reportedTokens} tokens',
              ),
              if (!ai.usePersonal && ai.pendingNanos > 0) ...[
                const SizedBox(height: 6),
                _description(context, '部分请求未返回用量，仍按保守上限计入；本地无法核实服务端账单。'),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Tooltip(
                  message: '刷新用量',
                  child: TextButton.icon(
                    onPressed: _editable
                        ? () => _save(context, ai.refreshBudget)
                        : null,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('刷新用量'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 18),
          ],
          _section(context, '助手权限', [
            ListTile(
              key: const Key('ai-agent-settings-entry'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.edit_calendar_rounded),
              title: const Text('助手操作课表'),
              subtitle: Text(aiPermissionLabel(ai.schedulePermission)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: !_editable
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => AiAgentSettingsPage(ai: ai),
                      ),
                    ),
            ),
          ]),
          const SizedBox(height: 18),
          if (!ai.byoOnly)
            _section(context, '高级连接', [
              ListTile(
                key: const Key('ai-advanced-entry'),
                contentPadding: EdgeInsets.zero,
                title: const Text('高级设置'),
                subtitle: const Text('个人 API'),
                leading: const Icon(Icons.tune_rounded),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: !_editable
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => AiAdvancedSettingsPage(ai: ai),
                        ),
                      ),
              ),
            ]),
          if (!ai.byoOnly) const SizedBox(height: 18),
          _section(context, '隐私与记录', [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('允许读取当前课表'),
              subtitle: const Text(
                '仅在发送相关问题时查询。关闭后不再查询；当前聊天历史仍会发送，需要独立聊天时可新建对话。',
              ),
              value: ai.readSchedule,
              onChanged: _editable
                  ? (v) => _save(context, () => ai.configure(readSchedule: v))
                  : null,
            ),
            _divider(context),
            _description(context, 'AI需要联网。发送的问题、必要上下文和授权查询的课程将交给模型平台处理。'),
            const SizedBox(height: 10),
            _description(
              context,
              ai.byoOnly
                  ? '聊天保存在本机，不进入课表CSV或系统备份。'
                  : '聊天保存在本机，不进入课表CSV或系统备份。共享额度是本地使用限制，并非平台账单的硬上限。',
            ),
            const SizedBox(height: 10),
            _description(context, ai.consent ? '已同意联网使用' : '首次发送时确认联网使用'),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _editable && ai.consent
                    ? () => _save(context, () => ai.configure(consent: false))
                    : null,
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('撤回联网使用同意'),
              ),
            ),
            _divider(context),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('清除聊天记录'),
              subtitle: const Text('清除所有课表的对话，保留额度、课表与课程'),
              leading: const Icon(Icons.delete_outline_rounded),
              onTap: !_editable
                  ? null
                  : () async {
                      final yes = await _confirm(
                        context,
                        title: '清除所有聊天记录？',
                        description: '此操作不会删除课程或重置额度。',
                        action: '清除',
                      );
                      if (yes && context.mounted && _editable) {
                        await _save(context, ai.clearHistory);
                      }
                    },
            ),
          ]),
        ],
      ),
    ),
  );
}
