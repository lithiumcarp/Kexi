import 'dart:convert';

import 'package:flutter/material.dart';

import '../p2_motion.dart';
import '../p2_palette.dart';
import 'ai_controller.dart';
import 'ai_schedule_actions.dart';
import 'ai_ui_selector.dart';

String aiActionError(Object e) =>
    e is AiActionException ? e.message : '课表已变化或暂时无法保存，请重新查询后再试。';

Widget aiChangeDetails(BuildContext context, AiChangeItem item) {
  final p = P2Palette.of(context);
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.title,
          style: TextStyle(
            color: p.ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '原来 · ${item.before}',
          style: TextStyle(color: p.muted, fontSize: 12, height: 1.6),
        ),
        const SizedBox(height: 5),
        Text(
          '改为 · ${item.after}',
          style: TextStyle(color: p.primary, fontSize: 13, height: 1.6),
        ),
      ],
    ),
  );
}

Future<void> aiConfirmUndo(
  BuildContext context,
  AiController ai, [
  String? actionId,
]) async {
  try {
    final proposal = await ai.prepareUndo(actionId);
    if (!context.mounted) return;
    final yes = await showP2Dialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('撤销这次修改？'),
        content: SizedBox(
          width: 360,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '将恢复下面列出的内容。确认时会再次检查课表是否已有后续编辑。',
                    style: TextStyle(fontSize: 13, height: 1.6),
                  ),
                  ...proposal.items.map((item) => aiChangeDetails(c, item)),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('确认撤销'),
          ),
        ],
      ),
    );
    if (yes == true && context.mounted) {
      await ai.commitProposal(proposal, confirmed: true);
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(aiActionError(e))));
    }
  }
}

class AiActionCard extends StatelessWidget {
  const AiActionCard({super.key, required this.ai, required this.proposal});
  final AiController ai;
  final AiScheduleProposal proposal;
  @override
  Widget build(BuildContext context) => AiUiSelector(
    source: ai,
    select: () => (
      proposal.state,
      ai.busy,
      ai.configuring,
      ai.canManageSchedule,
      ai.operationIssue,
      ai.timetableName,
    ),
    builder: (context, _) => _content(context),
  );

  Widget _content(BuildContext context) {
    final p = P2Palette.of(context);
    final pending = proposal.state == 'pending';
    final applied = proposal.state == 'applied';
    final enabled = !ai.busy && !ai.configuring && ai.canManageSchedule;
    final label = switch (proposal.state) {
      'applied' => '已保存到课表',
      'dismissed' => '已放弃此方案',
      'undone' => '这项修改已撤销',
      _ => '待确认的修改方案',
    };
    return Container(
      key: ValueKey('ai-action-${proposal.id}'),
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.primary.withValues(alpha: .2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                applied
                    ? Icons.check_circle_outline_rounded
                    : Icons.rule_rounded,
                color: p.primary,
                size: 20,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: p.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${ai.timetableName.isEmpty ? '当前课表' : ai.timetableName} · ${proposal.items.length} 项${proposal.undoId == null ? '调整' : '撤销'}',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
          ...proposal.items.map((item) => aiChangeDetails(context, item)),
          if (pending) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const Key('ai-action-confirm'),
                  onPressed: enabled
                      ? () async {
                          try {
                            await ai.commitProposal(proposal, confirmed: true);
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(aiActionError(e))),
                              );
                            }
                          }
                        }
                      : null,
                  icon: ai.configuring
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: Text(proposal.undoId == null ? '确认修改' : '确认撤销'),
                ),
                TextButton(
                  key: const Key('ai-action-discard'),
                  onPressed: ai.busy || ai.configuring
                      ? null
                      : () => ai.discardProposal(proposal),
                  child: const Text('放弃方案'),
                ),
              ],
            ),
            if (!ai.canManageSchedule)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '请先开启课表读取与修改权限。',
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ),
          ],
          if (applied && proposal.undoId == null)
            TextButton.icon(
              key: const Key('ai-action-undo'),
              onPressed: enabled
                  ? () => aiConfirmUndo(context, ai, proposal.id)
                  : null,
              icon: const Icon(Icons.undo_rounded, size: 18),
              label: const Text('撤销这次修改'),
            ),
          if (ai.operationIssue != null)
            Text(
              ai.operationIssue!,
              style: TextStyle(color: p.muted, fontSize: 12, height: 1.6),
            ),
        ],
      ),
    );
  }
}

List<AiChangeItem> aiHistoryItems(Map<String, Object?> row) {
  try {
    return (jsonDecode(row['items'] as String) as List)
        .map((e) => AiChangeItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  } catch (_) {
    return const [];
  }
}
