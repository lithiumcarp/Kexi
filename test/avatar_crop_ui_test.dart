import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_avatar.dart';
import 'package:ruqiclass_p0/p2_avatar_crop.dart';

void main() {
  testWidgets(
    'two-pointer zoom, drag, reset and confirm work on a narrow large-text page',
    (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final photo = (await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(Colors.blue, BlendMode.src);
        final picture = recorder.endRecording();
        final image = await picture.toImage(200, 100);
        try {
          return (await image.toByteData(format: ui.ImageByteFormat.png))!
              .buffer
              .asUint8List();
        } finally {
          image.dispose();
          picture.dispose();
        }
      }))!;
      Map? crop;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        LocalAvatarStorage.channel,
        (call) async {
          expect(call.method, 'crop');
          crop = call.arguments as Map;
          return photo;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          LocalAvatarStorage.channel,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => P2AvatarCropPage(
                      bytes: photo,
                      storage: LocalAvatarStorage(),
                    ),
                  ),
                ),
                child: const Text('进入'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('进入'));
      final viewport = find.byKey(const Key('avatar-crop-viewport'));
      for (var i = 0; i < 40 && viewport.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(viewport, findsOneWidget);
      await Scrollable.ensureVisible(tester.element(viewport), alignment: .2);
      await tester.pumpAndSettle();
      final center = tester.getCenter(viewport);
      final a = await tester.startGesture(
        center - const Offset(35, 0),
        pointer: 1,
      );
      final b = await tester.startGesture(
        center + const Offset(35, 0),
        pointer: 2,
      );
      await a.moveBy(const Offset(-25, 0));
      await b.moveBy(const Offset(25, 0));
      await tester.pump();
      // Continue moving after the recognizer passes its initial touch slop.
      await a.moveBy(const Offset(-25, 0));
      await b.moveBy(const Offset(25, 0));
      await tester.pump();
      await a.up();
      await b.up();
      await tester.pump();
      expect(
        tester.widget<Slider>(find.byKey(const Key('avatar-crop-zoom'))).value,
        greaterThan(1),
      );
      await tester.drag(viewport, const Offset(35, 0));
      await tester.pump();
      await tester.ensureVisible(find.text('重置'));
      await tester.tap(find.text('重置'));
      await tester.pump();
      expect(
        tester.widget<Slider>(find.byKey(const Key('avatar-crop-zoom'))).value,
        1,
      );
      final confirm = find.byKey(const Key('avatar-crop-confirm'));
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(crop!['size'], 100);
      expect(crop!['left'], 50);
      expect(crop!['top'], 0);
      expect(find.text('进入'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
