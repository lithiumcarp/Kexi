import 'package:flutter/material.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';

final qualityChoice = ValueNotifier<GaussianQuality>(GaussianQuality.high);
void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(),
    builder: (context, child) => const bool.fromEnvironment('TOP_TRANSFORM_PROBE')
        ? Transform.translate(offset: const Offset(13, 19), child: Opacity(opacity: .72, child: child))
        : child!,
    home: Scaffold(
      body: Column(
        children: [
          const SizedBox(height: 50),
          ValueListenableBuilder<GaussianQuality>(
            valueListenable: qualityChoice,
            builder: (context, quality, _) => P2EffectsScope(
              frostedGlass: true,
              gaussianQuality: quality,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Semantics(
                  label: 'seam-region',
                  container: true,
                  child: SizedBox(
                    height: 180,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(painter: _Pattern()),
                        const Align(
                          alignment: Alignment.topCenter,
                          child: SizedBox(
                            height: 127.2,
                            child: P2ProgressiveTopBackdrop(fullBlurEnd: 70),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          TextButton(
            onPressed: () => qualityChoice.value =
                qualityChoice.value == GaussianQuality.high
                ? GaussianQuality.standard
                : GaussianQuality.high,
            child: const Text('toggle-quality'),
          ),
        ],
      ),
    ),
  ),
);

class _Pattern extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xff22282e), BlendMode.src);
    final paint = Paint()..color = const Color(0xffb9c9dc);
    // Stationary high-frequency signal across the entire fade and both
    // sides of the former resolution split. White backgrounds missed it.
    for (double x = 0; x < size.width * .65; x += 12) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 6, size.height), paint);
    }
    canvas.drawRect(
      Rect.fromLTWH(size.width * .80, 0, size.width * .06, size.height),
      paint,
    );
  }

  @override
  bool shouldRepaint(_Pattern oldDelegate) => false;
}
