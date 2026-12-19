import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_visual.dart';
import 'package:ruqiclass_p0/ai/ai_ui_widgets.dart';
import 'package:ruqiclass_p0/ai/ai_ui_protocol.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/local_reminders.dart';

void main() {
  testWidgets(
    'reviewed reminder diagnostics never hide a denied notification permission',
    (t) async {
      final store = P2Store()
        ..snapshot = ScheduleSnapshot()
        ..preferences = const LocalPreferences(remindersEnabled: true)
        ..reminderStatus = const ReminderStatus({
          'supported': true,
          'sourceValid': true,
          'notificationsAllowed': false,
          'checkNeeded': false,
        });
      addTearDown(store.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: P2SettingsPage(store: store, openPage: (_) async {}),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('未允许通知'), findsOneWidget);
      expect(find.text('已开启'), findsNothing);
    },
  );
  testWidgets('material help respects reduced animations', (t) async {
    final store = P2Store()
      ..preferences = const LocalPreferences(reduceMotion: true);
    addTearDown(store.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: P2MaterialSettingsPage(store: store),
        ),
      ),
    );
    final help = t.widget<ExpansionTile>(find.byType(ExpansionTile));
    expect(help.expansionAnimationStyle?.duration, Duration.zero);
  });
  for (final dark in [false, true]) {
    testWidgets(
      'long settings values stay readable at 320dp and 2x text, dark=$dark',
      (t) async {
        t.view.physicalSize = const Size(320, 700);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        var opened = false;
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              brightness: dark ? Brightness.dark : Brightness.light,
            ),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(
                body: P2SettingsRow(
                  key: const Key('long-row'),
                  title: '学校作息',
                  value: '上午、下午和晚间共 12 个课时',
                  icon: Icons.schedule,
                  onTap: () => opened = true,
                ),
              ),
            ),
          ),
        );
        expect(t.takeException(), isNull);
        expect(find.text('上午、下午和晚间共 12 个课时'), findsOneWidget);
        final title = t.getRect(find.text('学校作息'));
        final value = t.getRect(find.text('上午、下午和晚间共 12 个课时'));
        expect(value.top, greaterThanOrEqualTo(title.bottom));
        expect(value.right, lessThanOrEqualTo(320));
        expect(
          t.getSize(find.byKey(const Key('long-row'))).height,
          greaterThanOrEqualTo(48),
        );
        await t.tap(find.text('学校作息'));
        expect(opened, isTrue);
      },
    );
  }
  testWidgets(
    'UI metadata is quiet while meaningful answer and readable copy remain',
    (t) async {
      final generic = AiUiNode('card', '解答要点', '要点解读', {
        'body': '明天 08:00 在 A505 上课。',
      }, 'a');
      final meaningful = AiUiNode('card', '考试地点', '请提前十分钟到场', {
        'body': '地点：综合楼 302。',
      }, 'b');
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AiUiSurface(node: generic),
                AiUiSurface(node: meaningful),
              ],
            ),
          ),
        ),
      );
      expect(find.text('解答要点'), findsNothing);
      expect(find.text('要点解读'), findsNothing);
      expect(find.text('考试地点'), findsOneWidget);
      expect(find.text('请提前十分钟到场'), findsOneWidget);
      expect(
        find.textContaining('明天 08:00', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('综合楼 302', findRichText: true),
        findsOneWidget,
      );
      expect(generic.plainText, contains('明天 08:00 在 A505 上课。'));
      expect(meaningful.plainText, contains('请提前十分钟到场'));
    },
  );
  testWidgets(
    'a navigation row with no description does not reserve a second text line',
    (t) async {
      var opened = false;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                P2SettingsRow(
                  key: const Key('row'),
                  title: '课程管理',
                  subtitle: '',
                  icon: Icons.book_outlined,
                  onTap: () => opened = true,
                ),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final rect = t.getRect(find.byKey(const Key('row')));
      expect(rect.height, inInclusiveRange(48, 64));
      await t.tap(find.text('课程管理'));
      expect(opened, isTrue);
      expect(find.text(''), findsNothing);
    },
  );
  testWidgets('empty page description leaves no extra subtitle gap', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              P2PageIntro(
                key: Key('intro'),
                eyebrow: '',
                title: '设置',
                description: '',
              ),
            ],
          ),
        ),
      ),
    );
    expect(
      t.getSize(find.byKey(const Key('intro'))).height,
      lessThanOrEqualTo(38),
    );
  });
}
