// Standalone render probe. Never launched by the normal application entry.
import 'package:flutter/material.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(scaffoldBackgroundColor: Colors.white),
    home: Scaffold(
      body: Column(
        children: [
          Semantics(
            label: '高斯半径验证区',
            container: true,
            child: SizedBox(
              width: double.infinity,
              height: 160,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(painter: _Line()),
                  const P2ProgressiveTopBackdrop(fullBlurEnd: 20),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text('仅供渲染验证：原生截图测量线条宽度及锐利中心，不读取课表。'),
          ),
        ],
      ),
    ),
  ),
);

class _Line extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(Colors.white, BlendMode.src);
    canvas.drawRect(
      Rect.fromLTWH(size.width / 2 - .5, 0, 1, size.height),
      Paint()..color = Colors.black,
    );
  }

  @override
  bool shouldRepaint(_Line oldDelegate) => false;
}
