import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/local_reminders.dart';
import 'package:ruqiclass_p0/p2_proactive_tips.dart';

void main() {
  final now = DateTime(2026, 11, 18, 12);
  int daysAgo(int days) =>
      now.subtract(Duration(days: days)).millisecondsSinceEpoch;

  test('tips share a 24 hour and rolling 7 day cap across app restarts', () {
    final shownToday = LocalPreferences(
      tipExposures: {P2Tip.assistant.name: daysAgo(0)},
    );
    expect(p2MayShowTip(shownToday, P2Tip.notifications, now), isFalse);
    final alreadyTwice = LocalPreferences(
      tipExposures: {
        P2Tip.assistant.name: daysAgo(2),
        P2Tip.widget.name: daysAgo(5),
      },
    );
    final restored = LocalPreferences.fromJson(alreadyTwice.toJson());
    expect(p2MayShowTip(restored, P2Tip.notifications, now), isFalse);
    expect(
      p2MayShowTip(
        restored,
        P2Tip.notifications,
        now.add(const Duration(days: 2)),
      ),
      isTrue,
    );
    expect(
      p2MayShowTip(
        restored,
        P2Tip.assistant,
        now.add(const Duration(days: 30)),
      ),
      isFalse,
    );
  });

  test(
    'permission notices require affirmative denial and relevant settings',
    () {
      const active = LocalPreferences(
        remindersEnabled: true,
        featureTips: false,
      );
      const globalDenied = ReminderStatus({
        'supported': true,
        'notificationsAllowed': false,
        'liveChannelAllowed': false,
      });
      const unknown = ReminderStatus({
        'supported': true,
        'notificationsAllowed': true,
        'liveChannelAllowed': true,
        'liveFocusAllowed': false,
        'livePromotionAllowed': false,
      });
      expect(
        p2PermissionTip(active, globalDenied, classSoon: true),
        P2Tip.notifications,
      );
      expect(p2PermissionTip(active, globalDenied, classSoon: false), isNull);
      expect(p2PermissionTip(active, unknown, classSoon: true), isNull);
      final liveDenied = ReminderStatus({
        ...unknown.data,
        'livePromotionPermission': false,
      });
      expect(
        p2PermissionTip(active, liveDenied, classSoon: true),
        P2Tip.liveCard,
      );
      expect(
        p2PermissionTip(
          active.copyWith(liveActivities: false),
          liveDenied,
          classSoon: true,
        ),
        isNull,
      );
      expect(p2MayShowTip(active, P2Tip.notifications, now), isTrue);
      expect(p2MayShowTip(active, P2Tip.assistant, now), isFalse);
    },
  );
}
