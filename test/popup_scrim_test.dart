import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_popup_scrim.dart';

const _captureKey = ValueKey('popup-capture');
const _scrimColor = Color(0x80000000);

Widget _scene({
  required Color scrim,
  Animation<double>? animation,
  Rect panel = const Rect.fromLTWH(60, 40, 200, 160),
  double radius = 26,
  bool oldBarrier = false,
  VoidCallback? onPanelTap,
  VoidCallback? onOutsideTap,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: RepaintBoundary(
    key: _captureKey,
    child: Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xffeaf3ff), Color(0xffffe9d0)],
            ),
          ),
        ),
        if (onOutsideTap != null)
          ModalBarrier(color: Colors.transparent, onDismiss: onOutsideTap),
        if (oldBarrier) ColoredBox(color: scrim),
        P2PopupScrim(
          animation: animation,
          color: oldBarrier ? Colors.transparent : scrim,
          radius: radius,
          builder: (context, panelKey) => Stack(
            children: [
              Positioned.fromRect(
                rect: panel,
                child: SizedBox(
                  key: panelKey,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onPanelTap,
                        child: Semantics(
                          label: 'Popup controls',
                          child: const ColoredBox(color: Color(0x20ffffff)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  ),
);

Future<({ByteData bytes, int width})> _capture(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  final result = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final width = image.width;
    image.dispose();
    return (bytes: bytes, width: width);
  });
  return result!;
}

List<int> _pixel(({ByteData bytes, int width}) image, int x, int y) {
  final offset = (y * image.width + x) * 4;
  return List.generate(4, (channel) => image.bytes.getUint8(offset + channel));
}

void main() {
  testWidgets('exterior follows opening animation while popup stays bright', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(320, 240));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final a = AnimationController(
      vsync: t,
      duration: const Duration(milliseconds: 200),
    );
    await t.pumpWidget(_scene(scrim: _scrimColor, animation: a));
    final before = await _capture(t);
    a.forward();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final middle = await _capture(t);
    await t.pumpAndSettle();
    final after = await _capture(t);
    expect(
      _pixel(middle, 15, 15).first,
      lessThan(_pixel(before, 15, 15).first),
    );
    expect(_pixel(after, 15, 15).first, lessThan(_pixel(middle, 15, 15).first));
    expect(_pixel(after, 160, 120), _pixel(before, 160, 120));
    await t.pumpWidget(const SizedBox());
    a.dispose();
  });
  testWidgets('glass samples original brightness while the outside darkens', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 240));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_scene(scrim: Colors.transparent));
    final baseline = await _capture(tester);
    await tester.pumpWidget(_scene(scrim: _scrimColor, oldBarrier: true));
    final oldBarrier = await _capture(tester);
    await tester.pumpWidget(_scene(scrim: _scrimColor));
    final excluded = await _capture(tester);

    for (final point in [const Offset(160, 120), const Offset(64, 120)]) {
      final x = point.dx.toInt(), y = point.dy.toInt();
      expect(_pixel(excluded, x, y), _pixel(baseline, x, y));
      expect(
        _pixel(oldBarrier, x, y).first,
        lessThan(_pixel(baseline, x, y).first - 60),
      );
    }
    expect(_pixel(excluded, 15, 15).first, inInclusiveRange(110, 130));
    expect(
      _pixel(excluded, 15, 15).first,
      lessThan(_pixel(baseline, 15, 15).first - 100),
    );
  });

  testWidgets(
    'rounded hole is measured on the first paint and after resizing',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 240));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_scene(scrim: _scrimColor));
      final first = await _capture(tester);
      expect(_pixel(first, 160, 120).first, greaterThan(220));
      // Inside the bounding rectangle, but outside its rounded corner.
      expect(_pixel(first, 61, 41).first, lessThan(140));
      expect(_pixel(first, 87, 41).first, greaterThan(220));

      await tester.binding.setSurfaceSize(const Size(420, 300));
      await tester.pumpWidget(
        _scene(
          scrim: _scrimColor,
          panel: const Rect.fromLTWH(180, 100, 200, 160),
          radius: 40,
        ),
      );
      final resized = await _capture(tester);
      expect(_pixel(resized, 160, 120).first, lessThan(140));
      expect(_pixel(resized, 280, 180).first, greaterThan(220));
      expect(_pixel(resized, 181, 101).first, lessThan(140));
      expect(_pixel(resized, 221, 101).first, greaterThan(220));
    },
  );

  testWidgets(
    'painted scrim preserves panel taps, outside dismiss and semantics',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 240));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final semantics = tester.ensureSemantics();
      var panelTaps = 0, outsideTaps = 0;
      await tester.pumpWidget(
        _scene(
          scrim: _scrimColor,
          onPanelTap: () => panelTaps++,
          onOutsideTap: () => outsideTaps++,
        ),
      );
      await tester.tapAt(const Offset(160, 120));
      await tester.tapAt(const Offset(15, 15));
      expect(panelTaps, 1);
      expect(outsideTaps, 1);
      expect(find.bySemanticsLabel('Popup controls'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );
}
