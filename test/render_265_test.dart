import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_render_selector.dart';
import 'package:ruqiclass_p0/p2_primary_header.dart';

void main() {
  testWidgets('scroll reuses content display list instead of repainting it', (
    t,
  ) async {
    var paints = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: P2PrimaryPage(
            index: 0,
            title: '今天',
            onOffset: (_) {},
            child: CustomPaint(
              painter: _PaintCounter(() => paints++),
              child: const SizedBox(height: 3000, width: double.infinity),
            ),
          ),
        ),
      ),
    );
    final scroll = t
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
        .controller!;
    scroll.jumpTo(200);
    await t.pump();
    paints = 0;
    for (var i = 1; i <= 60; i++) {
      scroll.jumpTo(200.0 + i * 5);
      await t.pump();
    }
    // Paint invocation counts measure retained display-list work, not GPU time.
    debugPrint('RENDER265 scrollFrames=60 contentPaints=$paints');
    expect(paints, 0);
  });
  testWidgets('120 source frames keep settled visual subtree retained', (
    t,
  ) async {
    final source = _Notifier(100.0);
    var builds = 0;
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: P2RenderSelector<double>(
          source: source,
          select: () => (source.value / 100).clamp(0, 1),
          builder: (_, value, _) {
            builds++;
            return Text('$value');
          },
        ),
      ),
    );
    for (var i = 1; i <= 120; i++) {
      source.value = 100.0 + i;
      await t.pump();
    }
    expect(builds, 1);
    source.value = 50;
    await t.pump();
    expect(builds, 2);
    expect(find.text('0.5'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    expect(source.listening, isFalse);
    source.dispose();
  });

  testWidgets('replacement source detaches and updates selection immediately', (
    t,
  ) async {
    final a = _Notifier(1), b = _Notifier(2);
    Widget host(ValueNotifier<int> source) => Directionality(
      textDirection: TextDirection.ltr,
      child: P2RenderSelector<int>(
        source: source,
        select: () => source.value,
        builder: (_, value, _) => Text('$value'),
      ),
    );
    await t.pumpWidget(host(a));
    await t.pumpWidget(host(b));
    expect(a.listening, isFalse);
    expect(find.text('2'), findsOneWidget);
    b.value = 3;
    await t.pump();
    expect(find.text('3'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    a.dispose();
    b.dispose();
  });

  testWidgets(
    'real header stays identical beyond collapse, reverse scroll updates',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P2PrimaryPage(
              index: 0,
              title: '今天',
              onOffset: (_) {},
              child: const SizedBox(
                height: 3000,
                child: P2PrimaryLargeTitle(child: Text('今天')),
              ),
            ),
          ),
        ),
      );
      final scroll = t
          .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
          .controller!;
      scroll.jumpTo(200);
      await t.pump();
      final finder = find.byKey(const Key('p2-small-title-opacity'));
      final settled = t.widget<Opacity>(finder);
      expect(settled.opacity, 1);
      for (var i = 1; i <= 60; i++) {
        scroll.jumpTo(200.0 + i * 5);
        await t.pump();
        expect(t.widget<Opacity>(finder), same(settled));
      }
      scroll.jumpTo(0);
      await t.pump();
      expect(t.widget<Opacity>(finder).opacity, 0);
      expect(t.takeException(), isNull);
    },
  );
}

class _PaintCounter extends CustomPainter {
  _PaintCounter(this.count);
  final VoidCallback count;
  @override
  void paint(Canvas canvas, Size size) {
    count();
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.blue);
  }

  @override
  bool shouldRepaint(covariant _PaintCounter oldDelegate) => false;
}

class _Notifier<T> extends ValueNotifier<T> {
  _Notifier(super.value);
  bool get listening => hasListeners;
}
