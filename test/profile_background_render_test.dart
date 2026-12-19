import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/profile_background.dart';

void main() {
  testWidgets('profile fade paints no pixels below its bounds', (tester) async {
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final photo = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(const Color(0xff163060), BlendMode.src);
      final picture = recorder.endRecording();
      final image = await picture.toImage(390, 300);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      return bytes!.buffer.asUint8List();
    });
    final boundary = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: boundary,
          child: ColoredBox(
            color: Colors.white,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 300,
                  child: ProfileBackgroundImage(image: MemoryImage(photo!)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => precacheImage(
        MemoryImage(photo),
        tester.element(find.byType(Stack).last),
      ),
    );
    await tester.pumpAndSettle();
    final pixels = await tester.runAsync(() async {
      final image =
          await (boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return bytes!.buffer.asUint8List();
    });
    var changed = 0;
    for (var y = 300; y < 342; y++) {
      for (var x = 20; x < 370; x += 5) {
        final offset = (y * 390 + x) * 4;
        if (pixels![offset] < 254 ||
            pixels[offset + 1] < 254 ||
            pixels[offset + 2] < 254) {
          changed++;
        }
      }
    }
    expect(
      changed,
      0,
      reason: 'Faded photo must not reappear as a horizontal strip below the header',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
