import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/home_widgets/home_widget_bridge.dart';
import 'package:ruqiclass_p0/home_widgets/home_widgets_page.dart';
import 'package:ruqiclass_p0/p2_visual.dart';

void main() {
  testWidgets(
    'nominal 2x2 preview remains square at narrow widths and both themes',
    (tester) async {
      for (final dark in [false, true]) {
        for (final width in [150.0, 220.0, 360.0]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Center(
                child: SizedBox(
                  width: width,
                  child: HomeWidgetPreview(size: 'small', dark: dark),
                ),
              ),
            ),
          );
          final size = tester.getSize(
            find.byKey(const Key('widget-preview-small')),
          );
          expect(size.width, size.height);
          expect(size.width, lessThanOrEqualTo(width));
          expect(tester.takeException(), isNull);
        }
      }
    },
  );
  testWidgets(
    'pin remains pending until first launcher receipt and survives a failed preparation',
    (tester) async {
      var receipt = 0;
      var requests = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(HomeWidgetBridge.channel, (call) async {
            if (call.method == 'status') {
              return {
                'pinSupported': true,
                'count': receipt == 0 ? 0 : 1,
                'pinConfirmedAt': receipt,
                'pinState': receipt == 0 ? 'waiting' : 'confirmed',
              };
            }
            if (call.method == 'pin') {
              requests++;
              return true;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(HomeWidgetBridge.channel, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: HomeWidgetsPage(
            prepare: () async => throw StateError('cache unavailable'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Initial preparation failure offers instructions; retry still reaches native config.
      final button = find.text('尝试快捷添加').first;
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(find.textContaining('已添加到桌面，课表与外观已保存'), findsNothing);
      expect(find.byType(P2BrandedScaffold), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('等待桌面确认'), findsOneWidget);
      receipt = 1234;
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.textContaining('已添加到桌面，课表与外观已保存'), findsOneWidget);
      expect(requests, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('slow preparation disables duplicate add gestures', (
    tester,
  ) async {
    final preparation = Completer<void>();
    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(HomeWidgetBridge.channel, (call) async {
          if (call.method == 'status') {
            return {'pinSupported': true, 'count': 0};
          }
          if (call.method == 'pin') {
            calls++;
            return true;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(HomeWidgetBridge.channel, null),
    );
    var preparations = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: HomeWidgetsPage(
          prepare: () {
            preparations++;
            return preparations == 1 ? Future.value() : preparation.future;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.text('尝试快捷添加').first;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
    expect(
      tester
          .widget<ButtonStyleButton>(
            find.ancestor(
              of: button,
              matching: find.bySubtype<ButtonStyleButton>(),
            ),
          )
          .onPressed,
      isNull,
    );
    expect(calls, 0);
    preparation.complete();
    await tester.pumpAndSettle();
    expect(calls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  test('native provider metadata keeps square nominal dimensions and explicit resize support', () {
    final xml = File('android/app/src/main/res/xml/widget_small_info.xml')
        .readAsStringSync();
    expect(
      RegExp(r'android:minWidth="(\d+)dp"').firstMatch(xml)!.group(1),
      RegExp(r'android:minHeight="(\d+)dp"').firstMatch(xml)!.group(1),
    );
    expect(xml, contains('android:targetCellWidth="2"'));
    expect(xml, contains('android:targetCellHeight="2"'));
    expect(xml, contains('android:resizeMode="horizontal|vertical"'));
  });
}
