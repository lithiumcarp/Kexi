import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_haptics.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late List<Object?> calls;
  late Duration elapsed;
  late P2Haptics haptics;

  setUp(() {
    calls = [];
    elapsed = Duration.zero;
    haptics = P2Haptics(elapsed: () => elapsed);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') calls.add(call.arguments);
        return null;
      },
    );
  });
  tearDown(() {
    haptics.dispose();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
  });

  test(
    'selection throttles repeats but successful commits remain distinct',
    () async {
      haptics.selection(enabled: true);
      elapsed = const Duration(milliseconds: 100);
      haptics.selection(enabled: true);
      haptics.confirmed(enabled: true);
      elapsed = const Duration(milliseconds: 150);
      haptics.selection(enabled: true);
      await Future<void>.delayed(Duration.zero);
      expect(calls, [
        'HapticFeedbackType.selectionClick',
        'HapticFeedbackType.lightImpact',
        'HapticFeedbackType.selectionClick',
      ]);
    },
  );

  test(
    'disabled, background and disposed instances never request feedback',
    () async {
      haptics.selection(enabled: false);
      haptics.confirmed(enabled: false);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      haptics.selection(enabled: true);
      haptics.confirmed(enabled: true);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      haptics.dispose();
      haptics.selection(enabled: true);
      haptics.confirmed(enabled: true);
      await Future<void>.delayed(Duration.zero);
      expect(calls, isEmpty);
    },
  );

  test(
    'unsupported or failed platform feedback cannot break the action',
    () async {
      var attempted = 0;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          attempted++;
          if (attempted == 1) throw PlatformException(code: 'unavailable');
          throw MissingPluginException();
        },
      );
      haptics.selection(enabled: true);
      haptics.confirmed(enabled: true);
      await Future<void>.delayed(Duration.zero);
      expect(attempted, 2);
    },
  );
}
