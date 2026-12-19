import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/home_widgets/home_widget_bridge.dart';
import 'package:ruqiclass_p0/home_widgets/home_widgets_page.dart';

void main() {
  for (final supported in [false, true]) {
    testWidgets('manual guide never invokes pin, supported=$supported', (
      t,
    ) async {
      var pins = 0;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(HomeWidgetBridge.channel, (
        call,
      ) async {
        if (call.method == 'status') {
          return {'pinSupported': supported, 'count': 0};
        }
        if (call.method == 'pin') {
          pins++;
          return true;
        }
        return null;
      });
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(HomeWidgetBridge.channel, null),
      );
      await t.pumpWidget(const MaterialApp(home: HomeWidgetsPage()));
      await t.pumpAndSettle();
      final guide = find.text('查看添加步骤').first;
      await t.ensureVisible(guide);
      await t.pumpAndSettle();
      await t.tap(guide);
      await t.pumpAndSettle();
      expect(pins, 0);
      expect(find.textContaining('安卓小组件'), findsOneWidget);
      expect(find.text('尝试快捷添加'), supported ? findsWidgets : findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
