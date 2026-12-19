import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p4_live_course_card.dart';

void main() {
  testWidgets('live preview adapts to narrow large type and reduced motion', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 1000));
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: SingleChildScrollView(
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 1000),
                  textScaler: TextScaler.linear(1.8),
                  disableAnimations: true,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: CourseLivePreview(
                    key: ValueKey(brightness),
                    reduceMotion: true,
                    location: '大学城校区 · 综合实验楼 B座 1206 多媒体教室',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('示例课程'), findsOneWidget);
      expect(find.text('大学城校区 · 综合实验楼 B座 1206 多媒体教室'), findsOneWidget);
      expect(
        tester.getRect(find.text('大学城校区 · 综合实验楼 B座 1206 多媒体教室')).bottom,
        lessThan(tester.getRect(find.text('12:35')).top),
      );
      await tester.tap(find.text('课前'));
      await tester.pumpAndSettle();
      expect(find.text('即将上课'), findsOneWidget);
      await tester.tap(find.text('课末'));
      await tester.pumpAndSettle();
      expect(find.text('即将下课'), findsOneWidget);
      await tester.ensureVisible(find.text('收起本节'));
      await tester.tap(find.text('收起本节'));
      await tester.pumpAndSettle();
      expect(find.text('重新展开示意'), findsOneWidget);
      await tester.tap(find.text('重新展开示意'));
      await tester.pumpAndSettle();
      expect(find.text('大学城校区 · 综合实验楼 B座 1206 多媒体教室'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.binding.setSurfaceSize(null);
  });
  testWidgets('phase and collapse transitions settle without layout errors', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: CourseLivePreview(location: '东校区 · 7号教学楼 A605'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('课前'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('课末'));
    await tester.pumpAndSettle();
    expect(find.text('东校区 · 7号教学楼 A605'), findsOneWidget);
    await tester.tap(find.text('收起本节'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重新展开示意'));
    await tester.pumpAndSettle();
    expect(find.text('东校区 · 7号教学楼 A605'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
