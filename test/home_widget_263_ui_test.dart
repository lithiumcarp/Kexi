import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/home_widgets/home_widget_bridge.dart';
import 'package:ruqiclass_p0/home_widgets/home_widgets_page.dart';

void main() {
  testWidgets(
    'widget previews fit narrow width and large text in both appearances',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final dark in [false, true]) {
        for (final size in ['small', 'wide', 'list']) {
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: HomeWidgetPreview(size: size, dark: dark),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '$size dark=$dark');
        }
      }
    },
  );
  testWidgets(
    'pin request tells user to confirm rather than claiming installation',
    (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(HomeWidgetBridge.channel, (call) async {
            if (call.method == 'status') {
              return {'pinSupported': true, 'count': 0};
            }
            if (call.method == 'pin') return true;
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(HomeWidgetBridge.channel, null),
      );
      await tester.pumpWidget(const MaterialApp(home: HomeWidgetsPage()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('尝试快捷添加').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('尝试快捷添加').first);
      await tester.pump();
      expect(find.textContaining('已打开组件设置'), findsOneWidget);
      expect(find.textContaining('已添加到桌面，课表'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
