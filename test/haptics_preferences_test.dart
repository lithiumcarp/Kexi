import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_preferences.dart';

void main() {
  test('haptic choice survives JSON and unrelated preference edits', () {
    final preferences = LocalPreferences.fromJson({
      'nickname': '',
      'avatar': 0,
      'appearance': 'system',
      'reduceMotion': false,
      'hapticFeedback': false,
    });
    expect(
      preferences.copyWith(nickname: '同学').toJson()['hapticFeedback'],
      false,
    );
  });

  test(
    'upgrading older preferences enables haptics without changing choices',
    () {
      final preferences = LocalPreferences.fromJson({
        'nickname': '同学',
        'avatar': 2,
        'appearance': 'dark',
        'reduceMotion': true,
        'frostedGlass': false,
      });
      expect(preferences.toJson()['hapticFeedback'], true);
      expect(preferences.nickname, '同学');
      expect(preferences.frostedGlass, false);
      expect(preferences.reduceMotion, true);
    },
  );
}
