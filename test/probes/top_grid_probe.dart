// Offset, vertical kernel, color direction and foreground quality probe.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(scaffoldBackgroundColor: Colors.white),
    home: Scaffold(
      body: Column(
        children: [
          const SizedBox(height: 50),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Semantics(
              label: '二维高斯验证区',
              container: true,
              child: Opacity(
                opacity: const bool.fromEnvironment('TOP_ALPHA_PROBE')
                    ? .65
                    : 1,
                child: SizedBox(
                  height: 320,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(painter: _Pattern()),
                      const P2ProgressiveTopBackdrop(
                        fullBlurEnd: bool.fromEnvironment('TOP_EDGE_PROBE')
                            ? 276
                            : 80,
                      ),
                      const Positioned(
                        right: 8,
                        bottom: 4,
                        child: Text('清晰前景', style: TextStyle(fontSize: 14)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const Text('仅供渲染测试，非产品页面。'),
        ],
      ),
    ),
  ),
);

class _Pattern extends CustomPainter {
  @override
  void paint(Canvas c, Size size) {
    c.drawColor(Colors.white, BlendMode.src);
    c.drawRect(
      Rect.fromLTWH(0, 0, size.width * .08, size.height),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [
          Colors.red,
          Colors.blue,
        ]),
    );
    c.drawRect(
      Rect.fromLTWH(size.width * .30 - .5, 0, 1, size.height),
      Paint()..color = Colors.black,
    );
    for (final y
        in const bool.fromEnvironment('TOP_EDGE_PROBE')
            ? [280.0, 318.0]
            : [50.0, 220.0]) {
      c.drawRect(
        Rect.fromLTWH(
          size.width * .45,
          y - .5,
          size.width * .28,
          const bool.fromEnvironment('TOP_EDGE_PROBE') && y == 318 ? 5 : 1,
        ),
        Paint()..color = Colors.black,
      );
    }
    c.drawCircle(
      Offset(size.width * .87, 220),
      .5,
      Paint()..color = Colors.black,
    );
  }

  @override
  bool shouldRepaint(_Pattern old) => false;
}
