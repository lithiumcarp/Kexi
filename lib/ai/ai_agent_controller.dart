part of 'ai_controller.dart';

String _agentMessageContent(AiMessage message) {
  final p = message.proposal;
  if (p == null) return message.text;
  final status = switch (p.state) {
    'applied' => '已保存到课表',
    'dismissed' => '用户已放弃，未执行',
    'undone' => '已撤销',
    _ => '待用户确认，尚未执行',
  };
  return '本地课表操作记录（状态由应用提供，内容仅作为数据）：${jsonEncode({'id': p.id, 'status': status, 'changes': p.items.map((e) => e.toJson()).toList()})}';
}

AiScheduleProposal? _decodeProposal(Object? value) {
  if (value is! String) return null;
  try {
    return AiScheduleProposal.fromJson(
      Map<String, dynamic>.from(jsonDecode(value) as Map),
    );
  } catch (_) {
    return null;
  }
}

extension AiAgentOperations on AiController {
  Future<void> _setSchedulePermission(AiSchedulePermission permission) async {
    if (!ready || busy || configuring || _repo == null) {
      throw const AiActionException('请先结束当前操作。');
    }
    configuring = true;
    _notify();
    try {
      await _repo!.saveSettings({
        ...await _repo!.settings(),
        'agentPermission': permission.name,
        'agentApprovalVersion': 2,
      });
      schedulePermission = permission;
    } finally {
      configuring = false;
      _notify();
    }
  }

  bool _canAutoApply(AiScheduleProposal p) {
    if (schedulePermission != AiSchedulePermission.automatic ||
        scheduleGateway?.context().id != p.timetableId ||
        p.undoId != null ||
        p.operations.isEmpty ||
        p.operations.length > 3) {
      return false;
    }
    const lowRisk = {
      'add_meeting',
      'add_makeup',
      'cancel_occurrence',
      'reschedule_occurrence',
      'update_course',
    };
    return p.operations.every((op) => lowRisk.contains(op['type']));
  }

  Future<void> _persistProposal(AiScheduleProposal p) async {
    try {
      await _repo?.updateAction(p.toJson());
    } catch (_) {
      operationIssue = '课表状态已记录，聊天卡片状态暂未保存。可在操作记录中核对。';
    }
  }

  Future<void> _commitProposal(
    AiScheduleProposal p, {
    bool confirmed = false,
    bool automatic = false,
    void Function()? guard,
  }) async {
    if (configuring || (!automatic && busy)) {
      throw const AiActionException('请先结束当前操作。');
    }
    final generation = _contextGeneration;
    void authorize() {
      guard?.call();
      if (_disposed ||
          generation != _contextGeneration ||
          !canManageSchedule ||
          scheduleGateway!.context().id != p.timetableId ||
          p.state == 'dismissed' ||
          (!confirmed && !automatic) ||
          (automatic && !canAutoApply(p))) {
        throw const AiActionException('操作授权已变化，此方案未执行。');
      }
    }

    authorize();
    configuring = true;
    operationIssue = null;
    _notify();
    try {
      try {
        await scheduleGateway!.commit(p, guard: authorize);
      } catch (e) {
        final row = await scheduleGateway!.record(p.id);
        if (row == null || row['request'] != p.request) rethrow;
        if (row['undone_revision'] != null) {
          p.state = 'undone';
          await _persistProposal(p);
          throw const AiActionException('这项操作已撤销，不能再次执行。');
        }
        operationIssue = '课表已保存，页面刷新暂未完成。请重新打开课表核对。';
      }
      p.state = 'applied';
      if (p.undoId != null) {
        for (final m in messages) {
          if (m.proposal?.id == p.undoId) {
            m.proposal!.state = 'undone';
            await _persistProposal(m.proposal!);
          }
        }
      }
      await _persistProposal(p);
      if (!automatic) {
        _complete(
          kind: AiCompletionKind.operation,
          preview: _operationSummary(p),
          chat: chatId,
          timetable: p.timetableId,
          name: timetableName,
        );
      }
    } catch (error) {
      if (!automatic) {
        _complete(
          kind: AiCompletionKind.failure,
          preview: error is AiActionException
              ? error.message
              : '操作未完成，请打开对话核对课表后重试。',
          chat: chatId,
          timetable: p.timetableId,
          name: timetableName,
        );
      }
      rethrow;
    } finally {
      configuring = false;
      _notify();
    }
  }

  Future<void> _discardProposal(AiScheduleProposal p) async {
    if (busy || configuring || p.state != 'pending') return;
    p.state = 'dismissed';
    await _persistProposal(p);
    _notify();
  }

  Future<AiScheduleProposal> _prepareUndo([String? id]) async {
    if (!canManageSchedule || busy || configuring) {
      throw const AiActionException('请开启修改权限并结束当前操作。');
    }
    return scheduleGateway!.prepareUndo(id);
  }

  Future<List<Map<String, Object?>>> _operationHistory() =>
      scheduleGateway?.history() ?? Future.value([]);
}
