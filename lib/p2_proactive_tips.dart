import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'domain/occurrence_resolver.dart';
import 'home_widgets/home_widget_bridge.dart';
import 'local_preferences.dart';
import 'local_reminders.dart';
import 'p2_home_state.dart';
import 'p2_store.dart';
import 'p2_top_notice.dart';

enum P2Tip { notifications, liveCard, assistant, widget }

/// Every category has at most one exposure in a rolling week, so the latest
/// timestamp per category is also enough to enforce the shared limits.
bool p2MayShowTip(LocalPreferences preferences, P2Tip tip, DateTime now) {
  final feature = tip == P2Tip.assistant || tip == P2Tip.widget;
  if (feature && !preferences.featureTips) return false;
  final previous = preferences.tipExposures[tip.name];
  if (previous != null &&
      (feature ||
          now.millisecondsSinceEpoch - previous <
              const Duration(days: 7).inMilliseconds)) {
    return false;
  }
  final ages = [
    for (final entry in preferences.tipExposures.entries)
      if (P2Tip.values.any((tip) => tip.name == entry.key))
        now.millisecondsSinceEpoch - entry.value,
  ];
  return !ages.any((age) => age < const Duration(days: 1).inMilliseconds) &&
      ages.where((age) => age < const Duration(days: 7).inMilliseconds).length <
          2;
}

P2Tip? p2PermissionTip(
  LocalPreferences preferences,
  ReminderStatus? status, {
  required bool classSoon,
}) {
  if (!classSoon ||
      !preferences.remindersEnabled ||
      status?.supported != true ||
      status!.error != null) {
    return null;
  }
  if (status.data['notificationsAllowed'] == false) return P2Tip.notifications;
  if (status.notificationsAllowed &&
      preferences.liveActivities &&
      (status.data['liveChannelAllowed'] == false ||
          (status.data['livePromotionPermission'] == false &&
              !status.liveFocusAllowed &&
              !status.localIslandEnabled))) {
    return P2Tip.liveCard;
  }
  return null;
}

/// Schedules one eligibility check per foreground visit, after the first
/// stable moment on a primary page. It never asks the OS for permission.
class P2TipController extends NavigatorObserver with WidgetsBindingObserver {
  P2TipController({
    required this.store,
    required this.rootReady,
    required this.assistantReady,
    required this.open,
  });

  final P2Store store;
  final bool Function() rootReady, assistantReady;
  final ValueChanged<P2Tip> open;
  final notice = ValueNotifier<P2Notice?>(null);
  final _random = Random();
  final _pointers = <int>{};
  Timer? _idle;
  bool _root = false, _dragging = false, _evaluated = false, _disposed = false;
  int _activity = 0;
  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool get _available =>
      !_disposed &&
      _foreground &&
      _root &&
      !_dragging &&
      _pointers.isEmpty &&
      rootReady() &&
      !store.ai.busy &&
      !WidgetsBinding.instance.platformDispatcher.views.any(
        (view) => view.viewInsets.bottom > 0,
      );

  void start() {
    store.addListener(_schedule);
    store.ai.addListener(_schedule);
    WidgetsBinding.instance.addObserver(this);
  }

  void pointerDown(int pointer) {
    _pointers.add(pointer);
    interaction();
  }

  void pointerUp(int pointer) {
    _pointers.remove(pointer);
    interaction();
  }

  void interaction() {
    _activity++;
    _idle?.cancel();
    _schedule();
  }

  void _schedule() {
    if (_disposed ||
        _evaluated ||
        !_foreground ||
        !_root ||
        _pointers.isNotEmpty ||
        _idle?.isActive == true) {
      return;
    }
    _idle = Timer(const Duration(seconds: 3), () => unawaited(_evaluate()));
  }

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    _root = topRoute.isFirst;
    if (!_root) clear();
    interaction();
  }

  @override
  void didStartUserGesture(
    Route<dynamic> route,
    Route<dynamic>? previousRoute,
  ) {
    _dragging = true;
    interaction();
  }

  @override
  void didStopUserGesture() {
    _dragging = false;
    interaction();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _evaluated = false;
    } else {
      _pointers.clear();
      clear();
    }
    interaction();
  }

  void clear() {
    if (!_disposed && notice.value != null) notice.value = null;
  }

  Future<bool> _assistantUnused() async {
    if (!assistantReady() || !store.ai.ready || !store.ai.enabled) return false;
    try {
      return !await store.ai.hasUsedAssistant();
    } catch (_) {
      return false;
    }
  }

  Future<bool> _widgetMissing() async {
    if (!HomeWidgetBridge.supported) return false;
    try {
      return (await HomeWidgetBridge.status())['count'] == 0;
    } catch (_) {
      return false;
    }
  }

  Future<void> _evaluate() async {
    if (!_available || _evaluated) return;
    final schedule = store.snapshot;
    if (schedule == null || schedule.courses.isEmpty) return;
    final generation = _activity;
    final now = DateTime.now();
    final next = OccurrenceResolver(schedule).at(now).next;
    final preferences = store.preferences;
    final permission = p2PermissionTip(
      preferences,
      store.reminderStatus,
      classSoon:
          next != null &&
          p2OccurrenceStart(next).difference(now) <= const Duration(hours: 48),
    );
    P2Tip? selected;
    if (permission != null && p2MayShowTip(preferences, permission, now)) {
      selected = permission;
    } else if (_random.nextDouble() < .20) {
      final eligible = <P2Tip>[
        if (p2MayShowTip(preferences, P2Tip.assistant, now) &&
            await _assistantUnused())
          P2Tip.assistant,
        if (p2MayShowTip(preferences, P2Tip.widget, now) &&
            await _widgetMissing())
          P2Tip.widget,
      ];
      if (eligible.isNotEmpty) {
        selected = eligible[_random.nextInt(eligible.length)];
      }
    }
    if (!_available || _activity != generation || _evaluated) return;
    _evaluated = true;
    if (selected != null && p2MayShowTip(store.preferences, selected, now)) {
      notice.value = _build(selected);
    }
  }

  P2Notice _build(P2Tip tip) {
    final (icon, title, description, action) = switch (tip) {
      P2Tip.notifications => (
        Icons.notifications_none_rounded,
        '课程提醒未获授权',
        '允许通知后，课前提醒才能送达。',
        '检查通知',
      ),
      P2Tip.liveCard => (
        Icons.timer_outlined,
        '实时课程卡片未获授权',
        '开启后可在支持的系统界面查看课程进度。',
        '查看开启方式',
      ),
      P2Tip.assistant => (
        Icons.auto_awesome_outlined,
        '试试课汐助手',
        '可以直接问「我明天几点上第一节课？」',
        '试一试',
      ),
      P2Tip.widget => (
        Icons.widgets_outlined,
        '在桌面看下一节课',
        '一眼看到上课时间和地点。',
        '查看添加方法',
      ),
    };
    return P2Notice(
      key: ValueKey('tip-${tip.name}'),
      icon: icon,
      title: title,
      description: description,
      lifetime: const Duration(seconds: 6),
      onShown: () => unawaited(_record(tip)),
      actions: [(label: action, run: () => open(tip), primary: true)],
    );
  }

  Future<void> _record(P2Tip tip) async {
    // The visit is already consumed in memory. A database failure cannot
    // restart the banner within this visit.
    try {
      await store.recordTipExposure(tip.name, DateTime.now());
    } catch (error) {
      debugPrint('Could not save tip exposure: $error');
    }
  }

  void dispose() {
    _disposed = true;
    _idle?.cancel();
    store.removeListener(_schedule);
    store.ai.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
    notice.dispose();
  }
}
