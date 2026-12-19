import 'package:flutter/services.dart';

import 'domain/reminder_plan.dart';

class ReminderStatus {
  const ReminderStatus(this.data);
  final Map<String, dynamic> data;
  bool get supported => data['supported'] == true;
  bool get notificationsAllowed => data['notificationsAllowed'] == true;
  bool get exact => data['exactAlarmsAllowed'] == true;
  bool get powerSave => data['powerSave'] == true;
  bool get batteryOptimized => data['batteryOptimized'] == true;
  bool get sourceValid => data['sourceValid'] == true;
  bool get checkNeeded => data['checkNeeded'] == true;
  bool get doNotDisturb => data['doNotDisturb'] == true;
  String get manufacturer => data['manufacturer'] as String? ?? '';
  int channelImportance(String kind) =>
      (data['${kind}ChannelImportance'] as num?)?.toInt() ?? 0;
  int get registeredWakeCount =>
      (data['registeredWakeCount'] as num?)?.toInt() ?? 0;
  DateTime? get pendingTestAt =>
      data['pendingTestAt'] is num && (data['pendingTestAt'] as num) > 0
      ? DateTime.fromMillisecondsSinceEpoch(
          (data['pendingTestAt'] as num).toInt(),
        )
      : null;
  bool channelAllowed(String kind) => data['${kind}ChannelAllowed'] == true;
  int get eventCount => data['eventCount'] as int? ?? 0;
  DateTime? get nextAt => data['nextAt'] is num
      ? DateTime.fromMillisecondsSinceEpoch((data['nextAt'] as num).toInt())
      : null;
  String? get error => data['error'] as String?;
  String get mode => data['mode'] as String? ?? 'off';
  String get liveDetail => data['liveDetail'] as String? ?? '正在检查本机实时通知能力';
  String? get liveError => data['liveError'] as String?;
  bool get liveVisible => data['liveVisible'] == true;
  bool get liveChannelAllowed => data['liveChannelAllowed'] == true;
  bool get liveFocusAllowed => data['liveFocusAllowed'] == true;
  bool get livePromotionAllowed => data['livePromotionAllowed'] == true;
  String get liveVendor => data['liveVendor'] as String? ?? 'android';
  String get liveLastResult => data['liveLastResult'] as String? ?? '';
  bool get localIslandSupported => data['localIslandSupported'] == true;
  bool get localIslandEnabled => data['localIslandEnabled'] == true;
  bool get shizukuInstalled => data['shizukuInstalled'] == true;
  bool get shizukuRunning => data['shizukuRunning'] == true;
  bool get shizukuAuthorized => data['shizukuAuthorized'] == true;
  bool get localIslandRecoveryPending =>
      data['localIslandRecoveryPending'] == true;
  String? get localIslandLastAttempt =>
      data['localIslandLastAttempt'] as String?;
  String get localIslandDetail =>
      data['localIslandDetail'] as String? ?? '正在检查兼容条件…';
  String? get localIslandError => data['localIslandError'] as String?;
}

class LocalReminders {
  static const channel = MethodChannel('app.ruqiclass.carp/reminders');
  Future<ReminderStatus> _status(String method, [Object? arguments]) async {
    try {
      final result = await channel.invokeMapMethod<String, dynamic>(
        method,
        arguments,
      );
      if (result == null) throw StateError('提醒服务未返回状态');
      return ReminderStatus(result);
    } on MissingPluginException {
      return const ReminderStatus({
        'supported': false,
        'error': '当前环境不支持 Android 本地提醒',
      });
    }
  }

  Future<ReminderStatus> status() => _status('status');
  Future<ReminderStatus> replace(ReminderPlan plan) =>
      _status('replace', plan.toJson());
  Future<bool> requestPermission() async =>
      await channel.invokeMethod<bool>('requestPermission') ?? false;
  Future<void> openSettings(String target) =>
      channel.invokeMethod<void>(target);
  Future<bool> test() async =>
      await channel.invokeMethod<bool>('test') ?? false;
  Future<bool> testDelayed() async =>
      await channel.invokeMethod<bool>('testDelayed') ?? false;
  Future<void> cancelDelayedTest() =>
      channel.invokeMethod<void>('cancelDelayedTest');
  Future<void> acknowledgeCheck() =>
      channel.invokeMethod<void>('acknowledgeCheck');
  Future<List<Map<String, dynamic>>> diagnostics() async =>
      (await channel.invokeListMethod<dynamic>('diagnostics') ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
  Future<bool> testLive() async =>
      await channel.invokeMethod<bool>('testLive') ?? false;
  Future<void> cancelLiveTest() => channel.invokeMethod<void>('cancelLiveTest');
  Future<ReminderStatus> setLocalIsland(bool enabled) =>
      _status('setLocalIsland', enabled);
  Future<ReminderStatus> restoreLocalIsland() => _status('restoreLocalIsland');
  Future<bool> requestIslandPermission() async =>
      await channel.invokeMethod<bool>('requestIslandPermission') ?? false;
}
