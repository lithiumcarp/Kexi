import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/profile_background.dart';

Future<Uint8List> stripedPhoto(WidgetTester tester) async {
  final bytes = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(const Color(0xff142846), BlendMode.src);
    final paint = Paint()..color = Colors.white;
    for (double x = 8; x < 320; x += 16) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 8, 300), paint);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(320, 300);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'settings card retains its ${dark ? 'dark' : 'light'} rendering',
      (tester) async {
        final provider = MemoryImage(await stripedPhoto(tester));
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: Center(
              child: RepaintBoundary(
                key: const Key('card-comparison'),
                child: SizedBox(
                  width: 320,
                  height: 140,
                  child: ColoredBox(
                    color: dark ? Colors.black : Colors.white,
                    child: ProfileBackgroundImage(image: provider, card: true),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => precacheImage(
            provider,
            tester.element(find.byType(ProfileBackgroundImage)),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(const Key('card-comparison')),
          matchesGoldenFile(
            'goldens/profile_card_215_${dark ? 'dark' : 'light'}.png',
          ),
        );
      },
    );
  }

  testWidgets(
    'profile keeps detail through the upper photo and fades only its foot',
    (tester) async {
      final provider = MemoryImage(await stripedPhoto(tester));
      final boundary = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(
                width: 320,
                height: 300,
                child: ColoredBox(
                  color: Colors.white,
                  child: ProfileBackgroundImage(image: provider),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          provider,
          tester.element(find.byType(ProfileBackgroundImage)),
        ),
      );
      await tester.pumpAndSettle();
      final pixels = await tester.runAsync(() async {
        final image =
            await (boundary.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 1);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return data!.buffer.asUint8List();
      });
      int contrast(int y) {
        final a = (y * 320 + 4) * 4, b = (y * 320 + 12) * 4;
        return (pixels![a] - pixels[b]).abs() +
            (pixels[a + 1] - pixels[b + 1]).abs() +
            (pixels[a + 2] - pixels[b + 2]).abs();
      }

      expect(
        contrast(150),
        greaterThan(350),
        reason: 'The photo centre must retain its sharp detail',
      );
      expect(
        contrast(270),
        lessThan(contrast(150) * .1),
        reason: 'Blur and fading belong only near the lower edge',
      );
      final last = (299 * 320 + 4) * 4;
      expect(
        pixels!.sublist(last, last + 3),
        everyElement(greaterThanOrEqualTo(254)),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
