import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/p2_theme.dart';
import 'package:ruqiclass_p0/p2_primary_pager.dart';

void main() {
  test('theme reuses equal input without mixing seed or brightness', () {
    final a = p2AppTheme(Brightness.light, 0xff527fae);
    expect(identical(a, p2AppTheme(Brightness.light, 0xff527fae)), isTrue);
    expect(identical(a, p2AppTheme(Brightness.dark, 0xff527fae)), isFalse);
    expect(identical(a, p2AppTheme(Brightness.light, 0xff789d8b)), isFalse);
  });
  test(
    'immutable occurrence results shared only for the identical snapshot',
    () {
      final a = ScheduleSnapshot();
      final b = ScheduleSnapshot();
      final first = OccurrenceResolver(a).allOccurrences();
      expect(identical(first, OccurrenceResolver(a).allOccurrences()), isTrue);
      expect(identical(first, OccurrenceResolver(b).allOccurrences()), isFalse);
      expect(() => first.clear(), throwsUnsupportedError);
    },
  );
  testWidgets(
    'pager caches stable scenes and invalidates data and environment',
    (t) async {
      final key = GlobalKey<P2PrimaryPagerState>();
      final progress = ValueNotifier<double>(0);
      var builds = 0;
      var revision = 0;
      var scale = 1.0;
      var payload = 'initial';
      Future<void> draw() async {
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                disableAnimations: true,
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: P2PrimaryPager(
                  key: key,
                  progress: progress,
                  sceneRevision: revision,
                  onSettled: (_) {},
                  itemBuilder: (context, index) {
                    builds++;
                    return Text(
                      '$payload-$index',
                      textDirection: TextDirection.ltr,
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await draw();
      final initial = builds;
      await draw();
      expect(builds, initial);
      payload = 'updated';
      revision++;
      await draw();
      expect(find.text('updated-0'), findsOneWidget);
      final beforeScale = builds;
      scale = 2;
      await draw();
      expect(builds, greaterThan(beforeScale));
      key.currentState!.goTo(1);
      await t.pumpAndSettle();
      expect(find.text('updated-1'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      progress.dispose();
    },
  );
}
