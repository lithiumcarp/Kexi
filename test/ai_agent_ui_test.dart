import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_action_card.dart';
import 'package:ruqiclass_p0/ai/ai_agent_settings.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_schedule_actions.dart';
import 'package:ruqiclass_p0/ai/ai_page.dart';
import 'package:ruqiclass_p0/ai/ai_context.dart';

import 'ai_agent_actions_test.dart' show agentSample;

class UiAgent extends AiController {
  UiAgent() {
    ready = true;
    consent = true;
    timetableName = '测试课表';
  }
  int writes = 0;
  @override
  bool get canManageSchedule =>
      consent && schedulePermission != AiSchedulePermission.readOnly;
  @override
  Future<void> commitProposal(
    AiScheduleProposal p, {
    bool confirmed = false,
    bool automatic = false,
    void Function()? guard,
  }) async {
    if (confirmed) {
      writes++;
      p.state = 'applied';
      notifyListeners();
    }
  }

  @override
  Future<void> setSchedulePermission(AiSchedulePermission permission) async {
    schedulePermission = permission;
    notifyListeners();
  }
}

AiScheduleProposal proposal() => AiScheduleProposal(
  id: 'ui',
  timetableId: 'default',
  revision: 1,
  operations: [
    {'type': 'update_course', 'course_id': 'c'},
  ],
  items: [
    const AiChangeItem(
      '课程默认地点',
      '经济数学 · 7号楼 A101',
      '经济数学 · 7号楼 A502，其他信息保持原有设置',
    ),
  ],
  createdMillis: DateTime.now().millisecondsSinceEpoch,
);

void main() {
  testWidgets(
    'action card shows before/after and explicit confirmation at narrow large text',
    (t) async {
      t.view.physicalSize = const Size(320, 720);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final ai = UiAgent();
      addTearDown(ai.dispose);
      final p = proposal();
      await t.pumpWidget(
        MaterialApp(
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
              textScaler: const TextScaler.linear(1.8),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiActionCard(ai: ai, proposal: p),
            ),
          ),
        ),
      );
      expect(find.textContaining('A101'), findsOneWidget);
      expect(find.textContaining('A502'), findsOneWidget);
      expect(ai.writes, 0);
      await t.ensureVisible(find.byKey(const Key('ai-action-confirm')));
      await t.tap(find.byKey(const Key('ai-action-confirm')));
      await t.pump();
      expect(ai.writes, 1);
      expect(find.text('已保存到课表'), findsOneWidget);
      expect(find.byKey(const Key('ai-action-confirm')), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('real chat action card updates after confirmation', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final ai = UiAgent();
    addTearDown(ai.dispose);
    final p = proposal();
    ai.messages.add(AiMessage('assistant', '请核对方案。', proposal: p));
    await t.pumpWidget(
      MaterialApp(
        home: AiPage(
          ai: ai,
          contextProvider: () =>
              AiScheduleContext(agentSample(), 'default', '测试课表'),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('ai-action-confirm')));
    await t.tap(find.byKey(const Key('ai-action-confirm')));
    await t.pumpAndSettle();
    expect(ai.writes, 1);
    expect(find.text('已保存到课表'), findsOneWidget);
    expect(find.byKey(const Key('ai-action-confirm')), findsNothing);
    expect(find.byKey(const Key('ai-action-undo')), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'read-only disables write button and permissions page has all modes',
    (t) async {
      final ai = UiAgent()..schedulePermission = AiSchedulePermission.readOnly;
      addTearDown(ai.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AiActionCard(ai: ai, proposal: proposal()),
          ),
        ),
      );
      final button = t.widget<FilledButton>(
        find.byKey(const Key('ai-action-confirm')),
      );
      expect(button.onPressed, isNull);
      await t.pumpWidget(MaterialApp(home: AiAgentSettingsPage(ai: ai)));
      await t.pump();
      expect(find.text('仅查询'), findsNothing);
      expect(find.text('需我允许'), findsOneWidget);
      expect(find.text('自动审批'), findsOneWidget);
      expect(find.text('编辑相关内容时始终询问'), findsOneWidget);
      expect(find.text('仅对检测到有风险操作询问批准'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
