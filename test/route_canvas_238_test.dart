import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_theme.dart';
import 'package:ruqiclass_p0/p2_palette.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'route scale never exposes transparent/black window in $brightness',
      (t) async {
        final navigator = GlobalKey<NavigatorState>();
        final imageKey = GlobalKey();
        final theme = p2AppTheme(brightness, p2DefaultSeed);
        await t.pumpWidget(
          MaterialApp(
            navigatorKey: navigator,
            theme: theme,
            builder: (context, child) => RepaintBoundary(
              key: imageKey,
              child: P2RouteCanvas(child: child!),
            ),
            home: const Scaffold(body: Center(child: Text('first'))),
          ),
        );
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Center(child: Text('next'))),
          ),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 45));
        final boundary =
            imageKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await t.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          try {
            final data = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            final pixel = data.buffer.asUint8List(data.offsetInBytes, 4);
            final expected = theme.scaffoldBackgroundColor;
            expect(pixel[0], (expected.r * 255).round());
            expect(pixel[1], (expected.g * 255).round());
            expect(pixel[2], (expected.b * 255).round());
            expect(
              pixel[3],
              255,
              reason: 'A moving page must never expose an unpainted window.',
            );
          } finally {
            image.dispose();
          }
        });
        await t.pumpAndSettle();
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.text('first'), findsOneWidget);
      },
    );
  }
}
