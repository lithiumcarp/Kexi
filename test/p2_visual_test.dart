import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_visual.dart';

void main() {
  test('legacy generated period labels use lesson wording in the UI', () {
    expect(displayPeriodLabel('第 1 段'), '第 1 节');
    expect(displayPeriodLabel('第2段'), '第 2 节');
    expect(displayPeriodLabel('实验课'), '实验课');
  });

  testWidgets('branded form appears immediately with reduced motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: P2BrandedScaffold(body: Center(child: Text('表单内容'))),
        ),
      ),
    );
    await tester.pump();
    final opacity = tester.widget<Opacity>(
      find.ancestor(of: find.text('表单内容'), matching: find.byType(Opacity)).first,
    );
    expect(opacity.opacity, 1);
    expect(tester.takeException(), isNull);
  });
}
