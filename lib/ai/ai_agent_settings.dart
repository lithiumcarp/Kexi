import 'package:flutter/material.dart';

import '../p2_palette.dart';
import '../p2_visual.dart';
import 'ai_controller.dart';
import 'ai_schedule_actions.dart';
import 'ai_action_card.dart';

String aiPermissionLabel(AiSchedulePermission p) => switch (p) {
  AiSchedulePermission.readOnly => '需我允许',
  AiSchedulePermission.confirm => '需我允许',
  AiSchedulePermission.automatic => '自动审批',
};

class AiAgentSettingsPage extends StatelessWidget {
  const AiAgentSettingsPage({super.key, required this.ai});
  final AiController ai;
  Future<void> _set(
    BuildContext context,
    AiSchedulePermission permission,
  ) async {
    try {
      await ai.setSchedulePermission(permission);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(aiActionError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: ai,
    builder: (context, _) => P2BrandedScaffold(
      title: '本地化操作',
      onBack: () => Navigator.pop(context),
      body: P2PageList(
        padding: const EdgeInsets.fromLTRB(18, 90, 18, 32),
        children: [
          const P2PageIntro(
            eyebrow: '由你掌控',
            title: '本地化操作',
            description: '让助手整理安排，决定每次修改如何生效。',
          ),
          const SizedBox(height: 20),
          _AgentSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '操作权限',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                for (final p in const [
                  AiSchedulePermission.confirm,
                  AiSchedulePermission.automatic,
                ])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(aiPermissionLabel(p)),
                    subtitle: Text(switch (p) {
                      AiSchedulePermission.readOnly => '编辑相关内容时始终询问',
                      AiSchedulePermission.confirm => '编辑相关内容时始终询问',
                      AiSchedulePermission.automatic => '仅对检测到有风险操作询问批准',
                    }),
                    trailing: Icon(
                      ai.schedulePermission == p
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      color: P2Palette.of(context).primary,
                    ),
                    onTap: !ai.ready || ai.busy || ai.configuring
                        ? null
                        : () => _set(context, p),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _AgentSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history_rounded),
                  title: const Text('操作记录与撤销'),
                  subtitle: const Text('查看本课表最近50次已保存修改'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => AiAgentHistoryPage(ai: ai),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '关闭课表读取或撤回联网同意后，助手不能提交修改。预览有效期为30分钟；课表发生变化时需要重新生成。',
                  style: TextStyle(
                    color: P2Palette.of(context).muted,
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '完整备份与操作日志保存在本机。聊天中的方案摘要会随对话发送给当前模型。只有最新且之后没有编辑的修改能直接撤销。',
                  style: TextStyle(
                    color: P2Palette.of(context).muted,
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class AiAgentHistoryPage extends StatefulWidget {
  const AiAgentHistoryPage({super.key, required this.ai});
  final AiController ai;
  @override
  State<AiAgentHistoryPage> createState() => _AiAgentHistoryPageState();
}

class _AiAgentHistoryPageState extends State<AiAgentHistoryPage> {
  late Future<List<Map<String, Object?>>> rows = widget.ai.operationHistory();
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.ai,
    builder: (context, _) => P2BrandedScaffold(
      title: '操作记录',
      onBack: () => Navigator.pop(context),
      body: P2PageList(
        padding: const EdgeInsets.fromLTRB(18, 90, 18, 32),
        children: [
          const P2PageIntro(
            eyebrow: '本机记录',
            title: '操作记录',
            description: '每次保存都有据可查。',
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  setState(() => rows = widget.ai.operationHistory()),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('刷新记录'),
            ),
          ),
          FutureBuilder<List<Map<String, Object?>>>(
            future: rows,
            builder: (context, snapshot) {
              if (snapshot.hasError) return const Text('暂时无法读取操作记录，请重试。');
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.data!.isEmpty) {
                return const _AgentSection(child: Text('还没有已保存的助手修改。'));
              }
              return Column(
                children: [
                  for (final row in snapshot.data!)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: _AgentSection(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row['undo_id'] != null
                                  ? '撤销操作'
                                  : row['undone_revision'] != null
                                  ? '修改已撤销'
                                  : '修改已保存',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              DateTime.fromMillisecondsSinceEpoch(
                                row['created_ms'] as int,
                              ).toString().substring(0, 16),
                              style: TextStyle(
                                color: P2Palette.of(context).muted,
                                fontSize: 12,
                              ),
                            ),
                            ...aiHistoryItems(row)
                                .map((e) => aiChangeDetails(context, e)),
                            if (row['undo_id'] == null &&
                                row['undone_revision'] == null &&
                                row['after_revision'] ==
                                    widget.ai.scheduleGateway
                                        ?.context()
                                        .snapshot
                                        .revision)
                              TextButton.icon(
                                onPressed:
                                    widget.ai.busy ||
                                        widget.ai.configuring ||
                                        !widget.ai.canManageSchedule
                                    ? null
                                    : () async {
                                        await aiConfirmUndo(
                                          context,
                                          widget.ai,
                                          row['id'] as String,
                                        );
                                        if (mounted) {
                                          setState(
                                            () => rows = widget.ai
                                                .operationHistory(),
                                          );
                                        }
                                      },
                                icon: const Icon(Icons.undo_rounded),
                                label: const Text('撤销这次修改'),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

class _AgentSection extends StatelessWidget {
  const _AgentSection({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => P2FormSection(
    child: Material(type: MaterialType.transparency, child: child),
  );
}
