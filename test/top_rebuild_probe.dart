// Synthetic visual/performance harness. Never loads app data or services.
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'dart:ui' as ui;

import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';

void main() => runApp(const MaterialApp(home: TopRebuildProbe()));

class TopRebuildProbe extends StatefulWidget {
  const TopRebuildProbe({super.key});
  @override
  State<TopRebuildProbe> createState() => _ProbeState();
}

class _ProbeState extends State<TopRebuildProbe>
    with SingleTickerProviderStateMixin {
  late final AnimationController motion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );
  int mode = 0, scene = 0;
  bool moving = false;
  void timings(List<FrameTiming> frames) {
    if (!moving) return;
    for (final f in frames) {
      debugPrint(
        'TOPREBUILD $mode ${f.buildDuration.inMicroseconds} ${f.rasterDuration.inMicroseconds} ${f.totalSpan.inMicroseconds}',
      );
    }
  }

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(timings);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(timings);
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quality = mode == 1 ? GaussianQuality.standard : GaussianQuality.high;
    final top = scene == 5 ? 0.0 : MediaQuery.paddingOf(context).top + 52;
    final fullEnd = scene == 1 || scene >= 3 ? 100.0 : 48.0;
    final height = scene == 5
        ? 88.0
        : scene == 1 || scene >= 3
        ? 157.2
        : 180.0;
    return P2EffectsScope(
      frostedGlass: true,
      gaussianQuality: quality,
      child: Scaffold(
        backgroundColor: scene == 5 ? Colors.black : null,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: scene == 2 || scene == 5 ? .72 : 1,
                child: AnimatedBuilder(
                  animation: motion,
                  builder: (context, child) => Transform.translate(
                    offset: scene == 5
                        ? Offset(7.4 * (1 - motion.value), 0)
                        : scene == 2
                        ? const Offset(0, 7)
                        : Offset.zero,
                    child: child,
                  ),
                  child: RepaintBoundary(child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: _Pattern(motion, scene, top),
                        ),
                      ),
                      for (
                        var copy = 0;
                        copy <
                            const int.fromEnvironment(
                              'TOP_BENCH_COPIES',
                              defaultValue: 1,
                            );
                        copy++
                      )
                        Positioned(
                          left: scene >= 3 ? 0 : 20,
                          right: scene >= 3 ? 0 : 20,
                          top: top,
                          height: height,
                          child: Semantics(
                            label: 'rebuild-region',
                            child: mode == 4
                                ? const _IdentityBackdrop()
                                : mode == 3
                                ? const SizedBox.expand()
                                : P2ProgressiveTopBackdrop(
                                    fullBlurEnd: fullEnd,
                                    reference: mode == 2,
                                  ),
                          ),
                        ),
                    ],
                  )),
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 24,
              child: ColoredBox(
                color: Colors.white,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Mode $mode / scene $scene / moving $moving'),
                    Row(
                      children: [
                        for (var i = 0; i < 5; i++)
                          Expanded(
                            child: TextButton(
                              onPressed: () => setState(() => mode = i),
                              child: Text('MODE $i'),
                            ),
                          ),
                      ],
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < 6; i++)
                          Expanded(
                            child: TextButton(
                              onPressed: () => setState(() => scene = i),
                              child: Text('SCENE $i'),
                            ),
                          ),
                      ],
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        moving = !moving;
                        if (moving) {
                          motion.repeat();
                        } else {
                          motion.stop();
                          motion.value = 0;
                        }
                      }),
                      child: const Text('MOTION'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pattern extends CustomPainter {
  _Pattern(this.motion, this.scene, this.anchorTop) : super(repaint: motion);
  final Animation<double> motion;
  final int scene;
  final double anchorTop;
  @override
  void paint(Canvas canvas, Size size) {
    if (scene != 2) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xfff6f7fa),
      );
    }
    canvas.save();
    canvas.translate(0, -motion.value * 24);
    final width = size.width;
    if (scene == 4 || scene == 5) {
      canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    } else if (scene != 1 && scene != 3) {
      for (var x = 0.0; x < width; x += 6) {
        canvas.drawRect(
          Rect.fromLTWH(x, 0, 3, size.height + 30),
          Paint()..color = Colors.black,
        );
      }
      for (var y = 0.0; y < size.height + 30; y += 10) {
        canvas.drawRect(
          Rect.fromLTWH(width * .6, y, width * .4, 5),
          Paint()..color = const Color(0xff1e4775),
        );
      }
    } else {
      for (var i = 0; i < 12; i++) {
        final top = 45.0 + i * 95;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(18, top, width - 36, 88),
            const Radius.circular(18),
          ),
          Paint()..color = Colors.white,
        );
        final p = TextPainter(
          text: TextSpan(
            text: i.isEven ? '高级材质 · 优美的实时高斯模糊' : '液态玻璃 · 折射与轻微形变',
            style: const TextStyle(fontSize: 18, color: Color(0xff18222a)),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: width - 125);
        p.paint(canvas, Offset(34, top + 18));
        p.dispose();
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(width - 89, top + 24, 50, 29),
            const Radius.circular(20),
          ),
          Paint()..color = const Color(0xff436a90),
        );
        canvas.drawCircle(
          Offset(width - 55, top + 38.5),
          11,
          Paint()..color = Colors.white,
        );
      }
    }
    canvas.drawRect(
      Rect.fromLTWH(width * .25, anchorTop + 20, 36, 16),
      Paint()..color = const Color(0xffcc4b36),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Pattern old) =>
      old.scene != scene || old.motion != motion || old.anchorTop != anchorTop;
}

/// Single-pass source orientation control. Unlike a two-pass identity it
/// cannot accidentally hide an axis reversal by reversing the image twice.
class _IdentityBackdrop extends StatefulWidget {
  const _IdentityBackdrop();
  @override
  State<_IdentityBackdrop> createState() => _IdentityState();
}

class _IdentityState extends State<_IdentityBackdrop> {
  ui.FragmentShader? shader;
  ui.Image? samplingImage;
  @override
  void initState() {
    super.initState();
    ui.FragmentProgram.fromAsset('shaders/top_gaussian.frag')
        .then((program) async {
          if (!mounted) return;
          final s = program.fragmentShader();
          for (var i = 2; i <= 16; i++) {
            s.setFloat(i, 0);
          }
          s.setFloat(15, 1);
          s.setFloat(4, 1);
          s.setFloat(5, 1);
          s.setFloat(12, 1);
          s.setFloat(13, 1);
          s.setFloat(11, 2);
          final recorder = ui.PictureRecorder();
          ui.Canvas(recorder).drawColor(Colors.transparent, ui.BlendMode.src);
          final picture = recorder.endRecording();
          final image = await picture.toImage(1, 1);
          picture.dispose();
          if (!mounted) {
            image.dispose();
            s.dispose();
            return;
          }
          samplingImage = image;
          s.setImageSampler(0, image, filterQuality: ui.FilterQuality.low);
          setState(() => shader = s);
        });
  }

  @override
  void dispose() {
    shader?.dispose();
    samplingImage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: shader == null
        ? const SizedBox.expand()
        : BackdropFilter(
            filter: ui.ImageFilter.shader(shader!),
            blendMode: ui.BlendMode.src,
            child: const SizedBox.expand(),
          ),
  );
}
