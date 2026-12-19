import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_motion_snapshot.dart';

void main() {
  testWidgets('source revisions retire stale textures across 20 movements', (
    t,
  ) async {
    final source = ValueNotifier(0);
    final moving = ValueNotifier(false);
    await t.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<int>(
          valueListenable: source,
          builder: (_, revision, _) => ValueListenableBuilder<bool>(
            valueListenable: moving,
            builder: (_, active, _) => P2MotionSnapshot(
              enabled: active,
              sceneRevision: revision,
              child: const Align(
                alignment: Alignment.topCenter,
                child: P2CachedMaterial(
                  contentRevision: 1,
                  child: SizedBox(
                    width: 300,
                    height: 80,
                    child: Text('header'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      moving.value = true;
      await t.pumpAndSettle();
      final image = t
          .widget<RawImage>(find.byKey(const Key('p2-material-snapshot')))
          .image!;
      source.value++;
      await t.pumpAndSettle();
      expect(image.debugDisposed, isTrue);
      expect(find.byKey(const Key('p2-material-snapshot')), findsNothing);
      moving.value = false;
      await t.pumpAndSettle();
    }
    await t.pumpWidget(const SizedBox.shrink());
    source.dispose();
    moving.dispose();
    expect(t.binding.transientCallbackCount, 0);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'equivalent parent rebuild retains texture; revised content returns live until next motion',
    (t) async {
      final pulse = ValueNotifier(0);
      final moving = ValueNotifier(true);
      var revision = 1;
      await t.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: moving,
            builder: (_, active, _) => P2MotionSnapshot(
              enabled: active,
              child: ValueListenableBuilder<int>(
                valueListenable: pulse,
                builder: (_, value, _) => Align(
                  alignment: Alignment.topCenter,
                  child: P2CachedMaterial(
                    contentRevision: revision,
                    child: SizedBox(
                      width: 300,
                      height: 80,
                      child: Text('content $revision'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final image = t
          .widget<RawImage>(find.byKey(const Key('p2-material-snapshot')))
          .image!;
      pulse.value++;
      await t.pumpAndSettle();
      expect(
        t.widget<RawImage>(find.byKey(const Key('p2-material-snapshot'))).image,
        same(image),
      );
      revision++;
      pulse.value++;
      await t.pumpAndSettle();
      expect(image.debugDisposed, isTrue);
      expect(find.byKey(const Key('p2-material-snapshot')), findsNothing);
      expect(find.text('content 2'), findsOneWidget);
      moving.value = false;
      await t.pumpAndSettle();
      moving.value = true;
      await t.pumpAndSettle();
      expect(find.byKey(const Key('p2-material-snapshot')), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      pulse.dispose();
      moving.dispose();
    },
  );
}
