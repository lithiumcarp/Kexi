import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_theme.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_liquid_glass.dart';

Future<void> _sendGesture(
  WidgetTester tester,
  String method, [
  double? progress,
]) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
  'flutter/backgesture',
  const StandardMethodCodec().encodeMethodCall(
    MethodCall(
      method,
      progress == null
          ? null
          : {
              'touchOffset': [9.0, 300.0],
              'progress': progress,
              'swipeEdge': 0,
            },
    ),
  ),
  (_) {},
);

void main() {
  test(
    'older preferences default off and only developer mode enables playback',
    () {
      final defaults = const LocalPreferences(developerMode: true);
      final old = defaults.toJson()..remove('predictiveBack');
      expect(LocalPreferences.fromJson(old).predictiveBackEnabled, isFalse);
      final chosen = defaults.copyWith(predictiveBack: true);
      final restored = LocalPreferences.fromJson(chosen.toJson());
      expect(restored.predictiveBackEnabled, isTrue);
      expect(
        restored.copyWith(developerMode: false).predictiveBackEnabled,
        isFalse,
      );
    },
  );

  testWidgets('secondary page enters and leaves with short travel', (t) async {
    final navigator = GlobalKey<NavigatorState>();
    final home = find.text('首页');
    final details = find.text('详情');
    await t.pumpWidget(
      MaterialApp(
        theme: p2AppTheme(Brightness.light, 0xff527fae),
        navigatorKey: navigator,
        home: const Scaffold(body: Text('首页')),
      ),
    );
    await t.pumpAndSettle();
    final route = MaterialPageRoute<void>(
      allowSnapshotting: false,
      builder: (_) => const Scaffold(body: Text('详情')),
    );
    navigator.currentState!.push(route);
    await t.pump();
    await t.pump(const Duration(milliseconds: 65));
    expect(t.getTopLeft(details).dx, inExclusiveRange(0, 80));
    expect(t.getTopLeft(home).dx, inExclusiveRange(-12, 0));
    await t.pumpAndSettle();
    expect(t.getTopLeft(details).dx, 0);
    navigator.currentState!.pop();
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    expect(t.getTopLeft(details).dx, inExclusiveRange(0, 80));
    await t.pumpAndSettle();
    expect(details, findsNothing);
    expect(t.getTopLeft(home).dx, 0);
  });

  testWidgets('moving dark routes never sample through the other route', (
    t,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    Widget page(String label) => Scaffold(
      body: P2BackdropSampling(
        suspended: false,
        child: P2LiquidGlass(child: Text(label)),
      ),
    );
    final gaussian = find.byKey(
      const Key('p2-liquid-gaussian'),
      skipOffstage: false,
    );
    await t.pumpWidget(
      MaterialApp(
        theme: p2AppTheme(Brightness.dark, 0xff527fae),
        navigatorKey: nav,
        home: page('设置'),
      ),
    );
    await t.pumpAndSettle();
    expect(gaussian, findsOneWidget);
    final route = MaterialPageRoute<void>(builder: (_) => page('校历时间设置'));
    nav.currentState!.push(route);
    await t.pump();
    await t.pump(const Duration(milliseconds: 45));
    expect(gaussian, findsNothing);
    nav.currentState!.pop(); // Interrupt the incoming transition.
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    expect(gaussian, findsNothing);
    await t.pumpAndSettle();
    expect(gaussian, findsOneWidget);
    expect(find.text('校历时间设置'), findsNothing);
    expect(t.takeException(), isNull);
  });

  for (final enabled in [false, true]) {
    testWidgets(
      'predictive gesture enabled=$enabled, normal back still works',
      (tester) async {
        final navigator = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            theme: p2AppTheme(
              Brightness.light,
              0xff527fae,
              predictiveBack: enabled,
            ),
            navigatorKey: navigator,
            home: const Scaffold(body: Text('首页')),
          ),
        );
        final route = MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('详情')),
        );
        navigator.currentState!.push(route);
        await tester.pumpAndSettle();

        await _sendGesture(tester, 'startBackGesture', 0);
        await _sendGesture(tester, 'updateBackGestureProgress', .35);
        await tester.pump();
        expect(route.popGestureInProgress, enabled);
        expect(route.animation!.value, enabled ? closeTo(.65, .001) : 1);

        if (enabled) {
          await _sendGesture(tester, 'cancelBackGesture');
          await tester.pumpAndSettle();
          expect(route.animation!.value, 1);
          expect(route.popGestureInProgress, isFalse);
          await _sendGesture(tester, 'startBackGesture', 0);
          await _sendGesture(tester, 'updateBackGestureProgress', .35);
          await tester.pump();
        }
        await _sendGesture(tester, 'commitBackGesture');
        await tester.pumpAndSettle();
        expect(find.text('详情'), findsNothing);
        expect(find.text('首页'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
