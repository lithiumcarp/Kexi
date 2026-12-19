import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_form_sheet.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

void main() {
  Future<
    ({
      P2FormSheetController background,
      ScrollController scroll,
      ValueNotifier<bool?> result,
    })
  >
  setup(
    WidgetTester t, {
    bool reduced = false,
    bool glass = true,
    GaussianQuality quality = GaussianQuality.standard,
    bool settle = true,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool topBackdrop = false,
    bool expandedHandle = false,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 24, bottom: 20);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPadding);
    final background = P2FormSheetController(),
        scroll = ScrollController(),
        result = ValueNotifier<bool?>(null);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        builder: (ctx, child) => P2EffectsScope(
          frostedGlass: glass,
          gaussianQuality: quality,
          child: MediaQuery(
            data: MediaQuery.of(ctx).copyWith(
              disableAnimations: reduced,
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
        ),
        home: Builder(
          builder: (context) => P2FormSheetHost(
            controller: background,
            child: Scaffold(
              appBar: topBackdrop
                  ? AppBar(
                      flexibleSpace: const P2ProgressiveTopBackdrop(
                        fullBlurEnd: 24,
                      ),
                    )
                  : null,
              body: Center(
                child: FilledButton(
                  key: const Key('open'),
                  onPressed: () async {
                    result.value = await showP2FormSheet<bool>(
                      context: context,
                      background: background,
                      label: '合成表单',
                      expandedHandle: expandedHandle,
                      builder: (ctx) => Scaffold(
                        body: ListView(
                          key: const Key('form-scroll'),
                          controller: scroll,
                          children: [
                            TextButton(
                              key: const Key('save-close'),
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('保存并关闭'),
                            ),
                            const TextField(key: Key('input')),
                            for (var i = 0; i < 24; i++)
                              SizedBox(height: 70, child: Text('合成字段 $i')),
                          ],
                        ),
                      ),
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    addTearDown(() async {
      await t.pumpWidget(const SizedBox.shrink());
      background.dispose();
      scroll.dispose();
      result.dispose();
    });
    await t.tap(find.byKey(const Key('open')));
    if (settle) {
      await t.pumpAndSettle();
    } else {
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
    }
    return (background: background, scroll: scroll, result: result);
  }

  testWidgets('expanded assistant handle dismisses from its outer area', (
    t,
  ) async {
    await setup(t, expandedHandle: true);
    final handle = find.byKey(const Key('p2-form-sheet-handle'));
    final bounds = t.getRect(handle);
    expect(bounds.size, const Size(390, 32));
    await t.dragFrom(
      bounds.topLeft + const Offset(24, 27),
      const Offset(0, 300),
    );
    await t.pumpAndSettle();
    expect(handle, findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('sheet capture never replays the high-quality header shader', (
    t,
  ) async {
    await setup(t, topBackdrop: true, quality: GaussianQuality.high);
    final standard = find.byKey(const Key('p2-top-standard-opacity'));
    expect(standard, findsOneWidget);
    expect(
      find.byKey(const Key('p2-form-background-snapshot')),
      findsOneWidget,
    );
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(standard, findsNothing);
    expect(find.byKey(const Key('p2-form-background-snapshot')), findsNothing);
  });

  testWidgets(
    'open sheet refreshes theme and releases snapshots in background',
    (t) async {
      addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
      void resume() {
        if (t.binding.lifecycleState == AppLifecycleState.paused) {
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        }
        if (t.binding.lifecycleState == AppLifecycleState.hidden) {
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        }
        if (t.binding.lifecycleState != AppLifecycleState.resumed) {
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        }
      }

      addTearDown(resume);
      await setup(t);
      final images = find.byKey(const Key('p2-form-background-snapshot'));
      final light = t.widget<RawImage>(images).image!;
      final oldTextures = [
        light,
        t
            .widget<RawImage>(
              find.byKey(const Key('p2-form-background-clear-snapshot')),
            )
            .image!,
      ];
      final created = <ui.Image>[];
      final previous = ui.Image.onCreate;
      ui.Image.onCreate = (image) {
        // RawImage clones handles for its render object; count backing textures.
        if (!oldTextures.any(image.isCloneOf) &&
            !created.any(image.isCloneOf)) {
          created.add(image);
        }
        previous?.call(image);
      };
      addTearDown(() => ui.Image.onCreate = previous);
      t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await t.pumpAndSettle();
      expect(light.debugDisposed, isTrue);
      final dark = t.widget<RawImage>(images).image!;
      expect(dark, isNot(same(light)));
      expect(
        created.length,
        2,
        reason: 'Only one clear/blur pair after theme settles.',
      );
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.scheduleForcedFrame();
      await t.pump();
      expect(dark.debugDisposed, isTrue);
      expect(images, findsNothing);
      resume();
      await t.pumpAndSettle();
      expect(images, findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  for (final quality in GaussianQuality.values) {
    testWidgets('sheet ${quality.name} fades one fixed blur snapshot', (
      t,
    ) async {
      final h = await setup(t, settle: false, quality: quality);
      final opacity = find.byKey(const Key('p2-form-background-blur-opacity'));
      expect(
        t.widget<Opacity>(opacity).opacity,
        closeTo(h.background.progress, .001),
      );
      final image = t
          .widget<RawImage>(
            find.byKey(const Key('p2-form-background-snapshot')),
          )
          .image;
      final clearImage = t
          .widget<RawImage>(
            find.byKey(const Key('p2-form-background-clear-snapshot')),
          )
          .image;
      expect(
        t
            .widget<Opacity>(find.byKey(const Key('p2-form-background-live')))
            .opacity,
        0,
      );
      expect(
        find.descendant(of: opacity, matching: find.byType(ImageFiltered)),
        findsNothing,
      );
      await t.pumpAndSettle();
      expect(
        t
            .widget<RawImage>(
              find.byKey(const Key('p2-form-background-snapshot')),
            )
            .image,
        same(image),
      );
      expect(
        t
            .widget<RawImage>(
              find.byKey(const Key('p2-form-background-clear-snapshot')),
            )
            .image,
        same(clearImage),
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(
        find.byKey(const Key('p2-form-background-snapshot')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('p2-form-background-clear-snapshot')),
        findsNothing,
      );
      expect(
        t
            .widget<Opacity>(find.byKey(const Key('p2-form-background-live')))
            .opacity,
        1,
      );
      await t.tap(find.byKey(const Key('open')));
      await t.pumpAndSettle();
      expect(
        t
            .widget<RawImage>(
              find.byKey(const Key('p2-form-background-snapshot')),
            )
            .image,
        isNot(same(image)),
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'an open sheet recaptures after size change without duplicating live state',
    (t) async {
      await setup(t);
      final old = t
          .widget<RawImage>(
            find.byKey(const Key('p2-form-background-snapshot')),
          )
          .image;
      t.view.physicalSize = const Size(320, 640);
      await t.pumpAndSettle();
      final next = t
          .widget<RawImage>(
            find.byKey(const Key('p2-form-background-snapshot')),
          )
          .image;
      expect(next, isNot(same(old)));
      expect(next!.width, 320);
      expect(
        t
            .widget<Opacity>(find.byKey(const Key('p2-form-background-live')))
            .opacity,
        0,
      );
      expect(find.byKey(const Key('open')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'spring sheet is full width, rounds/scales background and preserves pop result',
    (t) async {
      final h = await setup(t);
      expect(t.getRect(find.byKey(const Key('p2-form-sheet'))).width, 390);
      final transform = t.widget<Transform>(
        find.byKey(const Key('p2-form-background-scale')),
      );
      expect(transform.transform.storage[0], closeTo(.92, .0001));
      expect(
        find.byKey(const Key('p2-form-background-snapshot')),
        findsOneWidget,
      );
      await t.tap(find.byKey(const Key('save-close')));
      await t.pumpAndSettle();
      expect(h.result.value, isTrue);
      expect(h.background.isActive, isFalse);
      expect(find.byKey(const Key('p2-form-sheet')), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('short downward drag springs back; upward drag has resistance', (
    t,
  ) async {
    final h = await setup(t);
    final handle = find.byKey(const Key('p2-form-sheet-handle'));
    final before = t.getTopLeft(find.byKey(const Key('p2-form-sheet')));
    final g = await t.startGesture(t.getCenter(handle));
    await g.moveBy(const Offset(0, 90));
    await t.pump();
    expect(h.background.progress, lessThan(1));
    await g.up();
    await t.pumpAndSettle();
    expect(h.background.progress, closeTo(1, .001));
    expect(find.byKey(const Key('p2-form-sheet')), findsOneWidget);
    final up = await t.startGesture(t.getCenter(handle));
    await up.moveBy(const Offset(0, -200));
    await t.pump();
    final travel =
        before.dy - t.getTopLeft(find.byKey(const Key('p2-form-sheet'))).dy;
    expect(travel, inInclusiveRange(1, 48));
    await up.up();
    await t.pumpAndSettle();
    expect(
      t.getTopLeft(find.byKey(const Key('p2-form-sheet'))).dy,
      closeTo(before.dy, .1),
    );
    expect(t.takeException(), isNull);
  });
  testWidgets('more than a quarter closes and releases the background', (
    t,
  ) async {
    final h = await setup(t);
    await t.drag(
      find.byKey(const Key('p2-form-sheet-handle')),
      const Offset(0, 300),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('p2-form-sheet')), findsNothing);
    expect(h.background.progress, 0);
    expect(h.background.isActive, isFalse);
    expect(t.takeException(), isNull);
  });
  testWidgets('fast downward fling closes below quarter distance', (t) async {
    final h = await setup(t);
    await t.fling(
      find.byKey(const Key('p2-form-sheet-handle')),
      const Offset(0, 85),
      1800,
    );
    await t.pumpAndSettle();
    expect(h.background.isActive, isFalse);
    expect(find.byKey(const Key('p2-form-sheet')), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('body rubber-band at top keeps dismissal separate', (t) async {
    final h = await setup(t);
    final top = t.getTopLeft(find.byKey(const Key('p2-form-sheet'))).dy;
    await t.drag(find.byKey(const Key('form-scroll')), const Offset(0, -200));
    await t.pumpAndSettle();
    expect(h.scroll.offset, greaterThan(100));
    expect(
      t.getTopLeft(find.byKey(const Key('p2-form-sheet'))).dy,
      closeTo(top, .1),
    );
    h.scroll.jumpTo(0);
    await t.pump();
    final g = await t.startGesture(const Offset(190, 410));
    await g.moveBy(const Offset(0, 20));
    await t.pump();
    await g.moveBy(const Offset(0, 75));
    await t.pump();
    expect(
      t.getTopLeft(find.byKey(const Key('p2-form-sheet'))).dy,
      closeTo(top, .1),
    );
    expect(h.scroll.offset, lessThan(0));
    await g.up();
    await t.pumpAndSettle();
    expect(h.scroll.offset, 0);
    expect(h.background.progress, closeTo(1, .001));
    expect(t.takeException(), isNull);
  });
  testWidgets('body rubber-band at bottom returns without moving sheet', (
    t,
  ) async {
    final h = await setup(t);
    final top = t.getTopLeft(find.byKey(const Key('p2-form-sheet'))).dy;
    h.scroll.jumpTo(h.scroll.position.maxScrollExtent);
    await t.pump();
    final max = h.scroll.position.maxScrollExtent;
    final g = await t.startGesture(const Offset(190, 410));
    await g.moveBy(const Offset(0, -20));
    await g.moveBy(const Offset(0, -95));
    await t.pump();
    expect(h.scroll.offset, greaterThan(max));
    expect(
      t.getTopLeft(find.byKey(const Key('p2-form-sheet'))).dy,
      closeTo(top, .1),
    );
    await g.up();
    await t.pumpAndSettle();
    expect(h.scroll.offset, closeTo(max, .1));
    expect(h.background.isActive, isTrue);
  });
  testWidgets('reduced motion and materials-off stay usable with system back', (
    t,
  ) async {
    final h = await setup(t, reduced: true, glass: false);
    expect(find.byKey(const Key('p2-form-background-snapshot')), findsNothing);
    expect(
      t
          .widget<Opacity>(
            find.byKey(const Key('p2-form-background-blur-opacity')),
          )
          .opacity,
      0,
    );
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(h.background.isActive, isFalse);
    expect(t.takeException(), isNull);
  });
  testWidgets('system back during entrance restores page and removes overlay', (
    t,
  ) async {
    final h = await setup(t, settle: false);
    expect(h.background.progress, inExclusiveRange(0, 1));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(h.background.isActive, isFalse);
    expect(h.background.progress, 0);
    expect(find.byKey(const Key('p2-form-sheet')), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('cancelled pointer rebounds even past dismissal distance', (
    t,
  ) async {
    final h = await setup(t);
    final g = await t.startGesture(
      t.getCenter(find.byKey(const Key('p2-form-sheet-handle'))),
    );
    await g.moveBy(const Offset(0, 300));
    await t.pump();
    await g.cancel();
    await t.pumpAndSettle();
    expect(h.background.progress, 1);
    expect(find.byKey(const Key('p2-form-sheet')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'narrow large-text sheet keeps input above keyboard and can close',
    (t) async {
      final h = await setup(t, size: const Size(320, 640), textScale: 1.4);
      addTearDown(t.view.resetViewInsets);
      await t.tap(find.byKey(const Key('input')));
      await t.enterText(find.byKey(const Key('input')), '合成输入');
      t.view.viewInsets = const FakeViewPadding(bottom: 260);
      await t.pumpAndSettle();
      expect(t.getBottomLeft(find.byKey(const Key('input'))).dy, lessThan(380));
      expect(t.getRect(find.byKey(const Key('p2-form-sheet'))).width, 320);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const Key('save-close')));
      await t.pumpAndSettle();
      expect(h.result.value, isTrue);
      expect(h.background.isActive, isFalse);
    },
  );
}
