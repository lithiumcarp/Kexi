import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/home_widgets/home_widget_bridge.dart';
import 'package:ruqiclass_p0/home_widgets/home_widgets_page.dart';

void main() {
  testWidgets('all preview directions fit a narrow viewport at 2x text', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 480);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    for (final design in ['calendar', 'countdown', 'agenda']) {
      for (final size in ['small', 'wide', 'list']) {
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(
                body: Center(
                  child: HomeWidgetPreview(
                    size: size,
                    design: design,
                    dark: true,
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final bounds = t.getSize(find.byKey(Key('widget-preview-$size')));
        expect(bounds.width, lessThanOrEqualTo(320));
        expect(
          bounds.width / bounds.height,
          closeTo(size == 'wide' ? 310 / 148 : 1, .001),
        );
        expect(t.takeException(), isNull);
      }
    }
  });
  testWidgets('approved widget directions are selectable and survive pin', (
    t,
  ) async {
    Map<Object?, Object?>? pin;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(HomeWidgetBridge.channel, (call) async {
      if (call.method == 'status') return {'pinSupported': true, 'count': 0};
      if (call.method == 'pin') {
        pin = call.arguments as Map<Object?, Object?>;
        return true;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(HomeWidgetBridge.channel, null),
    );
    await t.pumpWidget(const MaterialApp(home: HomeWidgetsPage()));
    await t.pumpAndSettle();
    expect(find.text('日历留白'), findsOneWidget);
    expect(find.text('时间优先'), findsOneWidget);
    expect(find.text('课程清单'), findsOneWidget);
    await t.tap(find.text('日历留白'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('尝试快捷添加').first);
    await t.pumpAndSettle();
    await t.tap(find.text('尝试快捷添加').first);
    await t.pump();
    expect(pin?['design'], 'calendar');
    expect(pin?['size'], 'small');
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('wide preview preserves approved 310 by 148 proportion', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: HomeWidgetPreview(size: 'wide', dark: false)),
      ),
    );
    await t.pumpAndSettle();
    final size = t.getSize(find.byKey(const Key('widget-preview-wide')));
    expect(size.width / size.height, closeTo(310 / 148, .001));
  });
}
