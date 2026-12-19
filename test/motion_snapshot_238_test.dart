import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_motion_snapshot.dart';

final _images = find.byKey(const Key('p2-material-snapshot'));

void main() {
  testWidgets('changed material replaces and releases the captured image', (
    t,
  ) async {
    final content = ValueNotifier('before');
    await t.pumpWidget(
      MaterialApp(
        home: P2MotionSnapshot(
          enabled: true,
          child: Align(
            alignment: Alignment.topCenter,
            child: ValueListenableBuilder<String>(
              valueListenable: content,
              builder: (context, text, _) => P2CachedMaterial(
                child: SizedBox(
                  height: 80,
                  width: double.infinity,
                  child: Text(text),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final first = t.widget<RawImage>(_images).image!;
    content.value = 'after';
    await t.pumpAndSettle();
    final second = t.widget<RawImage>(_images).image!;
    expect(second, isNot(same(first)));
    expect(first.debugDisposed, isTrue);
    expect(find.text('after'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    expect(second.debugDisposed, isTrue);
    content.dispose();
  });

  testWidgets('interrupted capture never survives background or unmount', (
    t,
  ) async {
    final active = ValueNotifier(false);
    final created = <ui.Image>[];
    final previous = ui.Image.onCreate;
    ui.Image.onCreate = (image) {
      created.add(image);
      previous?.call(image);
    };
    addTearDown(() => ui.Image.onCreate = previous);
    await t.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<bool>(
          valueListenable: active,
          builder: (context, moving, _) => P2MotionSnapshot(
            enabled: moving,
            child: const Align(
              alignment: Alignment.topCenter,
              child: P2CachedMaterial(
                child: SizedBox(height: 80, child: Text('retained')),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    active.value = true;
    await t.pump();
    active.value = false;
    await t.pump();
    active.value = true;
    await t.pumpAndSettle();
    expect(_images, findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    t.binding.scheduleForcedFrame();
    await t.pump();
    expect(_images, findsNothing);
    expect(created, isNotEmpty);
    expect(created.every((image) => image.debugDisposed), isTrue);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(_images, findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    expect(created.every((image) => image.debugDisposed), isTrue);
    expect(t.takeException(), isNull);
    active.dispose();
  });

  testWidgets('cached material keeps its live actions and semantics', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        home: P2MotionSnapshot(
          enabled: true,
          child: Align(
            alignment: Alignment.topCenter,
            child: P2CachedMaterial(
              child: SizedBox(
                height: 80,
                child: TextButton(
                  onPressed: () => taps++,
                  child: const Text('Back action'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(_images, findsOneWidget);
    expect(find.bySemanticsLabel('Back action'), findsOneWidget);
    await t.tap(find.text('Back action'));
    expect(taps, 1);
    await t.pumpWidget(const SizedBox.shrink());
    semantics.dispose();
  });
}
