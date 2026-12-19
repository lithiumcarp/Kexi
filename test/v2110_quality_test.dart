import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_lifecycle.dart';
import 'package:ruqiclass_p0/p2_top_blur.dart';

void main() {
  testWidgets('background presentation is muted and resumes', (tester) async {
    bool enabled = false;
    await tester.pumpWidget(
      P2LifecycleGate(
        child: Builder(
          builder: (context) {
            enabled = TickerMode.valuesOf(context).enabled;
            return const SizedBox();
          },
        ),
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(enabled, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    // A paused engine suppresses normal frames. Force one test frame solely
    // to inspect the gate's newly requested ticker state.
    tester.binding.scheduleForcedFrame();
    await tester.pump();
    expect(enabled, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(enabled, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
  test('missing Gaussian quality uses the accepted standard default without changing concentration', () {
    final old = const LocalPreferences(
      glassLevel: FrostedGlassLevel.high,
    ).toJson()..remove('gaussianQuality');
    final loaded = LocalPreferences.fromJson(old);
    expect(loaded.toJson()['gaussianQuality'], 'standard');
    expect(loaded.glassLevel, FrostedGlassLevel.high);
    final standard = Map<String, dynamic>.from(old)
      ..['gaussianQuality'] = 'standard';
    expect(
      LocalPreferences.fromJson(standard).toJson()['gaussianQuality'],
      'standard',
    );
    standard['gaussianQuality'] = 'future-unknown';
    expect(
      LocalPreferences.fromJson(standard).toJson()['gaussianQuality'],
      'standard',
    );
  });
  test('accepted top fade extent keeps the original content inset', () {
    expect(p2PrimaryFadeExtent, 92);
    expect(p2ToolbarExtent, 16);
    expect(p2BackToolbarExtent, 64);
  });
}
