import 'dart:async';

import 'package:flutter/material.dart';

import 'r12/step_flow.dart';

import 'local_preferences.dart';
import 'p2_setup.dart';
import 'p2_store.dart';
import 'p2_visual.dart';
import 'p4_live_course_card.dart';
import 'p4_reminder_check.dart';
import 'p4_island_setup.dart';

class P4ReminderPage extends StatefulWidget {
  const P4ReminderPage({super.key, required this.store, this.openLive = false});
  final P2Store store;
  final bool openLive;
  @override
  State<P4ReminderPage> createState() => _P4ReminderPageState();
}

class _P4ReminderPageState extends State<P4ReminderPage>
    with WidgetsBindingObserver {
  bool _busy = false;
  Timer? _testRefresh;
  P2Store get store => widget.store;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(store.refreshReminders());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(store.refreshReminders());
  }

  @override
  void dispose() {
    _testRefresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _action(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(LocalPreferences value) => _action(() async {
    await store.savePreferences(value.copyWith(reminderPrompted: true));
    store.haptics.selection(enabled: store.preferences.hapticFeedback);
  });
  Future<void> _enable(bool value) => _action(() async {
    // Save explicit intent first; denial leaves a visible permission warning.
    await store.savePreferences(
      store.preferences.copyWith(
        remindersEnabled: value,
        reminderPrompted: true,
      ),
    );
    if (value &&
        mounted &&
        store.reminderStatus?.notificationsAllowed != true) {
      await store.reminders.requestPermission();
      await store.refreshReminders();
    }
    if (value && mounted && store.reminderStatus?.supported == true) {
      await _openCheck();
    }
    store.haptics.selection(enabled: store.preferences.hapticFeedback);
  });
  Widget _status(
    String title,
    String text, {
    String? button,
    VoidCallback? onTap,
  }) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 5),
        Text(text, style: const TextStyle(fontSize: 12, height: 1.6)),
        if (button != null)
          TextButton(onPressed: _busy ? null : onTap, child: Text(button)),
      ],
    ),
  );
  void _settings(String target) =>
      _action(() => store.reminders.openSettings(target));
  Future<void> _openCheck() => Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => P4ReminderCheckPage(store: store)),
  );
  Future<void> _delayedTest() => _action(() async {
    final scheduled = await store.reminders.testDelayed();
    await store.refreshReminders();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          scheduled
              ? '已登记一分钟后测试。请返回桌面或锁屏，确认是否收到通知；未允许精确提醒时可能延迟。'
              : '测试未能登记，请检查通知权限、课前提醒类别及课表同步状态。',
        ),
      ),
    );
    _testRefresh?.cancel();
    if (scheduled) {
      _testRefresh = Timer(const Duration(seconds: 62), () {
        if (mounted) unawaited(store.refreshReminders());
      });
    }
  });
  Future<void> _localIsland(bool enabled) => _action(() async {
    if (enabled) {
      final confirmed = await confirmIslandMode(context);
      if (confirmed != true || !mounted) return;
    }
    await store.reminders.setLocalIsland(enabled);
    await store.refreshReminders();
  });
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final prefs = store.preferences;
      final status = store.reminderStatus;
      final canSave =
          !_busy && !store.savingPreferences && store.preferencesError == null;
      final available = canSave && status?.supported == true;
      final next = status?.nextAt;
      final nextText = next == null
          ? '暂无待发送提醒；到点后已过期的提醒会跳过。'
          : '${next.month}月${next.day}日 ${next.hour.toString().padLeft(2, '0')}:${next.minute.toString().padLeft(2, '0')} · ${status!.eventCount} 条有效提醒';
      return P2BrandedScaffold(
        title: '提醒与实时状态',
        titleInset: p2BackToolbarExtent,
        onBack: () => Navigator.of(context).pop(),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent, 18, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const P2PageIntro(
                eyebrow: 'LOCAL REMINDERS',
                title: '提醒与实时状态',
                description: '',
              ),
              const SizedBox(height: 18),
              if (status?.supported == false)
                _status('系统提醒不可用', '仍可在日程或课表查看课程时间。')
              else if (status?.supported == true &&
                  !status!.notificationsAllowed)
                _status(
                  '通知权限未开启',
                  '允许通知后，才能收到课程提醒和实时卡片。',
                  button: '系统通知设置',
                  onTap: () => _settings('notificationSettings'),
                ),
              if (status != null &&
                  (!status.supported || !status.notificationsAllowed))
                const SizedBox(height: 12),
              P2FormSection(
                key: const Key('reminder-preferences-card'),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    children: [
                      SwitchListTile.adaptive(
                        key: const Key('reminders-enabled'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('开启课程提醒'),
                        subtitle: const Text('默认关闭，可随时撤销所有课程提醒'),
                        value: prefs.remindersEnabled,
                        onChanged:
                            (prefs.remindersEnabled ? canSave : available)
                            ? _enable
                            : null,
                      ),
                      const Divider(),
                      if (!prefs.remindersEnabled)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 6),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '以下偏好已保存，开启课程提醒后生效',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      for (final (key, title, description, value) in [
                        (
                          'before',
                          '课前提醒',
                          '上课前 15 分钟弹出，开课后再留 10 分钟方便找教室',
                          prefs.remindBefore,
                        ),
                        (
                          'ending',
                          '下课提醒',
                          '下课前 5 分钟显示倒计时，到下课时结束',
                          prefs.remindEnding,
                        ),
                        (
                          'after',
                          '下一节提示',
                          '下课后显示未来 7 天内的下一节，保留 2 分钟',
                          prefs.remindAfter,
                        ),
                      ])
                        SwitchListTile.adaptive(
                          key: Key('reminders-$key'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(title),
                          subtitle: Text(
                            description,
                            style: const TextStyle(fontSize: 12),
                          ),
                          value: prefs.remindersEnabled && value,
                          onChanged: available && prefs.remindersEnabled
                              ? (v) => _save(switch (key) {
                                  'before' => prefs.copyWith(remindBefore: v),
                                  'ending' => prefs.copyWith(remindEnding: v),
                                  _ => prefs.copyWith(remindAfter: v),
                                })
                              : null,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              R12Fold(
                key: const Key('reminder-fold-live'),
                initiallyOpen: widget.openLive,
                title: '实时课程卡片',
                subtitle: switch (status?.liveVendor) {
                  'xiaomi' => '超级岛 · 通知栏倒计时',
                  'oppo' => '流体云 · 通知栏倒计时',
                  _ => '通知栏倒计时 · 厂商支持说明',
                },
                child: Column(
                  children: [
                    P2FormSection(
                      child: Material(
                        type: MaterialType.transparency,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '课程实时状态',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SwitchListTile.adaptive(
                              key: const Key('reminders-live'),
                              contentPadding: EdgeInsets.zero,
                              title: const Text('实时课程卡片'),
                              subtitle: const Text(
                                '超级岛 / 流体云 / 系统倒计时，按本机能力适配',
                                style: TextStyle(fontSize: 12, height: 1.5),
                              ),
                              value:
                                  prefs.remindersEnabled &&
                                  prefs.liveActivities,
                              onChanged: canSave && prefs.remindersEnabled
                                  ? (value) => _save(
                                      prefs.copyWith(liveActivities: value),
                                    )
                                  : null,
                            ),
                            if (!prefs.remindersEnabled)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 12),
                                child: Text(
                                  '开启上方课程提醒后生效；可与课前、下课提醒分别设置。',
                                  style: TextStyle(fontSize: 12, height: 1.6),
                                ),
                              ),
                            _status(
                              '本机呈现能力',
                              status?.liveDetail ?? '正在检查本机系统…',
                            ),
                            if (status != null && status.liveVendor != 'xiaomi')
                              _status('超级岛', '适用于支持该功能的小米系设备。'),
                            if (status != null && status.liveVendor != 'oppo')
                              _status('流体云', '适用于支持实时通知的 OPPO 系统。'),
                            if (status?.supported == true) ...[
                              const SizedBox(height: 12),
                              CourseLivePreview(
                                reduceMotion: prefs.reduceMotion,
                              ),
                            ],
                            if (status?.liveError != null)
                              _status('实时状态需要检查', status!.liveError!),
                            if (status?.liveVisible == true)
                              _status('当前状态', '课程实时卡片已提交，可在系统通知栏查看。'),
                            if (status?.liveLastResult.isNotEmpty == true)
                              _status('最近一次提交', status!.liveLastResult),
                            if (status?.liveVendor == 'xiaomi') ...[
                              const SizedBox(height: 14),
                              const Divider(),
                              SwitchListTile.adaptive(
                                key: const Key('local-island-enabled'),
                                contentPadding: EdgeInsets.zero,
                                title: const Text('超级岛实验模式'),
                                subtitle: const Text(
                                  '通过 Shizuku 授权 · 默认关闭',
                                  style: TextStyle(fontSize: 12, height: 1.6),
                                ),
                                value: status!.localIslandEnabled,
                                // R12b: never a dead grey switch. When something
                                // is missing, a tap opens the guide at that step.
                                onChanged: _busy
                                    ? null
                                    : (value) async {
                                        if (status.localIslandEnabled ||
                                            (status.localIslandSupported &&
                                                !status
                                                    .localIslandRecoveryPending)) {
                                          await _localIsland(value);
                                          return;
                                        }
                                        await Navigator.of(context).push<void>(
                                          MaterialPageRoute(
                                            builder: (_) => P4IslandSetupPage(
                                              reminders: store.reminders,
                                              initialStatus:
                                                  store.reminderStatus,
                                            ),
                                          ),
                                        );
                                        await store.refreshReminders();
                                      },
                              ),
                              Text(
                                status.localIslandDetail,
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.7,
                                ),
                              ),
                              TextButton.icon(
                                key: const Key('island-guide-entry'),
                                onPressed: _busy
                                    ? null
                                    : () async {
                                        await Navigator.of(context).push<void>(
                                          MaterialPageRoute(
                                            builder: (_) => P4IslandSetupPage(
                                              reminders: store.reminders,
                                              initialStatus:
                                                  store.reminderStatus,
                                            ),
                                          ),
                                        );
                                        await store.refreshReminders();
                                      },
                                icon: const Icon(
                                  Icons.help_outline_rounded,
                                  size: 18,
                                ),
                                label: const Text('Shizuku 授权指引'),
                              ),
                              if (status.localIslandError != null)
                                _status('兼容状态', status.localIslandError!),
                              if (status.localIslandRecoveryPending)
                                TextButton.icon(
                                  key: const Key('local-island-restore'),
                                  onPressed: _busy
                                      ? null
                                      : () => _action(() async {
                                          await store.reminders
                                              .restoreLocalIsland();
                                          await store.refreshReminders();
                                        }),
                                  icon: const Icon(Icons.restore_rounded),
                                  label: const Text('恢复小米服务联网'),
                                ),
                              const SizedBox(height: 8),
                              const Text(
                                '开启后点击下方「测试实时卡片」，在手机上检查超级岛；提示已提交不代表系统已展示。',
                                style: TextStyle(fontSize: 12, height: 1.7),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                OutlinedButton.icon(
                                  key: const Key('reminders-live-test'),
                                  onPressed:
                                      _busy ||
                                          status?.notificationsAllowed != true
                                      ? null
                                      : () => _action(() async {
                                          final sent = await store.reminders
                                              .testLive();
                                          await store.refreshReminders();
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      sent
                                                          ? '演示卡片已发送，约 1 分钟后自动结束；请查看系统通知栏'
                                                          : '演示未发送，请检查通知权限和课程实时状态类别',
                                                    ),
                                                  ),
                                                );
                                          }
                                        }),
                                  icon: const Icon(
                                    Icons.play_circle_outline_rounded,
                                  ),
                                  label: const Text('测试实时卡片'),
                                ),
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _settings('liveSettings'),
                                  child: const Text('系统实时通知设置'),
                                ),
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _action(
                                          store.reminders.cancelLiveTest,
                                        ),
                                  child: const Text('结束演示'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              '课前 15 分钟开始，跟随上课与下课自动切换。倒计时交给系统运行，应用不会逐秒唤醒；收起本节后不再重复显示。厂商授权、系统版本及后台限制会影响实际呈现。',
                              style: TextStyle(fontSize: 12, height: 1.7),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (status?.supported == true) ...[
                TextButton.icon(
                  key: const Key('reminder-check-open'),
                  onPressed: _busy ? null : _openCheck,
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(status!.checkNeeded ? '权限待检查' : '权限检查'),
                ),
                const SizedBox(height: 12),
              ],
              R12Fold(
                key: const Key('reminder-fold-diag'),
                title: '系统权限与诊断',
                subtitle: '发一条测试通知，查看提醒状态',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    P2FormSection(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '系统与提醒状态',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (status == null)
                            const Padding(
                              padding: EdgeInsets.only(top: 12),
                              child: Text('正在读取本机状态…'),
                            ),
                          if (store.reminderError != null)
                            _status(
                              '提醒需要检查',
                              '提醒计划尚未成功同步：${store.reminderError}。课程数据已保留。',
                              button: '重新同步',
                              onTap: () => _action(store.refreshReminders),
                            ),
                          if (status?.supported == true) ...[
                            _status(
                              '通知权限',
                              status!.notificationsAllowed
                                  ? '已允许应用发送通知'
                                  : '系统尚未允许通知，开启权限后才能收到提醒。',
                              button: status.notificationsAllowed
                                  ? '系统通知设置'
                                  : '允许通知',
                              onTap: () => _action(() async {
                                if (!status.notificationsAllowed) {
                                  await store.reminders.requestPermission();
                                  await store.refreshReminders();
                                }
                                if (status.notificationsAllowed ||
                                    store
                                            .reminderStatus
                                            ?.notificationsAllowed !=
                                        true) {
                                  await store.reminders.openSettings(
                                    'notificationSettings',
                                  );
                                }
                                await store.refreshReminders();
                              }),
                            ),
                            if (!status.channelAllowed('before') ||
                                !status.channelAllowed('ending') ||
                                !status.channelAllowed('after'))
                              _status('通知类别', '系统中部分通知类别已关闭，可在系统通知设置中分别调整。'),
                            _status(
                              '准时提醒',
                              status.exact
                                  ? '已允许精确提醒；省电和厂商后台限制仍可能影响提醒。'
                                  : '当前使用非精确提醒，系统可能延迟发送，超过有效时间则跳过。',
                              button: '管理准时提醒权限',
                              onTap: () => _settings('exactSettings'),
                            ),
                            _status(
                              '后台与省电',
                              status.powerSave
                                  ? '当前处于省电模式，提醒可能受到影响。'
                                  : status.batteryOptimized
                                  ? '系统电池优化已开启。可按需检查本应用后台设置。'
                                  : '本应用未受系统电池优化限制；厂商设置仍可能影响后台。',
                              button: '查看应用后台设置',
                              onTap: () => _settings('batterySettings'),
                            ),
                            _status(
                              prefs.remindersEnabled ? '下一次提醒' : '提醒已关闭',
                              prefs.remindersEnabled
                                  ? nextText
                                  : '不会安排或发送课程提醒。',
                            ),
                            OutlinedButton.icon(
                              key: const Key('reminders-test'),
                              onPressed: _busy || !status.notificationsAllowed
                                  ? null
                                  : () => _action(() async {
                                      final sent = await store.reminders.test();
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  sent
                                                      ? '已请求发送测试通知，请查看系统通知栏'
                                                      : '测试通知未发送，请检查系统权限和通知类别',
                                                ),
                                              ),
                                            );
                                      }
                                    }),
                              icon: const Icon(
                                Icons.notifications_active_outlined,
                              ),
                              label: const Text('立即测试'),
                            ),
                            OutlinedButton.icon(
                              key: const Key('reminders-test-delayed'),
                              onPressed: _busy || !status.notificationsAllowed
                                  ? null
                                  : _delayedTest,
                              icon: const Icon(Icons.timer_outlined),
                              label: const Text('一分钟后测试'),
                            ),
                            if (status.pendingTestAt != null) ...[
                              Text(
                                '等待系统触发测试 · ${status.pendingTestAt!.hour.toString().padLeft(2, '0')}:${status.pendingTestAt!.minute.toString().padLeft(2, '0')}:${status.pendingTestAt!.second.toString().padLeft(2, '0')}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.6,
                                ),
                              ),
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _action(() async {
                                        await store.reminders
                                            .cancelDelayedTest();
                                        await store.refreshReminders();
                                      }),
                                child: const Text('取消后台测试'),
                              ),
                            ],
                            TextButton.icon(
                              key: const Key('reminder-diagnostics-open'),
                              onPressed: _busy
                                  ? null
                                  : () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            P4ReminderDiagnosticsPage(
                                              reminders: store.reminders,
                                            ),
                                      ),
                                    ),
                              icon: const Icon(Icons.receipt_long_outlined),
                              label: const Text('查看提醒诊断'),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '提醒重叠时，课前优先于下课，下课优先于下一节提示。已错过、被替代的提醒不补发。强行停止应用后，需要再次打开应用恢复调度；重启后需先解锁设备。立即测试检查显示，一分钟后测试用于检查后台触发；测试记录不代表一定看到了横幅。',
                      style: TextStyle(fontSize: 12, height: 1.7),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
