import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_device_visual_card.dart';
import 'package:ruqiclass_p0/p2_device_visual.dart';
import 'package:ruqiclass_p0/p2_countdown.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('countdown boundaries retain seconds only when useful', () {
    expect(p2CountdownText(const Duration(minutes: 61)), '1 小时 1 分后上课');
    expect(p2CountdownText(const Duration(hours: 1)), '60 分钟后上课');
    expect(p2CountdownText(const Duration(minutes: 20)), '20 分钟后上课');
    expect(
      p2CountdownText(const Duration(minutes: 19, seconds: 59)),
      '19 分 59 秒后上课',
    );
    expect(
      p2CountdownText(const Duration(seconds: 1), ending: true),
      '1 秒后下课',
    );
    expect(p2CountdownText(Duration.zero), null);
  });
  test('vendor and unknown suffix cannot silently match a known chip', () {
    final rules = {
      '高通::sm8750': {'name': 'Snapdragon 8 Elite', 'profile': 'refined'},
    };
    expect(
      resolveDeviceVisual('Qualcomm', ' SM8750 ', rules)?.profile,
      VisualPreset.refined,
    );
    expect(resolveDeviceVisual('MediaTek', 'SM8750', rules), null);
    expect(resolveDeviceVisual('Qualcomm', 'SM8750-X', rules), null);
    expect(resolveDeviceVisual('Qualcomm', '', rules), null);
  });
  test(
    'bundled rules accept documented chips and reject shared identifiers',
    () async {
      const channel = MethodChannel('app.ruqiclass.carp/device');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {'manufacturer': 'Qualcomm', 'model': 'SM8975'},
      );
      expect(
        (await readDeviceVisualAdvice()).advice?.name,
        'Snapdragon 8 Elite Extreme Gen 6',
      );
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {'manufacturer': 'MediaTek', 'model': 'MT6895'},
      );
      // R12: part numbers are now covered (cautious preset of the family).
      expect(
        (await readDeviceVisualAdvice()).advice?.profile,
        VisualPreset.balanced,
      );
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {'manufacturer': '', 'model': '', 'platform': 'lahaina'},
      );
      expect((await readDeviceVisualAdvice()).advice?.profile, VisualPreset.balanced);
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {'manufacturer': 'QTI', 'model': 'SM8750-X'},
      );
      expect((await readDeviceVisualAdvice()).advice, null,
          reason: 'unknown suffixed variants are never guessed');
    },
  );
  test(
    'presets keep personal data and set both concentrations to standard',
    () {
      const current = LocalPreferences(
        nickname: '保持',
        glassLevel: FrostedGlassLevel.high,
      );
      for (final p in VisualPreset.values) {
        final value = p.apply(current);
        expect(value.nickname, '保持');
        expect(value.glassLevel, FrostedGlassLevel.medium);
        expect(value.liquidLevel, FrostedGlassLevel.medium);
      }
      expect(VisualPreset.minimal.apply(current).frostedGlass, false);
      expect(VisualPreset.light.apply(current).liquidGlass, false);
    },
  );
  testWidgets(
    'seconds update in place, pause in background and catch up on resume',
    (t) async {
      var now = DateTime(2026, 10, 12, 8, 59, 50);
      final item = ResolvedOccurrence(
        originId: 'a',
        courseId: 'c',
        title: '合成',
        actualDate: CalendarDate(2026, 10, 12),
        startMinute: 540,
        endMinute: 585,
      );
      Widget content(bool enabled) => MaterialApp(
        home: TickerMode(
          enabled: enabled,
          child: P2CourseCountdown(item: item, now: () => now, current: false),
        ),
      );
      await t.pumpWidget(content(true));
      expect(find.text('10 秒后上课'), findsOneWidget);
      now = now.add(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 1010));
      expect(find.text('9 秒后上课'), findsOneWidget);
      await t.pumpWidget(content(false));
      now = now.add(const Duration(seconds: 3));
      await t.pump(const Duration(seconds: 3));
      expect(find.text('9 秒后上课'), findsOneWidget);
      await t.pumpWidget(content(true));
      expect(find.text('6 秒后上课'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('current course starts second countdown at ten minutes', (
    t,
  ) async {
    var now = DateTime(2026, 10, 12, 9, 34, 59);
    final item = ResolvedOccurrence(
      originId: 'a',
      courseId: 'c',
      title: '合成',
      actualDate: CalendarDate(2026, 10, 12),
      startMinute: 540,
      endMinute: 585,
    );
    await t.pumpWidget(
      MaterialApp(
        home: P2CourseCountdown(item: item, now: () => now, current: true),
      ),
    );
    expect(find.byKey(const Key('home-course-countdown')), findsNothing);
    now = DateTime(2026, 10, 12, 9, 35);
    await t.pump(const Duration(milliseconds: 1010));
    expect(find.text('10 分 00 秒后下课'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'recommendation stays readable at narrow width with enlarged text',
    (t) async {
      t.view.physicalSize = const Size(320, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: SingleChildScrollView(
              child: P2DeviceVisualCard(
                preferences: const LocalPreferences(),
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('visual-preset-minimal')), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
