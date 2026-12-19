import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_primary_pager.dart';
import 'package:ruqiclass_p0/p2_motion.dart';
import 'package:ruqiclass_p0/p2_motion_snapshot.dart';

class _PaintCounter extends CustomPainter {
  int paints = 0;
  @override
  void paint(Canvas c, Size s) {
    paints++;
    c.drawRect(Offset.zero & s, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

final images = find.byKey(const Key('p2-material-snapshot'));

class _RetainedHeader extends StatefulWidget {
  const _RetainedHeader({required this.onMount, required this.onUnmount});
  final VoidCallback onMount, onUnmount;
  @override
  State<_RetainedHeader> createState() => _RetainedHeaderState();
}

class _RetainedHeaderState extends State<_RetainedHeader> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onUnmount();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      const SizedBox(height: 90, child: Text('retained header'));
}

void main() {
  testWidgets('route movement caches only visible retained primary page', skip: true, // R12d: routes now move as one SnapshotWidget texture (r12d_route_snapshot_test)
  (
    t,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    final pager = GlobalKey<P2PrimaryPagerState>();
    final progress = ValueNotifier(0.0);
    Widget header(String text) => Builder(
      builder: (c) => Align(
        alignment: Alignment.topCenter,
        child: P2CachedMaterial(
          child: SizedBox(
            height: 90,
            width: double.infinity,
            child: Text('$text ${P2MotionSnapshot.activeOf(c)}'),
          ),
        ),
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        theme: ThemeData(
          pageTransitionsTheme: const PageTransitionsTheme(
            builders: {TargetPlatform.android: P2PageTransitions()},
          ),
        ),
        home: Scaffold(
          body: P2PrimaryPager(
            key: pager,
            progress: progress,
            onSettled: (_) {},
            itemBuilder: (c, i) => header('primary $i'),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    pager.currentState!.goTo(1);
    await t.pumpAndSettle();
    pager.currentState!.goTo(2);
    await t.pumpAndSettle();
    nav.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => Scaffold(body: header('target'))),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    await t.pump();
    expect(images, findsNWidgets(2));
    expect(
      find.byKey(const Key('p2-material-snapshot'), skipOffstage: false),
      findsNWidgets(2),
    );
    expect(find.text('primary 0 false', skipOffstage: false), findsOneWidget);
    expect(find.text('primary 1 false', skipOffstage: false), findsOneWidget);
    await t.pumpAndSettle();
    expect(images, findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
    progress.dispose();
  });
  testWidgets('material retains live header state across cache handoff', (
    t,
  ) async {
    final active = ValueNotifier(false);
    var mounts = 0, unmounts = 0;
    final header = P2CachedMaterial(
      child: _RetainedHeader(
        onMount: () => mounts++,
        onUnmount: () => unmounts++,
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<bool>(
          valueListenable: active,
          builder: (c, moving, _) => P2MotionSnapshot(
            enabled: moving,
            child: Align(alignment: Alignment.topCenter, child: header),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    active.value = true;
    await t.pumpAndSettle();
    expect(images, findsOneWidget);
    expect(mounts, 1);
    expect(unmounts, 0);
    active.value = false;
    await t.pumpAndSettle();
    expect(images, findsNothing);
    expect(mounts, 1);
    expect(unmounts, 0);
    await t.pumpWidget(const SizedBox.shrink());
    expect(unmounts, 1);
    active.dispose();
  });
  testWidgets('material caches release on background and obey reduced motion', (
    t,
  ) async {
    Widget scene({bool reduced = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: const P2MotionSnapshot(
          enabled: true,
          child: Align(
            alignment: Alignment.topCenter,
            child: P2CachedMaterial(
              child: SizedBox(
                height: 100,
                width: double.infinity,
                child: Text('header'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpWidget(scene());
    await t.pumpAndSettle();
    expect(images, findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    t.binding.scheduleForcedFrame();
    await t.pump();
    expect(images, findsNothing);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(images, findsOneWidget);
    await t.pumpWidget(scene(reduced: true));
    await t.pumpAndSettle();
    expect(images, findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('horizontal transit reuses small native textures then releases', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetDevicePixelRatio);
    final progress = ValueNotifier(0.0);
    final key = GlobalKey<P2PrimaryPagerState>();
    final paints = List.generate(3, (_) => _PaintCounter());
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: P2PrimaryPager(
            key: key,
            progress: progress,
            onSettled: (_) {},
            itemBuilder: (c, i) => Align(
              alignment: Alignment.topCenter,
              child: P2CachedMaterial(
                child: SizedBox(
                  height: 100,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: paints[i],
                    child: Text('page $i'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    key.currentState!.goTo(1);
    await t.pump();
    await t.pump(const Duration(milliseconds: 45));
    await t.pump();
    expect(images, findsWidgets);
    final rasters = t.widgetList<RawImage>(images).map((w) => w.image).toList();
    expect(
      rasters.every((image) => image!.height >= 100 && image.height <= 101),
      isTrue,
    );
    final before = paints.map((p) => p.paints).toList();
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(paints.map((p) => p.paints).toList(), before);
    expect(
      t.widgetList<RawImage>(images).map((w) => w.image).toList(),
      rasters,
    );
    await t.pumpAndSettle();
    expect(progress.value, closeTo(1, .001));
    expect(images, findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
    progress.dispose();
  });
  testWidgets(
    'ordinary route movement caches both headers and restores live UI',
    skip: true, // R12d: superseded by r12d_route_snapshot_test
    (t) async {
      final nav = GlobalKey<NavigatorState>();
      Widget page(String text) => Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: P2CachedMaterial(
            child: SizedBox(
              height: 90,
              width: double.infinity,
              child: Text(text),
            ),
          ),
        ),
      );
      await t.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          theme: ThemeData(
            pageTransitionsTheme: const PageTransitionsTheme(
              builders: {TargetPlatform.android: P2PageTransitions()},
            ),
          ),
          home: page('source'),
        ),
      );
      await t.pumpAndSettle();
      nav.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => page('target')),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      await t.pump();
      expect(images, findsNWidgets(2));
      await t.pumpAndSettle();
      expect(images, findsNothing);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(find.text('source'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
