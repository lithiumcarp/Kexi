// Throwaway feasibility probe. No repositories, preferences or notifications.
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

void main() => runApp(const MaterialApp(home: InputGate()));

class InputGate extends StatefulWidget {
  const InputGate({super.key});
  @override
  State<InputGate> createState() => _InputGateState();
}

class _InputGateState extends State<InputGate> {
  ui.FragmentShader? shader;
  int mode = 0;
  @override
  void initState() {
    super.initState();
    ui.FragmentProgram.fromAsset('shaders/top_texture_probe.frag').then((p) {
      if (!mounted) return;
      final s = p.fragmentShader();
      for (var i = 2; i <= 14; i++) { s.setFloat(i, 0); }
      setState(() => shader = s);
    });
  }

  @override
  void dispose() { shader?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top + 100;
    final roi = Rect.fromLTWH(20, top, media.size.width - 40, 140);
    ui.ImageFilter? filter;
    if (shader != null) {
      filter = ui.ImageFilter.shader(shader!);
      if (mode == 1) {
        filter = ui.ImageFilter.compose(
          outer: filter,
          inner: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8, bounds: roi.inflate(26)),
        );
      } else if (mode == 2) {
        filter = ui.ImageFilter.compose(
          outer: ui.ImageFilter.matrix(Matrix4.diagonal3Values(2, 2, 1).storage),
          inner: ui.ImageFilter.compose(
            outer: filter,
            inner: ui.ImageFilter.matrix(Matrix4.diagonal3Values(.5, .5, 1).storage),
          ),
        );
      }
    }
    return Scaffold(
      body: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Color(0xffeeeeee)),
        Column(children: List.generate(32, (i) => Expanded(child: ColoredBox(
          color: i.isEven ? Colors.white : const Color(0xff224488),
          child: const SizedBox.expand(),
        )))),
        Positioned.fromRect(rect: roi, child: Semantics(
          label: 'gate-region',
          child: ClipRect(child: filter == null
            ? const ColoredBox(color: Colors.red)
            : mode == 3
              ? ImageFiltered(imageFilter: filter, child: const ColoredBox(color: Colors.white))
              : BackdropFilter(filter: filter, blendMode: BlendMode.src, child: const SizedBox.expand())),
        )),
        Positioned(left: 20, right: 20, bottom: 40, child: ColoredBox(
          color: Colors.white,
          child: Column(children: [
            Text('MODE $mode · shader ${shader != null}'),
            for (var i = 0; i < 4; i++) TextButton(
              onPressed: () => setState(() => mode = i),
              child: Text('MODE $i: ${['clipped backdrop', 'bounded native prefilter', 'matrix half scale', 'local child control'][i]}'),
            ),
          ]),
        )),
      ]),
    );
  }
}
