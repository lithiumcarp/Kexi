import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_ui_selector.dart';

void main() {
  testWidgets(
    'only selected state rebuilds and source subscription is released',
    (t) async {
      final source = ChangeNotifier();
      final next = ChangeNotifier();
      var selected = 1, builds = 0;
      Widget host(Listenable listenable) => MaterialApp(
        home: AiUiSelector<int>(
          source: listenable,
          select: () => selected,
          builder: (_, value) {
            builds++;
            return Text('$value');
          },
        ),
      );
      await t.pumpWidget(host(source));
      final initial = builds;
      for (var i = 0; i < 30; i++) {
        source.notifyListeners();
        await t.pump();
      }
      expect(builds, initial);
      selected = 2;
      source.notifyListeners();
      await t.pump();
      expect(builds, initial + 1);
      expect(find.text('2'), findsOneWidget);
      await t.pumpWidget(host(next));
      final swapped = builds;
      selected = 3;
      source.notifyListeners();
      await t.pump();
      expect(builds, swapped);
      next.notifyListeners();
      await t.pump();
      expect(find.text('3'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      expect(next.hasListeners, isFalse);
      source.dispose();
      next.dispose();
    },
  );
}
