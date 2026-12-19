import 'dart:convert';
import 'dart:math';

import '../data/sqlite_schedule_repository.dart';
import 'ai_context.dart';
import 'ai_schedule_actions.dart';

class AiScheduleGateway {
  AiScheduleGateway({
    required this.repository,
    required this.context,
    required this.onCommitted,
  });
  final SqliteScheduleRepository repository;
  final AiScheduleContext Function() context;
  final Future<void> Function() onCommitted;
  String newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${Random.secure().nextInt(0x7fffffff).toRadixString(36)}';
  Future<AiScheduleProposal> prepare(
    List<Map<String, dynamic>> operations,
  ) async {
    final c = context();
    final state = await repository.loadState();
    if (state.activeId != c.id ||
        state.snapshot.revision != c.snapshot.revision) {
      throw const AiActionException('课表已变化，请重新查询后生成方案。');
    }
    final id = newId();
    final draft = AiScheduleActions.preview(c.snapshot, operations, id);
    return AiScheduleProposal(
      id: id,
      timetableId: c.id,
      revision: c.snapshot.revision,
      operations: List.unmodifiable(
        operations.map((e) => Map<String, dynamic>.unmodifiable(e)),
      ),
      items: draft.items,
      createdMillis: DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<AiScheduleProposal> prepareUndo([String? actionId]) async {
    final c = context();
    final history = await repository.agentHistory(c.id);
    final rows = history
        .where(
          (r) =>
              r['undo_id'] == null &&
              r['undone_revision'] == null &&
              r['after_revision'] == c.snapshot.revision &&
              (actionId == null || r['id'] == actionId),
        )
        .toList();
    if (rows.length != 1) {
      throw const AiActionException('没有可直接撤销的操作。若之后已有编辑，请按具体课程重新调整。');
    }
    final record = rows.single;
    await repository.agentUndoDraft(
      record['id'] as String,
      c.id,
      c.snapshot.revision,
    );
    final old = (jsonDecode(record['items'] as String) as List)
        .map((e) => AiChangeItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return AiScheduleProposal(
      id: newId(),
      timetableId: c.id,
      revision: c.snapshot.revision,
      operations: const [],
      items: [
        for (final item in old)
          AiChangeItem('撤销 · ${item.title}', item.after, item.before),
      ],
      createdMillis: DateTime.now().millisecondsSinceEpoch,
      undoId: record['id'] as String,
    );
  }

  Future<Map<String, Object?>?> record(String id) => repository.agentRecord(id);
  Future<List<Map<String, Object?>>> history() =>
      repository.agentHistory(context().id);

  Future<void> commit(AiScheduleProposal p, {void Function()? guard}) async {
    final c = context();
    if (c.id != p.timetableId) throw const AiActionException('课表已切换，此方案未执行。');
    final prior = await record(p.id);
    if (prior != null) {
      if (prior['timetable_id'] != p.timetableId ||
          prior['request'] != p.request) {
        throw const AiActionException('操作记录不匹配。');
      }
      if (prior['undone_revision'] != null) {
        throw const AiActionException('这项操作已撤销，不能重复执行。');
      }
      return;
    }
    final age = DateTime.now().millisecondsSinceEpoch - p.createdMillis;
    if (age < 0 || age > 30 * 60 * 1000) {
      throw const AiActionException('方案已过期，请重新生成以核对当前课表。');
    }
    if (c.snapshot.revision != p.revision) {
      throw const AiActionException('预览之后课表已变化，请重新生成方案。');
    }
    final draft = p.undoId == null
        ? AiScheduleActions.preview(c.snapshot, p.operations, p.id).snapshot
        : await repository.agentUndoDraft(p.undoId!, p.timetableId, p.revision);
    guard?.call();
    await repository.saveAgent(
      draft,
      timetableId: p.timetableId,
      actionId: p.id,
      request: p.request,
      items: p.items.map((e) => e.toJson()).toList(),
      undoId: p.undoId,
      beforeWrite: guard,
    );
    // The journal is authoritative if the UI refresh itself fails after commit.
    await onCommitted();
  }
}
