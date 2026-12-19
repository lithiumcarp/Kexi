import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_advanced_settings.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_settings_page.dart';
import 'package:ruqiclass_p0/p2_palette.dart';
import 'package:ruqiclass_p0/p2_visual.dart';

// UI tests do not open a database, load credentials, or send a request.
class SettingsController extends AiController {
  SettingsController() {
    ready = true;
    consent = true;
    requestCount = 7;
    reportedTokens = 1234;
  }
  int refreshes = 0, clears = 0, recoveries = 0;
  @override
  Future<void> selectPreset(AiPreset preset) async {
    builtInModel = preset.model;
    effort = preset.effort;
    notifyListeners();
  }

  @override
  Future<void> refreshBudget() async {
    refreshes++;
    notifyListeners();
  }

  @override
  Future<void> clearHistory() async {
    clears++;
    notifyListeners();
  }

  @override
  Future<void> recoverCredentials() async {
    recoveries++;
    credentialError = false;
    ready = true;
    notifyListeners();
  }

  @override
  Future<void> configure({
    bool? consent,
    bool? enabled,
    bool? readSchedule,
    bool? right,
    double? orbFraction,
    AiOrbLongPressAction? orbLongPressAction,
    AiEffort? effort,
  }) async {
    this.consent = consent ?? this.consent;
    this.enabled = enabled ?? this.enabled;
    this.readSchedule = readSchedule ?? this.readSchedule;
    this.right = right ?? this.right;
    this.orbFraction = orbFraction ?? this.orbFraction;
    this.orbLongPressAction = orbLongPressAction ?? this.orbLongPressAction;
    this.effort = effort ?? this.effort;
    notifyListeners();
  }
}

Future<void> mount(
  WidgetTester t,
  SettingsController ai, {
  double scale = 1,
  Brightness brightness = Brightness.light,
}) async {
  final palette = P2Palette(
    seed: const Color(p2DefaultSeed),
    brightness: brightness,
  );
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData(colorScheme: palette.scheme, extensions: [palette]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: AiSettingsPage(ai: ai),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> reveal(WidgetTester t, Finder finder) async {
  t.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
  await t.pumpAndSettle();
  await t.scrollUntilVisible(
    finder,
    280,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 50,
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('advanced entry observes ready busy and configuring guards', (
    t,
  ) async {
    final ai = SettingsController();
    addTearDown(ai.dispose);
    await mount(t, ai);
    for (final state in ['loading', 'busy', 'saving', 'ready']) {
      ai.ready = state != 'loading';
      ai.busy = state == 'busy';
      ai.configuring = state == 'saving';
      ai.notifyListeners();
      await t.pumpAndSettle();
      // R12 BYO: the provider entry replaced the hosted "高级设置" entry.
      await reveal(t, find.byKey(const Key('ai-provider-entry')));
      final tile = t.widget<ListTile>(
        find.byKey(const Key('ai-provider-entry')),
      );
      expect(tile.onTap != null, state == 'ready', reason: state);
    }
    await t.tap(find.byKey(const Key('ai-provider-entry')));
    await t.pumpAndSettle();
    expect(find.byType(AiAdvancedSettingsPage), findsOneWidget);
    expect(find.byKey(const Key('ai-own-endpoint')), findsOneWidget);
  });

  testWidgets('effort setting is per connected model', skip: true, // R12c: superseded by r12c_ai_reasoning_test (per-provider reasoning, unclipped text roll)
 (t) async {
    // R12 BYO: depth is chosen for the user's own model, not hosted presets.
    final ai = SettingsController()
      ..personalConnection = AiConnection.custom(
        endpoint: 'https://api.deepseek.com',
        model: 'deepseek-chat',
        provider: 'deepseek',
      )
      ..usePersonal = true;
    addTearDown(ai.dispose);
    await mount(t, ai);
    await reveal(t, find.text('思考深度'));
    await t.tap(find.text('思考深度'));
    await t.pumpAndSettle();
    await t.tap(find.text('深度').last);
    await t.pumpAndSettle();
    expect(ai.effort, AiEffort.high);
  });

  testWidgets(
    'settings group controls with P2 cards and hide operator details',
    (t) async {
      final ai = SettingsController();
      addTearDown(ai.dispose);
      await mount(t, ai);
      expect(find.byType(P2PageList), findsOneWidget);
      expect(find.text('入口与语音'), findsOneWidget);
      await reveal(t, find.text('连接我的模型服务'));
      expect(
        find.ancestor(
          of: find.text('连接我的模型服务'),
          matching: find.byType(P2FormSection),
        ),
        findsOneWidget,
      );
      expect(find.text('模型连接'), findsNothing);
      expect(find.textContaining('ai-pixel.online'), findsNothing);
      // Hosted "高级设置" is gone in bring-your-own mode.
      expect(find.text('高级设置'), findsNothing);
      expect(find.text('今日剩余额度'), findsNothing);
    },
  );

  testWidgets('personal API shows its statistics without shared quota caps', (
    t,
  ) async {
    final ai = SettingsController()
      ..personalConnection = AiConnection.custom(
        endpoint: 'https://example.com/v1',
        model: 'own-model',
      )
      ..usePersonal = true
      ..spent = 9999999999
      ..weekSpent = 9999999999;
    addTearDown(ai.dispose);
    await mount(t, ai);
    await reveal(t, find.textContaining('7 次请求'));
    expect(find.textContaining('1234 tokens'), findsOneWidget);
    expect(find.text('今日剩余额度'), findsNothing);
    expect(find.text('本周剩余额度'), findsNothing);
    expect(find.textContaining('0.00%'), findsNothing);
    expect(find.textContaining('own-model'), findsOneWidget);
  });

  testWidgets('320 width at large text preserves all settings controls', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final ai = SettingsController();
    addTearDown(ai.dispose);
    await mount(t, ai, scale: 1.8, brightness: Brightness.dark);
    expect(t.takeException(), isNull);
    await reveal(t, find.text('显示悬浮入口'));
    await t.tap(find.text('显示悬浮入口'));
    await t.pumpAndSettle();
    expect(ai.enabled, isFalse);
    await reveal(t, find.byKey(const Key('ai-position-entry')));
    await t.tap(find.byKey(const Key('ai-position-entry')));
    await t.pumpAndSettle();
    await reveal(t, find.text('靠左'));
    await t.tap(find.text('靠左'));
    await t.pumpAndSettle();
    expect(ai.right, isFalse);
    Navigator.of(t.element(find.text('靠左'))).pop();
    await t.pumpAndSettle();
    await reveal(t, find.text('允许读取当前课表'));
    await t.tap(find.text('允许读取当前课表'));
    await t.pumpAndSettle();
    expect(ai.readSchedule, isFalse);
    await reveal(t, find.text('撤回联网使用同意'));
    await t.tap(find.text('撤回联网使用同意'));
    await t.pumpAndSettle();
    expect(ai.consent, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('clearing history and unreadable credentials need confirmation', (
    t,
  ) async {
    final ai = SettingsController()..credentialError = true;
    addTearDown(ai.dispose);
    await mount(t, ai);
    await reveal(t, find.text('移除无法读取的个人凭证'));
    await t.tap(find.text('移除无法读取的个人凭证'));
    await t.pumpAndSettle();
    expect(ai.recoveries, 0);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(ai.recoveries, 0);
    await t.tap(find.text('移除无法读取的个人凭证'));
    await t.pumpAndSettle();
    await t.tap(find.text('移除'));
    await t.pumpAndSettle();
    expect(ai.recoveries, 1);
    await reveal(t, find.text('清除聊天记录'));
    await t.tap(find.text('清除聊天记录'));
    await t.pumpAndSettle();
    expect(ai.clears, 0);
    await t.tap(find.text('清除'));
    await t.pumpAndSettle();
    expect(ai.clears, 1);
  });
}
